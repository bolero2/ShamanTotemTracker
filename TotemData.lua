local ADDON_NAME, STT = ...

-----------------------------------------------------------
-- TotemData: Scan spellbook for learned totem spells (Midnight 12.0.1)
-----------------------------------------------------------

STT.TotemData = {}
local TD = STT.TotemData

-- Collected totem spells from spellbook
-- Format: ordered list of { spellID, name, icon, element }
TD.playerTotems = {}

-- Quick lookup: spellID -> index in playerTotems
TD.spellIndex = {}

-- Element colors by totem slot (GetTotemInfo slot)
TD.SlotColors = {
    [1] = { r = 0.95, g = 0.20, b = 0.15 },  -- Fire
    [2] = { r = 0.45, g = 0.35, b = 0.20 },  -- Earth
    [3] = { r = 0.20, g = 0.50, b = 0.95 },  -- Water
    [4] = { r = 0.70, g = 0.55, b = 0.95 },  -- Air
}

TD.DefaultIcons = {
    [1] = "Interface\\Icons\\Spell_FireResistanceTotem_01",
    [2] = "Interface\\Icons\\Spell_Nature_StoneClawTotem",
    [3] = "Interface\\Icons\\Spell_FrostResistanceTotem_01",
    [4] = "Interface\\Icons\\Spell_NatureResistanceTotem_01",
}

-----------------------------------------------------------
-- Known totem spellIDs for Midnight 12.0.1.
-- Any learned spell whose ID is in this table is considered a totem.
-- (Midnight removed Cloudburst, Earthen Wall, Ancestral Protection,
--  Mana Tide, and Stone Bulwark — they are intentionally absent.)
-----------------------------------------------------------
-- Totems that are available without any talent selection (spec-baseline).
-- These bypass the talent cross-check in ScanSpellbook.
TD.BaselineTotems = {
    [5394] = true,  -- Healing Stream Totem (Resto baseline from level 10; class talent for others)
}

-- PvP-only totems. Midnight removed GetPvpTalentInfoByID, so we can't
-- resolve selected PvP talent IDs to spellIDs. Strict mode therefore falls
-- back to trusting IsLearnedSpell for these — if the player can cast it,
-- they must have selected it in the PvP talent panel.
TD.PvPTotems = {
    [204336] = true,  -- Grounding Totem
    [208963] = true,  -- Counterstrike Totem
    [30706]  = true,  -- Totem of Wrath
}

-- Ordering metadata: spellID -> { category, cooldown }
-- Category order on the bar (lowest first):
--   1 = Hero talent (Totemic hero tree)
--   2 = Class tree (baseline/shared)
--   3 = Spec-specific talents
--   4 = PvP talents
--   99 = Unknown (shown last; used for manual/Stormstream fallback)
-- Within a category, shorter cooldown first, then name.
TD.TotemMeta = {
    -- Category 1: Hero talent (Totemic)
    [444995] = { category = 1, cooldown = 30  },  -- Surging Totem
    [3599]   = { category = 1, cooldown = 0   },  -- Searing Totem (passive summon)

    -- Category 2: Class tree
    [5394]   = { category = 2, cooldown = 30  },  -- Healing Stream Totem
    [2484]   = { category = 2, cooldown = 30  },  -- Earthbind Totem
    [51485]  = { category = 2, cooldown = 30  },  -- Earthgrab Totem
    [192058] = { category = 2, cooldown = 60  },  -- Capacitor Totem
    [8143]   = { category = 2, cooldown = 60  },  -- Tremor Totem
    [192077] = { category = 2, cooldown = 120 },  -- Wind Rush Totem
    [383013] = { category = 2, cooldown = 120 },  -- Poison Cleansing Totem

    -- Category 3: Spec-specific
    [192222] = { category = 3, cooldown = 30  },  -- Liquid Magma Totem (Elemental)
    [8512]   = { category = 3, cooldown = 0   },  -- Windfury Totem (Enhancement, GCD only)
    [108280] = { category = 3, cooldown = 180 },  -- Healing Tide Totem (Restoration)
    [98008]  = { category = 3, cooldown = 180 },  -- Spirit Link Totem (Restoration)

    -- Category 4: PvP
    [204336] = { category = 4, cooldown = 30  },  -- Grounding Totem
    [208963] = { category = 4, cooldown = 40  },  -- Counterstrike Totem
    [30706]  = { category = 4, cooldown = 0   },  -- Totem of Wrath (proc)
}

