-- Task board (see data/custom/taskboard/lib.lua).
function onKill(killer, target)
	if not killer or not killer:isPlayer() or not target or not target:isMonster() then
		return true
	end
	-- Summons never count: not the player's own, nor the ones a monster calls
	-- (a demon would be an endless source of fire elementals).
	if target:getMaster() then
		return true
	end
	TaskBoard.onKill(killer, target)
	return true
end

function onExtendedOpcode(player, opcode, buffer)
	return TaskBoard.onExtendedOpcode(player, opcode, buffer)
end

function onLogout(player)
	TaskBoard.onLogout(player)
	return true
end
