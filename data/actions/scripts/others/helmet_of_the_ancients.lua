function onUse(player, item, fromPosition, target, toPosition)
	-- A plain "Use" (no crosshair) comes without a target, as a plain table.
	if not target or type(target.isItem) ~= "function" then
		return false
	end
	if not target:isItem() then
		return false
	end
	
	if target:getId() == 3030 then
		item:getPosition():sendMagicEffect(14)
		item:transform(3230, 1)
		item:decay()
		target:remove(1)
		return true
	end
	return false
end