local UNKNOWN_META = { category = 99, cooldown = 999 }
function TD:GetMeta(spellID)
    return self.TotemMeta[spellID] or UNKNOWN_META
end

TD.KnownTotemSlots = {
    -- Fire (1)
    [3599]   = 1, -- Searing Totem (Totemic hero tree)
    [192222] = 1, -- Liquid Magma Totem (Elemental)
    [30706]  = 1, -- Totem of Wrath (PvP)

    -- Earth (2)
    [2484]   = 2, -- Earthbind Totem
    [8143]   = 2, -- Tremor Totem
    [51485]  = 2, -- Earthgrab Totem

    -- Water (3)
    [5394]   = 3, -- Healing Stream Totem
    [108280] = 3, -- Healing Tide Totem (Restoration)
    [98008]  = 3, -- Spirit Link Totem (Restoration)
    [383013] = 3, -- Poison Cleansing Totem
    [444995] = 3, -- Surging Totem (Totemic hero tree)

    -- Air (4)
    [8512]   = 4, -- Windfury Totem (Enhancement)
    [192077] = 4, -- Wind Rush Totem
    [192058] = 4, -- Capacitor Totem
    [204336] = 4, -- Grounding Totem (PvP)
    [208963] = 4, -- Counterstrike Totem (PvP)
    -- Static Field Totem and Stormstream Totem spellIDs are unconfirmed for
    -- Midnight; the name/description fallback in ScanSpellbook picks them up.
}

-----------------------------------------------------------
-- Blacklist: spells whose name contains "totem"/"토템" but
-- do not actually summon a totem (passives/utility).
-----------------------------------------------------------
TD.NonTotemNamePatterns = {
    "totemic mastery",
    "totemic projection",
    "totemic recall",
    "totemic focus",
    "totemic surge",
    "totemic rebound",
    "totemic rest",
    "totemic wrath",
    "totemic coordination",
    "oversized totems",
    "amplification core",
    "pulse capacitor",
    "wind barrier",
    "splitstream",
    "lively totems",
    "토템 숙련",
    "토템 투사",
    "토템 회수",
    "토템 집중",
    "토템 급증",
    "토템 반동",
    "토템 휴식",
    "토템 조율",
    "대형 토템",
    "증폭 핵심",
    "펄스 축전기",
    "바람 방벽",
    "분류",
    "활기찬 토템",
}

local function NameIsBlacklisted(lowerName)
    for _, pat in ipairs(TD.NonTotemNamePatterns) do
        if lowerName:find(pat, 1, true) then
            return true
        end
    end
    return false
end

local function DescSuggestsSummonTotem(lowerDesc)
    if not lowerDesc or lowerDesc == "" then return false end

    -- Reject passive/trigger descriptions like "토템 소환 시 ...", "when you
    -- summon a totem ...", etc. These are effects, not totem-summoning spells.
    local passivePatterns = {
        "소환 시", "소환할 때", "소환하면", "소환될 때", "소환하는 경우",
        "when you summon", "when a totem", "upon summoning",
        "after summoning", "whenever you summon", "each time you summon",
    }
    for _, pat in ipairs(passivePatterns) do
        if lowerDesc:find(pat, 1, true) then
            return false
        end
    end

    -- Active summon patterns: the spell itself casts a totem.
    if lowerDesc:find("토템을 소환", 1, true) then
        return true
    end
    if (lowerDesc:find("summons a ", 1, true) or lowerDesc:find("summons an ", 1, true))
        and lowerDesc:find("totem", 1, true) then
        return true
    end

    return false
