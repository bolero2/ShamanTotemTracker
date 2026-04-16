local ADDON_NAME, STT = ...

-----------------------------------------------------------
-- CooldownTracker: Track cooldowns for all totem spells
-----------------------------------------------------------

STT.CooldownTracker = {}
local CT = STT.CooldownTracker
local TD = STT.TotemData

CT.cooldowns = {}  -- [spellID] = { start, duration }

-----------------------------------------------------------
-- Initialize
-----------------------------------------------------------
function CT:Initialize()
    if self.frame then return end

    local frame = CreateFrame("Frame", "STTCooldownTracker", UIParent)
    self.frame = frame

    frame:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    frame:SetScript("OnEvent", function(_, event)
        if event == "SPELL_UPDATE_COOLDOWN" then
            CT:UpdateCooldowns()
        end
    end)

    self:UpdateCooldowns()
end

-----------------------------------------------------------
-- Scan cooldowns for all known totem spells
-----------------------------------------------------------
function CT:UpdateCooldowns()
    local totems = TD:GetPlayerTotems()
    for _, entry in ipairs(totems) do
        local spellCDInfo = C_Spell.GetSpellCooldown(entry.spellID)
        if spellCDInfo and spellCDInfo.startTime and spellCDInfo.duration and spellCDInfo.duration > 1.5 then
            self.cooldowns[entry.spellID] = {
                start = spellCDInfo.startTime,
                duration = spellCDInfo.duration,
            }
        else
            self.cooldowns[entry.spellID] = nil
        end
    end
end

-----------------------------------------------------------
-- Get cooldown info for a specific spell
-- Queries live data each call so we don't miss cooldowns between events.
-----------------------------------------------------------
function CT:GetCooldown(spellID)
    if not spellID then return 0, 0 end
    if not C_Spell or not C_Spell.GetSpellCooldown then return 0, 0 end

    local info = C_Spell.GetSpellCooldown(spellID)
    if info and info.startTime and info.duration and info.duration > 1.5 then
        local remaining = info.startTime + info.duration - GetTime()
        if remaining > 0 then
            return remaining, info.duration
        end
    end
    return 0, 0
end
