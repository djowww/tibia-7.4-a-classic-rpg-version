function doDestroyItem(target)
	-- A simple use/no target can pass a position table rather than an Item.
	if not target or type(target.isItem) ~= 'function' or not target:isItem() then
		return false
	end

	local itemType = ItemType(target:getId())
	if not itemType:isDestroyable() then
		return false
	end
	
	-- Scripted map objects (quest/door/lever ids) are never destroyed.
	if target:getActionId() ~= 0 or target:getMovementId() ~= 0 then
		return false
	end

	-- Only objects lying on the map: a box carried or kept in the depot would
	-- lose everything inside, because the debris is not a container.
	local parent = target:getParent()
	if not parent or not parent:isTile() then
		return false
	end

	-- Furniture packages never lie on the floor outside a house: a box that holds
	-- one is only broken inside a house.
	if target:isContainer() and Furniture and not parent:getHouse() then
		for i = 0, target:getSize() - 1 do
			local inside = target:getItem(i)
			if inside and Furniture.isKit(inside:getId()) then
				return false
			end
		end
	end

	if math.random(1,10) <= 3 then
		-- Like the original game, the contents fall to the floor instead of
		-- vanishing together with the container.
		if target:isContainer() then
			local position = target:getPosition()
			for i = target:getSize() - 1, 0, -1 do
				local inside = target:getItem(i)
				if inside and not inside:moveTo(position) then
					return true
				end
			end
		end
		target:transform(itemType:getDestroyTarget())
		target:decay()
		target:getPosition():sendMagicEffect(CONST_ME_BLOCKHIT)
	else
		target:getPosition():sendMagicEffect(CONST_ME_POFF)
	end
	
	return true
end
