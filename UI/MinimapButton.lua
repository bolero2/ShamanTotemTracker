local ADDON_NAME, STT = ...

-----------------------------------------------------------
-- MinimapButton: Minimap icon for quick access
-----------------------------------------------------------

STT.MinimapButton = {}
local MB = STT.MinimapButton

local BUTTON_SIZE = 32

-----------------------------------------------------------
-- Initialize
-----------------------------------------------------------
function MB:Initialize()
    if self.button then return end

    local button = CreateFrame("Button", "STTMinimapButton", Minimap)
    self.button = button

    button:SetSize(BUTTON_SIZE, BUTTON_SIZE)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:SetClampedToScreen(true)
    button:SetMovable(true)

    -- Icon
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    icon:SetTexture("Interface\\Icons\\Spell_Nature_TotemOfWrath")
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    button.icon = icon

    -- Border overlay (minimap button style)
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(54, 54)
    border:SetPoint("CENTER")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    button.border = border

    -- Highlight
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetSize(24, 24)
    highlight:SetPoint("CENTER")
    highlight:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    highlight:SetBlendMode("ADD")

    -- Click handlers
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(_, btn)
        if btn == "LeftButton" then
            STT:ToggleUI()
        elseif btn == "RightButton" then
            if STT.Settings then
                STT.Settings:Toggle()
            end
        end
    end)

    -- Tooltip
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Shaman Totem Tracker", 0.8, 0.6, 1.0)
        GameTooltip:AddLine(STT.L["Left-Click"] .. ": " .. STT.L["Toggle UI"], 1, 1, 1)
        GameTooltip:AddLine(STT.L["Right-Click"] .. ": " .. STT.L["Open Settings"], 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- Drag to reposition around minimap
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function(self)
        self.isDragging = true
    end)
    button:SetScript("OnDragStop", function(self)
        self.isDragging = false
    end)

    button:SetScript("OnUpdate", function(self)
        if not self.isDragging then return end

        local mx, my = Minimap:GetCenter()
        local cx, cy = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        cx, cy = cx / scale, cy / scale

        local angle = math.atan2(cy - my, cx - mx)
        local degrees = math.deg(angle)

        if STT.db then
            STT.db.minimapPos = degrees
        end

        MB:UpdatePosition()
    end)

    self:UpdatePosition()
    self:UpdateVisibility()
end

-----------------------------------------------------------
-- Position around minimap
-----------------------------------------------------------
function MB:UpdatePosition()
    if not self.button then return end

    local angle = STT.db and STT.db.minimapPos or 220
    local rad = math.rad(angle)
    -- Hug the outer rim of the minimap regardless of user-resizing.
    local mapW = Minimap and Minimap:GetWidth() or 140
    local radius = (mapW * 0.5) + 5

    self.button:ClearAllPoints()
    self.button:SetPoint("CENTER", Minimap, "CENTER",
        math.cos(rad) * radius,
        math.sin(rad) * radius)
end

-----------------------------------------------------------
-- Visibility
-----------------------------------------------------------
function MB:UpdateVisibility()
    if not self.button then return end
    if STT.db and STT.db.showMinimap then
        self.button:Show()
    else
        self.button:Hide()
    end
end