end

-----------------------------------------------------------
-- API compatibility shims
-----------------------------------------------------------
local function IsLearnedSpell(spellID)
    -- Covers talents, passives, spec-granted spells
    if IsPlayerSpell and IsPlayerSpell(spellID) then return true end
    if IsSpellKnown and IsSpellKnown(spellID) then return true end
    if C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(spellID) then
        return true
    end
    return false
end

-- Resolve a talent ID into spellID/name/icon using every available API.
-- Midnight removed C_SpecializationInfo.GetPvpTalentInfoByID, so we fall
-- back to the C_Traits tree lookup when needed.
local function ResolveTalentInfo(talentID)
    if not talentID then return nil end

    local CSI = C_SpecializationInfo
    if CSI and CSI.GetPvpTalentInfoByID then
        local ok, info = pcall(CSI.GetPvpTalentInfoByID, talentID)
        if ok and info and info.spellID then
            return { spellID = info.spellID, name = info.name, icon = info.icon }
        end
    end

    if C_Traits and C_Traits.GetNodeInfo
        and C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        local ok1, configID = pcall(C_ClassTalents.GetActiveConfigID)
        if ok1 and configID then
            local ok2, node = pcall(C_Traits.GetNodeInfo, configID, talentID)
            if ok2 and node and node.activeEntry and node.activeEntry.entryID
                and C_Traits.GetEntryInfo then
                local ok3, entry = pcall(C_Traits.GetEntryInfo, configID, node.activeEntry.entryID)
                if ok3 and entry and entry.definitionID and C_Traits.GetDefinitionInfo then
                    local ok4, def = pcall(C_Traits.GetDefinitionInfo, entry.definitionID)
                    if ok4 and def and def.spellID then
                        local name = def.overriddenName
                        if not name and C_Spell and C_Spell.GetSpellName then
                            name = C_Spell.GetSpellName(def.spellID)
                        end
                        local icon = def.overrideIcon
                        if not icon and C_Spell and C_Spell.GetSpellTexture then
                            icon = C_Spell.GetSpellTexture(def.spellID)
                        end
                        return { spellID = def.spellID, name = name, icon = icon }
                    end
                end
            end
        end
    end

    return nil
end

-- Get info for currently selected PvP talents. Returns a list of
-- { spellID, name, icon } tables.
local function GetSelectedPvPTalents()
    local talents = {}
    if not C_SpecializationInfo then return talents end

    local function addFromID(talentID)
        local info = ResolveTalentInfo(talentID)
        if info and info.spellID then
            table.insert(talents, info)
        end
    end

    if C_SpecializationInfo.GetAllSelectedPvpTalentIDs then
        local ok, selected = pcall(C_SpecializationInfo.GetAllSelectedPvpTalentIDs)
        if ok and selected then
            for _, talentID in ipairs(selected) do
                addFromID(talentID)
            end
        end
    end

    if #talents == 0 and C_SpecializationInfo.GetPvpTalentSlotInfo then
        for slot = 1, 4 do
            local ok, slotInfo = pcall(C_SpecializationInfo.GetPvpTalentSlotInfo, slot)
            if ok and slotInfo then
                addFromID(slotInfo.selectedTalentID)
            end
        end
    end

    return talents
end

-- Scan every action-bar slot for castable spells. This is the fallback
-- for PvP totems in Midnight where GetPvpTalentInfoByID is gone: if the
-- user put Counterstrike / Static Field / Totem of Wrath on an action bar,
-- GetActionInfo will hand us the spellID directly.
local function GetActionBarSpells()
    local out = {}
    if not GetActionInfo then return out end
    -- Midnight expanded action bars; scan generously.
    for slot = 1, 240 do
        local ok, actionType, id = pcall(GetActionInfo, slot)
        if ok and actionType == "spell" and id then
            local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
            local icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id)
            if name then
                table.insert(out, { spellID = id, name = name, icon = icon })
            end
        end
    end
    return out
end

