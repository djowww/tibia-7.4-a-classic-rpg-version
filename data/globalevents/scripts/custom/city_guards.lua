-- Guardas das cidades atacando monstros (ver data/lib/custom/cityGuards.lua).
function onThink(interval)
	CityGuards.think()
	return true
end
