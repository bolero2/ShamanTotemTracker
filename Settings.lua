local ADDON_NAME, STT = ...

-----------------------------------------------------------
-- Settings v2: two-column options panel + totem list manager.
--   Left column : general (lock, minimap, scale, icon size/spacing/columns)
--   Right column: display (active strip, click-to-cast, visibility mode)
--                 and alerts
--   Bottom      : every detected totem with a show/hide checkbox
-- All changes apply live. /stt config or right-click the minimap button.
-----------------------------------------------------------

STT.Settings = {}
local S = STT.Settings
local L = STT.L

local PANEL_W, PANEL_H = 580, 640
local COL1_X, COL2_X = 20, 304
local COL_W = 256

S.refreshers = {}

-----------------------------------------------------------
-- Widget builders (self-contained; no fragile Blizzard templates
-- beyond UICheckButtonTemplate / UIPanelButtonTemplate)
-----------------------------------------------------------
local function MakeSection(parent, x, y, width, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetText(text)
    fs:SetTextColor(1, 0.82, 0.2)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", x, y - 15)
    line:SetPoint("TOPRIGHT", parent, "TOPLEFT", x + width, y - 15)
    line:SetColorTexture(0.5, 0.42, 0.25, 0.4)
    return y - 24
end

local function MakeCheck(parent, x, y, label, get, set)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    cb:SetPoint("TOPLEFT", x - 4, y + 3)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    fs:SetText(label)
    cb:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
    end)
    table.insert(S.refreshers, function()
        cb:SetChecked(get() and true or false)
    end)
    return y - 26
end

-- Radio behaviour for the visibility mode: clicking one refreshes the
-- whole panel so the sibling boxes untick.
local function MakeRadio(parent, x, y, label, value)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(20, 20)
    cb:SetPoint("TOPLEFT", x + 6, y + 2)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    fs:SetText(label)
    cb:SetScript("OnClick", function()
        if STT.db then
            STT.db.visibility = value
            STT._manualHide = nil
            STT:ApplyVisibility()
        end
        S:RefreshControls()
    end)
    table.insert(S.refreshers, function()
        cb:SetChecked(STT.db and STT.db.visibility == value)
    end)
    return y - 24
end

local function MakeSlider(parent, x, y, width, label, minV, maxV, step, fmt, get, set)
    local labelFS = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    labelFS:SetPoint("TOPLEFT", x, y)
    labelFS:SetText(label)
    local valueFS = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    valueFS:SetPoint("LEFT", labelFS, "RIGHT", 8, 0)

    local slider = CreateFrame("Slider", nil, parent, "BackdropTemplate")
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(width, 15)
    slider:SetPoint("TOPLEFT", x, y - 17)
    slider:SetBackdrop({
        bgFile   = "Interface\\Buttons\\UI-SliderBar-Background",
        edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
        edgeSize = 8, tile = true, tileSize = 8,
        insets   = { left = 3, right = 3, top = 6, bottom = 6 },
    })
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    slider:SetMinMaxValues(minV, maxV)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)

    local updating = false
    slider:SetScript("OnValueChanged", function(_, v)
        v = tonumber(string.format("%.2f", math.floor(v / step + 0.5) * step))
        valueFS:SetText(fmt(v))
        if updating then return end
        set(v)
    end)
    table.insert(S.refreshers, function()
        updating = true
        local v = get()
        slider:SetValue(v)
        valueFS:SetText(fmt(v))
        updating = false
    end)
    return y - 46
end

local function FmtInt(v) return string.format("%d", v) end
local function FmtPct(v) return string.format("%d%%", v * 100 + 0.5) end
local function FmtSec(v) return string.format("%ds", v) end

local function RebuildBar()
    if STT.TotemBar then STT.TotemBar:Rebuild() end
end

