result.getDataInt = result.getNumber
result.getDataLong = result.getNumber
result.getDataString = result.getString
result.getDataStream = result.getStream

THING_TYPE_PLAYER = 1 + 1
THING_TYPE_MONSTER = 2 + 1
THING_TYPE_NPC = 3 + 1

COMBAT_POISONDAMAGE = COMBAT_EARTHDAMAGE

do
	local function CreatureIndex(self, key)
		local methods = getmetatable(self)
		if key == "uid" then
			return methods.getId(self)
		elseif key == "type" then
			local creatureType = 0
			if methods.isPlayer(self) then
				creatureType = THING_TYPE_PLAYER
			elseif methods.isMonster(self) then
				creatureType = THING_TYPE_MONSTER
			elseif methods.isNpc(self) then
				creatureType = THING_TYPE_NPC
			end
			return creatureType
		elseif key == "itemid" then
			return 1
		elseif key == "actionid" then
			return 0
		end
		return methods[key]
	end
	rawgetmetatable("Player").__index = CreatureIndex
	rawgetmetatable("Monster").__index = CreatureIndex
	rawgetmetatable("Npc").__index = CreatureIndex
end

do
	local function ItemIndex(self, key)
		local methods = getmetatable(self)
		if key == "itemid" then
			return methods.getId(self)
		elseif key == "actionid" then
			return methods.getActionId(self)
		elseif key == "uid" then
			return methods.getUniqueId(self)
		elseif key == "type" then
			return methods.getSubType(self)
		end
		return methods[key]
	end
	rawgetmetatable("Item").__index = ItemIndex
	rawgetmetatable("Container").__index = ItemIndex
	rawgetmetatable("Teleport").__index = ItemIndex
end

createCombatObject = Combat
setCombatArea = Combat.setArea
setCombatCallback = Combat.setCallback
setCombatCondition = Combat.setCondition
setCombatParam = Combat.setParameter

createConditionObject = Condition
setConditionParam = Condition.setParameter
setConditionFormula = Condition.setFormula

function doCombat(cid, combat, var) return combat:execute(cid, var) end

function doRelocate(fromPos, toPos)
	if fromPos == toPos then
		return false
	end

	local fromTile = Tile(fromPos)
	if fromTile == nil then
		return false
	end

	if Tile(toPos) == nil then
		return false
	end

	for i = fromTile:getThingCount() - 1, 0, -1 do
		local thing = fromTile:getThing(i)
		if thing ~= nil then
			if thing:isItem() then
				if ItemType(thing:getId()):isMovable() then
					thing:moveTo(toPos)
				elseif ItemType(thing:getId()):isMagicField() then
					thing:remove()
				elseif ItemType(thing:getId()):isSplash() then
					thing:remove()
				end
			elseif thing:isCreature() then
				thing:teleportTo(toPos)
			end
		end
	end
	return true
end

-- A lever is about to put a wall, fence or stone back on a tile: push whatever
-- stands there (players, monsters, loose items) to a free tile next to it, so
-- nobody ends up inside the obstacle.
local ASIDE_OFFSETS = {{0, 1}, {1, 0}, {0, -1}, {-1, 0}}

function doRelocateAside(position)
	if not Tile(position) then
		return false
	end
	for _, offset in ipairs(ASIDE_OFFSETS) do
		local target = Position(position.x + offset[1], position.y + offset[2], position.z)
		local tile = Tile(target)
		if tile and tile:getGround() and not tile:hasFlag(TILESTATE_BLOCKSOLID)
				and not tile:hasFlag(TILESTATE_TELEPORT) and not tile:getHouse() then
			return doRelocate(position, target)
		end
	end
	return false
end

function broadcastMessage(message, messageType)
	Game.broadcastMessage(message, messageType)
	print("> Broadcasted message: \"" .. message .. "\".")
end
