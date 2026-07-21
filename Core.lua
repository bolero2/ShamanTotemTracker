local ADDON_NAME, STT = ...

-----------------------------------------------------------
-- Shaman Totem Tracker v2 - Core state engine
--
-- Midnight (12.x) marks combat data as "secret values": numbers/strings
-- returned by APIs like GetTotemInfo and C_Spell.GetSpellCooldown may be
-- unreadable by addon Lua (comparisons/arithmetic error), while UI widgets
-- (Cooldown frames) can still consume them. The engine therefore keeps
-- THREE layers of truth:
--
--   L1  Widget passthrough - raw (possibly secret) values go straight into
--       Cooldown widgets; the widget renders sweep + countdown numbers
--       natively, so what the user SEES is always Blizzard-accurate.
--   L2  Exact reads - every read goes through SafeNumber(); when values are
--       clean (at minimum out of combat) we get exact state for logic.
--   L3  Event estimates - UNIT_SPELLCAST_SUCCEEDED (clean spellIDs) +
--       PLAYER_TOTEM_UPDATE (clean slot) + TotemData.TotemMeta durations
--       drive state when reads are secret. Estimates are labeled as such.
-----------------------------------------------------------

ShamanTotemTracker = STT
STT.version = "2.0.0"

local L = STT.L
local TD = STT.TotemData

-- Totem slot capacity is DYNAMIC in Midnight: more than the classic 4
-- totems can be down at once (6 observed live). Start from the client
-- constant (floor of 6) and grow whenever an event reports a higher slot.
STT.maxSlots = math.max(tonumber(MAX_TOTEMS) or 4, 6)

function STT:EnsureSlotCapacity(slot)
    if slot and slot > self.maxSlots then
        self.maxSlots = slot
    end
end

-----------------------------------------------------------
-- Default saved variables (v1 keys preserved for migration)
-----------------------------------------------------------
local DEFAULTS = {
    scale = 1.0,
    locked = false,
    showMinimap = true,
    minimapPos = 220,

    iconSize = 42,
    iconSpacing = 4,
    showCountdown = true,
    columns = 0,   -- 0 = auto (all icons in one row)
    rows = 0,      -- 0 = auto

    framePoint = { "CENTER", nil, "CENTER", 0, -220 },

    alertsEnabled = true,
    alertText = true,
    expiryWarning = 3,
    soundReady = true,           -- chime when an opted-in totem is usable again
    soundExpire = false,         -- sound when a totem expires
    soundWarning = false,        -- sound on the "expiring soon" warning
    readyAlertEnabled = true,
    readyAlerts = {},            -- [tostring(spellID)] = true (per-totem opt-in)

    manualTotems = {},
    ignoredTotems = {},
    totemHistory = {},
    learnedDurations = {},       -- [spellID] = last clean-read FULL duration

    -- v2
    showActiveRow = true,        -- 4-socket "what is down right now" strip
    clickToCast = true,          -- grid icons are secure cast buttons
    visibility = "always",       -- "always" | "combat" | "smart"
}
STT.HISTORY_MAX = 50

-----------------------------------------------------------
-- Runtime state
-----------------------------------------------------------
-- [slot] = { occupied, spellID, rawStart, rawDur, rawIcon, estStart, estDur }
STT.slots = {}
-- [canonical spellID] = { spellID, slot, startTime, duration, warned, exact }
STT.activeTotems = {}
-- [canonical spellID] = GetTime() of last cast (L3 cooldown estimates)
STT.lastCastAt = {}
-- name -> canonical spellID (rebuilt on every spellbook scan)
STT.nameToSpell = {}

STT._pendingCast = nil    -- { spellID, t } set on totem cast, consumed by slot update

-----------------------------------------------------------
-- Core frame
-----------------------------------------------------------
local CoreFrame = CreateFrame("Frame", "ShamanTotemTrackerCore", UIParent)
STT.CoreFrame = CoreFrame

local updateElapsed = 0
local UPDATE_INTERVAL = 0.2

local function IsShaman()
    local _, className = UnitClass("player")
    return className == "SHAMAN"
end

local function SafeCall(label, fn, ...)
    if not fn then return end
    local ok, err = pcall(fn, ...)
    if not ok then
        print(format("|cffff4040[STT]|r %s error: %s", label, tostring(err)))
    end
end

-----------------------------------------------------------
-- Secret-safe primitives
-----------------------------------------------------------
-- Reads a possibly-secret value as a plain Lua number.
-- Returns a clean number, or nil when the value is nil/secret/non-numeric.
-- Fast path: 12.0's issecretvalue(). Fallback: pcall'd arithmetic (works
-- under every secrecy semantic - if an operation throws, we report nil).
function STT.SafeNumber(v)
    if issecretvalue and issecretvalue(v) then return nil end
    local ok, n = pcall(function()
        local x = v + 0
        if x > -math.huge and x < math.huge then return x end
        return nil
    end)
    if ok and n ~= nil then return n end
    return nil
end

