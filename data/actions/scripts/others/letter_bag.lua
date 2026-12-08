function onUse(player, item, fromPosition, target, toPosition)
	-- A plain "Use" (no crosshair) comes without a target, as a plain table.
	if not target or type(target.isItem) ~= "function" then
		return false
	end
	if target:getId() == 3221 and toPosition.x == 31948 and toPosition.y == 31711 and toPosition.z == 06 then 
		item:transform(2859, 1)
		item:decay()
		player:setStorageValue(244, 2)
		Game.sendMagicEffect({x = 31948, y = 31711, z = 06}, 19)
		return true
	end
	return false
end
