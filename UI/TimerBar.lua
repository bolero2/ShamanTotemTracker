local ADDON_NAME, STT = ...

-----------------------------------------------------------
-- TimerBar: Reusable status bar component for totem timers
-----------------------------------------------------------

STT.TimerBar = {}

function STT.TimerBar:Create(parent, width, height)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetSize(width, height)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")

    -- Background
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.6)
    bar.bg = bg

    -- Spark (moving glow at the end of the bar)
    local spark = bar:CreateTexture(nil, "OVERLAY")
    spark:SetSize(16, height + 4)
    spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
    spark:SetBlendMode("ADD")
    spark:SetPoint("CENTER", bar:GetStatusBarTexture(), "RIGHT", 0, 0)
    bar.spark = spark

    -- Time text
    local timeText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    timeText:SetPoint("RIGHT", bar, "RIGHT", -2, 0)
    bar.timeText = timeText

    -- Name text
    local nameText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("LEFT", bar, "LEFT", 2, 0)
    nameText:SetPoint("RIGHT", timeText, "LEFT", -4, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    bar.nameText = nameText

    function bar:SetTimerInfo(name, timeLeft, duration, color)
        if duration and duration > 0 then
            self:SetMinMaxValues(0, duration)
            self:SetValue(timeLeft)
            self:SetStatusBarColor(color.r, color.g, color.b, 0.8)
            self.nameText:SetText(name or "")
            self.timeText:SetText(STT:FormatTime(timeLeft))
            self.spark:Show()
            self:Show()
        else
            self:Hide()
        end
    end

    function bar:SetEmpty()
        self:SetMinMaxValues(0, 1)
        self:SetValue(0)
        self:SetStatusBarColor(0.3, 0.3, 0.3, 0.4)
        self.nameText:SetText("")
        self.timeText:SetText("")
        self.spark:Hide()
    end

    return bar
end
