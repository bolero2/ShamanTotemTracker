local ADDON_NAME, STT = ...

-----------------------------------------------------------
-- Presets: Save and load totem configurations
-----------------------------------------------------------

STT.Presets = {}
local PR = STT.Presets

local MAX_PRESETS = 10

-----------------------------------------------------------
-- Initialize
-----------------------------------------------------------
function PR:Initialize()
    -- Ensure presets table exists
    if STT.db and not STT.db.presets then
        STT.db.presets = {}
    end
end

-----------------------------------------------------------
-- Save current active totems as a preset
-----------------------------------------------------------
function PR:Save(name)
    if not STT.db then return end
    if not name or name == "" then return end

    -- Check max presets
    local count = 0
    for _ in pairs(STT.db.presets) do
        count = count + 1
    end
    if count >= MAX_PRESETS and not STT.db.presets[name] then
        print("|cffff8800[STT]|r " .. STT.L["Max presets reached"])
        return false
    end

    local preset = {}
    if STT.activeTotems then
        for _, data in pairs(STT.activeTotems) do
            if data and data.slot then
                preset[data.slot] = {
                    name = data.name,
                    icon = data.icon,
                    spellID = data.spellID,
                }
            end
        end
    end

    STT.db.presets[name] = preset
    print("|cff00ff00[STT]|r " .. format(STT.L["Preset saved: %s"], name))
    return true
end

-----------------------------------------------------------
-- Get list of preset names
-----------------------------------------------------------
function PR:GetList()
    local list = {}
    if STT.db and STT.db.presets then
        for name in pairs(STT.db.presets) do
            table.insert(list, name)
        end
        table.sort(list)
    end
    return list
end

-----------------------------------------------------------
-- Load a preset (returns info for display, doesn't cast)
-----------------------------------------------------------
function PR:Load(name)
    if not STT.db or not STT.db.presets or not STT.db.presets[name] then
        return nil
    end

    print("|cff00ff00[STT]|r " .. format(STT.L["Preset loaded: %s"], name))
    return STT.db.presets[name]
end

-----------------------------------------------------------
-- Delete a preset
-----------------------------------------------------------
function PR:Delete(name)
    if not STT.db or not STT.db.presets then return end
    if STT.db.presets[name] then
        STT.db.presets[name] = nil
        print("|cff00ff00[STT]|r " .. format(STT.L["Preset deleted: %s"], name))
        return true
    end
    return false
end

-----------------------------------------------------------
-- Get preset count
-----------------------------------------------------------
function PR:GetCount()
    local count = 0
    if STT.db and STT.db.presets then
        for _ in pairs(STT.db.presets) do
            count = count + 1
        end
    end
    return count
end
