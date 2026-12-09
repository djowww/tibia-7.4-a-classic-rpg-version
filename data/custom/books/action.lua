-- Books, scrolls and documents of the world: the Bookworm achievement counts
-- each text once. Returning false lets the engine open the text as usual.
function onUse(player, item, fromPosition, target, toPosition)
	if AntigasDeeds then AntigasDeeds.onRead(player, item) end
	return false
end
