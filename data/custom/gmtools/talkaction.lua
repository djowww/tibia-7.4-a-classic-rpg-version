-- !commands: opens the staff command window of the client (opcode 134).
-- It replaced the F1 key, which also fired every hotkey bound to F1.
function onSay(player, words, param)
	if not player:getGroup():getAccess() then
		return true
	end
	GmCommands.send(player, true)
	return false
end
