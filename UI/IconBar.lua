local ADDON_NAME, STT = ...

-----------------------------------------------------------
-- TotemBar v2.1
--   * Active strip: a DYNAMIC list of the totems that are down right now
--     (engine's activeTotems), in placement order. Only active totems are
--     shown - no fixed slot sockets. Midnight reshuffles totem slot numbers
--     freely, so a slot-indexed display cannot be trusted; the engine's
--     spell-keyed records can. Cells are insecure frames, so the strip
--     updates instantly even in combat.
--   * Grid: every learned totem as a secure cast button (left-click casts),
--     with spell-cooldown sweep, charges, element-colored borders and a
--     green active glow. Proc-only totems are dim until they trigger.
--
-- Combat rules: the grid (secure buttons) is laid out ONLY out of combat;
-- the reserved strip row height never changes at runtime, so grid cells
-- never need to move in combat. Frame WIDTH may change any time (grid cells
-- are TOPLEFT-anchored, so widening never moves them).
-----------------------------------------------------------

STT.TotemBar = {}
local TB = STT.TotemBar
local TD = STT.TotemData

local PAD = 6
local DIVIDER_GAP = 7
local QUESTION_MARK_ICON = 134400

local COLOR_ACTIVE   = { r = 0.25, g = 1.00, b = 0.35 }
local COLOR_COOLDOWN = { r = 0.35, g = 0.35, b = 0.38 }

-----------------------------------------------------------
-- Small helpers
-----------------------------------------------------------
local function FeedCooldown(cd, start, duration)
    -- Verbatim pass-through; returns true if the widget accepted the values.
    local ok = pcall(cd.SetCooldown, cd, start, duration)
    return ok
end

local function ApplyBorder(btn, color, alpha)
    btn:SetBackdropBorderColor(color.r, color.g, color.b, alpha or 0.9)
end

-----------------------------------------------------------
-- Spell-cooldown sweep for a grid cell (L2 exact -> passthrough -> L3)
-----------------------------------------------------------
local function ApplySpellCooldown(b)
    local spellID = b.spellID
    if not spellID then return end

    local start, dur, _, isActive, isOnGCD = STT.GetSpellCooldownRaw(spellID)
    local cleanDur = STT.SafeNumber(dur)

    if cleanDur then
        if cleanDur > 1.6 then
            FeedCooldown(b.cooldown, start, dur)
        else
            b.cooldown:Clear()
        end
        return
    end

    -- Numbers are secret but isActive/isOnGCD are NeverSecret: skip the
    -- sweep entirely when no real cooldown is running (avoids GCD blips).
    local okA, shouldShow = pcall(function()
        if isActive == nil then return nil end
        return (isActive and not isOnGCD) and true or false
    end)
    if okA and shouldShow == false then
        b.cooldown:Clear()
        return
    end

    -- Possibly-secret values: let the widget consume them directly.
    if FeedCooldown(b.cooldown, start, dur) then return end

    -- Unreadable API: estimate from our own cast log.
    local castAt = STT.lastCastAt[spellID]
    if castAt then
        local cd = STT:GetMetaCooldown(spellID)
        if cd > 1.6 and (GetTime() - castAt) < cd then
            b.cooldown:SetCooldown(castAt, cd)
            return
        end
    end
    b.cooldown:Clear()
end

-----------------------------------------------------------
-- Grid cell state
-----------------------------------------------------------
local function ApplyCellState(b)
    local spellID = b.spellID
    if not spellID then return end

    local active = STT:GetActiveTotemBySpell(spellID)

    -- Proc-summoned totems (passive talents, e.g. Totem of Wrath): the cell
    -- has no cast/cooldown of its own - it just signals whether the totem is
    -- currently down. Idle = dim, procced = normal active treatment below.
    if not active and b.procOnly then
        if b.mode == "active" then
            b.mode = nil
            b.cooldown:SetReverse(false)
        end
        b.cooldown:Clear()
        b.glow:Hide()
        b.icon:SetDesaturated(true)
        b.icon:SetAlpha(0.55)
        ApplyBorder(b, COLOR_COOLDOWN, 0.7)
        b.chargeText:SetText("")
        return
    end

    local phase = active and "active" or STT:GetCooldownPhase(spellID)

    if phase == "active" then
        if b.mode ~= "active" then
            b.mode = "active"
            b.cooldown:SetReverse(true)
        end
        -- Clean engine values (exact when reads were clean, estimated
        -- otherwise). Slot raws are NOT used here: Midnight reshuffles slot
        -- contents, so raw values may belong to a different totem.
        if active.startTime and active.duration then
            b.cooldown:SetCooldown(active.startTime, active.duration)
        end
        b.icon:SetDesaturated(false)
        b.icon:SetAlpha(1)
        b.glow:Show()
        ApplyBorder(b, COLOR_ACTIVE, 1)
    else
        if b.mode == "active" then
            b.mode = nil
            b.cooldown:SetReverse(false)
            b.cooldown:Clear()
        end
        ApplySpellCooldown(b)
        b.glow:Hide()
        if phase == "cooldown" then
            b.icon:SetDesaturated(true)
            b.icon:SetAlpha(0.75)
            ApplyBorder(b, COLOR_COOLDOWN, 0.9)
        else
            b.icon:SetDesaturated(false)
            b.icon:SetAlpha(1)
            local c = TD:GetElementColor(spellID)
            ApplyBorder(b, c, 0.8)
        end
    end

    -- Charges (e.g. Healing Stream Totem). maxCharges is NeverSecret; the
    -- current count may be secret in combat - SetText accepts secret values,
    -- so pass it through verbatim in that case.
    local cur, max = STT.GetSpellChargesRaw(spellID)
    local c, m = STT.SafeNumber(cur), STT.SafeNumber(max)
    if m and m > 1 then
        if c then
            b.chargeText:SetText(c)
        elseif not pcall(b.chargeText.SetText, b.chargeText, cur) then
            b.chargeText:SetText("")
        end
    else
        b.chargeText:SetText("")
    end
end

-----------------------------------------------------------
-- Frame construction
-----------------------------------------------------------
function TB:Initialize()
    if self.frame then return end
    if not STT.db then return end

    local frame = CreateFrame("Frame", "STTTotemBar", UIParent)
    self.frame = frame

    -- The visual background lives on a CHILD frame with no secure
    -- descendants. The root (ancestor of the secure cast buttons) is FULLY
    -- protected in combat - even SetWidth is blocked (confirmed live) -
    -- while protection never propagates downward, so this child's geometry
    -- stays freely adjustable and the background can keep tracking the
    -- active strip's width mid-fight.
    local bg = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    self.bg = bg
    bg:SetPoint("TOPLEFT")
    bg:SetSize(120, 60)
    bg:SetFrameLevel(frame:GetFrameLevel())
    bg:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 10,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    bg:SetBackdropColor(0.04, 0.04, 0.05, 0.75)
    bg:SetBackdropBorderColor(0.25, 0.22, 0.20, 0.9)

    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(f)
        if STT.db and not STT.db.locked then f:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(f)
        f:StopMovingOrSizing()
        if STT.db then
            local point, _, relPoint, x, y = f:GetPoint()
            STT.db.framePoint = { point, nil, relPoint, x, y }
        end
    end)

    if STT.db.framePoint then
        local p = STT.db.framePoint
        frame:ClearAllPoints()
        frame:SetPoint(p[1], UIParent, p[3], p[4], p[5])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, -220)
    end
    frame:SetScale(STT.db.scale or 1)

    -- Divider between active strip and grid (a region of bg so it draws
    -- above the backdrop and below the cells)
    self.divider = bg:CreateTexture(nil, "ARTWORK")
    self.divider:SetHeight(1)
    self.divider:SetColorTexture(0.5, 0.42, 0.25, 0.4)
    self.divider:Hide()

    -- Shown when the strip is enabled but no totem is down
    self.emptyText = bg:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    self.emptyText:SetText(STT.L["NO_ACTIVE"])
    self.emptyText:Hide()

    self.buttons = {}      -- secure grid cells
    self.activeCells = {}  -- insecure active-strip cells

    self:Rebuild()
    frame:Show()