-- Reads a possibly-secret boolean. Returns true/false, or nil if unreadable.
function STT.SafeBool(v)
    if issecretvalue and issecretvalue(v) then return nil end
    local ok, b = pcall(function()
        if v == true then return true end
        if v == false or v == nil then return false end
        return true   -- non-boolean truthy
    end)
    if ok then return b end
    return nil
end

-- Category-level secrecy predicates (C_Secrets, 12.0+). Return true/false,
-- or nil when the API is unavailable.
function STT.AreCooldownsSecret()
    if C_Secrets and C_Secrets.ShouldCooldownsBeSecret then
        local ok, v = pcall(C_Secrets.ShouldCooldownsBeSecret)
        if ok then return v and true or false end
    end
    return nil
end

function STT.IsTotemSlotSecret(slot)
    if C_Secrets and C_Secrets.ShouldTotemSlotBeSecret then
        local ok, v = pcall(C_Secrets.ShouldTotemSlotBeSecret, slot)
        if ok then return v and true or false end
    end
    return nil
end

-- Spell cooldown, raw. startTime/duration may be secret - pass to widgets,
-- or read through SafeNumber. isActive/isOnGCD are NeverSecret in 12.x, so
-- they give an exact "on cooldown?" answer even mid-combat.
function STT.GetSpellCooldownRaw(spellID)
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, info = pcall(C_Spell.GetSpellCooldown, spellID)
        if ok and type(info) == "table" then
            return info.startTime, info.duration, info.isEnabled,
                info.isActive, info.isOnGCD
        end
        return nil
    end
    if GetSpellCooldown then
        local ok, s, d, e = pcall(GetSpellCooldown, spellID)
        if ok then return s, d, e end
    end
    return nil
end

-- Spell charges, raw.
function STT.GetSpellChargesRaw(spellID)
    if C_Spell and C_Spell.GetSpellCharges then
        local ok, info = pcall(C_Spell.GetSpellCharges, spellID)
        if ok and type(info) == "table" then
            return info.currentCharges, info.maxCharges,
                info.cooldownStartTime, info.cooldownDuration
        end
        return nil
    end
    if GetSpellCharges then
        local ok, c, m, s, d = pcall(GetSpellCharges, spellID)
        if ok then return c, m, s, d end
    end
    return nil
end

-- Totem slot query, raw. First return is a CLEAN occupancy verdict when one
-- can be derived without touching secrets (nil = unknown, decide via events).
local function QueryTotemSlotRaw(slot)
    if C_Totem and C_Totem.GetTotemInfo then
        local ok, info = pcall(C_Totem.GetTotemInfo, slot)
        if not ok then return nil end
        if info == nil then return false end          -- empty slot: clean nil
        if type(info) ~= "table" then return nil end
        return STT.SafeBool(info.haveTotem),          -- may still be nil
            info.name, info.startTime, info.duration, info.icon
    end
    if GetTotemInfo then
        local ok, have, name, start, dur, icon = pcall(GetTotemInfo, slot)
        if not ok then return nil end
        return STT.SafeBool(have), name, start, dur, icon
    end
    return nil
end
STT.QueryTotemSlotRaw = QueryTotemSlotRaw

-----------------------------------------------------------
-- Meta helpers
-----------------------------------------------------------
-- Cooldown estimate. Primary source is the spell's REAL base cooldown from
-- the client (static data, not subject to secrecy) - this covers spells the
-- curated meta knows nothing about (토템 재배치 showed a 17-minute sweep
-- because the unknown-meta fallback was 999s). The curated meta only steps
-- in when the API has nothing, honoring spec variants (Surging 60s Enh /
-- 25s Resto).
function STT:GetMetaCooldown(spellID)
    if GetSpellBaseCooldown then
        local ok, cdMS = pcall(GetSpellBaseCooldown, spellID)
        local n = ok and tonumber(cdMS) or nil
        if n and n > 0 then return n / 1000 end
    end
    local meta = TD:GetMeta(spellID)
    local spec
    local ok, s = pcall(function()
        if GetSpecialization then return GetSpecialization() end
        if C_SpecializationInfo and C_SpecializationInfo.GetSpecialization then
            return C_SpecializationInfo.GetSpecialization()
        end
    end)
    if ok then spec = s end
    if spec == 3 and meta.cooldownResto then return meta.cooldownResto end
    return meta.cooldown or 0
end

-----------------------------------------------------------
-- Active totem bookkeeping
-----------------------------------------------------------
local function CanonicalSpellID(spellID)
    if not spellID then return nil end
    local idx = TD.spellIndex and TD.spellIndex[spellID]
    if idx and TD.playerTotems and TD.playerTotems[idx] then
        return TD.playerTotems[idx].spellID
    end
    return spellID
end

local function SetSlotActive(slot, spellID, startTime, duration, exact)
    local newly = STT.activeTotems[spellID] == nil
    STT.activeTotems[spellID] = {
        spellID = spellID,
        slot = slot,
        startTime = startTime,
        duration = duration,
        warned = false,
        exact = exact and true or false,
    }
    if newly and STT.Alerts and STT.db and STT.db.alertsEnabled then
        STT.Alerts:OnTotemSummoned(slot, spellID)
    end
