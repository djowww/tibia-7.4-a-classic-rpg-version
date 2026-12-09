function onUse(player, item, fromPosition, target, toPosition)
	
	local chestQuestNumber = item:getAttribute(ITEM_ATTRIBUTE_CHESTQUESTNUMBER)
	if not chestQuestNumber or chestQuestNumber <= 0 then
		return false
	end
	
	if player:getStorageValue(chestQuestNumber) > 0 then
		player:sendTextMessage(MESSAGE_INFO_DESCR, "The " .. item:getName() .. " is empty.")
		return true
	end
	
	local playerCapacity = player:getFreeCapacity()

	-- A few map chests (quests 292, 294, 295, 298, 319, 324, 328 and 331, and the
	-- three of quest 2006 in Edron) held only items from later Tibia versions,
	-- which this 7.4 server retired. They stay on the map as ordinary empty chests.
	if item:getSize() <= 0 then
		player:sendTextMessage(MESSAGE_INFO_DESCR, "The " .. item:getName() .. " is empty.")
		return true
	end
	
	local reward = item:getItem(0)
	if not reward or ItemType(reward:getId()):isRetired() then
		player:sendTextMessage(MESSAGE_INFO_DESCR, "This item reward is no longer available.")
		return true
	end
	local stackable = reward:getType():isStackable()
	local rewardName = reward:getName()
	local rewardWeight = reward:getWeight()

	if stackable then
		if reward:getCount() > 1 then
			rewardName = reward:getCount() .. " " .. reward:getPluralName()
		else
			rewardName = reward:getName()
		end
	end
	
	if reward:getArticle():len() > 0 and reward:getCount() <= 1 then
		rewardName = reward:getArticle() .. " " .. rewardName
	end
	
	if rewardWeight > playerCapacity and not getPlayerFlagValue(player, PlayerFlag_HasInfiniteCapacity) then
		local term = "it is"
		if stackable and reward:getCount() > 1 then
			term = "they are"
		end
		
		player:sendTextMessage(MESSAGE_INFO_DESCR, string.format("You have found %s. Weighing %d.%02d oz %s too heavy.", rewardName, rewardWeight / 100, rewardWeight % 100, term))
		return true
	end
	 
	local copy = reward:clone()
	if not copy then
		player:sendTextMessage(MESSAGE_INFO_DESCR, "This reward could not be collected.")
		return true
	end
	if player:addItemEx(copy, true) ~= RETURNVALUE_NOERROR then
		copy:remove()
		player:sendTextMessage(MESSAGE_INFO_DESCR, "Make room before collecting this reward.")
		return true
	end
	player:sendTextMessage(MESSAGE_INFO_DESCR, "You have found " .. rewardName .. ".")
	if not getPlayerFlagValue(player, PlayerFlag_HasInfiniteCapacity) then
		player:setStorageValue(chestQuestNumber, 1)
		if AntigasDeeds then AntigasDeeds.checkQuests(player) end
	end
	return true
end



