local ovens = {
	2535, 2537, 2539, 2541, 3510
}

local milestone = {
	1943, 1944, 1945, 1946
}

-- Turns one piece of `item` into `productId`. A full container gave no room for
-- the product: addItem answered nil, the script stopped with an error and the
-- water was gone with the flour still there. The last piece now changes in
-- place; out of a stack the product goes to the same container, else to the
-- character (or to the floor under it).
local function produce(player, item, productId)
	if item:getCount() <= 1 then
		item:transform(productId)
		item:decay()
		return
	end

	local parent = item:getParent()
	local product
	if parent and parent:isContainer() then
		product = parent:addItem(productId, 1)
	elseif parent and parent:isTile() then
		product = Game.createItem(productId, 1, item:getPosition())
	end
	product = product or player:addItem(productId, 1, true)
	if product then
		product:decay()
		item:remove(1)
	end
end

function onUse(player, item, fromPosition, target, toPosition)
	-- A plain "Use" (no crosshair) comes without a target, as a plain table.
	if not target or type(target.isItem) ~= "function" then
		return false
	end
	if not target:isItem() then
		return false
	end
	
	if item:getId() == 3603 then
		if (target:getId() == 2524 or target:getId() == 2873) and target:getFluidType() == FLUID_WATER then
			target:transform(target:getId(), FLUID_NONE)
			produce(player, item, 3604)
			return true
		end
	elseif item:getId() == 3604 then
		if table.contains(ovens, target:getId()) then
			Game.createItem(3600, 1, target:getPosition()) 
			item:remove(1)
			return true
		end
	elseif item:getId() == 3605 then
		if table.contains(milestone, target:getId()) then
			produce(player, item, 3603)
			return true
		end
	end
	return false
end
