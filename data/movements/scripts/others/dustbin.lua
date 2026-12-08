function onAddItem(item, tileitem, position)
	-- Only what can be carried is thrown away: furniture pushed over a dustbin
	-- (a trunk with all it holds, a chair of a furniture kit) stays.
	if not ItemType(item:getId()):isPickupable() then
		return true
	end
	item:remove()
	return true
end