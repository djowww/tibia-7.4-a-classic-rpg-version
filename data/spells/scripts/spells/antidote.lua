local combat = Combat()
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_MAGIC_BLUE)
combat:setParameter(COMBAT_PARAM_DISPEL, CONDITION_POISON)
combat:setParameter(COMBAT_PARAM_AGGRESSIVE, false)

function onCastSpell(creature, variant)
	-- The dispel above is postponed by the engine for a player that used an item
	-- a moment ago (opening a bag is enough) and then never ends a poison: the
	-- mana was spent and the poison stayed. Cure the caster here.
	creature:removeCondition(CONDITION_POISON)
	return combat:execute(creature, variant)
end