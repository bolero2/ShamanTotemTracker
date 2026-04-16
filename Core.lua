local ADDON_NAME, STT = ...

-----------------------------------------------------------
-- Namespace setup
-----------------------------------------------------------
ShamanTotemTracker = STT
STT.version = "1.1.0"

local L = STT.L
local TD = STT.TotemData

-----------------------------------------------------------
-- Default saved variables
-----------------------------------------------------------
local DEFAULTS = {
    scale = 1.0,
    locked = false,
    showMinimap = true,
    minimapPos = 220,

    -- Icon bar
    iconSize = 42,
    iconSpacing = 4,
    showCountdown = true,
    columns = 0,   -- 0 = auto (all icons in one row)
    rows = 0,      -- 0 = auto (fit all icons)

    -- Position
    framePoint = { "CENTER", nil, "CENTER", 0, -220 },

    -- Alerts
    alertsEnabled = true,
    alertSound = true,
    alertText = true,
    expiryWarning = 3,

    -- Manually-added spellIDs for totems that auto-detection can't resolve
    -- (e.g. PvP talents in Midnight where GetPvpTalentInfoByID was removed).
    manualTotems = {},
    -- Spell IDs the user explicitly hid from the bar.
    ignoredTotems = {},
    -- Action history for undo: list of { action, spellID, name, timestamp }
    -- Newest entries at the end. Capped at HISTORY_MAX.
    totemHistory = {},
}
STT.HISTORY_MAX = 50

-----------------------------------------------------------
-- Active totem state (from GetTotemInfo slots 1-MAX_TOTEMS)
-----------------------------------------------------------
STT.activeTotems = {}

-----------------------------------------------------------
-- Core frame and event handling
-----------------------------------------------------------
local CoreFrame = CreateFrame("Frame", "ShamanTotemTrackerCore", UIParent)
STT.CoreFrame = CoreFrame

local updateElapsed = 0
local UPDATE_INTERVAL = 0.1

local function IsShaman()
    local _, className = UnitClass("player")
    return className == "SHAMAN"
end

local function SafeCall(label, fn, ...)
    if not fn then return end
    local ok, err = pcall(fn, ...)
    if not ok then
        print(format("|cffff4040[STT]|r %s init error: %s", label, tostring(err)))
    end
end

-- Midnight moved GetTotemInfo to C_Totem.GetTotemInfo (returns TotemInfo table).
-- Keep compat with the old multi-return global in case it still exists.
local function QueryTotemSlot(slot)
    if C_Totem and C_Totem.GetTotemInfo then
        local info = C_Totem.GetTotemInfo(slot)
        if info then
            return info.isActive, info.name, info.startTime, info.duration, info.icon
        end
        return false
    end
    if GetTotemInfo then
        return GetTotemInfo(slot)
    end
    return false
end

