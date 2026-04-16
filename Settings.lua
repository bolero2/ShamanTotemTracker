local ADDON_NAME, STT = ...

-----------------------------------------------------------
-- Settings: minimal configuration panel (Midnight-compatible)
-----------------------------------------------------------

STT.Settings = {}
local S = STT.Settings

local PANEL_WIDTH = 360
local PANEL_HEIGHT = 500

-----------------------------------------------------------
-- Initialize
-----------------------------------------------------------
function S:Initialize()
    if self.frame then return end

    local frame = CreateFrame("Frame", "STTSettingsPanel", UIParent, "BackdropTemplate")
    self.frame = frame

    frame:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 14,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    frame:SetBackdropColor(0.08, 0.08, 0.10, 0.95)
    frame:SetBackdropBorderColor(0.5, 0.4, 0.7, 1)

    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", frame, "TOP", 0, -12)
    title:SetText(STT.L["Shaman Totem Tracker"])
    title:SetTextColor(0.8, 0.6, 1.0)

    local closeBtn = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)

    local yOffset = -40
    yOffset = self:CreateSlider(frame, "Columns (0 = auto)", yOffset, 0, 12, 1,
        function() return STT.db.columns end,
        function(v)
            STT.db.columns = v
            if STT.TotemBar then STT.TotemBar:Rebuild() end
        end)

    yOffset = self:CreateSlider(frame, "Rows (0 = auto)", yOffset, 0, 6, 1,
        function() return STT.db.rows end,
        function(v)
            STT.db.rows = v
            if STT.TotemBar then STT.TotemBar:Rebuild() end
        end)

    yOffset = self:CreateSlider(frame, "Icon Size", yOffset, 24, 64, 2,
        function() return STT.db.iconSize end,
        function(v)
            STT.db.iconSize = v
            if STT.TotemBar then STT.TotemBar:Rebuild() end
        end)

    yOffset = self:CreateSlider(frame, "Icon Spacing", yOffset, 0, 12, 1,
        function() return STT.db.iconSpacing end,
        function(v)
            STT.db.iconSpacing = v
            if STT.TotemBar then STT.TotemBar:Rebuild() end
        end)

    yOffset = self:CreateSlider(frame, STT.L["Scale"], yOffset, 0.5, 2.0, 0.1,
        function() return STT.db.scale end,
        function(v)
            STT.db.scale = v
            if STT.TotemBar and STT.TotemBar.frame then
                STT.TotemBar.frame:SetScale(v)
            end
        end)

    yOffset = self:CreateCheckbox(frame, STT.L["Lock Position"], yOffset,
        function() return STT.db.locked end,
        function(v) STT.db.locked = v end)

    yOffset = self:CreateCheckbox(frame, STT.L["Show Minimap Button"], yOffset,
        function() return STT.db.showMinimap end,
        function(v)
            STT.db.showMinimap = v
            if STT.MinimapButton then STT.MinimapButton:UpdateVisibility() end
        end)

    yOffset = self:CreateCheckbox(frame, STT.L["Enable Alerts"], yOffset,
        function() return STT.db.alertsEnabled end,
        function(v) STT.db.alertsEnabled = v end)

    yOffset = self:CreateCheckbox(frame, STT.L["Alert Text"], yOffset,
        function() return STT.db.alertText end,
        function(v) STT.db.alertText = v end)

    yOffset = self:CreateCheckbox(frame, STT.L["Alert Sound"], yOffset,
        function() return STT.db.alertSound end,
        function(v) STT.db.alertSound = v end)

    yOffset = yOffset - 10
    local infoText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    infoText:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, yOffset)
    infoText:SetTextColor(0.55, 0.55, 0.55)
    local totemCount = STT.TotemData and STT.TotemData:GetTotemCount() or 0
    infoText:SetText(format("|cff888888Detected %d totem spells.|r", totemCount))
    self.infoText = infoText

    frame:Hide()
end

-----------------------------------------------------------
-- Scan info panel: side frame attached to settings, shows scanned totems
-- in a copyable EditBox.
-----------------------------------------------------------
local MANAGER_WIDTH = 460
local FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

