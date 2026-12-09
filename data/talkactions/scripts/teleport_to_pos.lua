function onSay(player, words, param)
	if not player:getGroup():getAccess() then
		return true
	end

	local split = param:split(",")
	local x, y, z = tonumber(split[1]), tonumber(split[2]), tonumber(split[3])
	if not x or not y or not z then
		player:sendCancelMessage("Usage: /gotopos x, y, z")
		return false
	end

	-- false = the command is not repeated in the default chat (the old
	-- "return player:teleportTo(...)" showed the coordinates to everyone around)
	if not player:teleportTo(Position(x, y, z)) then
		player:sendCancelMessage("You cannot teleport there.")
	end
	return false
end