end

local function ClearSlot(slot, notify)
    local s = STT.slots[slot]
    if not s then return end
    local prev = s.spellID
    s.occupied, s.spellID = false, nil
    s.estStart, s.estDur = nil, nil
    s.rawStart, s.rawDur, s.rawIcon = nil, nil, nil
    s.stretch = nil
    -- Only drop the active record if it belongs to THIS slot (the same spell
    -- can occupy two slots, e.g. Healing Stream with two charges).
    local a = prev and STT.activeTotems[prev]
    if a and (a.slot == slot or a.slot == nil) then
        STT.activeTotems[prev] = nil
        if notify and STT.Alerts and STT.db and STT.db.alertsEnabled then
            STT.Alerts:OnTotemRemoved(slot, prev)
        end
    end
end

-- The heart of active-totem tracking. isEvent = true when driven by a real
-- PLAYER_TOTEM_UPDATE, false for bulk resync sweeps.
local function OnTotemUpdate(slot, isEvent)
    if not slot or slot < 1 then return end
    STT:EnsureSlotCapacity(slot)
    local s = STT.slots[slot]
    if not s then
        s = {}
        STT.slots[slot] = s
    end

    local occupied, rawName, rawStart, rawDur, rawIcon = QueryTotemSlotRaw(slot)
    local now = GetTime()

    -- L2: clean numbers give us exact truth
    local cleanDur = STT.SafeNumber(rawDur)
    local cleanStart = STT.SafeNumber(rawStart)
    if occupied == nil and cleanDur then
        occupied = cleanDur > 0
    end

    local pending = STT._pendingCast
    local pendingFresh = pending and (now - pending.t) < 1.0

    -- Secret world: in combat the slot reads carry no information at all
    -- (even empty slots can read unreadable - confirmed live via ghost
    -- cells on every natural expiry), so classification must come from
    -- CONTEXT instead:
    --  * event right after a totem cast          -> placement (bind pending)
    --  * event on an OCCUPIED slot, no cast      -> expiry/destroy: clear it
    --    (keeping it alive turned every natural expiry into a ghost cell)
    --  * event on an EMPTY slot, no cast         -> anonymous placement
    --    (proc totems like Totem of Wrath landing without a player cast)
    --  * bulk resync sweep (no event)            -> keep current state
    --    (a mid-combat rescan must never wipe slots - Surging Totem case)
    if occupied == nil then
        if isEvent then
            if pendingFresh then
                occupied = true
            elseif s.occupied then
                occupied = false
            else
                occupied = true
            end
        else
            return
        end
    end

    if occupied then
        s.rawStart, s.rawDur, s.rawIcon = rawStart, rawDur, rawIcon

        -- Bind the slot to a spell. Priority: fresh cast correlation, then
        -- the slot's own (clean) name - which also OVERRIDES a stale binding
        -- because Midnight RESHUFFLES slot contents as totems come and go -
        -- and only as a last resort the previous binding (secret name).
        -- The nil check lives INSIDE the pcall: even comparing a secret
        -- string against nil is a blocked operation.
        local spellID
        if pendingFresh then
            spellID = pending.spellID
            STT._pendingCast = nil
        end
        if not spellID then
            local okN, sid = pcall(function()
                return rawName and STT.nameToSpell[rawName] or nil
            end)
            if okN and sid then spellID = sid end
        end
        if not spellID then
            spellID = s.spellID
        end

        -- Slot now holds a different totem. The old one was EVICTED from
        -- this slot but may well still be alive in the world: Midnight only
        -- exposes a handful of slots of data, and extra totems push older
        -- ones out of the API's view. DEMOTE its record to slotless instead
        -- of deleting it - the display keeps showing it, and its lifetime is
        -- governed by the recorded (exact or estimated) duration. If the
        -- totem merely moved to another slot, that slot's own update
        -- re-promotes the record.
        local prevBound = s.spellID
        if prevBound and spellID and prevBound ~= spellID then
            local a = STT.activeTotems[prevBound]
            if a and a.slot == slot then
                a.slot = nil
            end
        end

        s.occupied = true
        s.spellID = spellID

        -- Learn real durations from clean reads: talents can change them
        -- (e.g. Earthgrab 30s vs the documented 20s), so an observed value
        -- beats any static table. Learned values persist per character and
        -- make combat estimates accurate after one clean placement.
        if cleanDur and spellID and STT.db and STT.db.learnedDurations then
            STT.db.learnedDurations[spellID] = cleanDur
        end
        local meta = spellID and TD:GetMeta(spellID) or nil
        local learned = spellID and STT.db and STT.db.learnedDurations
            and STT.db.learnedDurations[spellID]
        local dur = cleanDur or learned or (meta and meta.duration) or 15
        local start = cleanStart or now
        s.estStart, s.estDur = start, dur
        s.exact = (cleanDur ~= nil)
        s.stretch = nil

        if spellID then
            SetSlotActive(slot, spellID, start, dur, cleanDur ~= nil)
        end
    else
        ClearSlot(slot, true)
    end

    STT:UpdateUI()
    STT:ApplyVisibility()
