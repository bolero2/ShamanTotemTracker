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
    [355580] = true,  -- Static Field Totem (ID unconfirmed for Midnight)
}

-- Ordering metadata: spellID -> { category, cooldown }
-- Category order on the bar (lowest first):
--   1 = Hero talent (Totemic hero tree)
--   2 = Class tree (baseline/shared)
--   3 = Spec-specific talents
--   4 = PvP talents
--   99 = Unknown (shown last; used for manual/Stormstream fallback)
-- Within a category, shorter cooldown first, then name.
-- Durations/cooldowns from the Midnight 12.0.1 shaman totem doc. Numbers here
-- only affect visual countdown accuracy — actual in-game behavior is Blizzard's.
-- Spec-variant values (e.g. Surging: Enh 60s cd vs Resto 25s cd) pick the more
-- common case or the Resto case where the user is more likely to be Resto-specced.
TD.TotemMeta = {
    -- Category 1: Hero talent (Totemic)
    [444995] = { category = 1, cooldown = 60, cooldownResto = 25, duration = 25 },  -- Surging Totem (Enh 60 / Resto 25 cd)
    [3599]   = { category = 1, cooldown = 0,   duration = 8   },  -- Searing Totem (proc-summoned)

    -- Category 2: Class tree
    [5394]   = { category = 2, cooldown = 30,  duration = 15  },  -- Healing Stream Totem
    [2484]   = { category = 2, cooldown = 30,  duration = 20  },  -- Earthbind Totem
    [51485]  = { category = 2, cooldown = 30,  duration = 30  },  -- Earthgrab Totem (30s confirmed live; overridden by learnedDurations anyway)
    [192058] = { category = 2, cooldown = 60,  duration = 2   },  -- Capacitor Totem (2s to detonate)
    [8143]   = { category = 2, cooldown = 60,  duration = 10  },  -- Tremor Totem
    [192077] = { category = 2, cooldown = 120, duration = 15  },  -- Wind Rush Totem
    [383013] = { category = 2, cooldown = 120, duration = 6   },  -- Poison Cleansing Totem

    -- Category 3: Spec-specific
    [192222] = { category = 3, cooldown = 30,  duration = 6   },  -- Liquid Magma Totem (Ele)
    [8512]   = { category = 3, cooldown = 0,   duration = 600 },  -- Windfury Totem (Enh, persistent)
    [108280] = { category = 3, cooldown = 180, duration = 10  },  -- Healing Tide Totem (Resto)
    [98008]  = { category = 3, cooldown = 180, duration = 6   },  -- Spirit Link Totem (Resto)

    -- Category 4: PvP
    [204336] = { category = 4, cooldown = 30,  duration = 3   },  -- Grounding Totem
    [208963] = { category = 4, cooldown = 40,  duration = 15  },  -- Counterstrike Totem
    [30706]  = { category = 4, cooldown = 0,   duration = 15  },  -- Totem of Wrath (procs from other spells)
    [355580] = { category = 4, cooldown = 60,  duration = 6   },  -- Static Field Totem (ID unconfirmed for Midnight; harmless if wrong - excluded when not learnable)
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
    [355580] = 4, -- Static Field Totem (PvP; ID unconfirmed for Midnight)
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
    "토템 도탄",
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

    -- Which hero sub-tree is actually active? Midnight keeps activeRank > 0
    -- on nodes of a DESELECTED hero tree (observed live: Surging Totem
    -- showing for a Stormbringer shaman), so hero nodes need this extra
    -- gate. Two independent sources, permissive fallback when unavailable.
    local activeSubTree
    if C_ClassTalents.GetActiveHeroTalentSpec then
        local okH, sub = pcall(C_ClassTalents.GetActiveHeroTalentSpec)
        if okH then activeSubTree = sub end
    end
    local function SubTreeIsActive(subTreeID)
        if not subTreeID or subTreeID == 0 then return true end   -- not a hero node
        if activeSubTree ~= nil then
            return subTreeID == activeSubTree
        end
        if C_Traits.GetSubTreeInfo then
            local okS, sti = pcall(C_Traits.GetSubTreeInfo, configID, subTreeID)
            if okS and type(sti) == "table" and sti.isActive ~= nil then
                return sti.isActive and true or false
            end
        end
        return true
    end

    for _, treeID in ipairs(cfg.treeIDs) do
        local ok3, nodes = pcall(C_Traits.GetTreeNodes, treeID)
        if ok3 and nodes then
            for _, nodeID in ipairs(nodes) do
                local ok4, node = pcall(C_Traits.GetNodeInfo, configID, nodeID)
                -- Trust ONLY activeRank (runtime state), and for hero-tree
                -- nodes additionally require the sub-tree itself to be the
                -- active hero spec (see SubTreeIsActive above).
                local selected = node and (node.activeRank or 0) > 0
                    and SubTreeIsActive(node.subTreeID)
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
                                -- hero-tree nodes carry a subTreeID (11.0+)
                                isHero = (node.subTreeID and node.subTreeID ~= 0)
                                    and true or nil,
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
-- Sanity gate for override results. The override APIs are conditionally
-- secret in Midnight: while Surging Totem's reposition override is live,
-- following the override mid-combat can hand back a SECRET number, and a
-- secret spellID poisons every table lookup and comparison downstream
-- (observed as the whole bar freezing). Only follow an override that is a
-- clean, plausible, named spell; otherwise keep the original ID.
local function IsValidSpellID(id)
    if type(id) ~= "number" then return false end
    if issecretvalue and issecretvalue(id) then return false end
    local ok, inRange = pcall(function() return id > 0 and id < 5000000 end)
    if not ok or not inRange then return false end
    return GetSpellName(id) ~= nil
end

local function ResolveOverride(spellID)
    if not spellID then return spellID end
    if FindSpellOverrideByID then
        local ok, overridden = pcall(FindSpellOverrideByID, spellID)
        if ok and IsValidSpellID(overridden) and overridden ~= spellID then
            return overridden
        end
    end
    if C_Spell and C_Spell.GetOverrideSpell then
        local ok, overridden = pcall(C_Spell.GetOverrideSpell, spellID)
        if ok and IsValidSpellID(overridden) and overridden ~= spellID then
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
-- Passive check + the unified "is this a totem spell?" filter
-----------------------------------------------------------
local function IsPassive(spellID)
    if C_Spell and C_Spell.IsSpellPassive then
        local ok, p = pcall(C_Spell.IsSpellPassive, spellID)
        if ok then return p and true or false end
    end
    if IsPassiveSpell then
        local ok, p = pcall(IsPassiveSpell, spellID)
        if ok then return p and true or false end
    end
    return false
end

-- Inclusion rule: name contains totem + not an active utility (Totemic
-- Recall/Projection are blacklisted by name) + not a passive talent.
-- No description checks: C_Spell.GetSpellDescription loads asynchronously
-- and silently returns "" at scan time, which made the old pipeline flaky.
local function LooksLikeTotem(spellID, name)
    if not spellID then return false end
    name = name or GetSpellName(spellID)
    if not name then return false end
    local lower = name:lower()
    if not (lower:find("totem", 1, true) or lower:find("토템", 1, true)) then
        return false
    end
    if NameIsBlacklisted(lower) then return false end
    -- Passives are allowed through: proc-summoned totems (Totem of Wrath,
    -- Searing Totem) are passive talents the user still wants to track.
    -- Non-summon passives stay out via the name blacklist, and TryAddTotem
    -- marks passive entries procOnly so the UI knows they can't be cast.
    return true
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
        procOnly = IsPassive(effectiveID) or nil,  -- proc-summoned, not castable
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

    -- A. PLAYER SPELLBOOK - the primary source of truth. The spellbook only
    -- contains what this character can cast RIGHT NOW (current spec, current
    -- talents, override winners like Earthgrab-over-Earthbind), so no
    -- whitelist gating is needed: castable + name contains totem + not
    -- passive = totem. Baseline spells (Earthbind!) and brand-new expansion
    -- totems are picked up automatically, no spellID list maintenance.
    local okScan, scanErr = pcall(function()
        if not (C_SpellBook
            and C_SpellBook.GetNumSpellBookSkillLines
            and C_SpellBook.GetSpellBookSkillLineInfo
            and C_SpellBook.GetSpellBookItemInfo) then
            return
        end
        local bank = Enum and Enum.SpellBookSpellBank
            and Enum.SpellBookSpellBank.Player or 0
        local spellType = Enum and Enum.SpellBookItemType
            and Enum.SpellBookItemType.Spell
        local flyoutType = Enum and Enum.SpellBookItemType
            and Enum.SpellBookItemType.Flyout
        for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
            local li = C_SpellBook.GetSpellBookSkillLineInfo(line)
            if li and not li.offSpecID then
                local offset = li.itemIndexOffset or 0
                for i = offset + 1, offset + (li.numSpellBookItems or 0) do
                    local info = C_SpellBook.GetSpellBookItemInfo(i, bank)
                    if info and not info.isOffSpec then
                        local sid = info.spellID or info.actionID
                        if info.itemType == spellType and sid then
                            if LooksLikeTotem(sid, info.name) then
                                TryAddTotem(self, sid, 0, info.name, info.iconID, "book")
                            end
                        elseif info.itemType == flyoutType and info.actionID
                            and GetFlyoutInfo and GetFlyoutSlotInfo then
                            local _, _, numSlots = GetFlyoutInfo(info.actionID)
                            for fs = 1, numSlots or 0 do
                                local fID, _, fKnown, fName =
                                    GetFlyoutSlotInfo(info.actionID, fs)
                                if fKnown and fID and LooksLikeTotem(fID, fName) then
                                    TryAddTotem(self, fID, 0, fName, nil, "book")
                                end
                            end
                        end
                    end
                end
            end
        end
    end)
    if not okScan then
        self.lastScanError = scanErr
    end

    -- B. Active talent tree (C_Traits): catches hero-talent totems that
    -- OVERRIDE a base spell (e.g. Surging Totem replacing Healing Rain /
    -- Windfury) - the spellbook may list those under the base spell's name.
    local classTalents = GetActiveClassTalentSpells()
    for _, t in ipairs(classTalents) do
        if t.spellID and not self.spellIndex[t.spellID]
            and LooksLikeTotem(t.spellID, t.name) then
            TryAddTotem(self, t.spellID, 0, t.name, t.icon, "trait")
        end
    end

    -- C. Selected PvP talents (resolved via C_Traits fallback since
    -- GetPvpTalentInfoByID is gone in Midnight).
    local pvpTalents = GetSelectedPvPTalents()
    for _, t in ipairs(pvpTalents) do
        if t.spellID and not self.spellIndex[t.spellID]
            and LooksLikeTotem(t.spellID, t.name) then
            TryAddTotem(self, t.spellID, 0, t.name, t.icon, "pvp")
        end
    end

    -- C2. Known PvP totem spellIDs: PvP-talent -> spellID resolution is
    -- unreliable in Midnight (GetPvpTalentInfoByID removed), so also trust
    -- IsLearnedSpell for the documented PvP totem IDs - a PvP talent only
    -- reads as learned while it is actually selected.
    for sid in pairs(self.PvPTotems) do
        if not self.spellIndex[sid] and IsLearnedSpell(sid) then
            local name = GetSpellName(sid)
            if name and LooksLikeTotem(sid, name) then
                TryAddTotem(self, sid, 0, name, GetSpellIcon(sid), "pvp")
            end
        end
    end

    -- Diagnostics snapshots (kept for /stt debugging)
    self.lastClassTalentSet = {}
    for _, t in ipairs(classTalents) do
        if t.spellID then self.lastClassTalentSet[t.spellID] = true end
    end
    self.lastPvPSpells = {}
    for _, t in ipairs(pvpTalents) do
        if t.spellID then self.lastPvPSpells[t.spellID] = t end
    end

    -- D. Manual additions - emergency escape hatch only; with the full
    -- spellbook scan above this should normally never be needed.
    if ShamanTotemTrackerDB and ShamanTotemTrackerDB.manualTotems then
        for idStr in pairs(ShamanTotemTrackerDB.manualTotems) do
            local sid = tonumber(idStr)
            if sid and not self.spellIndex[sid] and IsLearnedSpell(sid) then
                local name = GetSpellName(sid)
                local icon = GetSpellIcon(sid)
                if name and icon then
                    TryAddTotem(self, sid, 0, name, icon, "manual")
                end
            end
        end
    end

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

    -- Classify every totem at runtime for display ordering (no hardcoding):
    --   base(1)   in the spellbook without being a talent pick
    --   talent(2) selected class/spec talent
    --   hero(3)   hero-tree talent (node.subTreeID)
    --   pvp(4)    PvP talent
    --   etc(5)    manual additions / unknown
    -- Within a group: castable before proc-only, then shortest base cooldown
    -- first (frequently usable totems lead), then name.
    local heroSet, talentSet, pvpSet = {}, {}, {}
    for _, t in ipairs(classTalents) do
        if t.spellID then
            if t.isHero then heroSet[t.spellID] = true
            else talentSet[t.spellID] = true end
        end
    end
    for _, t in ipairs(pvpTalents) do
        if t.spellID then pvpSet[t.spellID] = true end
    end

    local function BaseCooldownSec(spellID)
        if GetSpellBaseCooldown then
            local ok, cdMS = pcall(GetSpellBaseCooldown, spellID)
            local n = ok and tonumber(cdMS) or nil
            if n then return n / 1000 end   -- 0 = no cooldown = most usable
        end
        local meta = self.TotemMeta[spellID]
        return (meta and meta.cooldown) or 999
    end

    for _, entry in ipairs(self.playerTotems) do
        local sid = entry.spellID
        if pvpSet[sid] or self.PvPTotems[sid] then entry.group = "pvp"
        elseif heroSet[sid] then entry.group = "hero"
        elseif talentSet[sid] then entry.group = "talent"
        elseif entry.source == "manual" then entry.group = nil
        else entry.group = "base" end
        entry.sortCd = BaseCooldownSec(sid)
    end

    local GROUP_RANK = { base = 1, talent = 2, hero = 3, pvp = 4 }
    table.sort(self.playerTotems, function(a, b)
        local ra = GROUP_RANK[a.group] or 5
        local rb = GROUP_RANK[b.group] or 5
        if ra ~= rb then return ra < rb end
        local pa = a.procOnly and 1 or 0
        local pb = b.procOnly and 1 or 0
        if pa ~= pb then return pa < pb end
        if a.sortCd ~= b.sortCd then return a.sortCd < b.sortCd end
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