-- Create a row inside a list: [icon] name [spellID] [actionBtn]
local function CreateRow(parent, index, iconTex, name, spellID, actionLabel, onAction, color)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(MANAGER_WIDTH - 36, 26)

    -- Use a Button with SetNormalTexture — more reliable than CreateTexture
    -- inside a ScrollChild, and gives us hover/click behavior for free.
    local iconBtn = CreateFrame("Button", nil, row)
    iconBtn:SetSize(22, 22)
    iconBtn:SetPoint("LEFT", row, "LEFT", 0, 0)
    iconBtn:SetNormalTexture(iconTex or FALLBACK_ICON)
    local tex = iconBtn:GetNormalTexture()
    if tex then
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    if spellID then
        iconBtn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetSpellByID(spellID)
            GameTooltip:Show()
        end)
        iconBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end

    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", iconBtn, "RIGHT", 6, 0)
    label:SetWidth(220)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    label:SetText(name or "?")
    if color then label:SetTextColor(color[1], color[2], color[3]) end

    local idText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    idText:SetPoint("LEFT", label, "RIGHT", 4, 0)
    idText:SetText(spellID and ("[" .. tostring(spellID) .. "]") or "")

    if actionLabel and onAction then
        local btn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        btn:SetSize(72, 20)
        btn:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        btn:SetText(actionLabel)
        btn:SetScript("OnClick", onAction)
    end
    return row
end

local function ClearChildren(container)
    if not container._children then container._children = {} end
    for _, c in ipairs(container._children) do c:Hide(); c:SetParent(nil) end
    wipe(container._children)
end