-----------------------------------------------------------
-- Initialize
-----------------------------------------------------------
local function Initialize()
    if not IsShaman() then
        print(L["NOT_SHAMAN"])
        CoreFrame:UnregisterAllEvents()
        return
    end

    -- Load or create saved variables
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

    -- Scan spellbook for totem spells
    SafeCall("TotemData", function() TD:ScanSpellbook() end)

    -- Scan active totems
    SafeCall("ScanActiveTotems", function() STT:ScanActiveTotems() end)

    -- Initialize UI modules (isolated so one failure doesn't break others)
    if STT.TotemBar      then SafeCall("TotemBar",      STT.TotemBar.Initialize,      STT.TotemBar) end
    if STT.MinimapButton then SafeCall("MinimapButton", STT.MinimapButton.Initialize, STT.MinimapButton) end
    if STT.CooldownTracker then SafeCall("CooldownTracker", STT.CooldownTracker.Initialize, STT.CooldownTracker) end
    if STT.Alerts        then SafeCall("Alerts",        STT.Alerts.Initialize,        STT.Alerts) end
    if STT.Settings      then SafeCall("Settings",      STT.Settings.Initialize,      STT.Settings) end

    print(format(L["ADDON_LOADED"], STT.version))
end

-----------------------------------------------------------
-- Scan active totems
-----------------------------------------------------------
function STT:ScanActiveTotems()
    wipe(self.activeTotems)

    local maxSlots = MAX_TOTEMS or 4
    for slot = 1, maxSlots do
        local haveTotem, totemName, startTime, duration, icon = QueryTotemSlot(slot)
        if haveTotem and totemName and totemName ~= "" and duration and duration > 0 then
            local matchedSpellID = nil
            for _, entry in ipairs(TD:GetPlayerTotems()) do
                if entry.name == totemName then
                    matchedSpellID = entry.spellID
                    break
                end
            end

            self.activeTotems[totemName] = {
                slot = slot,
                name = totemName,
                spellID = matchedSpellID,
                startTime = startTime,
                duration = duration,
                icon = icon,
                warned = false,
            }
        end
    end
end

-----------------------------------------------------------
-- Check if a specific totem spell is currently active
-----------------------------------------------------------
function STT:GetActiveTotemBySpell(spellID)
    for _, data in pairs(self.activeTotems) do
        if data.spellID == spellID then
            return data
        end
    end

    local idx = TD.spellIndex[spellID]
    if idx then
        local totemInfo = TD.playerTotems[idx]
        if totemInfo then
            return self.activeTotems[totemInfo.name]
        end
    end

    return nil
end

-----------------------------------------------------------
-- Get time left for an active totem
-----------------------------------------------------------
function STT:GetTotemTimeLeft(data)
    if not data then return 0 end
    local remaining = data.startTime + data.duration - GetTime()
    return remaining > 0 and remaining or 0
end

function STT:FormatTime(seconds)
    if seconds <= 0 then return "" end
    if seconds < 60 then
        return tostring(math.floor(seconds))
    else
        local m = math.floor(seconds / 60)
        return m .. "m"
    end
end

-----------------------------------------------------------
-- Update UI
-----------------------------------------------------------
function STT:UpdateUI()
    if self.TotemBar then self.TotemBar:Update() end
end

function STT:ToggleUI()
    if self.TotemBar then self.TotemBar:Toggle() end
end

-----------------------------------------------------------
-- Manual totem + ignore list + history helpers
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
    if STT.TotemData then STT.TotemData:ScanSpellbook() end
    if STT.TotemBar then STT.TotemBar:Rebuild() end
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

-- Undo a history entry (by index in db.totemHistory). Reverses the action
-- without pushing a new history entry.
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
-- OnUpdate timer
-----------------------------------------------------------
CoreFrame:SetScript("OnUpdate", function(self, elapsed)
    updateElapsed = updateElapsed + elapsed
    if updateElapsed < UPDATE_INTERVAL then return end
    updateElapsed = 0

    STT:UpdateUI()

    if STT.Alerts and STT.db and STT.db.alertsEnabled then
        STT.Alerts:CheckExpiryWarnings()
    end
end)

-----------------------------------------------------------
-- Event handling
-----------------------------------------------------------
CoreFrame:RegisterEvent("ADDON_LOADED")
CoreFrame:RegisterEvent("PLAYER_TOTEM_UPDATE")
CoreFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
CoreFrame:RegisterEvent("SPELLS_CHANGED")
CoreFrame:RegisterEvent("TRAIT_CONFIG_UPDATED")
CoreFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
CoreFrame:RegisterEvent("PLAYER_PVP_TALENT_UPDATE")

CoreFrame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        local name = ...
        if name == ADDON_NAME then
            Initialize()
            self:UnregisterEvent("ADDON_LOADED")
        end

    elseif event == "PLAYER_TOTEM_UPDATE" then
        local slot = ...
        if slot then
            local oldTotems = {}
            for name, data in pairs(STT.activeTotems) do
                if data.slot == slot then
                    oldTotems[name] = data
                end
            end

            STT:ScanActiveTotems()
            STT:UpdateUI()

            if STT.Alerts and STT.db and STT.db.alertsEnabled then
                for name in pairs(oldTotems) do
                    if not STT.activeTotems[name] then
                        STT.Alerts:OnTotemRemoved(slot, name)
                    end
                end
                for name, data in pairs(STT.activeTotems) do
                    if data.slot == slot and not oldTotems[name] then
                        STT.Alerts:OnTotemSummoned(slot, name)
                    end
                end
            end
        end

    elseif event == "PLAYER_ENTERING_WORLD" then
        -- Talent / PvP-talent data often loads after PEW fires, so rescan
        -- a few times to make sure we catch everything without user input.
        local function rescan()
            if TD then TD:ScanSpellbook() end
            STT:ScanActiveTotems()
            if STT.TotemBar then STT.TotemBar:Rebuild() end
        end
        C_Timer.After(1, rescan)
        C_Timer.After(3, rescan)
        C_Timer.After(6, rescan)

    elseif event == "SPELLS_CHANGED"
        or event == "TRAIT_CONFIG_UPDATED"
        or event == "PLAYER_SPECIALIZATION_CHANGED"
        or event == "PLAYER_PVP_TALENT_UPDATE" then
        C_Timer.After(0.5, function()
            if TD then TD:ScanSpellbook() end
            if STT.TotemBar then STT.TotemBar:Rebuild() end
        end)
    end
end)

-----------------------------------------------------------
-- Debug dump popup: scrollable, copyable text window
-----------------------------------------------------------
local function ShowDebugWindow(text)
    local f = STT.DebugFrame
    if not f then
        f = CreateFrame("Frame", "STTDebugFrame", UIParent, "BackdropTemplate")
        STT.DebugFrame = f
        f:SetSize(540, 420)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true); f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 14,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        f:SetBackdropColor(0.05, 0.05, 0.08, 0.95)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", 0, -10)
        title:SetText("Shaman Totem Tracker - Scan Output")

        local hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        hint:SetPoint("TOP", 0, -32)
        hint:SetText("Ctrl+A / Ctrl+C to copy. Esc to close.")
        hint:SetTextColor(0.7, 0.7, 0.7)

        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -2, -2)

        local scroll = CreateFrame("ScrollFrame", "STTDebugScroll", f, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 12, -50)
        scroll:SetPoint("BOTTOMRIGHT", -28, 12)

        local eb = CreateFrame("EditBox", nil, scroll)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetFontObject("ChatFontNormal")
        eb:SetWidth(500)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        scroll:SetScrollChild(eb)
        f.editBox = eb
    end
    f.editBox:SetText(text)
    f.editBox:HighlightText(0, 0)
    f:Show()
    f.editBox:SetFocus()
