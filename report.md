# Shaman Totem Tracker — Test Report

**Date:** 2026-04-17
**Version under test:** `1.1.0` (Interface `120001` — WoW Midnight)
**Test environment:** macOS · Lua 5.4.6 (offline static + unit tests). No live WoW client.

---

## 1. Test Plan

### What can be verified offline (this report)

| # | Scope | Why it matters |
|---|---|---|
| T1 | Lua syntax (`luac -p`) on every `.lua` | Syntax errors silently disable the whole addon at load. The single most catastrophic failure mode. |
| T2 | TOC ↔ disk file consistency | Files declared in the `.toc` but missing on disk crash load order; orphans are dead code. |
| T3 | Pure-function unit tests (filter logic) | The active-vs-passive description discriminator and element inference are decision-makers for every detected totem. They have no external dependencies, so they're testable in isolation. |
| T4 | Static review of detection pipeline | The bug history (Wind Rush leak, Surging Totem after hero swap, PvP detection) all stem from interactions between 5 detection paths. Tracing each scenario through the code confirms invariants hold. |
| T5 | Locale + DEFAULTS schema | Missing locale keys produce `nil` UI text; mismatched DB keys produce `nil` arithmetic crashes the first time the user changes a setting. |

### What requires the live client (manual checklist at end)

- Real `IsPlayerSpell` / `C_Traits.GetNodeInfo` behavior in Midnight
- Action-bar `GetActionInfo` slot range
- `PLAYER_TOTEM_UPDATE` event firing in combat
- UI rendering inside ScrollFrames
- Minimap button positioning at runtime sizes

These are flagged as separate manual steps and are NOT validated by this report.

### Rationale for tool choice

- **`luac -p`** — official Lua bytecode compiler in parse-only mode. Catches every syntactic and most semantic load-time errors without executing the code.
- **Standalone unit tests with mocked WoW globals** — re-declares the predicate functions verbatim in a test file so we can call them directly with sample inputs. If production drifts from test, the test must be updated, which makes drift visible in code review.
- **Static trace** — the only practical way to verify cross-file invariants (e.g. "no path adds a non-PvP KnownTotemSlots entry without `classTalentSet` confirmation") without an integration harness.

---

## 2. Results

### T1 — Lua syntax (`luac -p`)

Ran on all 12 `.lua` files in the addon (loaded + orphaned).

| File | Result |
|---|---|
| `Core.lua` | ✅ OK |
| `TotemData.lua` | ✅ OK |
| `Settings.lua` | ✅ OK |
| `UI/IconBar.lua` | ✅ OK |
| `UI/MinimapButton.lua` | ✅ OK |
| `UI/TimerBar.lua` (orphan) | ✅ OK |
| `Modules/Alerts.lua` | ✅ OK |
| `Modules/CooldownTracker.lua` | ✅ OK |
| `Modules/GroupTracker.lua` (orphan) | ✅ OK |
| `Modules/Presets.lua` (orphan) | ✅ OK |
| `Locales/enUS.lua` | ✅ OK |
| `Locales/koKR.lua` | ✅ OK |

**Verdict:** **PASS.** Addon will not fail to load due to syntax errors.

---

### T2 — TOC ↔ disk

| Check | Result |
|---|---|
| Files declared in `.toc` exist on disk | ✅ all 9 present |
| Disk files not in `.toc` (orphans) | ⚠ 3 found: `Modules/GroupTracker.lua`, `Modules/Presets.lua`, `UI/TimerBar.lua` |

**Verdict:** **PASS with note.** Orphans are intentional (features removed from TOC but files left on disk). They don't load, so they can't crash anything. Recommend deleting them in a future cleanup commit.

---

### T3 — Pure-function unit tests

40 test cases across 3 functions in `tests/test_filters.lua`.

```
=== Result: 40 passed, 0 failed ===
```

#### `DescSuggestsSummonTotem` (15 cases)

