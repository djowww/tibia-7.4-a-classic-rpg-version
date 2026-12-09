-- /globalboost exp|skill|magic, percent, hours (GOD). The boost itself is applied
-- in data/events/scripts/player.lua through data/custom/globalboost/lib.lua.
function onSay(player, words, param)
    if not player:getGroup():getAccess() then
        return true
    end

    if player:getAccountType() < ACCOUNT_TYPE_GOD then
        return false
    end

    local split = param:split(",")
    if split[3] == nil then
        player:sendCancelMessage("Insufficient parameters [(exp,skill,magic),percentage,hours].")
        return false
    end

    local skillName = split[1]:trim():lower()
    local percentage = tonumber(split[2])
    local hours = tonumber(split[3])

    if not GlobalBoost.KINDS[skillName] then
        player:sendCancelMessage("Skill name value must be one of the following: exp, skill, magic.")
        return false
    end

    if not percentage or percentage <= 0 or percentage > GlobalBoost.MAX_PERCENT or percentage % 1 ~= 0 then
        player:sendCancelMessage("Percentage must be a whole number from 1 to " .. GlobalBoost.MAX_PERCENT .. ". For example, 50 means 1.5x the normal rate.")
        return false
    end

    if not hours or hours <= 0 or hours > GlobalBoost.MAX_HOURS then
        player:sendCancelMessage("Hours must be higher than 0 and at most " .. GlobalBoost.MAX_HOURS .. ".")
        return false
    end

    if not GlobalBoost.set(skillName, percentage, os.time() + math.floor(hours * 60 * 60)) then
        player:sendCancelMessage("Could not store the boost. Please try again later.")
        return false
    end
    broadcastMessage(player:getName() .. " has activated a global +" .. percentage .. "% " .. skillName .. " rate boost for the next " .. hours .. " " .. (hours == 1 and "hour" or "hours") .. ".", MESSAGE_STATUS_WARNING)

    return false
end
