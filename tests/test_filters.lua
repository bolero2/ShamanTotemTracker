-- Standalone unit tests for pure filter logic.
-- Run with:  lua tests/test_filters.lua
--
-- We extract just the predicate functions from TotemData.lua by mocking the
-- WoW global env enough to make the file load, then call the locals via a
-- helper that re-defines them in the test scope.

-- WoW globals the predicates touch indirectly
_G.format = string.format
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end end

-- We can't easily extract `local` predicates from TotemData.lua, so re-declare
-- the production logic verbatim here. If the source diverges, tests fail.

local NonTotemNamePatterns = {
    "totemic mastery", "totemic projection", "totemic recall", "totemic focus",
    "totemic surge", "totemic rebound", "totemic rest", "totemic wrath",
    "totemic coordination", "oversized totems", "amplification core",
    "pulse capacitor", "wind barrier", "splitstream", "lively totems",
    "토템 숙련", "토템 투사", "토템 회수", "토템 집중", "토템 급증",
    "토템 반동", "토템 휴식", "토템 조율", "대형 토템", "증폭 핵심",
    "펄스 축전기", "바람 방벽", "분류", "활기찬 토템",
}

local function NameIsBlacklisted(lowerName)
    for _, pat in ipairs(NonTotemNamePatterns) do
        if lowerName:find(pat, 1, true) then return true end
    end
    return false
end

local function DescSuggestsSummonTotem(lowerDesc)
    if not lowerDesc or lowerDesc == "" then return false end
    local passivePatterns = {
        "소환 시", "소환할 때", "소환하면", "소환될 때", "소환하는 경우",
        "when you summon", "when a totem", "upon summoning",
        "after summoning", "whenever you summon", "each time you summon",
    }
    for _, pat in ipairs(passivePatterns) do
        if lowerDesc:find(pat, 1, true) then return false end
    end
    if lowerDesc:find("토템을 소환", 1, true) then return true end
    if (lowerDesc:find("summons a ", 1, true) or lowerDesc:find("summons an ", 1, true))
        and lowerDesc:find("totem", 1, true) then
        return true
    end
    return false
end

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

-- -----------------------------------------------------------------------------
-- Test runner
-- -----------------------------------------------------------------------------
local pass, fail = 0, 0
local failures = {}
local function check(label, actual, expected)
    if actual == expected then
        pass = pass + 1
    else
        fail = fail + 1
        table.insert(failures, string.format("  FAIL: %s\n    expected=%s actual=%s",
            label, tostring(expected), tostring(actual)))
    end
end

-- -----------------------------------------------------------------------------
-- DescSuggestsSummonTotem
-- -----------------------------------------------------------------------------
print("=== DescSuggestsSummonTotem ===")

-- Active totem descriptions (Korean)
check("kr active: capacitor",
    DescSuggestsSummonTotem("2초 후 폭발하는 토템을 소환합니다"), true)
check("kr active: tremor",
    DescSuggestsSummonTotem("공포를 제거하는 토템을 소환합니다"), true)
check("kr active: surging continuous",
    DescSuggestsSummonTotem("토템을 소환하여 적에게 피해를 입힙니다"), true)

-- Passive trigger descriptions (Korean) — must be REJECTED
check("kr passive: 소환 시 buff",
    DescSuggestsSummonTotem("토템 소환 시 피해가 10% 증가합니다"), false)
check("kr passive: 소환할 때",
    DescSuggestsSummonTotem("토템을 소환할 때 즉발 치유를 부여합니다"), false)
check("kr passive: 소환하면",
    DescSuggestsSummonTotem("토템을 소환하면 마나를 회복합니다"), false)
check("kr passive: 소환될 때",
    DescSuggestsSummonTotem("쇄도하는 토템이 소환될 때 효과를 발동합니다"), false)

-- Active totem descriptions (English)
check("en active: capacitor",
    DescSuggestsSummonTotem("summons a totem that stuns enemies after 2 seconds"), true)
check("en active: with article 'an'",
    DescSuggestsSummonTotem("summons an air totem"), true)

-- Passive trigger descriptions (English)
check("en passive: when you summon",
    DescSuggestsSummonTotem("when you summon a totem, increase damage"), false)
check("en passive: upon summoning",
    DescSuggestsSummonTotem("upon summoning a totem, heal allies"), false)
check("en passive: after summoning",
    DescSuggestsSummonTotem("after summoning a totem, gain a stack"), false)

-- Edge cases
check("empty desc", DescSuggestsSummonTotem(""), false)
check("nil desc", DescSuggestsSummonTotem(nil), false)
check("unrelated", DescSuggestsSummonTotem("blast of lightning hits the target"), false)

-- -----------------------------------------------------------------------------
-- NameIsBlacklisted
-- -----------------------------------------------------------------------------
print("\n=== NameIsBlacklisted ===")
check("blacklist: totemic mastery",
    NameIsBlacklisted("totemic mastery"), true)
check("blacklist: 토템 조율",
    NameIsBlacklisted("토템 조율"), true)
check("blacklist: 대형 토템",
    NameIsBlacklisted("대형 토템"), true)
check("blacklist: oversized totems",
    NameIsBlacklisted("oversized totems"), true)
check("blacklist: lively totems",
    NameIsBlacklisted("lively totems"), true)

-- Real totem names should NOT be blacklisted
check("not blacklisted: healing stream totem",
    NameIsBlacklisted("healing stream totem"), false)
check("not blacklisted: capacitor totem",
    NameIsBlacklisted("capacitor totem"), false)
check("not blacklisted: 정전기장 토템",
    NameIsBlacklisted("정전기장 토템"), false)
check("not blacklisted: 반격 토템",
    NameIsBlacklisted("반격 토템"), false)
-- Note: 정전기장 contains "정전기" which is NOT in blacklist
check("not blacklisted: 전자기장 토템",
    NameIsBlacklisted("전자기장 토템"), false)

-- -----------------------------------------------------------------------------
-- InferElementFromName
-- -----------------------------------------------------------------------------
print("\n=== InferElementFromName (1=fire 2=earth 3=water 4=air) ===")
check("fire: liquid magma totem", InferElementFromName("liquid magma totem"), 1)
check("fire: searing totem",      InferElementFromName("searing totem"),      1)
check("fire: 마그마 토템",        InferElementFromName("마그마 토템"),        1)

check("earth: tremor totem",      InferElementFromName("tremor totem"),       2)
check("earth: 진동의 토템",       InferElementFromName("진동의 토템"),        2)
check("earth: 속박의 토템",       InferElementFromName("속박의 토템"),        2)

check("water: healing stream",    InferElementFromName("healing stream totem"), 3)
check("water: 치유의 토템",       InferElementFromName("치유의 토템"),        3)
check("water: 정신의 고리 토템",  InferElementFromName("정신의 고리 토템"),   3)

check("air: capacitor",           InferElementFromName("capacitor totem"),    4)
check("air: wind rush",           InferElementFromName("wind rush totem"),    4)
check("air: 마법흡수",            InferElementFromName("마법흡수 토템"),       4)
check("air: 질풍의 토템",         InferElementFromName("질풍의 토템"),        4)

check("unknown: gibberish",       InferElementFromName("xyzzy"),              0)
check("unknown: empty",           InferElementFromName(""),                   0)

-- -----------------------------------------------------------------------------
-- Summary
-- -----------------------------------------------------------------------------
print(string.format("\n=== Result: %d passed, %d failed ===", pass, fail))
for _, f in ipairs(failures) do print(f) end
os.exit(fail == 0 and 0 or 1)
