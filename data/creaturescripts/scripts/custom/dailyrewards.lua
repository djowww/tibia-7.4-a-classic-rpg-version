-- Daily rewards (see data/lib/custom/dailyRewards.lua).
function onExtendedOpcode(player, opcode, buffer)
	return DailyRewards.onExtendedOpcode(player, opcode, buffer)
end

function onLogout(player)
	DailyRewards.onLogout(player)
	return true
end