end

-- Insecure display cell for one ACTIVE totem (tooltip only, no clicks).
function TB:CreateActiveCell(index)
    local c = CreateFrame("Button", "STTActiveCell" .. index, self.frame,
        "BackdropTemplate")
    c:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    c:SetBackdropColor(0, 0, 0, 0.45)
    c:SetBackdropBorderColor(0.7, 0.7, 0.7, 1)

    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetPoint("TOPLEFT", 1, -1)
    c.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    c.cooldown = CreateFrame("Cooldown", nil, c, "CooldownFrameTemplate")
    c.cooldown:SetAllPoints(c.icon)
    c.cooldown:SetDrawEdge(false)
    c.cooldown:SetReverse(true)
    c.cooldown:SetHideCountdownNumbers(false)
    pcall(c.cooldown.SetCountdownFont, c.cooldown, "GameFontHighlightSmall")

    c:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if self.spellID then
            GameTooltip:SetSpellByID(self.spellID)
        else
            GameTooltip:SetText(STT.L["ACTIVE_ROW"])
        end
        -- This cell's OWN timer (two instances of the same totem have
        -- independent timers).
        local remain
        if self.startTime and self.duration then
            remain = self.startTime + self.duration - GetTime()
        end
        if remain and remain > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(
                format(STT.L["ACTIVE_REMAIN"], STT:FormatTime(remain))
                .. (self.exact and "" or STT.L["EST_SUFFIX"]), 0.25, 1, 0.35)
        end
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return c
end