-----------------------------------------------------------
-- Panel construction
-----------------------------------------------------------
function S:Initialize()
    if self.frame then return end
    if not STT.db then return end

    local frame = CreateFrame("Frame", "STTSettingsPanel", UIParent, "BackdropTemplate")
    self.frame = frame
    frame:SetSize(PANEL_W, PANEL_H)
    frame:SetPoint("CENTER")
    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 14,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    frame:SetBackdropColor(0.05, 0.05, 0.07, 0.96)
    frame:SetBackdropBorderColor(0.62, 0.52, 0.3, 1)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:Hide()
    tinsert(UISpecialFrames, "STTSettingsPanel")

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -12)
    title:SetText(L["Shaman Totem Tracker"] .. " - " .. L["Settings"])
    title:SetTextColor(1, 0.82, 0.2)

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)

    ---------------------------------------------------- left column ------
    local y = MakeSection(frame, COL1_X, -44, COL_W, L["OPT_GENERAL"])

    y = MakeCheck(frame, COL1_X, y, L["Lock Position"],
        function() return STT.db.locked end,
        function(v) STT.db.locked = v end)

    y = MakeCheck(frame, COL1_X, y, L["Show Minimap Button"],
        function() return STT.db.showMinimap end,
        function(v)
            STT.db.showMinimap = v
            if STT.MinimapButton then STT.MinimapButton:UpdateVisibility() end
        end)

    y = y - 6
    y = MakeSlider(frame, COL1_X, y, COL_W, L["Scale"], 0.5, 2.0, 0.05, FmtPct,
        function() return STT.db.scale or 1 end,
        function(v)
            STT.db.scale = v
            if STT.TotemBar and STT.TotemBar.frame then
                STT.TotemBar.frame:SetScale(v)
            end
        end)

    y = MakeSlider(frame, COL1_X, y, COL_W, L["OPT_ICON_SIZE"], 24, 64, 2, FmtInt,
        function() return STT.db.iconSize or 42 end,
        function(v) STT.db.iconSize = v; RebuildBar() end)

    y = MakeSlider(frame, COL1_X, y, COL_W, L["OPT_SPACING"], 0, 12, 1, FmtInt,
        function() return STT.db.iconSpacing or 4 end,
        function(v) STT.db.iconSpacing = v; RebuildBar() end)

    y = MakeSlider(frame, COL1_X, y, COL_W, L["OPT_COLUMNS"], 0, 10, 1, FmtInt,
        function() return STT.db.columns or 0 end,
        function(v) STT.db.columns = v; RebuildBar() end)

    --------------------------------------------------- right column ------
    y = MakeSection(frame, COL2_X, -44, COL_W, L["OPT_DISPLAY"])

    y = MakeCheck(frame, COL2_X, y, L["ACTIVE_ROW"],
        function() return STT.db.showActiveRow end,
        function(v) STT.db.showActiveRow = v; RebuildBar() end)

    y = MakeCheck(frame, COL2_X, y, L["CAST_CLICK"],
        function() return STT.db.clickToCast end,
        function(v) STT.db.clickToCast = v; RebuildBar() end)

    local visLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    visLabel:SetPoint("TOPLEFT", COL2_X, y - 2)
    visLabel:SetText(L["VISIBILITY"])
    visLabel:SetTextColor(0.7, 0.7, 0.7)
    y = y - 20

    y = MakeRadio(frame, COL2_X, y, L["OPT_VIS_ALWAYS"], "always")
    y = MakeRadio(frame, COL2_X, y, L["OPT_VIS_COMBAT"], "combat")
    y = MakeRadio(frame, COL2_X, y, L["OPT_VIS_SMART"], "smart")

    y = y - 8
    y = MakeSection(frame, COL2_X, y, COL_W, L["Alerts"])

    y = MakeCheck(frame, COL2_X, y, L["Enable Alerts"],
        function() return STT.db.alertsEnabled end,
        function(v) STT.db.alertsEnabled = v end)

    y = MakeCheck(frame, COL2_X, y, L["Alert Text"],
        function() return STT.db.alertText end,
        function(v) STT.db.alertText = v end)

    y = MakeCheck(frame, COL2_X, y, L["READY_ALERT"],
        function() return STT.db.readyAlertEnabled end,
        function(v) STT.db.readyAlertEnabled = v end)

    -- per-event sound toggles, one compact row
    local sndLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sndLabel:SetPoint("TOPLEFT", COL2_X, y - 2)
    sndLabel:SetText(L["SOUND_LABEL"])
    sndLabel:SetTextColor(0.7, 0.7, 0.7)
    y = y - 20

    local function MiniSound(x, label, key)
        local cb = CreateFrame("CheckButton", nil, frame, "UICheckButtonTemplate")
        cb:SetSize(20, 20)
        cb:SetPoint("TOPLEFT", COL2_X + x, y + 2)
        local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", cb, "RIGHT", 0, 0)
        fs:SetText(label)
        cb:SetScript("OnClick", function(self)
            STT.db[key] = self:GetChecked() and true or false
        end)
        table.insert(S.refreshers, function()
            cb:SetChecked(STT.db[key] and true or false)
        end)
        return x + 22 + fs:GetStringWidth() + 10
    end
    local sndX = 4
    sndX = MiniSound(sndX, L["SND_READY"], "soundReady")
    sndX = MiniSound(sndX, L["SND_EXPIRE"], "soundExpire")
    MiniSound(sndX, L["SND_WARNING"], "soundWarning")
    y = y - 26

    y = y - 6
    MakeSlider(frame, COL2_X, y, COL_W, L["Expiry Warning"], 1, 10, 1, FmtSec,
        function() return STT.db.expiryWarning or 3 end,
        function(v) STT.db.expiryWarning = v end)

    ------------------------------------------------- totem list ----------
    local listY = -440
    MakeSection(frame, COL1_X, listY, PANEL_W - 40, L["OPT_TOTEM_LIST"])

    local rescan = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    rescan:SetSize(90, 20)
    rescan:SetPoint("TOPRIGHT", -20, listY + 4)
    rescan:SetText(L["RESCAN"])
    rescan:SetScript("OnClick", function()
        STT:Rescan()
        S:RefreshTotemManager()
    end)

    local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", COL1_X, listY - 22)
    hint:SetText(L["TOTEM_LIST_HINT"])

    local scroll = CreateFrame("ScrollFrame", "STTSettingsScroll", frame,
        "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", COL1_X, listY - 40)
    scroll:SetPoint("BOTTOMRIGHT", -38, 16)

    self.listChild = CreateFrame("Frame", nil, scroll)
    self.listChild:SetSize(PANEL_W - 80, 10)
    scroll:SetScrollChild(self.listChild)

    self.rows = {}

    frame:SetScript("OnShow", function()
        S:RefreshControls()
        S:RefreshTotemManager()
    end)