function S:EnsureScanPanel()
    if self.scanFrame then return true end
    if not self.frame then return false end

    local ok, err = pcall(function()
        local scan = CreateFrame("Frame", "STTScanPanel", self.frame, "BackdropTemplate")
        self.scanFrame = scan
        scan:SetSize(MANAGER_WIDTH, PANEL_HEIGHT)
        scan:SetPoint("TOPLEFT", self.frame, "TOPRIGHT", 8, 0)
        scan:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 14,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        scan:SetBackdropColor(0.05, 0.05, 0.08, 0.95)
        scan:SetBackdropBorderColor(0.5, 0.4, 0.7, 1)

        local title = scan:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOP", scan, "TOP", 0, -10)
        title:SetText("Totem Manager")
        title:SetTextColor(0.8, 0.6, 1.0)

        local refreshBtn = CreateFrame("Button", nil, scan, "UIPanelButtonTemplate")
        refreshBtn:SetSize(80, 20)
        refreshBtn:SetPoint("TOPRIGHT", scan, "TOPRIGHT", -10, -8)
        refreshBtn:SetText("Rescan")
        refreshBtn:SetScript("OnClick", function()
            local ok, err = pcall(function()
                if STT.TotemData then STT.TotemData:ScanSpellbook() end
                if STT.TotemBar then STT.TotemBar:Rebuild() end
                S:RefreshTotemManager()
            end)
            if not ok then
                print("|cffff4040[STT]|r Rescan error: " .. tostring(err))
            end
        end)

        local scroll = CreateFrame("ScrollFrame", "STTManagerScroll", scan, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", scan, "TOPLEFT", 12, -36)
        scroll:SetPoint("BOTTOMRIGHT", scan, "BOTTOMRIGHT", -28, 12)

        local content = CreateFrame("Frame", nil, scroll)
        content:SetSize(MANAGER_WIDTH - 36, 10)
        scroll:SetScrollChild(content)
        self.managerContent = content
        self.managerScroll = scroll
    end)

    if not ok then
        print("|cffff4040[STT]|r Manager panel creation error: " .. tostring(err))
        self.scanFrame = nil
        return false
    end
    return true
end

-----------------------------------------------------------
-- Stub kept for backwards-compat of Toggle flow; delegates to the new manager.
function S:RefreshScanInfo()
    return self:RefreshTotemManager()
end

function S:RefreshTotemManager()
    local content = self.managerContent
    if not content then return end
    ClearChildren(content)

    local TD = STT.TotemData
    local db = STT.db or {}
    db.manualTotems = db.manualTotems or {}
    db.ignoredTotems = db.ignoredTotems or {}
    db.totemHistory = db.totemHistory or {}

    local y = 0

    local function SectionHeader(text, count)
        local header = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        header:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
        header:SetText(format("|cffcc99ff%s|r  |cff888888(%d)|r", text, count))
        content._children = content._children or {}
        table.insert(content._children, header)
        y = y - 22
    end

    local function AddRow(iconTex, name, spellID, actionLabel, onAction, color)
        local row = CreateRow(content, nil, iconTex, name, spellID, actionLabel, onAction, color)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
        row:Show()
        content._children = content._children or {}
        table.insert(content._children, row)
        y = y - 26
    end

    local function Spacer(h)
        y = y - (h or 8)
    end

    -- Auto-detected totems (exclude manual ones)
    local totems = TD and TD:GetPlayerTotems() or {}
    local autoList, manualList = {}, {}
    for _, t in ipairs(totems) do
        if t.source == "manual" then
            table.insert(manualList, t)
        else
            table.insert(autoList, t)
        end
    end

    SectionHeader("Auto-detected", #autoList)
    if #autoList == 0 then
        local t = content:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        t:SetPoint("TOPLEFT", content, "TOPLEFT", 4, y)
        t:SetText("(none)")
        content._children = content._children or {}
        table.insert(content._children, t)
        y = y - 20
    else
        for _, entry in ipairs(autoList) do
            local sid = entry.spellID
            AddRow(entry.icon, entry.name, sid, "Ignore", function()
                STT:IgnoreTotem(sid)
            end)
        end
    end
    Spacer(8)

    SectionHeader("Manual", #manualList)

    -- Wowhead help line
    local hint = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", content, "TOPLEFT", 4, y)
    hint:SetWidth(MANAGER_WIDTH - 40)
    hint:SetJustifyH("LEFT")
    hint:SetTextColor(0.6, 0.75, 0.9)
    hint:SetText("Find spellID: search the totem on wowhead.com, copy the number "
        .. "after |cffffd700spell=|r in the URL (e.g. |cffffffffwowhead.com/spell=208963|r).")
    content._children = content._children or {}
    table.insert(content._children, hint)
    y = y - 30

    if #manualList == 0 then
        local t = content:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        t:SetPoint("TOPLEFT", content, "TOPLEFT", 4, y)
        t:SetText("(none)")
        content._children = content._children or {}
        table.insert(content._children, t)
        y = y - 20
    else
        for _, entry in ipairs(manualList) do
            local sid = entry.spellID
            AddRow(entry.icon, entry.name, sid, "Remove", function()
                STT:RemoveManualTotem(sid)
            end, { 0.9, 0.8, 0.4 })
        end
    end

    -- Add manual input
    local addFrame = CreateFrame("Frame", nil, content)
    addFrame:SetSize(MANAGER_WIDTH - 36, 26)
    addFrame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)

    local lbl = addFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("LEFT", addFrame, "LEFT", 0, 0)
    lbl:SetText("Add spellID:")

    local eb = CreateFrame("EditBox", nil, addFrame, "InputBoxTemplate")
    eb:SetSize(110, 20)
    eb:SetPoint("LEFT", lbl, "RIGHT", 8, 0)
    eb:SetAutoFocus(false)
    eb:SetNumeric(true)
    eb:SetMaxLetters(9)

    local addBtn = CreateFrame("Button", nil, addFrame, "UIPanelButtonTemplate")
    addBtn:SetSize(72, 20)
    addBtn:SetPoint("LEFT", eb, "RIGHT", 8, 0)
    addBtn:SetText("Add")
    local function doAdd()
        local id = tonumber(eb:GetText())
        if not id then return end
        if STT:AddManualTotem(id) then
            eb:SetText("")
        else
            print(format("|cffff8800[STT]|r Can't add %d (already present or invalid).", id))
        end
    end
    addBtn:SetScript("OnClick", doAdd)
    eb:SetScript("OnEnterPressed", doAdd)
    eb:SetScript("OnEscapePressed", function() eb:ClearFocus() end)

    content._children = content._children or {}
    table.insert(content._children, addFrame)
    y = y - 30
    Spacer(4)

    -- Ignored list
    local ignoredCount = 0
    for _ in pairs(db.ignoredTotems) do ignoredCount = ignoredCount + 1 end
    SectionHeader("Ignored", ignoredCount)
    if ignoredCount == 0 then
        local t = content:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        t:SetPoint("TOPLEFT", content, "TOPLEFT", 4, y)
        t:SetText("(none)")
        content._children = content._children or {}
        table.insert(content._children, t)
        y = y - 20
    else
        for idStr in pairs(db.ignoredTotems) do
            local sid = tonumber(idStr)
            local name = sid and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(sid) or "?"
            local icon = sid and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(sid)
            AddRow(icon, name, sid, "Restore", function()
                STT:UnignoreTotem(sid)
            end, { 0.7, 0.4, 0.4 })
        end
    end
    Spacer(8)

    -- History
    SectionHeader("History", #db.totemHistory)
    if #db.totemHistory == 0 then
        local t = content:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        t:SetPoint("TOPLEFT", content, "TOPLEFT", 4, y)
        t:SetText("(empty)")
        content._children = content._children or {}
        table.insert(content._children, t)
        y = y - 20
    else
        -- Newest first
        for i = #db.totemHistory, 1, -1 do
            local e = db.totemHistory[i]
            local timeStr = e.timestamp and date("%H:%M:%S", e.timestamp) or ""
            local verb = ({ add = "+", remove = "-", ignore = "ignored", unignore = "restored" })[e.action] or e.action
            local label = format("%s  %s %s", timeStr, verb, e.name or tostring(e.spellID))
            local sid = e.spellID
            local icon = sid and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(sid)
            local idx = i
            AddRow(icon, label, sid, "Undo", function()
                STT:UndoHistory(idx)
            end, { 0.6, 0.7, 1.0 })
        end
    end
    Spacer(6)

    -- Clear history button
    if #db.totemHistory > 0 then
        local clear = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
        clear:SetSize(120, 20)
        clear:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
        clear:SetText("Clear history")
        clear:SetScript("OnClick", function()
            wipe(db.totemHistory)
            S:RefreshTotemManager()
        end)
        content._children = content._children or {}
        table.insert(content._children, clear)
        y = y - 28
    end

    content:SetHeight(math.max(10, -y))
end


-----------------------------------------------------------
-- UI helpers — use only stable templates
-----------------------------------------------------------
function S:CreateCheckbox(parent, label, yOffset, getter, setter)
    -- UICheckButtonTemplate is the long-standing stable checkbox template
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, yOffset)

    local text = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    text:SetText(label)

    cb:SetChecked(getter())
    cb:SetScript("OnClick", function(self) setter(self:GetChecked()) end)

    return yOffset - 28
end

function S:CreateSlider(parent, label, yOffset, minVal, maxVal, step, getter, setter)
    local container = CreateFrame("Frame", nil, parent)
    container:SetSize(PANEL_WIDTH - 40, 42)
    container:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, yOffset)

    local text = container:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
    text:SetText(label)

    local slider = CreateFrame("Slider", nil, container, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -18)
    slider:SetSize(PANEL_WIDTH - 120, 16)
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)
    slider:SetValue(getter() or minVal)

    if slider.Low then slider.Low:SetText(tostring(minVal)) end
    if slider.High then slider.High:SetText(tostring(maxVal)) end

    local valueText = container:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    valueText:SetPoint("LEFT", slider, "RIGHT", 10, 0)

    local function FormatVal(v)
        if step >= 1 then return tostring(math.floor(v + 0.5)) end
        return format("%.1f", v)
    end
    valueText:SetText(FormatVal(getter() or minVal))

    slider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value / step + 0.5) * step
        setter(value)
        valueText:SetText(FormatVal(value))
    end)

    return yOffset - 46
end

-----------------------------------------------------------
-- Toggle
-----------------------------------------------------------
function S:Toggle()
    if not self.frame then return end
    if self.frame:IsShown() then
        self.frame:Hide()
    else
        if self.infoText and STT.TotemData then
            self.infoText:SetText(format("|cff888888Detected %d totem spells.|r",
                STT.TotemData:GetTotemCount()))
        end
        self.frame:Show()

        -- Scan panel is lazy-initialized and best-effort. Never block settings.
        if self:EnsureScanPanel() then
            local ok, err = pcall(function() self:RefreshScanInfo() end)
            if not ok then
                print("|cffff4040[STT]|r Scan refresh error: " .. tostring(err))
            end
        end
    end
end
