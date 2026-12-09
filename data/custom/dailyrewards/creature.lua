-- Daily rewards (see data/custom/dailyrewards/lib.lua).
function onExtendedOpcode(player, opcode, buffer)
	return DailyRewards.onExtendedOpcode(player, opcode, buffer)
end

function onLogout(player)
	DailyRewards.onLogout(player)
	return true
end
