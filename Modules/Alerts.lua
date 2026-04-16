local ADDON_NAME, STT = ...

-----------------------------------------------------------
-- Alerts: Totem summoned/expired/expiring notifications
-----------------------------------------------------------

STT.Alerts = {}
local AL = STT.Alerts

local ALERT_SOUND_EXPIRE = 8959     -- SOUNDKIT.RAID_WARNING
local ALERT_SOUND_WARNING = 8958    -- SOUNDKIT.ALARM_CLOCK_WARNING_3

-----------------------------------------------------------
-- Initialize
-----------------------------------------------------------
function AL:Initialize()
    -- Nothing extra needed; driven by Core events
end

-----------------------------------------------------------
-- Totem summoned
-----------------------------------------------------------
function AL:OnTotemSummoned(slot, name)
    if not STT.db or not STT.db.alertsEnabled then return end
    if not name or name == "" then return end

    -- Reset expiry-warning flag so we can warn again on the new totem.
    local data = STT.activeTotems and STT.activeTotems[name]
    if data then
        data.warned = false
    end
end

-----------------------------------------------------------
-- Totem removed (expired or destroyed)
-----------------------------------------------------------
function AL:OnTotemRemoved(slot, name)
    if not STT.db or not STT.db.alertsEnabled then return end
    if not name or name == "" then return end

    if STT.db.alertText then
        self:ShowAlert(format(STT.L["TOTEM_EXPIRED"], name))
    end
    if STT.db.alertSound then
        PlaySound(ALERT_SOUND_EXPIRE, "Master")
    end
end

-----------------------------------------------------------
-- Check for expiry warnings (called on OnUpdate)
-----------------------------------------------------------
function AL:CheckExpiryWarnings()
    if not STT.db or not STT.db.alertsEnabled then return end
    if not STT.activeTotems then return end

    local threshold = STT.db.expiryWarning or 3

    for name, data in pairs(STT.activeTotems) do
        if data and not data.warned then
            local timeLeft = STT:GetTotemTimeLeft(data)
            if timeLeft > 0 and timeLeft <= threshold then
                data.warned = true
                if STT.db.alertText then
                    self:ShowAlert(format(STT.L["TOTEM_EXPIRING"],
                        data.name or name, math.ceil(timeLeft)))
                end
                if STT.db.alertSound then
                    PlaySound(ALERT_SOUND_WARNING, "Master")
                end
            end
        end
    end
end

-----------------------------------------------------------
-- Display alert message
-----------------------------------------------------------
function AL:ShowAlert(msg)
    if RaidNotice_AddMessage then
        RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"])
    end
    print("|cffff8800[STT]|r " .. msg)
end
