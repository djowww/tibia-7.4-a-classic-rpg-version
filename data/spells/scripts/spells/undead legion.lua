local combat = createCombatObject()
setCombatParam(combat, COMBAT_PARAM_EFFECT, CONST_ME_MAGIC_BLUE)

local area = createCombatArea(AREA_CIRCLE3X3)
setCombatArea(combat, area)

-- Same limit as utevo res and animate dead: at most 2 summons.
local MAX_SUMMONS = 2

-- Dead players are never animated: their corpse holds the items they dropped.
local humanBodies = {
	4240, 4241, 4247, 4248
}

function onTargetCorpse(creature, pos)
	if not creature or #creature:getSummons() >= MAX_SUMMONS then
		return
	end

	local tile = Tile(pos)
	local corpse = tile and tile:getTopDownItem()
	if not corpse or table.contains(humanBodies, corpse:getId()) then
		return
	end

	local itemType = corpse:getType()
	if not itemType:isCorpse() or not itemType:isMovable() then
		return
	end

	local summon = Game.createMonster("Skeleton", pos, true)
	if summon then
		corpse:remove()
		summon:setMaster(creature)
		pos:sendMagicEffect(CONST_ME_MAGIC_BLUE)
	end
end
setCombatCallback(combat, CALLBACK_PARAM_TARGETTILE, "onTargetCorpse")

function onCastSpell(creature, var)
	if #creature:getSummons() >= MAX_SUMMONS then
		creature:sendCancelMessage("You cannot summon more creatures.")
		creature:getPosition():sendMagicEffect(CONST_ME_POFF)
		return false
	end
	return doCombat(creature, combat, var)
end
