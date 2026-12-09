-- Sem loot quando os guardas da cidade deram a maior parte do dano (ver data/custom/cityguards/lib.lua).
function onDeath(creature, corpse, killer, mostDamageKiller, unjustified, mostDamageUnjustified)
	return CityGuards.onDeath(creature, corpse, killer, mostDamageKiller)
end
