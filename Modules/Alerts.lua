local ADDON_NAME, STT = ...

-----------------------------------------------------------
-- Alerts: Totem summoned/expired/expiring notifications
-----------------------------------------------------------

STT.Alerts = {}
local AL = STT.Alerts

local ALERT_SOUND_EXPIRE = 8959     -- SOUNDKIT.RAID_WARNING
local ALERT_SOUND_WARNING = 8958    -- SOUNDKIT.ALARM_CLOCK_WARNING_3
-- The whisper-received chime: the classic gentle "ding~"
local ALERT_SOUND_READY = (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081

-- Distinct colors so the three alert kinds are tellable at a glance
local COLOR_EXPIRED = { r = 1.0, g = 0.30, b = 0.30 }   -- red: gone
local COLOR_WARNING = { r = 1.0, g = 0.80, b = 0.10 }   -- yellow: expiring
local COLOR_READY   = { r = 0.30, g = 1.0, b = 0.40 }   -- green: ready

-----------------------------------------------------------
-- Initialize
-----------------------------------------------------------
function AL:Initialize()
    -- Nothing extra needed; driven by Core events
end

-----------------------------------------------------------
-- Totem summoned
-----------------------------------------------------------
function AL:OnTotemSummoned(slot, nameOrID)
    if not STT.db or not STT.db.alertsEnabled then return end
    if not nameOrID then return end

    -- activeTotems is now keyed by canonical spellID. Reset warned flag so
    -- the next expiry warning fires for this new cast.
    if type(nameOrID) == "number" and STT.activeTotems then
        local data = STT.activeTotems[nameOrID]
        if data then data.warned = false end
    end
end

-----------------------------------------------------------
-- Totem removed (expired or destroyed)
-----------------------------------------------------------
local function ResolveName(nameOrID)
    if type(nameOrID) == "number" then
        if C_Spell and C_Spell.GetSpellName then
            return C_Spell.GetSpellName(nameOrID) or ("spell " .. nameOrID)
        end
        return "spell " .. nameOrID
    end
    return nameOrID
end

function AL:OnTotemRemoved(slot, nameOrID)
    if not STT.db or not STT.db.alertsEnabled then return end
    local name = ResolveName(nameOrID)
    if not name or name == "" then return end

    if STT.db.alertText then
        self:ShowAlert(format(STT.L["TOTEM_EXPIRED"], name), COLOR_EXPIRED)
    end
    if STT.db.soundExpire then
        PlaySound(ALERT_SOUND_EXPIRE, "Master")
    end
end

-----------------------------------------------------------
-- Check for expiry warnings (called on OnUpdate)
-----------------------------------------------------------
function AL:CheckExpiryWarnings()
    if not STT.db or not STT.db.alertsEnabled then return end
    if not STT.activeTotems then return end

    local threshold = STT.db.expiryWarning or 3

    for spellID, data in pairs(STT.activeTotems) do
        -- Skip totems whose whole lifetime is barely longer than the warning
        -- threshold (e.g. 2s Capacitor Totem) - warning on those is spam.
        if data and not data.warned
            and (data.duration or 0) > threshold + 2 then
            local timeLeft = STT:GetTotemTimeLeft(data)
            if timeLeft > 0 and timeLeft <= threshold then
                data.warned = true
                if STT.db.alertText then
                    local name = ResolveName(data.spellID or spellID)
                    self:ShowAlert(format(STT.L["TOTEM_EXPIRING"],
                        name, math.ceil(timeLeft)), COLOR_WARNING)
                end
                if STT.db.soundWarning then
                    PlaySound(ALERT_SOUND_WARNING, "Master")
                end
            end
        end
    end
end

-----------------------------------------------------------
-- Ready alerts: fire when an opted-in totem's cooldown finishes
-- (polled from the Core ticker; per-totem opt-in via the settings panel)
-----------------------------------------------------------
AL.readyPhase = {}

function AL:CheckReadyAlerts()
    if not STT.db or not STT.db.alertsEnabled or not STT.db.readyAlertEnabled then
        return
    end
    local flagged = STT.db.readyAlerts
    if not flagged or not next(flagged) then return end

    for sidStr in pairs(flagged) do
        local sid = tonumber(sidStr)
        if sid then
            local phase
            if STT:GetActiveTotemBySpell(sid) then
                phase = "active"
            else
                phase = STT:GetCooldownPhase(sid)
            end
            local prev = self.readyPhase[sid]
            self.readyPhase[sid] = phase
            -- Alert only on the transition INTO ready (never on login/rescan
            -- baseline, where prev is nil).
            if phase == "ready" and (prev == "cooldown" or prev == "active") then
                if STT.db.alertText then
                    self:ShowAlert(format(STT.L["TOTEM_READY"], ResolveName(sid)),
                        COLOR_READY)
                end
                if STT.db.soundReady then
                    PlaySound(ALERT_SOUND_READY, "Master")
                end
            end
        end
    end
end

-----------------------------------------------------------
-- Display alert message
-----------------------------------------------------------
function AL:ShowAlert(msg, color)
    local c = color or ChatTypeInfo["RAID_WARNING"] or { r = 1, g = 1, b = 1 }
    if RaidNotice_AddMessage then
        RaidNotice_AddMessage(RaidWarningFrame, msg, c)
    end
    print(format("|cff%02x%02x%02x[STT] %s|r",
        math.floor((c.r or 1) * 255 + 0.5),
        math.floor((c.g or 1) * 255 + 0.5),
        math.floor((c.b or 1) * 255 + 0.5), msg))
end
