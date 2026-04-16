local ADDON_NAME, STT = ...

-----------------------------------------------------------
-- TotemBar: Clean horizontal row of learned-totem icons.
-- Matches the reference screenshot: dark rounded container,
-- flat icons, yellow countdown number on active totems.
-----------------------------------------------------------

STT.TotemBar = {}
local TB = STT.TotemBar
local TD = STT.TotemData

local PADDING = 5

-----------------------------------------------------------
-- Initialize
-----------------------------------------------------------
function TB:Initialize()
    if self.frame then return end

    local frame = CreateFrame("Frame", "STTTotemBar", UIParent, "BackdropTemplate")
    self.frame = frame

    frame:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 10,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    frame:SetBackdropColor(0.04, 0.04, 0.05, 0.75)
    frame:SetBackdropBorderColor(0.25, 0.22, 0.20, 0.9)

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
            STT.db.framePoint = { point, nil, relPoint, x, y }
        end
    end)

    self.buttons = {}

    -- Restore position
    if STT.db and STT.db.framePoint then
        local p = STT.db.framePoint
        frame:ClearAllPoints()
        frame:SetPoint(p[1], UIParent, p[3], p[4], p[5])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, -220)
    end

    if STT.db and STT.db.scale then
        frame:SetScale(STT.db.scale)
    end

    self:Rebuild()
    frame:Show()
end

-----------------------------------------------------------
-- Rebuild (when totems change)
-----------------------------------------------------------
function TB:Rebuild()
    if not self.frame then return end
    if not STT.db then return end

    for _, btn in ipairs(self.buttons) do
        btn:Hide()
    end

    local totems = TD:GetPlayerTotems()
    local count = #totems
    if count == 0 then
        self.frame:SetSize(80, 30)
        return
    end

    local iconSize = STT.db.iconSize or 42
    local spacing = STT.db.iconSpacing or 4
    local cols = STT.db.columns or 0
    local rows = STT.db.rows or 0

    -- Resolve grid dimensions. 0 on either axis means "auto".
    if cols <= 0 and rows <= 0 then
        cols = count
        rows = 1
    elseif cols <= 0 then
        cols = math.ceil(count / rows)
    elseif rows <= 0 then
        rows = math.ceil(count / cols)
    end

    -- Cap visible totems to the grid capacity.
    local visibleCount = math.min(count, cols * rows)

    local totalW = iconSize * cols + spacing * math.max(0, cols - 1) + PADDING * 2
    local totalH = iconSize * rows + spacing * math.max(0, rows - 1) + PADDING * 2
    self.frame:SetSize(totalW, totalH)

    for i = 1, visibleCount do
        local entry = totems[i]
        local btn = self.buttons[i]
        if not btn then
            btn = self:CreateButton(i)
            self.buttons[i] = btn
        end

        local col = (i - 1) % cols
        local row = math.floor((i - 1) / cols)
        local x = PADDING + col * (iconSize + spacing)
        local y = -(PADDING + row * (iconSize + spacing))

        btn:SetSize(iconSize, iconSize)
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", self.frame, "TOPLEFT", x, y)

        btn.spellID = entry.spellID
        btn.totemName = entry.name
        btn.icon:SetTexture(entry.icon)
        btn:Show()
    end

    for i = visibleCount + 1, #self.buttons do
        self.buttons[i]:Hide()
    end

    self:Update()
end

