-- Loot is delivered individually by the server; players cannot broadcast here.
function onSpeak(player, type, message)
	player:sendCancelMessage("The Loot channel is read-only.")
	return false
end
