function onUse(player, item, fromPosition, target, toPosition)
	-- A plain "Use" (no crosshair) comes without a target, as a plain table.
	if not target or type(target.isItem) ~= "function" then
		return false
	end
	if not target:isItem() then
		return false
	end
	
	if target:getId() == 3594 then 
		target:transform(2977, 1)
		target:decay()
		return true
	end
	return false
end
