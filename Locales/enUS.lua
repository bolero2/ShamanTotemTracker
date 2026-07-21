local ADDON_NAME, STT = ...

STT.L = {}
local L = STT.L

-- General
L["Shaman Totem Tracker"] = "Shaman Totem Tracker"
L["ADDON_LOADED"] = "Shaman Totem Tracker v%s loaded. Type /stt for options."
L["NOT_SHAMAN"] = "Shaman Totem Tracker: You are not a Shaman. Addon disabled."

-- Totem Elements
L["Fire"] = "Fire"
L["Earth"] = "Earth"
L["Water"] = "Water"
L["Air"] = "Air"
L["Empty"] = "Empty"

-- UI
L["Icon Bar"] = "Icon Bar"
L["Grid Panel"] = "Grid Panel"
L["Lock"] = "Lock"
L["Unlock"] = "Unlock"
L["Left-Click"] = "Left-Click"
L["Right-Click"] = "Right-Click"
L["Toggle UI"] = "Toggle UI"
L["Open Settings"] = "Open Settings"

-- Alerts
L["TOTEM_EXPIRED"] = "%s has expired!"
L["TOTEM_EXPIRING"] = "%s expiring in %d seconds!"
L["TOTEM_SUMMONED"] = "%s summoned."
L["TOTEM_DESTROYED"] = "%s was destroyed!"

-- Group Tracker
L["Group Totems"] = "Group Totems"
L["No shamans in group"] = "No shamans in group"

-- Presets
L["Presets"] = "Presets"
L["Save Preset"] = "Save Preset"
L["Load Preset"] = "Load Preset"
L["Delete Preset"] = "Delete Preset"
L["Enter preset name"] = "Enter preset name:"
L["Preset saved: %s"] = "Preset saved: %s"
L["Preset loaded: %s"] = "Preset loaded: %s"
L["Preset deleted: %s"] = "Preset deleted: %s"
L["Max presets reached"] = "Maximum 10 presets reached."

-- Settings
L["Settings"] = "Settings"
L["General"] = "General"
L["UI Mode"] = "UI Mode"
L["UI Mode Desc"] = "Choose between Icon Bar or Grid Panel display"
L["Scale"] = "Scale"
L["Scale Desc"] = "Adjust the size of the tracker"
L["Lock Position"] = "Lock Position"
L["Lock Desc"] = "Lock the tracker frame in place"
L["Show Minimap Button"] = "Show Minimap Button"
L["Minimap Desc"] = "Show or hide the minimap button"

L["Alerts"] = "Alerts"
L["Enable Alerts"] = "Enable Alerts"
L["Alerts Desc"] = "Show alerts when totems expire or are about to expire"
L["Alert Text"] = "Alert Text"
L["Alert Sound"] = "Alert Sound"
L["Sound Desc"] = "Play a sound when a totem expires"
L["Expiry Warning"] = "Expiry Warning (seconds)"
L["Expiry Desc"] = "Warn when totem has this many seconds remaining"

L["Group"] = "Group"
L["Enable Group Tracker"] = "Enable Group Tracker"
L["Group Desc"] = "Track totems from other shamans in your party/raid"

-- Time format
L["%ds"] = "%ds"
L["%dm %ds"] = "%dm %ds"

-- v2
L["ACTIVE_ROW"] = "Active totems"
L["CAST_HINT"] = "Left-Click: cast"
L["DESTROY_HINT"] = "Right-Click: destroy this totem"
L["READY"] = "Ready"
L["ON_COOLDOWN"] = "On cooldown"
L["ACTIVE_REMAIN"] = "Active - %s left"
L["EST_SUFFIX"] = " (approx.)"
L["CAST_CLICK"] = "Click-to-cast"
L["VISIBILITY"] = "Visibility"

L["PROC_ONLY"] = "Auto-triggered totem (cannot be cast directly)"
L["POS_RESET"] = "Bar position has been reset."
L["HELP_TOGGLE"] = "show/hide the totem bar"
L["HELP_CONFIG"] = "open the settings panel"
L["HELP_LOCK"] = "lock/unlock the bar position"
L["HELP_RESET"] = "reset the bar position"
L["HELP_SCAN"] = "re-scan totems (prints diagnostics)"
L["HELP_SLOTS"] = "print totem slot diagnostics"
L["NO_ACTIVE"] = "No active totems"
L["SOUND_LABEL"] = "Alert sounds:"
L["SND_READY"] = "Ready"
L["SND_EXPIRE"] = "Expired"
L["SND_WARNING"] = "Expiring"
L["BAR_IN_COMBAT"] = "The bar cannot be toggled during combat."

L["OPT_GENERAL"] = "General"
L["OPT_DISPLAY"] = "Display"
L["OPT_TOTEM_LIST"] = "Totem List"
L["OPT_ICON_SIZE"] = "Icon size"
L["OPT_SPACING"] = "Icon spacing"
L["OPT_COLUMNS"] = "Columns (0 = one row)"
L["OPT_VIS_ALWAYS"] = "Always show"
L["OPT_VIS_COMBAT"] = "In combat only"
L["OPT_VIS_SMART"] = "In combat or while a totem is active"
L["RESCAN"] = "Re-scan"
L["TOTEM_LIST_HINT"] = "Uncheck a totem to hide it from the bar."
L["GROUP_BASE"] = "Base"
L["GROUP_TALENT"] = "Talent"
L["GROUP_HERO"] = "Hero"
L["GROUP_PVP"] = "PvP"
L["GROUP_ETC"] = "Other"

L["CONFIG_IN_COMBAT"] = "Settings can't be opened in combat - the panel will open automatically when combat ends."
L["TOTEM_READY"] = "%s is ready!"
L["READY_ALERT"] = "Ready alerts"
L["READY_ALERT_TIP"] = "Alert when this totem comes off cooldown."
L["READY_ALERT_SHORT"] = "Alert"