end

-- Discover totems that landed in slots we have never seen an event for
-- (missed events, capacity growth without a PLAYER_TOTEM_UPDATE).
local function ProbeHigherSlots()
    local top = STT.maxSlots
    for slot = top + 1, top + 3 do
        local occupied, _, _, rawDur = QueryTotemSlotRaw(slot)
        local cleanDur = STT.SafeNumber(rawDur)
        if occupied == true or (cleanDur and cleanDur > 0) then
            STT:EnsureSlotCapacity(slot)
            OnTotemUpdate(slot, false)
        end
    end
end

-- Full resync of every slot (login, zone-in, /stt scan). A sweep, not an
-- event: unreadable slots keep their current state.
function STT:ScanActiveTotems()
    for slot = 1, self.maxSlots do
        OnTotemUpdate(slot, false)
    end
    ProbeHigherSlots()
end

-- Drop totems whose (estimated or exact) duration has fully elapsed but for
-- which no PLAYER_TOTEM_UPDATE arrived (missed events, secret reads).
function STT:PurgeExpiredTotems()
    local now = GetTime()
    for slot = 1, self.maxSlots do
        local s = self.slots[slot]
        if s and s.occupied and s.estStart and s.estDur
            and now > s.estStart + s.estDur + 0.5 then
            -- Re-check reality first: if a clean read says it is still up
            -- (talents extended it), extend the estimate instead of clearing.
            local occupied, _, rawStart, rawDur = QueryTotemSlotRaw(slot)
            local cleanDur = STT.SafeNumber(rawDur)
            if occupied == true or (cleanDur and cleanDur > 0) then
                s.rawStart, s.rawDur = rawStart, rawDur
                local cleanStart = STT.SafeNumber(rawStart)
                if cleanStart and cleanDur then
                    s.estStart, s.estDur = cleanStart, cleanDur
                    local a = s.spellID and self.activeTotems[s.spellID]
                    if a then
                        a.startTime, a.duration, a.exact = cleanStart, cleanDur, true
                    end
                else
                    s.estDur = (s.estDur or 15) + 5   -- stretch, re-check later
                end
            elseif occupied == nil then
                -- Unreadable: assume still up and re-check, but only for a
                -- bounded grace - endless stretching turned missed removals
                -- into immortal ghost cells cycling 5s -> 0s.
                s.stretch = (s.stretch or 0) + 1
                if s.stretch <= 4 then
                    s.estDur = (s.estDur or 15) + 5
                else
                    ClearSlot(slot, true)
                end
            else
                ClearSlot(slot, true)
            end
        end
    end

    -- Second pass: active records not bound to any live slot (optimistic
    -- cast records in a fully-secret world, or missed slot events).
    -- Aura-tracked records live and die by their aura instead; the clock is
    -- only a +10s stale-data safety net for them.
    for spellID, data in pairs(self.activeTotems) do
        local grace = data.fromAura and 10 or 0.5
        if (data.startTime or 0) + (data.duration or 0) + grace < now then
            self.activeTotems[spellID] = nil
            if STT.Alerts and self.db and self.db.alertsEnabled then
                STT.Alerts:OnTotemRemoved(data.slot, spellID)
            end
        end
    end
end

-----------------------------------------------------------
-- Aura channel: proc-summoned totems (e.g. Totem of Wrath) buff the player
-- with an aura carrying the totem's name while active. This detects them
-- even when no cast event fires and the totem slots are unreadable.
-----------------------------------------------------------
local function ScanProcAuras()
    if not (STT.db and C_UnitAuras and C_UnitAuras.GetBuffDataByIndex) then
        return
    end
    local found = {}
    for i = 1, 80 do
        local ok, aura = pcall(C_UnitAuras.GetBuffDataByIndex, "player", i)
        if ok and aura == nil then break end    -- true end of the buff list
        if ok and aura then
            local okN, sid = pcall(function()
                return aura.name and STT.nameToSpell[aura.name] or nil
            end)
            if okN and sid then
                local idx = TD.spellIndex[sid]
                local entry = idx and TD.playerTotems[idx]
                if entry and entry.procOnly then
                    found[sid] = aura
                end
            end
        end
        -- not ok = secret/erroring aura: skip it, keep scanning the rest
    end

    local now = GetTime()
    for sid, aura in pairs(found) do
        if not STT.activeTotems[sid] then
            local dur = STT.SafeNumber(aura.duration)
            local expire = STT.SafeNumber(aura.expirationTime)
            local meta = TD:GetMeta(sid)
            local d = dur
                or (STT.db.learnedDurations and STT.db.learnedDurations[sid])
                or (meta and meta.duration) or 15
            local start = (dur and expire) and (expire - dur) or now
            SetSlotActive(nil, sid, start, d, dur ~= nil)
            local a = STT.activeTotems[sid]
            if a then a.fromAura = true end
        end
    end
    for sid, a in pairs(STT.activeTotems) do
        if a.fromAura and not found[sid] then
            STT.activeTotems[sid] = nil
        end
    end
    STT:UpdateUI()
