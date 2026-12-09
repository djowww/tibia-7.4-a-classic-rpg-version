local DISABLE_CONTAINER_WEIGHT = 0 -- 0 = ENABLE CONTAINER WEIGHT CHECK | 1 = DISABLE CONTAINER WEIGHT CHECK
local CONTAINER_WEIGHT = 1000000 -- 1000000 = 10k = 10000.00 oz | this function is only for containers, item below the weight determined here can be moved inside the container, for others items look game.cpp at the src

function Player:onLook(thing, position, distance)
	local description = "You see " .. thing:getDescription(distance)
	if self:getGroup():getAccess() then
		if thing:isItem() then
			description = string.format("%s\nItem ID: %d", description, thing:getId())

			local actionId = thing:getActionId()
			if actionId ~= 0 then
				description = string.format("%s, Action ID: %d", description, actionId)
			end

			local uniqueId = thing:getAttribute(ITEM_ATTRIBUTE_MOVEMENTID)
			if uniqueId > 0 and uniqueId < 65536 then
				description = string.format("%s, Movement ID: %d", description, uniqueId)
			end

			local itemType = thing:getType()

			local transformEquipId = itemType:getTransformEquipId()
			local transformDeEquipId = itemType:getTransformDeEquipId()
			if transformEquipId ~= 0 then
				description = string.format("%s\nTransforms to: %d (onEquip)", description, transformEquipId)
			elseif transformDeEquipId ~= 0 then
				description = string.format("%s\nTransforms to: %d (onDeEquip)", description, transformDeEquipId)
			end

			local decayId = itemType:getDecayId()
			if decayId ~= -1 then
				description = string.format("%s\nDecays to: %d", description, decayId)
			end
			if thing:getAttribute(ITEM_ATTRIBUTE_DECAYSTATE) == 1 then
				description = string.format("%s\nDecaying in %d minutes (%d seconds).", description, thing:getAttribute(ITEM_ATTRIBUTE_DURATION) / 1000 / 60, thing:getAttribute(ITEM_ATTRIBUTE_DURATION) / 1000)
			end
		elseif thing:isCreature() then
			local str = "%s\nHealth: %d / %d"
			if thing:isPlayer() and thing:getMaxMana() > 0 then
				str = string.format("%s, Mana: %d / %d", str, thing:getMana(), thing:getMaxMana())
			end
			description = string.format(str, description, thing:getHealth(), thing:getMaxHealth()) .. "."
		end

		local position = thing:getPosition()
		description = string.format(
			"%s\nPosition: %d, %d, %d",
			description, position.x, position.y, position.z
		)

		if thing:isCreature() then
			if thing:isPlayer() then
				description = string.format("%s\nIP: %s.", description, Game.convertIpToString(thing:getIp()))
			end
		end
	end
	
	self:sendTextMessage(MESSAGE_INFO_DESCR, description)
end

function Player:onLookInBattleList(creature, distance)
	local description = "You see " .. creature:getDescription(distance)
	if self:getGroup():getAccess() then
		local str = "%s\nHealth: %d / %d"
		if creature:isPlayer() and creature:getMaxMana() > 0 then
			str = string.format("%s, Mana: %d / %d", str, creature:getMana(), creature:getMaxMana())
		end
		description = string.format(str, description, creature:getHealth(), creature:getMaxHealth()) .. "."

		local position = creature:getPosition()
		description = string.format(
			"%s\nPosition: %d, %d, %d",
			description, position.x, position.y, position.z
		)

		if creature:isPlayer() then
			description = string.format("%s\nIP: %s", description, Game.convertIpToString(creature:getIp()))
		end
	end
	self:sendTextMessage(MESSAGE_INFO_DESCR, description)
end

function Player:onLookInTrade(partner, item, distance)
	self:sendTextMessage(MESSAGE_INFO_DESCR, "You see " .. item:getDescription(distance))
end

function Player:onMoveItem(item, count, fromPosition, toPosition, fromCylinder, toCylinder)
	-- Loot is an item taken out of an opened corpse into a container. Checking the
	-- source container itself keeps backpack moves on top of a corpse from counting.
	local corpse = toPosition.x == CONTAINER_POSITION and fromPosition.x == CONTAINER_POSITION
		and fromCylinder and fromCylinder:isItem() and fromCylinder or nil

	if corpse then
		local itemType = corpse:getType()
		if itemType:isCorpse() or corpse:isRecoveryCorpse() then
			self:checkAnalyzerLootItem(item:getId(), count)
			
			local dropAnalyzer = {}
				table.insert(dropAnalyzer, item:getName())
			table.insert(dropAnalyzer, count)
				table.insert(dropAnalyzer, item:getId())
			self:addAnalyzerDrop(dropAnalyzer)
			if AntigasDeeds then AntigasDeeds.onLoot(self, item) end
		end
	end
	
	-- Straw mats and props of the Tournament Camp stay in place.
	if fromPosition.x ~= CONTAINER_POSITION and CampTraining.isFixed(item) then
		self:sendCancelMessage(RETURNVALUE_NOTMOVEABLE)
		return false
	end

	-- Furniture packages stay off the floor outside houses; furniture stays inside.
	if Furniture and not Furniture.onMoveItem(self, item, fromPosition, toPosition, toCylinder) then
		return false
	end

	-- No move parcel very heavy
	if DISABLE_CONTAINER_WEIGHT == 0 and ItemType(item:getId()):isContainer() and item:getWeight() > CONTAINER_WEIGHT then
		self:sendCancelMessage("Your cannot move this item too heavy.")
		return false
	end
	
	return true