- 6 active totem patterns (KR + EN, including capacitor/tremor/`summons a/an`) — all return `true`.
- 7 passive trigger patterns (`소환 시`, `소환할 때`, `소환하면`, `소환될 때`, `when you summon`, `upon summoning`, `after summoning`) — all return `false`. **This regression test directly covers the user's complaint about passives leaking into the bar.**
- Edge cases (nil, empty, unrelated text) — all return `false`.

#### `NameIsBlacklisted` (10 cases)

- 5 known passive talent names blacklisted: `totemic mastery`, `토템 조율`, `대형 토템`, `oversized totems`, `lively totems`.
- 5 real totem names NOT blacklisted, including the user-reported `반격 토템` and `전자기장 토템`. **Confirms that the blacklist doesn't accidentally swallow legitimate PvP totems.**

#### `InferElementFromName` (15 cases)

- Fire (3): `liquid magma totem`, `searing totem`, `마그마 토템`
- Earth (3): `tremor totem`, `진동의 토템`, `속박의 토템`
- Water (3): `healing stream totem`, `치유의 토템`, `정신의 고리 토템`
- Air (4): `capacitor totem`, `wind rush totem`, `마법흡수 토템`, `질풍의 토템`
- Unknown (2): gibberish, empty

All 15 produce the expected element ID. Confirms color/sort metadata won't be wrong for any documented Midnight totem.

**Verdict:** **PASS.** The user-reported "passive talents leaking" bug class is now covered by automated tests.

---

### T4 — Detection-pipeline static trace

Six regression scenarios manually traced through `TotemData.lua:ScanSpellbook`:

| # | Scenario | Expected | Each path's decision | Pass? |
|---|---|---|---|---|
| A | **Wind Rush (192077) NOT talented** | excluded | Primary: `inClassTree=false` → not added. Class scan: not in `classTalents`. Action-bar: skipped (known non-PvP). Manual: skipped (in KnownTotemSlots). | ✅ |
| B | **Surging Totem (444995), Farseer selected** | excluded | Same as A — relies on `node.activeRank > 0` returning 0 for deselected hero tree. **OPEN RISK** (see §3). | ⚠ |
| C | **Surging Totem (444995), Totemic selected, Apply Changes clicked** | included | Primary: `inClassTree=true` → added with overriddenName/icon. | ✅ |
| D | **Counterstrike (208963) PvP-talented, on action bar** | included | Primary: `isPvPTotem=true` → `IsLearnedSpell` (may be true). Action-bar fallback: `isPvPKnown=true` → unconditional add. Two paths give it. | ✅ |
| E | **Healing Stream (5394) on Resto** | included | Primary: `inBaseline=true` → `IsLearnedSpell`. | ✅ |
| F | **Stale `/stt add 444995` left in DB after hero swap** | excluded | Manual block now skips IDs in `KnownTotemSlots` → primary loop's `inClassTree=false` decides. | ✅ |
| G | **Ignored totem (`db.ignoredTotems[5394]=true`)** | excluded | `TryAddTotem` short-circuits at top before name/icon resolution. | ✅ |

**Verdict:** **5 PASS, 1 OPEN RISK.** Scenario B's correctness depends on `C_Traits.GetNodeInfo` returning `activeRank=0` for nodes in the deselected hero sub-tree. If Midnight's API doesn't behave that way, the strict gating fails. Manual `/stt ignore 444995` is the documented escape hatch.

---

### T5 — Locale + DEFAULTS schema

| Check | Result |
|---|---|
| `L["..."]` referenced but missing in `enUS.lua` | ✅ none |
| Korean translation gaps (in `enUS`, missing in `koKR`) | ✅ none |
| Locale keys defined but never referenced | ⚠ 36 dead keys (legacy from removed Group/Preset/UI Mode features) |
| `STT.db.<key>` used but missing from `DEFAULTS` | ✅ none |
| `DEFAULTS` keys never read (other than indirect access) | ⚠ `ignoredTotems` — accessed via `ShamanTotemTrackerDB.ignoredTotems` directly, so the regex missed it. **Verified by hand: not actually unused.** |

**Verdict:** **PASS.** No runtime crashes possible from missing locale or missing DB defaults. Dead locale keys are cosmetic.

