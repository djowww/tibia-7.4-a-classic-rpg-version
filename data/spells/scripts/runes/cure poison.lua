local combat = Combat()
combat:setParameter(COMBAT_PARAM_EFFECT, CONST_ME_MAGIC_BLUE)
combat:setParameter(COMBAT_PARAM_TARGETCASTERORTOPMOST, true)
combat:setParameter(COMBAT_PARAM_AGGRESSIVE, false)

-- The rune cures whoever it is used on: it used to cure the caster and leave a
-- poisoned friend as he was. The poison is removed here and not with
-- COMBAT_PARAM_DISPEL, which does nothing for a player that used an item a
-- moment ago (the engine postpones it and the poison never ends).
function onTargetCreature(creature, target)
	target:removeCondition(CONDITION_POISON)
end
combat:setCallback(CALLBACK_PARAM_TARGETCREATURE, "onTargetCreature")

function onCastSpell(creature, variant, isHotkey)
	return combat:execute(creature, variant)
end