end

function Player:onMoveCreature(creature, fromPosition, toPosition)
	if creature and creature:getId() == self:getId() then
		local position = self:getPosition()
		-- The movement callback is also used before a pushed creature moves.
		-- Count only the post-move callback emitted by the walk path.
		if position.x == toPosition.x and position.y == toPosition.y and position.z == toPosition.z then
			AntigasAchievements.onWalk(self, fromPosition, toPosition)
		end
	end
	return true
end

function Player:onReportBug(message, position, category)
	if self:getAccountType() == ACCOUNT_TYPE_NORMAL then
		return false
	end

	local name = self:getName()
	local reportFilename = name
	if name:find("/", 1, true) or name:find("\\", 1, true) then
		reportFilename = tostring(self:getGuid())
	end
	local file = io.open("data/reports/bugs/" .. reportFilename .. " report.txt", "a")

	if not file then
		self:sendTextMessage(MESSAGE_EVENT_DEFAULT, "There was an error when processing your report, please contact a gamemaster.")
		return true
	end

	file:write("------------------------------\n")
	file:write("Name: " .. name)
	if position then
		file:write(" [Map position: " .. position.x .. ", " .. position.y .. ", " .. position.z .. "]")
	end
	local playerPosition = self:getPosition()
	file:write(" [Player Position: " .. playerPosition.x .. ", " .. playerPosition.y .. ", " .. playerPosition.z .. "]\n")
	file:write("Comment: " .. message:sub(1,4096) .. "\n")
	file:close()

	self:sendTextMessage(MESSAGE_EVENT_DEFAULT, "Your report has been sent to " .. configManager.getString(configKeys.SERVER_NAME) .. ".")
	return true
end

function Player:onTurn(direction)
    if self:getGroup():getAccess() and self:getDirection() == direction then
        local nextPosition = self:getPosition()
        nextPosition:getNextPosition(direction)

        self:teleportTo(nextPosition, true)
    end

    return true
end

local soulCondition = Condition(CONDITION_SOUL, CONDITIONID_DEFAULT)
soulCondition:setTicks(4 * 60 * 1000)
soulCondition:setParameter(CONDITION_PARAM_SOULGAIN, 1)

local function getExpForLevel(level)
	level = level - 1
	return ((50 * level * level * level) - (150 * level * level) + (400 * level)) / 3
end

function Player:onGainExperience(source, exp, rawExp)
 -- Numerical awards follow the audited server; custom progress/UI is retained.
 local vocation = self:getVocation()
 if source and not source:isPlayer() and self:getSoul() < vocation:getMaxSoul() and exp >= self:getLevel() then
  soulCondition:setParameter(CONDITION_PARAM_SOULTICKS, vocation:getSoulGainTicks() * 1000)
  self:addCondition(soulCondition)
 end
 -- Online bonus, completed bestiaries and account achievements add their percentage to monster kills.
 if source and not source:isPlayer() then
  exp = self:applyHuntRules(exp, source)
  exp = exp + self:applyOnlineStayBonus(exp, ONLINE_STAY_BONUS_XP_REMAINDER_STORAGE) + self:applyBestiaryExperienceBonus(exp)
   + (AntigasAchievements and AntigasAchievements.applyExperienceBonus(self, exp) or 0)
   + (GlobalBoost and GlobalBoost.extra("exp", exp) or 0)
  if DailyRewards then DailyRewards.onGainExperience(self, exp) end
  if AntigasAchievements and exp > 0 then AntigasAchievements.onHuntExperience(self) end
 end
 self:addAnalyzerExp(exp, math.max(0, getExpForLevel(self:getLevel() + 1) - self:getExperience() - exp))
 return exp
end

function Player:onGainSkillTries(skill, tries)
 -- The dummies of the Tournament Camp only measure damage.
 if CampTraining and CampTraining.blocksSkillGain(self, skill) then
  return 0
 end
 -- The online bonus and a /globalboost also apply to skill and magic level training.
 local boost = GlobalBoost and GlobalBoost.extra(skill == SKILL_MAGLEVEL and "magic" or "skill", tries) or 0
 return tries + self:applyOnlineStayBonus(tries, ONLINE_STAY_BONUS_SKILL_REMAINDER_BASE + skill) + boost
end