-- Scan all selected talents in the active class talent configuration via
-- C_Traits. Covers hero talents (Totemic tree: Surging Totem, Searing Totem)
-- and spec/class talents that aren't directly in the spellbook (e.g. when
-- they override an existing base spell like Healing Rain -> Surging Totem).
-- Returns a list of { spellID, name, icon } for every active talent node.
local function GetActiveClassTalentSpells()
    local out = {}
    if not C_Traits or not C_Traits.GetConfigInfo
        or not C_Traits.GetTreeNodes or not C_Traits.GetNodeInfo
        or not C_Traits.GetEntryInfo or not C_Traits.GetDefinitionInfo then
        return out
    end
    if not C_ClassTalents or not C_ClassTalents.GetActiveConfigID then
        return out
    end

    local ok, configID = pcall(C_ClassTalents.GetActiveConfigID)
    if not ok or not configID then return out end

    local ok2, cfg = pcall(C_Traits.GetConfigInfo, configID)
    if not ok2 or not cfg or not cfg.treeIDs then return out end

    for _, treeID in ipairs(cfg.treeIDs) do
        local ok3, nodes = pcall(C_Traits.GetTreeNodes, treeID)
        if ok3 and nodes then
            for _, nodeID in ipairs(nodes) do
                local ok4, node = pcall(C_Traits.GetNodeInfo, configID, nodeID)
                -- Trust ONLY activeRank (runtime state). ranksPurchased can
                -- persist from prior loadouts / deselected hero trees in
                -- Midnight even though the node isn't currently allocated.
                local selected = node and (node.activeRank or 0) > 0
                if ok4 and node and selected and node.activeEntry and node.activeEntry.entryID then
                    local ok5, entry = pcall(C_Traits.GetEntryInfo, configID,
                        node.activeEntry.entryID)
                    if ok5 and entry and entry.definitionID then
                        local ok6, def = pcall(C_Traits.GetDefinitionInfo,
                            entry.definitionID)
                        if ok6 and def and def.spellID then
                            local name = def.overriddenName
                                or (C_Spell and C_Spell.GetSpellName
                                    and C_Spell.GetSpellName(def.spellID))
                            local icon = def.overrideIcon
                                or (C_Spell and C_Spell.GetSpellTexture
                                    and C_Spell.GetSpellTexture(def.spellID))
                            table.insert(out, {
                                spellID = def.spellID,
                                name = name,
                                icon = icon,
                            })
                        end
                    end
                end
            end
        end
    end

    return out
end

local function GetSpellName(spellID)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(spellID) end
    if GetSpellInfo then return (GetSpellInfo(spellID)) end
    return nil
end

local function GetSpellIcon(spellID)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(spellID) end
    if GetSpellTexture then return GetSpellTexture(spellID) end
    return nil
end

local function GetSpellDescription(spellID)
    if C_Spell and C_Spell.GetSpellDescription then return C_Spell.GetSpellDescription(spellID) end
    if GetSpellDescription then return GetSpellDescription(spellID) end
    return ""
end

-- Resolve override spellID (e.g. Earthbind -> Earthgrab when the talent is
-- selected). Returns the effective spellID that the base is overridden to,
-- or the original if no override.
local function ResolveOverride(spellID)
    if not spellID then return spellID end
    if FindSpellOverrideByID then
        local overridden = FindSpellOverrideByID(spellID)
        if overridden and overridden ~= 0 then
            return overridden
        end
    end
    if C_Spell and C_Spell.GetOverrideSpell then
        local overridden = C_Spell.GetOverrideSpell(spellID)
        if overridden and overridden ~= 0 and overridden ~= spellID then
            return overridden
        end
    end
    return spellID
end