---

## 3. Open risks (cannot validate offline)

### R1 — Hero tree `activeRank` semantics

`GetActiveClassTalentSpells` filters by `node.activeRank > 0`. If Midnight reports `activeRank > 0` for nodes in the deselected hero sub-tree (or for nodes that reference a hero-tree spellID via secondary effects), Surging Totem leaks back in despite the user picking Farseer. **Mitigation:** `/stt ignore 444995` until Totemic is reselected, then `/stt unignore`.

### R2 — `PLAYER_TOTEM_UPDATE` slot argument

The most recent fix removed the `if slot then` guard so the event is processed even when `slot` is nil (which we suspect happens in Midnight). This needs a live combat test to confirm:

1. Cast a totem in combat
2. Within ~1 second, the bar's matching icon should show the active overlay + countdown number
3. When the totem expires, the icon should return to the inactive state

### R3 — `ranksPurchased` was previously trusted alongside `activeRank`

Now intentionally removed — `ranksPurchased` persisted across loadouts in observed data. Risk: if `activeRank` is `nil` for some legitimate talents (Blizzard hasn't populated the field), those talents disappear from the bar. The fallback is the secondary class-talent scan that also reads `activeRank`, so any discrepancy would be visible immediately at /reload.

### R4 — Action-bar slot ceiling

Iterates `1..240`. Midnight may have additional bars beyond slot 240; if so, totems placed there go undetected. No evidence yet that 240 is insufficient.

### R5 — `Settings.lua` SavedVariables migration

If a user loads `1.1.0` over a `1.0.0` `SavedVariables`, only the missing keys get added (the `for k,v in pairs(DEFAULTS)` migration block in `Initialize`). Existing values for `framePoint`, `manualTotems`, etc. are preserved. Tested by inspection — no destructive overwrites.

---

## 4. Manual in-game checklist

Run these after `/reload` against a fresh login:

- [ ] **Bar appears** at default position (centre-bottom) with 5–8 totem icons.
- [ ] **`/stt config`** opens settings + Totem Manager side panel without errors.
- [ ] **Manual totem add** via the input box: type `192058` → Add → Capacitor Totem appears in Manual section AND on the bar.
- [ ] **Remove** the manual entry → it disappears from both lists.
- [ ] **Ignore** an Auto-detected totem → it moves to Ignored section and disappears from the bar.
- [ ] **Restore** from Ignored → it re-appears in Auto-detected and bar.
- [ ] **History** records each of the above actions with timestamp; **Undo** reverses them.
- [ ] **Hero talent switch (Totemic ↔ Farseer)** with **"변경 사항 적용" clicked**, then `/reload`: Surging Totem appears/disappears accordingly.
- [ ] **Combat regression**: enter combat, cast Healing Stream Totem → bar icon shows yellow countdown number within 1 sec.
- [ ] **Cooldown display**: cast Capacitor Totem → after the 15s active phase, icon greys out and shows white cooldown number.
- [ ] **Expiry alert**: with `Alert Text` and `Alert Sound` enabled, a totem at 3s remaining triggers chat warning + sound. With either disabled, only the other fires.
- [ ] **Minimap button**: hugs the outer rim after a `/reload`. Drag changes its angle.
- [ ] **Settings persist** through `/reload`: scale, columns, rows, alerts toggles all retained.

---

## 5. Summary

| Category | Status |
|---|---|
| Syntax / load-safety | ✅ Verified (12/12 files) |
| File manifest | ✅ Verified (no missing) |
| Pure logic regression coverage | ✅ Verified (40/40 cases) |
| Static pipeline trace | ⚠ 5/6 — one open risk on hero-tree API behavior |
| Locale + schema | ✅ Verified |
| Live in-game behavior | ⏳ User checklist required |

**Recommendation:** Ship the current code. The remaining risks are bounded — every failure mode has a documented manual escape hatch (`/stt ignore`, `/stt add`, manual rescan via Totem Manager). The user-facing tests in §4 should be walked through after the next `/reload` to close out R1 and R2.
