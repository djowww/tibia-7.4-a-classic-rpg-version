function onSay(player, words, param)
	if not player:getGroup():getAccess() then
		return true
	end

	local position = player:getPosition()
	position.z = position.z - 1
	if not player:teleportTo(position) then
		player:sendCancelMessage("You cannot teleport there.")
	end
	return false
end