end

local auraScanQueued = false
local function QueueAuraScan()
    if auraScanQueued then return end
    auraScanQueued = true
    C_Timer.After(0.2, function()
        auraScanQueued = false
        pcall(ScanProcAuras)
    end)
end

-----------------------------------------------------------
-- Queries used by UI / Alerts
-----------------------------------------------------------
function STT:GetActiveTotemBySpell(spellID)
    if not spellID then return nil end
    -- Direct key first: resilient against canonical-ID flips caused by
    -- temporary combat overrides (e.g. Surging Totem's reposition swap).
    return self.activeTotems[spellID]
        or self.activeTotems[CanonicalSpellID(spellID)]
end

-- Remaining time of an active totem as a CLEAN number (exact when reads were
-- clean, estimated otherwise), or nil if not active.
function STT:GetActiveRemaining(spellID)
    local data = self:GetActiveTotemBySpell(spellID)
    if not data then return nil end
    local remain = (data.startTime or 0) + (data.duration or 0) - GetTime()
    if remain > 0 then return remain, data.exact end
    return 0, data.exact
end

-- Back-compat (v1 signature used by old modules).
function STT:GetTotemTimeLeft(data)
    if not data then return 0 end
    local remain = (data.startTime or 0) + (data.duration or 0) - GetTime()
    if remain > 0 then return remain end
    return 0
end

-- Cooldown phase for tinting: "ready" | "cooldown".
-- L2 first (clean reads), then L3 (last cast + meta estimate).
function STT:GetCooldownPhase(spellID)
    -- Charges: a spell with a charge available is castable regardless of
    -- the recharge timer.
    local cur = STT.SafeNumber((STT.GetSpellChargesRaw(spellID)))
    if cur and cur > 0 then return "ready" end

    local _, d, _, isActive, isOnGCD = STT.GetSpellCooldownRaw(spellID)
    local ds = STT.SafeNumber(d)
    if ds then
        if ds > 1.6 then return "cooldown" end   -- ignore GCD
        return "ready"
    end

    -- Numbers are secret, but isActive/isOnGCD are NeverSecret (12.0.1+):
    -- exact phase without touching the secret timings.
    local okA, phase = pcall(function()
        if isActive == nil then return nil end
        if isActive and not isOnGCD then return "cooldown" end
        return "ready"
    end)
    if okA and phase then return phase end

    -- Secret reads: estimate from our own cast log.
    local canonical = CanonicalSpellID(spellID)
    local castAt = canonical and self.lastCastAt[canonical]
    if castAt then
        local cd = self:GetMetaCooldown(canonical)
        if cd > 0 and (GetTime() - castAt) < cd then return "cooldown" end
    end
    return "ready"
end

function STT:FormatTime(seconds)
    if not seconds or seconds <= 0 then return "" end
    if seconds < 60 then
        return tostring(math.floor(seconds + 0.5))
    end
    local m = math.floor(seconds / 60)
    local s = math.floor(seconds % 60)
    return format("%d:%02d", m, s)
end

-----------------------------------------------------------
-- UI plumbing
-----------------------------------------------------------
function STT:UpdateUI()
    if self.TotemBar then self.TotemBar:Update() end
end

function STT:ToggleUI()
    local TB = self.TotemBar
    if not TB or not TB.frame then return end
    -- The bar frame contains secure buttons, so Show/Hide on it is a
    -- PROTECTED operation during combat (protection propagates to parents
    -- - confirmed live via ADDON_ACTION_BLOCKED on SetShown).
    if InCombatLockdown() then
        print("|cff00ccff[STT]|r " .. L["BAR_IN_COMBAT"])
        return
    end
    self._manualHide = TB.frame:IsShown()
    TB.frame:SetShown(not self._manualHide)
end

function STT:ApplyVisibility()
    local TB = self.TotemBar
    if not TB or not TB.frame or not self.db then return end
    local frame = TB.frame
    local mode = self.db.visibility or "always"

    if not InCombatLockdown() then
        -- Combat-driven visibility is delegated to a secure state driver:
        -- Blizzard's secure code may show/hide protected frames in combat,
        -- our insecure code may not.
        if mode == "always" then
            if frame.sttDriver then
                pcall(UnregisterStateDriver, frame, "visibility")
                frame.sttDriver = nil
            end
        elseif frame.sttDriver ~= mode then
            pcall(RegisterStateDriver, frame, "visibility", "[combat] show; hide")
            frame.sttDriver = mode
        end
    else
        -- In combat we must not touch Show/Hide at all; the state driver
        -- owns visibility until PLAYER_REGEN_ENABLED re-runs this.
        return
    end

    if self._manualHide then
        frame:Hide()
        return
    end
    local show = true
    if mode == "combat" then
        show = false   -- out of combat: hidden (the driver shows it in combat)
    elseif mode == "smart" then
        show = next(self.activeTotems) ~= nil
    end
    frame:SetShown(show)
end

-----------------------------------------------------------
-- Initialize
-----------------------------------------------------------
local function Initialize()
    if not IsShaman() then
        STT._notShaman = true
        return
    end
    STT._notShaman = false
    if STT.db then return end   -- idempotent (ADDON_LOADED + PLAYER_LOGIN)

    if not ShamanTotemTrackerDB then
        ShamanTotemTrackerDB = CopyTable(DEFAULTS)
    else
        for k, v in pairs(DEFAULTS) do
            if ShamanTotemTrackerDB[k] == nil then
                if type(v) == "table" then
                    ShamanTotemTrackerDB[k] = CopyTable(v)
                else
                    ShamanTotemTrackerDB[k] = v
                end
            end
        end
    end
    STT.db = ShamanTotemTrackerDB

    SafeCall("TotemData", function() TD:ScanSpellbook() end)
    SafeCall("NameMap", function() STT:RebuildNameMap() end)

    if STT.TotemBar      then SafeCall("TotemBar",      STT.TotemBar.Initialize,      STT.TotemBar) end
    if STT.MinimapButton then SafeCall("MinimapButton", STT.MinimapButton.Initialize, STT.MinimapButton) end
    if STT.Alerts        then SafeCall("Alerts",        STT.Alerts.Initialize,        STT.Alerts) end
    if STT.Settings      then SafeCall("Settings",      STT.Settings.Initialize,      STT.Settings) end

    SafeCall("ScanActiveTotems", function() STT:ScanActiveTotems() end)
    STT:ApplyVisibility()

    print(format(L["ADDON_LOADED"], STT.version))
end

function STT:RebuildNameMap()
    wipe(self.nameToSpell)
    for _, t in ipairs(TD:GetPlayerTotems()) do
        if t.name then
            self.nameToSpell[t.name] = t.spellID
        end
    end
end

local function RescanAll()
    if not STT.db then return end
    SafeCall("Rescan", function()
        TD:ScanSpellbook()
        STT:RebuildNameMap()

        -- Temporary combat overrides (Surging Totem's cast swaps the spell
        -- to a same-named reposition version) can change an entry's resolved
        -- canonical spellID between scans. Migrate live records so active
        -- state survives the identity flip.
        for sid, data in pairs(STT.activeTotems) do
            local idx = TD.spellIndex and TD.spellIndex[sid]
            local canonical = idx and TD.playerTotems[idx]
                and TD.playerTotems[idx].spellID or sid
            if canonical ~= sid and not STT.activeTotems[canonical] then
                data.spellID = canonical
                STT.activeTotems[canonical] = data
                STT.activeTotems[sid] = nil
                if data.slot and STT.slots[data.slot]
                    and STT.slots[data.slot].spellID == sid then
                    STT.slots[data.slot].spellID = canonical
                end
            end
        end

        if STT.TotemBar then STT.TotemBar:Rebuild() end
        STT:ScanActiveTotems()
    end)
end

function STT:Rescan()
    RescanAll()
end

-----------------------------------------------------------
-- Manual totem + ignore list + history helpers (Settings.lua API)
-----------------------------------------------------------
local function GetName(spellID)
    if C_Spell and C_Spell.GetSpellName then
        return C_Spell.GetSpellName(spellID) or ("spell " .. tostring(spellID))
    end
    return "spell " .. tostring(spellID)
end

local function PushHistory(action, spellID, name)
    if not STT.db then return end
    STT.db.totemHistory = STT.db.totemHistory or {}
    table.insert(STT.db.totemHistory, {
        action = action,
        spellID = spellID,
        name = name or GetName(spellID),
        timestamp = time(),
    })
    while #STT.db.totemHistory > (STT.HISTORY_MAX or 30) do
        table.remove(STT.db.totemHistory, 1)
    end
end

local function RescanAndRefresh()
    RescanAll()
    if STT.Settings and STT.Settings.RefreshTotemManager then
        pcall(function() STT.Settings:RefreshTotemManager() end)
    end
end

function STT:AddManualTotem(spellID, skipHistory)
    if not self.db then return false end
    spellID = tonumber(spellID)
    if not spellID then return false end
    self.db.manualTotems = self.db.manualTotems or {}
    local key = tostring(spellID)
    if self.db.manualTotems[key] then return false end
    self.db.manualTotems[key] = true
    if not skipHistory then PushHistory("add", spellID) end
    RescanAndRefresh()
    return true
end

function STT:RemoveManualTotem(spellID, skipHistory)
    if not self.db then return false end
    spellID = tonumber(spellID)
    if not spellID then return false end
    self.db.manualTotems = self.db.manualTotems or {}
    local key = tostring(spellID)
    if not self.db.manualTotems[key] then return false end
    self.db.manualTotems[key] = nil
    if not skipHistory then PushHistory("remove", spellID) end
    RescanAndRefresh()
    return true
end

function STT:IgnoreTotem(spellID, skipHistory)
    if not self.db then return false end
    spellID = tonumber(spellID)
    if not spellID then return false end
    self.db.ignoredTotems = self.db.ignoredTotems or {}
    local key = tostring(spellID)
    if self.db.ignoredTotems[key] then return false end
    self.db.ignoredTotems[key] = true
    if not skipHistory then PushHistory("ignore", spellID) end
    RescanAndRefresh()
    return true
end

function STT:UnignoreTotem(spellID, skipHistory)
    if not self.db then return false end
    spellID = tonumber(spellID)
    if not spellID then return false end
    self.db.ignoredTotems = self.db.ignoredTotems or {}
    local key = tostring(spellID)
    if not self.db.ignoredTotems[key] then return false end
    self.db.ignoredTotems[key] = nil
    if not skipHistory then PushHistory("unignore", spellID) end
    RescanAndRefresh()
    return true
end

function STT:UndoHistory(index)
    if not self.db or not self.db.totemHistory then return false end
    local e = self.db.totemHistory[index]
    if not e then return false end
    local spellID = e.spellID
    local action = e.action
    if action == "add" then
        self:RemoveManualTotem(spellID, true)
    elseif action == "remove" then
        self:AddManualTotem(spellID, true)
    elseif action == "ignore" then
        self:UnignoreTotem(spellID, true)
    elseif action == "unignore" then
        self:IgnoreTotem(spellID, true)
    end
    table.remove(self.db.totemHistory, index)
    RescanAndRefresh()
    return true
end

-----------------------------------------------------------
-- OnUpdate ticker
-----------------------------------------------------------
CoreFrame:SetScript("OnUpdate", function(_, elapsed)
    updateElapsed = updateElapsed + elapsed
    if updateElapsed < UPDATE_INTERVAL then return end
    updateElapsed = 0
    if not STT.db then return end

    STT:PurgeExpiredTotems()
    STT:UpdateUI()

    if STT.Alerts and STT.db.alertsEnabled then
        STT.Alerts:CheckExpiryWarnings()
        if STT.Alerts.CheckReadyAlerts then
            STT.Alerts:CheckReadyAlerts()
        end
    end
end)

-----------------------------------------------------------
-- Events
-----------------------------------------------------------
CoreFrame:RegisterEvent("ADDON_LOADED")
CoreFrame:RegisterEvent("PLAYER_LOGIN")
if CoreFrame.RegisterUnitEvent then
    CoreFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    CoreFrame:RegisterUnitEvent("UNIT_AURA", "player")
else
    CoreFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    CoreFrame:RegisterEvent("UNIT_AURA")
end
CoreFrame:RegisterEvent("PLAYER_TOTEM_UPDATE")
CoreFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
CoreFrame:RegisterEvent("SPELLS_CHANGED")
CoreFrame:RegisterEvent("TRAIT_CONFIG_UPDATED")
CoreFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
CoreFrame:RegisterEvent("PLAYER_PVP_TALENT_UPDATE")
CoreFrame:RegisterEvent("SPELL_UPDATE_COOLDOWN")
CoreFrame:RegisterEvent("SPELL_UPDATE_CHARGES")
CoreFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
CoreFrame:RegisterEvent("PLAYER_REGEN_ENABLED")

local rescanQueued = false
local function QueueRescan()
    if rescanQueued then return end
    rescanQueued = true
    C_Timer.After(0.5, function()
        rescanQueued = false
        RescanAll()
    end)
end

CoreFrame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        local name = ...
        if name == ADDON_NAME then
            Initialize()
            self:UnregisterEvent("ADDON_LOADED")
        end

    elseif event == "PLAYER_LOGIN" then
        if STT._notShaman or not STT.db then
            Initialize()
        end
        self:UnregisterEvent("PLAYER_LOGIN")

    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        -- spellID has no NeverSecret guarantee in 12.x; a secret value used
        -- as a table key would error, so drop it defensively.
        if issecretvalue and issecretvalue(spellID) then spellID = nil end
        if unit == "player" and spellID and STT.db and TD then
            local isTotem = TD:IsTotemSpell(spellID)
            if not isTotem then
                -- Proc summons (e.g. Totem of Wrath) fire the cast event
                -- under a DIFFERENT spellID than the talent entry; match by
                -- spell name instead.
                local okN, sid = pcall(function()
                    local n = C_Spell and C_Spell.GetSpellName
                        and C_Spell.GetSpellName(spellID)
                    return n and STT.nameToSpell[n] or nil
                end)
                if okN and sid then
                    spellID = sid
                    isTotem = true
                end
            end
            if isTotem then
                local canonical = CanonicalSpellID(spellID)
                STT._pendingCast = { spellID = canonical, t = GetTime() }
                STT.lastCastAt[canonical] = GetTime()
                -- Optimistic record: if PLAYER_TOTEM_UPDATE never gives us a
                -- readable slot (deep-secret world), the L3 estimate still
                -- shows the totem as active for its documented duration.
                local meta = TD:GetMeta(canonical)
                local optDur = (STT.db.learnedDurations
                    and STT.db.learnedDurations[canonical])
                    or (meta and meta.duration)
                if optDur and optDur > 0 then
                    if not STT.activeTotems[canonical] then
                        SetSlotActive(nil, canonical, GetTime(), optDur, false)
                    end
                end
                STT:UpdateUI()
            end
        end

    elseif event == "UNIT_AURA" then
        local unit = ...
        if unit == "player" and STT.db then
            QueueAuraScan()
        end

    elseif event == "PLAYER_TOTEM_UPDATE" then
        local slot = ...
        if STT.db then
            local n = STT.SafeNumber(slot)   -- secret-proof slot read
            if n then
                OnTotemUpdate(n, true)
                ProbeHigherSlots()
            else
                STT:ScanActiveTotems()
            end
        end

    elseif event == "PLAYER_ENTERING_WORLD" then
        if STT.db then
            C_Timer.After(1, RescanAll)
            C_Timer.After(4, RescanAll)
        end

    elseif event == "SPELLS_CHANGED"
        or event == "TRAIT_CONFIG_UPDATED"
        or event == "PLAYER_SPECIALIZATION_CHANGED"
        or event == "PLAYER_PVP_TALENT_UPDATE" then
        if STT.db then QueueRescan() end

    elseif event == "SPELL_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_CHARGES" then
        if STT.db and STT.TotemBar then STT.TotemBar:UpdateCooldowns() end

    elseif event == "PLAYER_REGEN_DISABLED" then
        if STT.db then STT:ApplyVisibility() end

    elseif event == "PLAYER_REGEN_ENABLED" then
        if STT.db then
            if STT.TotemBar and STT.TotemBar.pendingRebuild then
                STT.TotemBar:Rebuild()
            end
            -- Values are readable again: re-bind slots that stayed anonymous
            -- during combat (secret names), upgrading "?" cells to the real
            -- spell (icon + tooltip).
            STT:ScanActiveTotems()
            STT:ApplyVisibility()
        end
    end
end)