end

-----------------------------------------------------------
-- Slash command
-----------------------------------------------------------
SLASH_STT1 = "/stt"
SLASH_STT2 = "/totemtracker"

SlashCmdList["STT"] = function(msg)
    msg = strtrim(msg):lower()

    if msg == "toggle" or msg == "" then
        STT:ToggleUI()
    elseif msg == "lock" then
        if STT.db then
            STT.db.locked = not STT.db.locked
            print("|cff00ccff[STT]|r " .. (STT.db.locked and L["Lock"] or L["Unlock"]))
        end
    elseif msg == "scan" or msg == "debug" then
        print("|cff00ccff[STT]|r Running scan...")
        local ok, err = pcall(function()
            if TD then TD:ScanSpellbook() end
            if STT.TotemBar then STT.TotemBar:Rebuild() end
        end)
        if not ok then
            print("|cffff4040[STT]|r Scan error: " .. tostring(err))
            return
        end
        local totems = TD and TD:GetPlayerTotems() or {}
        print(format("|cff00ccff[STT]|r Detected %d totems:", #totems))
        for i, t in ipairs(totems) do
            print(format("  %d. [%d] %s", i, t.spellID, t.name))
        end
        if STT.Settings and STT.Settings.RefreshTotemManager then
            pcall(function() STT.Settings:RefreshTotemManager() end)
        end
    elseif msg == "config" or msg == "options" or msg == "settings" then
        if STT.Settings then STT.Settings:Toggle() end
    elseif msg:find("^add%s+") then
        local id = tonumber(msg:match("^add%s+(%d+)"))
        if not id then
            print("|cffff8800[STT]|r Usage: /stt add <spellID>")
        elseif not (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) then
            print(format("|cffff8800[STT]|r spellID %d has no spell data.", id))
        elseif STT:AddManualTotem(id) then
            print(format("|cff00ff00[STT]|r Added %s [%d].",
                C_Spell.GetSpellName(id), id))
        else
            print(format("|cffff8800[STT]|r %d already in manual list.", id))
        end
    elseif msg:find("^remove%s+") or msg:find("^rm%s+") then
        local id = tonumber(msg:match("^%w+%s+(%d+)"))
        if not id then
            print("|cffff8800[STT]|r Usage: /stt remove <spellID>")
        elseif STT:RemoveManualTotem(id) then
            print(format("|cff00ff00[STT]|r Removed manual totem %d.", id))
        else
            print(format("|cffff8800[STT]|r %d not in manual list.", id))
        end
    elseif msg:find("^ignore%s+") then
        local id = tonumber(msg:match("^ignore%s+(%d+)"))
        if not id then
            print("|cffff8800[STT]|r Usage: /stt ignore <spellID>")
        elseif STT:IgnoreTotem(id) then
            print(format("|cff00ff00[STT]|r Ignoring spellID %d.", id))
        else
            print(format("|cffff8800[STT]|r %d already ignored.", id))
        end
    elseif msg:find("^unignore%s+") then
        local id = tonumber(msg:match("^unignore%s+(%d+)"))
        if id and STT:UnignoreTotem(id) then
            print(format("|cff00ff00[STT]|r Restored spellID %d.", id))
        else
            print("|cffff8800[STT]|r Usage: /stt unignore <spellID>")
        end
    elseif msg == "list" then
        STT.db.manualTotems = STT.db.manualTotems or {}
        local any = false
        print("|cff00ccff[STT]|r Manual totems:")
        for idStr in pairs(STT.db.manualTotems) do
            local id = tonumber(idStr)
            local name = id and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id) or "(unknown)"
            print(format("  %s [%s]", name, tostring(id)))
            any = true
        end
        if not any then print("  (none)") end
    elseif msg == "help" then
        print("|cff00ccff/stt|r - Toggle tracker")
        print("|cff00ccff/stt lock|r - Toggle position lock")
        print("|cff00ccff/stt scan|r - Re-scan spellbook")
        print("|cff00ccff/stt config|r - Open settings + totem manager")
        print("|cff00ccff/stt add <spellID>|r - Add totem manually")
        print("|cff00ccff/stt remove <spellID>|r - Remove manual totem")
        print("|cff00ccff/stt ignore <spellID>|r - Hide a detected totem")
        print("|cff00ccff/stt unignore <spellID>|r - Restore hidden totem")
        print("|cff00ccff/stt list|r - List manual totems")
    else
        print("Unknown command. Type |cff00ccff/stt help|r for commands.")
    end
end
