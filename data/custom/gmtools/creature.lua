-- The client asks for the staff command list when its window is shown.
function onExtendedOpcode(player, opcode, buffer)
	if opcode ~= GmCommands.OPCODE or buffer ~= 'list' then
		return false
	end
	GmCommands.send(player)
	return true
end
