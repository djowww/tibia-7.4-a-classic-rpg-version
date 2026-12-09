local downstairs = {
	435
}

local upstairs = {
	1948, 1968
}

function onUse(player, item, fromPosition, target, toPosition)
	local destination
	if table.contains(downstairs, item:getId()) then
		destination = item:getPosition():moveRel(0, 0, 1)
	elseif table.contains(upstairs, item:getId()) then
		destination = item:getPosition():moveRel(0, 1, -1)
	end
	if destination then
		local landing = player:getLandingPosition(destination)
		if landing then
			player:teleportTo(landing)
		else
			player:sendCancelMessage(RETURNVALUE_NOTPOSSIBLE)
		end
	end
	return true
end