-----------------------------------------------------------
-- Inference helpers
-----------------------------------------------------------
local function InferElementFromName(lowerName)
    if not lowerName or lowerName == "" then return 0 end
    if lowerName:find("fire", 1, true) or lowerName:find("magma", 1, true)
        or lowerName:find("flame", 1, true) or lowerName:find("searing", 1, true)
        or lowerName:find("불", 1, true) or lowerName:find("화염", 1, true)
        or lowerName:find("마그마", 1, true) or lowerName:find("불타는", 1, true) then
        return 1
    elseif lowerName:find("earth", 1, true) or lowerName:find("tremor", 1, true)
        or lowerName:find("stone", 1, true) or lowerName:find("대지", 1, true)
        or lowerName:find("땅", 1, true) or lowerName:find("진동", 1, true)
        or lowerName:find("속박", 1, true) or lowerName:find("움켜쥐기", 1, true) then
        return 2
    elseif lowerName:find("heal", 1, true) or lowerName:find("water", 1, true)
        or lowerName:find("tide", 1, true) or lowerName:find("stream", 1, true)
        or lowerName:find("cleans", 1, true) or lowerName:find("spirit link", 1, true)
        or lowerName:find("물", 1, true) or lowerName:find("치유", 1, true)
        or lowerName:find("해일", 1, true) or lowerName:find("정신", 1, true)
        or lowerName:find("정화", 1, true) or lowerName:find("폭풍의 흐름", 1, true) then
        return 3
    elseif lowerName:find("wind", 1, true) or lowerName:find("air", 1, true)
        or lowerName:find("sky", 1, true) or lowerName:find("capacitor", 1, true)
        or lowerName:find("grounding", 1, true) or lowerName:find("바람", 1, true)
        or lowerName:find("공기", 1, true) or lowerName:find("축전", 1, true)
        or lowerName:find("질풍", 1, true) or lowerName:find("마법흡수", 1, true) then
        return 4
    end
    return 0
end

-----------------------------------------------------------
-- Add a known learned totem to the player list.
-- Dedupes by both spellID and display name: Blizzard's choice-node talents
-- (e.g. Earthbind <-> Earthgrab) override one spellID to the other so both
-- appear "known" with the same name/icon.
-----------------------------------------------------------
local function TryAddTotem(self, spellID, element, fallbackName, fallbackIcon, source)
    if self.spellIndex[spellID] then return end

    -- User-ignored spellIDs are skipped entirely.
    if ShamanTotemTrackerDB and ShamanTotemTrackerDB.ignoredTotems
        and ShamanTotemTrackerDB.ignoredTotems[tostring(spellID)] then
        return
    end

    -- Resolve override target first so choice-node pairs collapse to one entry.
    local effectiveID = ResolveOverride(spellID)
    if effectiveID ~= spellID and self.spellIndex[effectiveID] then
        self.spellIndex[spellID] = self.spellIndex[effectiveID]
        return
    end

    -- Also skip if override target is ignored.
    if effectiveID ~= spellID and ShamanTotemTrackerDB
        and ShamanTotemTrackerDB.ignoredTotems
        and ShamanTotemTrackerDB.ignoredTotems[tostring(effectiveID)] then
        return
    end

    local name = GetSpellName(effectiveID) or fallbackName
    local icon = GetSpellIcon(effectiveID) or fallbackIcon
    if not name or not icon then return end

    -- Fallback dedup by display name: some override APIs don't report the
    -- talent swap, but the name/icon are identical.
    for _, existing in ipairs(self.playerTotems) do
        if existing.name == name then
            self.spellIndex[spellID] = self.spellIndex[existing.spellID]
            if effectiveID ~= spellID then
                self.spellIndex[effectiveID] = self.spellIndex[existing.spellID]
            end
            return
        end
    end

    if element == 0 or not element then
        element = InferElementFromName(name:lower())
    end
    table.insert(self.playerTotems, {
        spellID = effectiveID,
        name = name,
        icon = icon,
        element = element or 0,
        source = source or "auto",  -- "auto" or "manual"
    })
    local newIdx = #self.playerTotems
    self.spellIndex[effectiveID] = newIdx
    if spellID ~= effectiveID then
        self.spellIndex[spellID] = newIdx
    end
end

