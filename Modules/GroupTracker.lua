local ADDON_NAME, STT = ...

-----------------------------------------------------------
-- GroupTracker: Track totems from other shamans in group
-----------------------------------------------------------

STT.GroupTracker = {}
local GT = STT.GroupTracker
local TD = STT.TotemData

GT.groupTotems = {}
-- Format: [playerName] = { [slot] = { name, icon, spellID, timestamp } }

local ICON_SIZE = 24
local ROW_HEIGHT = 28
local FRAME_WIDTH = 180

-----------------------------------------------------------
-- Initialize
-----------------------------------------------------------
function GT:Initialize()
    if self.frame then return end

    local frame = CreateFrame("Frame", "STTGroupTracker", UIParent, "BackdropTemplate")
    self.frame = frame

    frame:SetSize(FRAME_WIDTH, 60)
    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    frame:SetBackdropColor(0.05, 0.05, 0.05, 0.85)
    frame:SetBackdropBorderColor(0.3, 0.3, 0.3, 0.9)

    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)

    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(f)
        if STT.db and not STT.db.locked then
            f:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(f)
        f:StopMovingOrSizing()
        if STT.db then
            local point, _, relPoint, x, y = f:GetPoint()
            STT.db.groupPoint = { point, nil, relPoint, x, y }
        end
    end)

    -- Title
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOP", frame, "TOP", 0, -6)
    title:SetText(STT.L["Group Totems"])
    title:SetTextColor(0.8, 0.6, 1.0)
    self.title = title

    -- Content container
    self.rows = {}

    -- Restore position
    if STT.db and STT.db.groupPoint then
        local p = STT.db.groupPoint
        frame:ClearAllPoints()
        frame:SetPoint(p[1], UIParent, p[3], p[4], p[5])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 200, -200)
    end

    -- Register combat log
    local eventFrame = CreateFrame("Frame")
    eventFrame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
    eventFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
    eventFrame:SetScript("OnEvent", function(_, event)
        if event == "COMBAT_LOG_EVENT_UNFILTERED" then
            GT:OnCombatLog()
        elseif event == "GROUP_ROSTER_UPDATE" then
            GT:CleanupLeftMembers()
            GT:UpdateVisibility()
            GT:UpdateDisplay()
        end
    end)
    self.eventFrame = eventFrame

    self:UpdateVisibility()
end

-----------------------------------------------------------
-- Combat log parsing
-----------------------------------------------------------
function GT:OnCombatLog()
    local _, subEvent, _, sourceGUID, sourceName, _, _, _, _, _, _, spellID, spellName = CombatLogGetCurrentEventInfo()

    if subEvent ~= "SPELL_SUMMON" and subEvent ~= "SPELL_CAST_SUCCESS" then return end
    if not sourceName or not spellID then return end

    -- Only track group members (not self)
    if sourceGUID == UnitGUID("player") then return end
    if not self:IsInGroup(sourceName) then return end

    -- Check if this is a known totem spell
    local slot = TD:GetSlotForSpell(spellID)
    if not slot then return end

    -- Store the totem info
    if not self.groupTotems[sourceName] then
        self.groupTotems[sourceName] = {}
    end

    -- C_Spell.GetSpellTexture replaces the deprecated GetSpellInfo in 11.0+
    local icon = C_Spell.GetSpellTexture(spellID)
    self.groupTotems[sourceName][slot] = {
        name = spellName,
        icon = icon,
        spellID = spellID,
        timestamp = GetTime(),
    }

    self:UpdateDisplay()
end

-----------------------------------------------------------
-- Check if player is in our group
-----------------------------------------------------------
function GT:IsInGroup(name)
    if not IsInGroup() then return false end

    local prefix = IsInRaid() and "raid" or "party"
    local count = IsInRaid() and GetNumGroupMembers() or GetNumGroupMembers() - 1

    for i = 1, count do
        local unitName = UnitName(prefix .. i)
        if unitName and unitName == Ambiguate(name, "short") then
            return true
        end
    end
    return false
end

-----------------------------------------------------------
-- Remove players who left the group
-----------------------------------------------------------
function GT:CleanupLeftMembers()
    for name in pairs(self.groupTotems) do
        if not self:IsInGroup(name) then
            self.groupTotems[name] = nil
        end
    end
end

-----------------------------------------------------------
-- Update display
-----------------------------------------------------------
function GT:UpdateDisplay()
    if not self.frame or not self.frame:IsShown() then return end

    -- Clear old rows
    for _, row in ipairs(self.rows) do
        row:Hide()
    end

    local yOffset = -22
    local rowIndex = 0

    for playerName, totems in pairs(self.groupTotems) do
        rowIndex = rowIndex + 1

        local row = self.rows[rowIndex]
        if not row then
            row = self:CreateRow(rowIndex)
            self.rows[rowIndex] = row
        end

        -- Player name
        row.nameText:SetText(playerName)

        -- Totem icons
        for slot = 1, MAX_TOTEMS do
            local data = totems[slot]
            if data and data.icon then
                row.icons[slot]:SetTexture(data.icon)
                row.icons[slot]:SetDesaturated(false)
                row.icons[slot]:SetAlpha(1)
            else
                row.icons[slot]:SetTexture(TD:GetDefaultIcon(slot))
                row.icons[slot]:SetDesaturated(true)
                row.icons[slot]:SetAlpha(0.3)
            end
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 6, yOffset)
        row:Show()

        yOffset = yOffset - ROW_HEIGHT
    end

    -- Resize frame
    local totalRows = math.max(rowIndex, 1)
    self.frame:SetHeight(26 + totalRows * ROW_HEIGHT)

    if rowIndex == 0 and IsInGroup() then
        -- Show "no shamans" message if in group but no tracking data
    end
end

-----------------------------------------------------------
-- Create a display row
-----------------------------------------------------------
function GT:CreateRow(index)
    local row = CreateFrame("Frame", nil, self.frame)
    row:SetSize(FRAME_WIDTH - 12, ROW_HEIGHT)

    -- Player name
    local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("LEFT", row, "LEFT", 0, 0)
    nameText:SetWidth(70)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    row.nameText = nameText

    -- 4 totem icons
    row.icons = {}
    for slot = 1, MAX_TOTEMS do
        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(ICON_SIZE, ICON_SIZE)
        icon:SetPoint("LEFT", row, "LEFT", 72 + (slot - 1) * (ICON_SIZE + 2), 0)
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        icon:SetTexture(TD:GetDefaultIcon(slot))
        row.icons[slot] = icon
    end

    return row
end

-----------------------------------------------------------
-- Visibility
-----------------------------------------------------------
function GT:UpdateVisibility()
    if not self.frame then return end
    if STT.db and STT.db.groupTrackerEnabled and IsInGroup() then
        self.frame:Show()
        self:UpdateDisplay()
    else
        self.frame:Hide()
    end
end

function GT:Show()
    if self.frame then self.frame:Show() end
end

function GT:Hide()
    if self.frame then self.frame:Hide() end
end