end

-----------------------------------------------------------
-- Refresh
-----------------------------------------------------------
function S:RefreshControls()
    if not self.frame or not STT.db then return end
    for _, fn in ipairs(self.refreshers) do
        pcall(fn)
    end
end

function S:RefreshTotemManager()
    if not self.frame or not self.listChild or not STT.db then return end
    local TD = STT.TotemData
    local rows = self.rows

    -- Visible totems + currently-hidden (ignored) ones so they can be
    -- re-enabled from the same list.
    local list, seen = {}, {}
    if TD then
        for _, t in ipairs(TD:GetPlayerTotems()) do
            list[#list + 1] = {
                spellID = t.spellID, name = t.name, icon = t.icon,
                group = t.group, procOnly = t.procOnly, shown = true,
            }
            seen[t.spellID] = true
        end
    end
    if STT.db.ignoredTotems then
        for idStr in pairs(STT.db.ignoredTotems) do
            local sid = tonumber(idStr)
            if sid and not seen[sid] then
                local name = C_Spell and C_Spell.GetSpellName
                    and C_Spell.GetSpellName(sid)
                local icon = C_Spell and C_Spell.GetSpellTexture
                    and C_Spell.GetSpellTexture(sid)
                list[#list + 1] = {
                    spellID = sid,
                    name = name or ("spell " .. sid),
                    icon = icon,
                    shown = false,
                }
            end
        end
    end

    local GROUP_LABEL = {
        base = L["GROUP_BASE"], talent = L["GROUP_TALENT"],
        hero = L["GROUP_HERO"], pvp = L["GROUP_PVP"],
    }

    for i, item in ipairs(list) do
        local row = rows[i]
        if not row then
            row = CreateFrame("Frame", nil, self.listChild)
            row:SetSize(PANEL_W - 80, 22)

            row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
            row.check:SetSize(20, 20)
            row.check:SetPoint("LEFT", 0, 0)
            row.check:SetScript("OnClick", function(self)
                if not row.spellID then return end
                if self:GetChecked() then
                    STT:UnignoreTotem(row.spellID)
                else
                    STT:IgnoreTotem(row.spellID)
                end
            end)

            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(18, 18)
            row.icon:SetPoint("LEFT", 24, 0)
            row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

            -- spell tooltip when hovering the icon
            row.iconHit = CreateFrame("Frame", nil, row)
            row.iconHit:SetPoint("TOPLEFT", row.icon, "TOPLEFT", -2, 2)
            row.iconHit:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 2, -2)
            row.iconHit:EnableMouse(true)
            row.iconHit:SetScript("OnEnter", function(self)
                if not row.spellID then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if not pcall(GameTooltip.SetSpellByID, GameTooltip, row.spellID) then
                    GameTooltip:SetText(row.name:GetText() or "")
                end
                GameTooltip:Show()
            end)
            row.iconHit:SetScript("OnLeave", function() GameTooltip:Hide() end)

            row.tag = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.tag:SetPoint("RIGHT", -8, 0)
            row.tag:SetJustifyH("RIGHT")
            row.tag:SetWidth(76)
            row.tag:SetWordWrap(false)

            -- per-totem "ready alert" opt-in
            row.bell = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
            row.bell:SetSize(18, 18)
            row.bell:SetPoint("RIGHT", -88, 0)
            row.bell:SetScript("OnClick", function(self)
                if not row.spellID or not STT.db then return end
                STT.db.readyAlerts = STT.db.readyAlerts or {}
                STT.db.readyAlerts[tostring(row.spellID)] =
                    self:GetChecked() and true or nil
            end)
            row.bell:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(L["READY_ALERT"], 1, 1, 1)
                GameTooltip:AddLine(L["READY_ALERT_TIP"], nil, nil, nil, true)
                GameTooltip:Show()
            end)
            row.bell:SetScript("OnLeave", function() GameTooltip:Hide() end)

            row.bellLabel = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.bellLabel:SetPoint("RIGHT", row.bell, "LEFT", 2, 0)
            row.bellLabel:SetText(L["READY_ALERT_SHORT"])

            row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            row.name:SetPoint("LEFT", 48, 0)
            row.name:SetPoint("RIGHT", row.bellLabel, "LEFT", -8, 0)
            row.name:SetJustifyH("LEFT")
            row.name:SetWordWrap(false)

            rows[i] = row
        end

        row.spellID = item.spellID
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(i - 1) * 24)
        row.check:SetChecked(item.shown)
        row.icon:SetTexture(item.icon or 134400)
        row.name:SetText(item.name or "?")
        if item.shown then
            row.name:SetTextColor(1, 1, 1)
        else
            row.name:SetTextColor(0.5, 0.5, 0.5)
        end
        local tag = GROUP_LABEL[item.group] or L["GROUP_ETC"]
        if item.procOnly then tag = tag .. " (proc)" end
        row.tag:SetText(tag)
        local canBell = item.shown and not item.procOnly
        row.bell:SetShown(canBell)
        row.bellLabel:SetShown(canBell)
        if canBell then
            row.bell:SetChecked(STT.db.readyAlerts
                and STT.db.readyAlerts[tostring(item.spellID)] and true or false)
        end
        row:Show()
    end
    for i = #list + 1, #rows do
        rows[i]:Hide()
    end
    self.listChild:SetHeight(math.max(#list * 24, 10))
end

-----------------------------------------------------------
-- Toggle
-----------------------------------------------------------
function S:Toggle()
    if not self.frame then
        self:Initialize()
        if not self.frame then return end
    end
    if self.frame:IsShown() then
        self.frame:Hide()
        self.pendingOpen = nil
        return
    end
    -- Layout/attribute changes don't apply during combat anyway, so keep the
    -- panel shut and reopen it automatically when combat ends.
    if InCombatLockdown() then
        self.pendingOpen = true
        print("|cff00ccff[STT]|r " .. L["CONFIG_IN_COMBAT"])
        return
    end
    self.frame:Show()
end

-----------------------------------------------------------
-- Combat gate: close while fighting, auto-reopen afterwards
-----------------------------------------------------------
local combatWatcher = CreateFrame("Frame")
combatWatcher:RegisterEvent("PLAYER_REGEN_DISABLED")
combatWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
combatWatcher:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        if S.frame and S.frame:IsShown() then
            S.frame:Hide()
            S.pendingOpen = true
            print("|cff00ccff[STT]|r " .. L["CONFIG_IN_COMBAT"])
        end
    else
        if S.pendingOpen then
            S.pendingOpen = nil
            if S.frame then S.frame:Show() end
        end
    end
end)
