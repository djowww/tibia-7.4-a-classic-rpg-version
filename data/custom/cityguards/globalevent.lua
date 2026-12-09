-- Guardas das cidades atacando monstros (ver data/custom/cityguards/lib.lua).
function onThink(interval)
	CityGuards.think()
	return true
end
