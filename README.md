# ShamanTotemTracker
World of Warcraft Addon - Shaman Totem Tracker

# Shaman Totem Tracker (STT)

A lightweight, icon-only totem tracker for Shamans in **World of Warcraft: Midnight (12.0.x)**.

샤먼 전용, 아이콘 전용 토템 추적기. Midnight 확장팩 (12.0.1) 기준으로 작성됨.

![Interface: 120001](https://img.shields.io/badge/Interface-120001-blue)
![Class: Shaman](https://img.shields.io/badge/Class-Shaman-orange)

---

## Features

- **Icon-only horizontal bar** showing every totem the player can actually cast.
- **Active-totem countdown** with a large, outlined yellow number drawn over the icon.
- **Cooldown tracking** for every detected totem — greyed-out icons with a white timer when on cooldown.
- **Grid layout** — configurable columns/rows (0 = auto).
- **Expiry alerts** — sound and on-screen warning, independently toggleable.
- **Totem Manager** panel (`/stt config`) for adding, removing, hiding, and restoring totems with a 50-entry undo history.
- **Minimap button** that hugs the outer rim even after the minimap is resized.

## Supported totems

Auto-detects all 18 Midnight shaman totems:

- **Class tree (7):** Healing Stream, Capacitor, Earthbind / Earthgrab (choice), Tremor, Wind Rush, Poison Cleansing
- **Spec talents (4):** Liquid Magma (Ele), Windfury (Enh), Healing Tide (Resto), Spirit Link (Resto)
- **Hero talents (Totemic, 2):** Surging Totem, Searing Totem
- **Apex talent (1):** Stormstream Totem (Resto)
- **PvP talents (4):** Grounding, Counterstrike, Static Field, Totem of Wrath

Auto-detection uses a multi-stage pipeline:

1. `IsPlayerSpell` on a curated known-spellID list (strict mode cross-checks against the active talent tree via `C_Traits`).
2. Active-talent scan (`C_ClassTalents` + `C_Traits`) for hero-talent spells like Surging Totem that override another base spell.
3. PvP-talent scan via `C_SpecializationInfo.GetAllSelectedPvpTalentIDs` / `GetPvpTalentSlotInfo`.
4. Action-bar scan (`GetActionInfo` 1–240) as a fallback for PvP spells that can't be resolved in Midnight (see *Known Issues*).
5. Manual spellIDs added by the user.

Active/manual/ignored totems are deduplicated by canonical display name and override target (`FindSpellOverrideByID`).

## Installation

1. Clone or download this repository into:
   ```
   World of Warcraft/_retail_/Interface/AddOns/ShamanTotemTracker/
   ```
2. Launch WoW. Make sure **Shaman Totem Tracker** is enabled in the AddOns list.
3. Log in on a Shaman character. The bar appears near the bottom-center of the screen.

## Slash commands

| Command | Description |
|---|---|
| `/stt` | Toggle the totem bar |
| `/stt lock` | Lock/unlock bar dragging |
| `/stt scan` | Re-scan spellbook and refresh the bar |
| `/stt config` | Open settings + Totem Manager panel |
| `/stt add <spellID>` | Manually add a totem by spellID |
| `/stt remove <spellID>` | Remove a manually added totem |
| `/stt ignore <spellID>` | Hide a detected totem |
| `/stt unignore <spellID>` | Restore a hidden totem |
| `/stt list` | Print the manual totem list |
| `/stt help` | Show command list |

## Totem Manager

Opened via `/stt config`. A side panel shows four sections, each with icons and per-row action buttons:

- **Auto-detected** — everything the scanner picked up. Click **Ignore** to hide.
- **Manual** — user-added spellIDs. A text input at the bottom lets you add more.
- **Ignored** — previously hidden totems. Click **Restore** to bring them back.
- **History** — last 50 add/remove/ignore actions with timestamps. Each has an **Undo** button.

### Finding a spellID

If a PvP or new talent totem can't be auto-detected, add it manually:

1. Look the totem up on [wowhead.com](https://www.wowhead.com) (e.g. "Static Field Totem").
2. Copy the number after `spell=` in the URL — for example `wowhead.com/spell=192058`.
3. Run `/stt add 192058` or type it into the Manual section's input box.

## Known issues — Midnight API changes

Midnight (12.0.1) removed or changed several APIs the previous tracker relied on:

| API | Status | Workaround |
|---|---|---|
| `C_SpellBook.GetNumSpellBookItems` | Gone | Direct `IsPlayerSpell` checks + C_Traits scan |
| `C_Totem.GetTotemInfo` | Gone (nil) | Fall back to the legacy `GetTotemInfo` global |
| `C_SpecializationInfo.GetPvpTalentInfoByID` | Gone | Talent IDs (e.g. 5567, 708, 715) can't be resolved to spellIDs — relies on action-bar scan or manual `/stt add` |

As a result, PvP talents that aren't on an action bar may not auto-detect. Drag them to any bar slot and reload, or add them manually.

## File layout

```
ShamanTotemTracker/
├── ShamanTotemTracker.toc     # addon manifest
├── Core.lua                   # init, events, slash commands, manual/history API
├── TotemData.lua              # spell-detection pipeline (IsPlayerSpell / C_Traits / action-bar)
├── Settings.lua               # options panel + Totem Manager UI
├── UI/
│   ├── IconBar.lua            # grid of totem icons with countdowns
│   └── MinimapButton.lua      # minimap icon that hugs the outer rim
├── Modules/
│   ├── CooldownTracker.lua    # live cooldown queries via C_Spell.GetSpellCooldown
│   └── Alerts.lua             # expiry warnings (sound + text, separately toggleable)
└── Locales/
    ├── enUS.lua
    └── koKR.lua
```

## Contributing

Bug reports and spellID corrections for new talents/PvP totems are welcome — please include:

- `/stt config` → the Totem Manager's "Auto-detected" list contents
- Character spec and the PvP / hero talents currently selected
- Expected vs. actual totems on the bar

## License

MIT.

## Credits

Author: **Bolero**. Data references from the Midnight 12.0.1 shaman totem summary included with this repo.