function TB:CreateButton(index)
    local btn = CreateFrame("Button", "STTTotemBtn" .. index, self.frame,
        "SecureActionButtonTemplate,BackdropTemplate")
    btn:RegisterForClicks("AnyDown", "AnyUp")

    btn:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
    })
    btn:SetBackdropColor(0, 0, 0, 0.3)

    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetPoint("TOPLEFT", 1, -1)
    btn.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    btn.glow = btn:CreateTexture(nil, "OVERLAY")
    btn.glow:SetAllPoints()
    btn.glow:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    btn.glow:SetBlendMode("ADD")
    btn.glow:SetAlpha(0.35)
    btn.glow:Hide()

    btn.cooldown = CreateFrame("Cooldown", nil, btn, "CooldownFrameTemplate")
    btn.cooldown:SetAllPoints(btn.icon)
    btn.cooldown:SetDrawEdge(false)
    btn.cooldown:SetHideCountdownNumbers(false)
    pcall(btn.cooldown.SetCountdownFont, btn.cooldown, "GameFontHighlightSmall")

    btn.chargeText = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    btn.chargeText:SetPoint("BOTTOMRIGHT", -2, 2)
    btn.chargeText:SetDrawLayer("OVERLAY", 7)

    btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    local hl = btn:GetHighlightTexture()
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.4)

    btn:SetScript("OnEnter", function(self)
        if not self.spellID then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(self.spellID)
        local remain, exact = STT:GetActiveRemaining(self.spellID)
        GameTooltip:AddLine(" ")
        if remain and remain > 0 then
            GameTooltip:AddLine(
                format(STT.L["ACTIVE_REMAIN"], STT:FormatTime(remain))
                .. (exact and "" or STT.L["EST_SUFFIX"]), 0.25, 1, 0.35)
        elseif STT:GetCooldownPhase(self.spellID) == "cooldown" then
            GameTooltip:AddLine(STT.L["ON_COOLDOWN"], 1, 0.45, 0.45)
        else
            GameTooltip:AddLine(STT.L["READY"], 0.6, 1, 0.6)
        end
        if self.procOnly then
            GameTooltip:AddLine(STT.L["PROC_ONLY"], 0.7, 0.7, 0.7)
        elseif STT.db and STT.db.clickToCast then
            GameTooltip:AddLine(STT.L["CAST_HINT"], 0.1, 1, 0.1)
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    return btn
end

-----------------------------------------------------------
-- Rebuild (grid layout + secure attributes; out of combat only)
-----------------------------------------------------------
function TB:Rebuild()
    if not self.frame or not STT.db then return end
    if InCombatLockdown() then
        self.pendingRebuild = true
        return
    end
    self.pendingRebuild = nil

    local db = STT.db
    local iconSize = db.iconSize or 42
    local spacing = db.iconSpacing or 4
    local totems = TD:GetPlayerTotems()
    local count = #totems

    -- Grid dimensions (0 = auto)
    local cols = db.columns or 0
    local rows = db.rows or 0
    if cols <= 0 and rows <= 0 then
        cols = math.max(count, 1)
        rows = 1
    elseif cols <= 0 then
        cols = math.ceil(math.max(count, 1) / rows)
    elseif rows <= 0 then
        rows = math.ceil(math.max(count, 1) / cols)
    end
    local visibleCount = math.min(count, cols * rows)
    local usedCols = math.min(cols, math.max(visibleCount, 1))
    local usedRows = math.max(math.ceil(visibleCount / cols), 0)

    local showActive = db.showActiveRow
    local gridW = visibleCount > 0
        and (usedCols * iconSize + (usedCols - 1) * spacing) or 0
    local gridH = usedRows > 0
        and (usedRows * iconSize + (usedRows - 1) * spacing) or 0

    -- The strip is one reserved row of fixed height; its cells are laid out
    -- dynamically in UpdateActiveStrip (combat-safe, insecure frames).
    self.stripSize = iconSize
    self.gridW = gridW
    local topH = showActive and (iconSize + DIVIDER_GAP) or 0
    local innerW = math.max(gridW, 80)
    local innerH = topH + math.max(gridH, showActive and 0 or 20)

    self.frame:SetSize(innerW + PAD * 2, innerH + PAD * 2)
    self.bg:SetSize(innerW + PAD * 2, innerH + PAD * 2)

    -- Divider
    if showActive then
        self.divider:ClearAllPoints()
        self.divider:SetPoint("TOPLEFT", self.frame, "TOPLEFT",
            PAD, -(PAD + iconSize + math.floor(DIVIDER_GAP / 2)))
        self.divider:SetPoint("RIGHT", self.frame, "RIGHT", -PAD, 0)
        self.divider:Show()
    else
        self.divider:Hide()
    end

    -- Empty-strip hint position
    self.emptyText:ClearAllPoints()
    self.emptyText:SetPoint("TOPLEFT", self.frame, "TOPLEFT",
        PAD + 4, -(PAD + math.floor(iconSize / 2) - 5))

    -- Grid cells
    for i = 1, visibleCount do
        local entry = totems[i]
        local btn = self.buttons[i]
        if not btn then
            btn = self:CreateButton(i)
            self.buttons[i] = btn
        end

        local col = (i - 1) % cols
        local row = math.floor((i - 1) / cols)
        local x = PAD + col * (iconSize + spacing)
        local y = -(PAD + topH + row * (iconSize + spacing))

        btn:SetSize(iconSize, iconSize)
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", self.frame, "TOPLEFT", x, y)

        btn.spellID = entry.spellID
        btn.procOnly = entry.procOnly
        btn.mode = nil
        btn.icon:SetTexture(entry.icon)
        btn.cooldown:SetReverse(false)
        btn.cooldown:Clear()

        if db.clickToCast and not entry.procOnly then
            btn:SetAttribute("type1", "spell")
            -- Cast by NAME, not by ID: override spells (Surging Totem
            -- replacing Healing Rain/Windfury, Earthgrab replacing
            -- Earthbind, ...) often refuse to cast via their override
            -- spellID, while casting by name always resolves to the
            -- currently-castable version - same as "/cast <name>".
            btn:SetAttribute("spell", entry.name or entry.spellID)
        else
            btn:SetAttribute("type1", nil)
            btn:SetAttribute("spell", nil)
        end
        btn:Show()
    end
    for i = visibleCount + 1, #self.buttons do
        self.buttons[i]:Hide()
        self.buttons[i].spellID = nil
    end

    self:Update()
end

-----------------------------------------------------------
-- Active strip: dynamic list of currently-down totems (insecure frames,
-- safe to re-layout at any time, including combat)
-----------------------------------------------------------
function TB:UpdateActiveStrip()
    if not STT.db or not STT.db.showActiveRow then
        for _, c in ipairs(self.activeCells) do c:Hide() end
        self.emptyText:Hide()
        return
    end

    -- One cell per totem INSTANCE: two charges of the same totem (e.g.
    -- Healing Stream x2) occupy two slots but share one spellID, so the
    -- spell-keyed records alone would collapse them into one cell. Occupied
    -- slots come first (each keeps its own timer); spell-keyed records
    -- (aura-tracked procs, optimistic casts while everything is secret)
    -- fill in whatever no slot represents.
    local list = {}
    local covered = {}
    for slot = 1, STT.maxSlots do
        local s = STT.slots[slot]
        if s and s.occupied then
            list[#list + 1] = {
                spellID = s.spellID,
                startTime = s.estStart,
                duration = s.estDur,
                exact = s.exact,
                rawIcon = s.rawIcon,
                rawStart = s.rawStart,
                rawDur = s.rawDur,
            }
            if s.spellID then
                covered[s.spellID] = true
            end
        end
    end
    for sid, data in pairs(STT.activeTotems) do
        if not covered[sid] then
            list[#list + 1] = {
                spellID = sid,
                startTime = data.startTime,
                duration = data.duration,
                exact = data.exact,
            }
        end
    end
    -- Defensive comparator: if a secret value ever sneaks into these fields,
    -- a raw comparison would throw INSIDE table.sort and kill the whole
    -- update pass every tick (the bar freezes while native countdown numbers
    -- keep ticking - deceptive). SafeNumber degrades such values to 0.
    table.sort(list, function(a, b)
        local sa = STT.SafeNumber(a.startTime) or 0
        local sb = STT.SafeNumber(b.startTime) or 0
        if sa ~= sb then return sa < sb end
        return (STT.SafeNumber(a.spellID) or 0) < (STT.SafeNumber(b.spellID) or 0)
    end)

    local size = self.stripSize or (STT.db.iconSize or 42)
    local spacing = STT.db.iconSpacing or 4

    for i, data in ipairs(list) do
        local c = self.activeCells[i]
        if not c then
            c = self:CreateActiveCell(i)
            self.activeCells[i] = c
        end
        c.spellID = data.spellID
        c.startTime, c.duration, c.exact = data.startTime, data.duration, data.exact
        c:SetSize(size, size)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", self.frame, "TOPLEFT",
            PAD + (i - 1) * (size + spacing), -PAD)

        local idx = data.spellID and TD.spellIndex[data.spellID]
        local entry = idx and TD.playerTotems[idx]
        local tex = entry and entry.icon
        if not tex and data.spellID and C_Spell and C_Spell.GetSpellTexture then
            local okT, t = pcall(C_Spell.GetSpellTexture, data.spellID)
            tex = okT and t or nil
        end
        if tex then
            c.icon:SetTexture(tex)
        else
            -- Unbound slot (secret name in combat, e.g. procced Totem of
            -- Wrath): fall back to the slot's raw icon. A secret fileID is
            -- still rendered natively by the texture widget.
            local raw = data.rawIcon
            local okSet = false
            if issecretvalue and issecretvalue(raw) then
                okSet = pcall(c.icon.SetTexture, c.icon, raw)
            elseif raw ~= nil then
                okSet = pcall(c.icon.SetTexture, c.icon, raw)
            end
            if not okSet then
                c.icon:SetTexture(QUESTION_MARK_ICON)
            end
        end

        -- Anonymous slots (unknown spell): the raw values can't mislabel
        -- anything, so feed them verbatim for a server-accurate sweep even
        -- when they are secret. Named cells use clean engine values.
        local fed = false
        if not data.spellID then
            fed = FeedCooldown(c.cooldown, data.rawStart, data.rawDur)
        end
        if not fed then
            if data.startTime and data.duration then
                c.cooldown:SetCooldown(data.startTime, data.duration)
            else
                c.cooldown:Clear()
            end
        end

        local color = data.spellID and TD:GetElementColor(data.spellID)
            or { r = 0.7, g = 0.7, b = 0.7 }
        c:SetBackdropBorderColor(color.r, color.g, color.b, 1)
        c:Show()
    end
    for i = #list + 1, #self.activeCells do
        self.activeCells[i]:Hide()
        self.activeCells[i].spellID = nil
    end

    self.emptyText:SetShown(#list == 0)

    -- Widen the BACKGROUND if the strip outgrows the grid. The bg child is
    -- never protected, so it may resize even in combat; the root (protected
    -- ancestor of the secure buttons - SetWidth on it is blocked mid-fight,
    -- confirmed live) only follows when out of combat. The root merely
    -- defines the drag hit area, so a combat-time mismatch is harmless.
    local cellsW = #list > 0 and (#list * size + (#list - 1) * spacing) or 0
    local wantW = math.max(self.gridW or 80, cellsW, 80) + PAD * 2
    if math.abs(self.bg:GetWidth() - wantW) > 0.5 then
        self.bg:SetWidth(wantW)
    end
    if not InCombatLockdown()
        and math.abs(self.frame:GetWidth() - wantW) > 0.5 then
        self.frame:SetWidth(wantW)
    end
end

-----------------------------------------------------------
-- Fast state pass (every 0.2s + on events; combat-safe operations only)
-----------------------------------------------------------
function TB:Update()
    if not self.frame or not self.frame:IsShown() or not STT.db then return end

    for _, btn in ipairs(self.buttons) do
        if btn:IsShown() and btn.spellID then
            ApplyCellState(btn)
        end
    end
    self:UpdateActiveStrip()
end

function TB:UpdateCooldowns()
    if not self.frame or not self.frame:IsShown() then return end
    for _, btn in ipairs(self.buttons) do
        if btn:IsShown() and btn.spellID and btn.mode ~= "active" then
            ApplySpellCooldown(btn)
        end
    end
end

-----------------------------------------------------------
-- Show / Hide / Toggle
-----------------------------------------------------------
-- The container holds secure buttons, so Show/Hide on it is protected in
-- combat; these are no-ops while locked down.
function TB:Show()
    if self.frame and not InCombatLockdown() then
        self.frame:Show()
        self:Update()
    end
end

function TB:Hide()
    if self.frame and not InCombatLockdown() then
        self.frame:Hide()
    end
end

function TB:Toggle()
    if not self.frame or InCombatLockdown() then return end
    if self.frame:IsShown() then
        self.frame:Hide()
    else
        self.frame:Show()
        self:Update()
    end
end
