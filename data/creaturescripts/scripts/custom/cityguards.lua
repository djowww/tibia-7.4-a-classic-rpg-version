-- Sem loot quando os guardas da cidade deram a maior parte do dano (ver data/lib/custom/cityGuards.lua).
function onDeath(creature, corpse, killer, mostDamageKiller, unjustified, mostDamageUnjustified)
	return CityGuards.onDeath(creature, corpse, killer, mostDamageKiller)
end