-----------------------------------------------------------
-- Create a single totem icon button
-----------------------------------------------------------
function TB:CreateButton(index)
    local btn = CreateFrame("Button", "STTTotemBtn" .. index, self.frame)

    -- Icon texture (cropped for flat look, no default border)
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn.icon = icon

    -- Dark overlay for inactive/cooldown dim
    local overlay = btn:CreateTexture(nil, "ARTWORK", nil, 2)
    overlay:SetAllPoints()
    overlay:SetColorTexture(0, 0, 0, 0)
    btn.overlay = overlay

    -- Cooldown swipe (used for both active-totem duration and spell cooldown)
    local cooldown = CreateFrame("Cooldown", "STTTotemCD" .. index, btn, "CooldownFrameTemplate")
    cooldown:SetAllPoints()
    cooldown:SetDrawEdge(false)
    cooldown:SetDrawSwipe(true)
    cooldown:SetReverse(false)
    cooldown:SetHideCountdownNumbers(true)  -- we draw our own
    btn.cooldown = cooldown

    -- Big yellow countdown number (matches screenshot "41")
    local timeText = btn:CreateFontString(nil, "OVERLAY")
    timeText:SetFont("Fonts\\FRIZQT__.TTF", 22, "THICKOUTLINE")
    timeText:SetPoint("CENTER", btn, "CENTER", 0, 0)
    timeText:SetTextColor(1, 0.82, 0)
    timeText:SetDrawLayer("OVERLAY", 7)  -- draw above the cooldown swipe
    btn.timeText = timeText

    btn:SetScript("OnEnter", function(self)
        if not self.spellID then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(self.spellID)
        local activeData = STT:GetActiveTotemBySpell(self.spellID)
        if activeData then
            local timeLeft = STT:GetTotemTimeLeft(activeData)
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("|cff00ff00ACTIVE|r - " .. STT:FormatTime(timeLeft) .. "s", 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    return btn
end

-----------------------------------------------------------
-- Update (called every 0.1s)
-----------------------------------------------------------
function TB:Update()
    if not self.frame or not self.frame:IsShown() then return end

    local showCountdown = STT.db and STT.db.showCountdown

    for _, btn in ipairs(self.buttons) do
        if btn:IsShown() and btn.spellID then
            local activeData = STT:GetActiveTotemBySpell(btn.spellID)

            if activeData and activeData.startTime and activeData.duration > 0 then
                -- ACTIVE totem: full color, duration swipe, yellow countdown
                btn.icon:SetDesaturated(false)
                btn.overlay:SetColorTexture(0, 0, 0, 0)
                btn.cooldown:SetCooldown(activeData.startTime, activeData.duration)

                if showCountdown then
                    local timeLeft = STT:GetTotemTimeLeft(activeData)
                    if timeLeft > 0 then
                        btn.timeText:SetText(STT:FormatTime(timeLeft))
                        local warn = STT.db.expiryWarning or 3
                        if timeLeft <= warn then
                            btn.timeText:SetTextColor(1, 0.25, 0.25)
                        else
                            btn.timeText:SetTextColor(1, 0.82, 0)
                        end
                    else
                        btn.timeText:SetText("")
                    end
                else
                    btn.timeText:SetText("")
                end
            else
                -- INACTIVE: check spell cooldown
                local cdRemain, cdDuration = 0, 0
                if STT.CooldownTracker then
                    cdRemain, cdDuration = STT.CooldownTracker:GetCooldown(btn.spellID)
                end

                if cdRemain > 0 and cdDuration > 1.5 then
                    btn.icon:SetDesaturated(true)
                    btn.overlay:SetColorTexture(0, 0, 0, 0.5)
                    local cdStart = GetTime() - (cdDuration - cdRemain)
                    btn.cooldown:SetCooldown(cdStart, cdDuration)

                    if showCountdown then
                        btn.timeText:SetText(STT:FormatTime(cdRemain))
                        btn.timeText:SetTextColor(1, 1, 1)  -- white for cooldown
                    else
                        btn.timeText:SetText("")
                    end
                else
                    btn.icon:SetDesaturated(false)
                    btn.overlay:SetColorTexture(0, 0, 0, 0)
                    btn.cooldown:Clear()
                    btn.timeText:SetText("")
                end
            end
        end
    end
end

-----------------------------------------------------------
-- Show / Hide / Toggle
-----------------------------------------------------------
function TB:Show()
    if self.frame then
        self.frame:Show()
        self:Update()
    end
end

function TB:Hide()
    if self.frame then self.frame:Hide() end
end

function TB:Toggle()
    if self.frame then
        if self.frame:IsShown() then
            self.frame:Hide()
        else
            self.frame:Show()
            self:Update()
        end
    end
end