-----------------------------------------------------------
-- Slash commands
-----------------------------------------------------------
SLASH_STT1 = "/stt"
SLASH_STT2 = "/totemtracker"

-- Kept intentionally small: everything else lives in the settings panel
-- (/stt config), including totem show/hide and visibility modes.
SlashCmdList["STT"] = function(msg)
    msg = strtrim(msg or ""):lower()

    if msg == "toggle" or msg == "" then
        STT:ToggleUI()
    elseif msg == "config" or msg == "options" or msg == "settings" then
        if STT.Settings then STT.Settings:Toggle() end
    elseif msg == "lock" then
        if STT.db then
            STT.db.locked = not STT.db.locked
            print("|cff00ccff[STT]|r " .. (STT.db.locked and L["Lock"] or L["Unlock"]))
        end
    elseif msg == "reset" then
        if STT.db and STT.TotemBar and STT.TotemBar.frame then
            STT.db.framePoint = { "CENTER", nil, "CENTER", 0, -220 }
            local f = STT.TotemBar.frame
            f:ClearAllPoints()
            f:SetPoint("CENTER", UIParent, "CENTER", 0, -220)
            STT._manualHide = nil
            STT:ApplyVisibility()
            print("|cff00ccff[STT]|r " .. L["POS_RESET"])
        end
    elseif msg == "slots" then
        print(format("|cff00ccff[STT]|r Slots (capacity %d):", STT.maxSlots))
        for slot = 1, STT.maxSlots do
            local s = STT.slots[slot]
            local occupied, rawName, _, rawDur = STT.QueryTotemSlotRaw(slot)
            local okN, nameStr = pcall(function()
                return rawName and tostring(rawName) or "-"
            end)
            local dur = STT.SafeNumber(rawDur)
            print(format("  %d: engine=%s spell=%s | api occupied=%s dur=%s name=%s",
                slot,
                (s and s.occupied) and "ACTIVE" or "empty",
                tostring(s and s.spellID or "-"),
                tostring(occupied),
                dur and format("%.1f", dur) or "secret/nil",
                okN and nameStr or "secret"))
        end
    elseif msg == "scan" then
        RescanAll()
        local totems = TD and TD:GetPlayerTotems() or {}
        print(format("|cff00ccff[STT]|r Detected %d totems:", #totems))
        for i, t in ipairs(totems) do
            print(format("  %d. [%d] %s  |cff909090%s/%s%s|r", i, t.spellID, t.name,
                t.group or "?", t.source or "?", t.procOnly and ", proc" or ""))
        end
    else
        print("|cff00ccff/stt|r - " .. L["HELP_TOGGLE"])
        print("|cff00ccff/stt config|r - " .. L["HELP_CONFIG"])
        print("|cff00ccff/stt lock|r - " .. L["HELP_LOCK"])
        print("|cff00ccff/stt reset|r - " .. L["HELP_RESET"])
        print("|cff00ccff/stt scan|r - " .. L["HELP_SCAN"])
        print("|cff00ccff/stt slots|r - " .. L["HELP_SLOTS"])
    end
end
