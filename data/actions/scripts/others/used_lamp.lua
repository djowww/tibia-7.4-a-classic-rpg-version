function onUse(player, item, fromPosition, target, toPosition)
	-- A plain "Use" (no crosshair) comes without a target, as a plain table.
	if not target or type(target.isItem) ~= "function" then
		return false
	end
	if not target:isItem() then
		return false
	end
	
	if target:getId() == 2874 and target:getFluidType() == FLUID_OIL then 
		target:transform(target:getId(), FLUID_NONE)
		item:transform(2914, 1)
		item:decay()
		return true
	end
	return false
end