-----------------------------------------------------------
-- Scan for all totem spells the player has learned.
-- Primary: IsPlayerSpell for each ID in KnownTotemSlots (stable).
-- Secondary: spellbook scan for totems not in the known list.
-----------------------------------------------------------
function TD:ScanSpellbook()
    wipe(self.playerTotems)
    wipe(self.spellIndex)

    -- PvP talents: selected PvP talent spells are authoritative for PvP totems
    local pvpTalents = GetSelectedPvPTalents()
    local pvpSpellLookup = {}
    for _, t in ipairs(pvpTalents) do
        pvpSpellLookup[t.spellID] = t
    end

    -- Build set of currently-selected class talent spellIDs (for cross-check).
    local classTalents = GetActiveClassTalentSpells()
    local classTalentSet = {}
    for _, t in ipairs(classTalents) do
        if t.spellID then classTalentSet[t.spellID] = true end
    end
    self.lastClassTalentSet = classTalentSet
    self.lastPvPSpells = pvpSpellLookup

    -- Primary: decide inclusion per-category. IsLearnedSpell is NOT
    -- authoritative in Midnight — it returns true for talents that have
    -- been deselected, so any talent-gated totem MUST be confirmed through
    -- C_Traits (classTalentSet) or be explicitly whitelisted (baseline).
    for spellID, element in pairs(self.KnownTotemSlots) do
        local pvp = pvpSpellLookup[spellID]
        local isPvPTotem = self.PvPTotems[spellID]
        local inClassTree = classTalentSet[spellID]
        local inBaseline = self.BaselineTotems[spellID]

        local include
        if isPvPTotem then
            -- PvP talent spellIDs can't be resolved in Midnight (API removed).
            -- Trust IsLearnedSpell as the sole signal — if the player can cast
            -- it, they selected it in the PvP panel.
            include = IsLearnedSpell(spellID)
        elseif inBaseline then
            include = IsLearnedSpell(spellID)
        else
            -- Hero / class tree / spec talent: REQUIRE talent-tree confirmation.
            -- No fallback to IsLearnedSpell; that's how deselected talents leak.
            include = inClassTree
        end

        if include then
            TryAddTotem(self, spellID, element, pvp and pvp.name, pvp and pvp.icon)
        end
    end

    -- PvP totems that aren't in KnownTotemSlots: add any selected PvP talent
    -- that looks like a totem. Check BOTH name and description — Midnight
    -- sometimes shows talent names without "토템" suffix.
    for _, t in ipairs(pvpTalents) do
        if not self.spellIndex[t.spellID] then
            local talentName = t.name or ""
            local lowerName = talentName:lower()
            local nameHasTotem = lowerName:find("totem", 1, true) ~= nil
                or lowerName:find("토템", 1, true) ~= nil

            local isTotem = nameHasTotem and not NameIsBlacklisted(lowerName)

            -- Description fallback: "summons ... totem" / "토템을 소환"
            if not isTotem and not NameIsBlacklisted(lowerName) then
                local desc = GetSpellDescription(t.spellID) or ""
                if DescSuggestsSummonTotem(desc:lower()) then
                    isTotem = true
                end
            end

            -- Icon-path fallback: totem icons usually have "Totem" in the path
            if not isTotem and t.icon and type(t.icon) == "string"
                and t.icon:lower():find("totem", 1, true) then
                isTotem = true
            end

            if isTotem then
                local element = InferElementFromName(lowerName)
                if element == 0 then
                    -- Try description for element clue
                    local desc = (GetSpellDescription(t.spellID) or ""):lower()
                    element = InferElementFromName(desc)
                end
                TryAddTotem(self, t.spellID, element, t.name, t.icon)
            end
        end
    end

    -- Manual spellIDs: ONLY process IDs NOT in KnownTotemSlots. Known totems
    -- always follow the primary loop's rules (talent-tree gating etc.) — a
    -- stale /stt add 444995 from past testing must not force Surging Totem
    -- to show when the player switched away from the Totemic hero tree.
    if ShamanTotemTrackerDB and ShamanTotemTrackerDB.manualTotems then
        for idStr in pairs(ShamanTotemTrackerDB.manualTotems) do
            local spellID = tonumber(idStr)
            if spellID
                and not self.KnownTotemSlots[spellID]
                and not self.spellIndex[spellID]
                and IsLearnedSpell(spellID) then
                local name = GetSpellName(spellID)
                local icon = GetSpellIcon(spellID)
                if name and icon then
                    local element = InferElementFromName(name:lower())
                    TryAddTotem(self, spellID, element, name, icon, "manual")
                end
            end
        end
    end

    -- Class talent tree scan via C_Traits: picks up hero-talent totems like
    -- Surging Totem (which overrides Healing Rain for Restoration) that are
    -- not in the regular spellbook under their own name. Strict filter: name
    -- has "토템"/"totem" AND description actually says it summons a totem —
    -- this keeps passives like "토템 조율" / "대형 토템" out.
    -- (classTalents was already fetched earlier for the strict cross-check.)
    for _, t in ipairs(classTalents) do
        if not self.spellIndex[t.spellID] then
            local lowerName = (t.name or ""):lower()
            local nameHasTotem = lowerName:find("totem", 1, true) ~= nil
                or lowerName:find("토템", 1, true) ~= nil
            if nameHasTotem and not NameIsBlacklisted(lowerName) then
                local desc = (GetSpellDescription(t.spellID) or ""):lower()
                if DescSuggestsSummonTotem(desc) or self.KnownTotemSlots[t.spellID] then
                    TryAddTotem(self, t.spellID, InferElementFromName(lowerName),
                        t.name, t.icon)
                end
            end
        end
    end

    -- Action-bar scan: narrow fallback for two cases only:
    --   (a) PvP totems we can't otherwise resolve in Midnight
    --       (GetPvpTalentInfoByID removed, talent IDs don't map to spellIDs).
    --   (b) Unknown totems not in KnownTotemSlots (e.g. new Midnight spells
    --       like Stormstream) discovered by name + description.
    -- Known non-PvP totems are intentionally SKIPPED here so that the primary
    -- loop's strict talent cross-check stays authoritative — otherwise a
    -- stale bar entry (e.g. Surging Totem on the bar after switching away
    -- from the Totemic hero tree) would leak back in.
    local barSpells = GetActionBarSpells()
    for _, t in ipairs(barSpells) do
        if not self.spellIndex[t.spellID] then
            local isKnown = self.KnownTotemSlots[t.spellID] ~= nil
            local isPvPKnown = self.PvPTotems[t.spellID]
            local lowerName = (t.name or ""):lower()
            local nameHasTotem = lowerName:find("totem", 1, true) ~= nil
                or lowerName:find("토템", 1, true) ~= nil

            if isPvPKnown then
                -- Action-bar placement implies the PvP talent is selected.
                TryAddTotem(self, t.spellID,
                    InferElementFromName(lowerName), t.name, t.icon)
            elseif not isKnown and nameHasTotem
                and not NameIsBlacklisted(lowerName) then
                local castable = IsLearnedSpell(t.spellID)
                    or classTalentSet[t.spellID]
                if castable then
                    local desc = (GetSpellDescription(t.spellID) or ""):lower()
                    if DescSuggestsSummonTotem(desc) then
                        TryAddTotem(self, t.spellID,
                            InferElementFromName(lowerName), t.name, t.icon)
                    end
                end
            end
            -- Known non-PvP totems: primary loop already decided. Skip.
        end
    end

    -- Secondary: spellbook fallback for unknown totems (e.g. Stormstream)
    local ok = pcall(function()
        if not C_SpellBook or not C_SpellBook.GetNumSpellBookItems then return end
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        local numSpells = C_SpellBook.GetNumSpellBookItems(bank) or 0

        for i = 1, numSpells do
            local info = C_SpellBook.GetSpellBookItemInfo and C_SpellBook.GetSpellBookItemInfo(i, bank)
            local spellType, spellID
            if info then
                spellType = info.itemType or info.spellType
                spellID = info.spellID or info.actionID
            elseif C_SpellBook.GetSpellBookItemType then
                spellType, spellID = C_SpellBook.GetSpellBookItemType(i, bank)
            end

            local isSpellType = (spellType == (Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell))
                or spellType == "SPELL"
            if isSpellType and spellID and not self.spellIndex[spellID] then
                local name = GetSpellName(spellID)
                local lowerName = name and name:lower() or ""

                local isTotem = false
                local element = 0

                local nameHasTotem = lowerName:find("totem", 1, true) ~= nil
                    or lowerName:find("토템", 1, true) ~= nil
                if nameHasTotem and not NameIsBlacklisted(lowerName) then
                    local lowerDesc = (GetSpellDescription(spellID) or ""):lower()
                    if DescSuggestsSummonTotem(lowerDesc) then
                        isTotem = true
                        element = InferElementFromName(lowerName)
                    end
                end

                if isTotem then
                    TryAddTotem(self, spellID, element)
                end
            end
        end
    end)
    -- (fallback scan errors are non-fatal; primary KnownTotemSlots list already populated)

    -- Snapshot name -> aliased spellIDs before re-sorting. This is how we
    -- preserve Earthbind<->Earthgrab style aliases (choice nodes that map
    -- two spellIDs to one canonical entry via TryAddTotem).
    local nameAliases = {}
    for spellID, idx in pairs(self.spellIndex) do
        local entry = self.playerTotems[idx]
        if entry then
            nameAliases[entry.name] = nameAliases[entry.name] or {}
            table.insert(nameAliases[entry.name], spellID)
        end
    end

    -- Sort: category → cooldown → name.
    -- Categories (hero / class / spec / pvp / unknown) come first so hero-talent
    -- totems lead and PvP talents sit at the tail. Within a category, shorter
    -- cooldown first (e.g. Healing Stream 30s before Tremor 60s).
    table.sort(self.playerTotems, function(a, b)
        local ma = self:GetMeta(a.spellID)
        local mb = self:GetMeta(b.spellID)
        if ma.category ~= mb.category then
            return ma.category < mb.category
        end
        if ma.cooldown ~= mb.cooldown then
            return ma.cooldown < mb.cooldown
        end
        return (a.name or "") < (b.name or "")
    end)

    -- Rebuild index after sort, re-attaching all aliased spellIDs by name.
    wipe(self.spellIndex)
    for i, entry in ipairs(self.playerTotems) do
        self.spellIndex[entry.spellID] = i
        local aliases = nameAliases[entry.name]
        if aliases then
            for _, sid in ipairs(aliases) do
                self.spellIndex[sid] = i
            end
        end
    end

    return self.playerTotems
end

-----------------------------------------------------------
-- Accessors
-----------------------------------------------------------
function TD:GetPlayerTotems()
    return self.playerTotems
end

function TD:GetTotemCount()
    return #self.playerTotems
end

function TD:GetElementColor(spellID)
    local slot = self:GetSlotForSpell(spellID)
    if slot and self.SlotColors[slot] then
        return self.SlotColors[slot]
    end
    return { r = 0.6, g = 0.6, b = 0.6 }
end

function TD:IsTotemSpell(spellID)
    return self.spellIndex[spellID] ~= nil
end

-- Expose the detection sets for diagnostics (filled each scan).
TD.lastClassTalentSet = {}
TD.lastPvPSpells = {}

function TD:GetSlotForSpell(spellID)
    if not spellID then return nil end
    if self.KnownTotemSlots[spellID] then
        return self.KnownTotemSlots[spellID]
    end
    local idx = self.spellIndex[spellID]
    if idx then
        local element = self.playerTotems[idx].element
        if element and element > 0 then
            return element
        end
    end
    return nil
end

function TD:GetDefaultIcon(slot)
    return self.DefaultIcons[slot] or "Interface\\Icons\\INV_Misc_QuestionMark"
end
