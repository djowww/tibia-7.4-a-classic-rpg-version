-- Guardas das cidades: NPCs guardas atacam monstros que entram na cidade.
-- Impede trazer monstros (lure) para dentro da cidade.
-- Nao atacam jogadores, summons de jogadores nem NPCs. Monstros nativos do lugar
-- (spawn a menos de CITY_GUARD_NATIVE_RADIUS do guarda) ficam em paz.
-- Monstro que levou golpe de guarda nao deixa loot nem conta para task (lure).

CITY_GUARD_RANGE_X = 7
CITY_GUARD_RANGE_Y = 5
CITY_GUARD_NATIVE_RADIUS = 12
CITY_GUARD_DAMAGE_MIN = 15 -- % da vida maxima do monstro por golpe
CITY_GUARD_DAMAGE_MAX = 25
CITY_GUARD_DAMAGE_FLOOR = 30 -- dano minimo por golpe
CITY_GUARD_SHOUT_COOLDOWN = 20 -- segundos entre falas de cada guarda

-- Guardas que defendem cidades: nome do NPC e a posicao de casa (Home do .npc).
CITY_GUARDS = {
	{name = "Dallheim", pos = Position(32093, 32180, 6)},         -- Rookgaard, ponte norte
	{name = "Zerbrus", pos = Position(32022, 32203, 6)},          -- Rookgaard, ponte oeste
	{name = "Baxter", pos = Position(32322, 32188, 7)},           -- Thais, castelo
	{name = "Gregor", pos = Position(32407, 32202, 6)},           -- Thais, guilda dos knights
	{name = "Trisha", pos = Position(32348, 31748, 7)},           -- Carlin
	{name = "Elf Guard", pos = Position(32642, 31709, 6)},        -- Ab'Dendriel
	{name = "Falk", pos = Position(33190, 31777, 7)},             -- Edron, porto
	{name = "Daniel Steelsoul", pos = Position(33191, 31795, 7)}, -- Edron, castelo
	{name = "Clark", pos = Position(32636, 32796, 7)},            -- Port Hope
	{name = "Duria", pos = Position(32617, 31938, 8)},            -- Kazordoon
	{name = "Tulf", pos = Position(32586, 31928, 3)},             -- Kazordoon, palacio
	-- Guardas novos (data/npc/cityguard.npc, posicoes no spawns.xml).
	{name = "City Guard", pos = Position(32342, 32276, 7)},       -- Thais, portao sul
	{name = "City Guard", pos = Position(32380, 32184, 7)},       -- Thais, portao norte
	{name = "City Guard", pos = Position(32370, 32252, 7)},       -- Thais, praca do templo
	{name = "City Guard", pos = Position(32341, 31752, 7)},       -- Carlin, portao norte
	{name = "City Guard", pos = Position(32380, 31757, 7)},       -- Carlin, estrada leste
	{name = "City Guard", pos = Position(32345, 31790, 7)},       -- Carlin, centro
	{name = "City Guard", pos = Position(32960, 32093, 7)},       -- Venore, sul do templo
}

CITY_GUARD_SHOUTS = {
	"Back, foul beast! This town is under our protection!",
	"Guards! A creature in the town!",
	"You will not harm our people, monster!",
	"Begone, beast!",
}

CityGuards = CityGuards or {state = {}}
CityGuards.struck = CityGuards.struck or {} -- id do monstro -> true depois do 1o golpe de guarda

function CityGuards.wasStruck(monster)
	return monster ~= nil and CityGuards.struck[monster:getId()] == true
end

local function findGuard(index, entry)
	local state = CityGuards.state[index] or {}
	CityGuards.state[index] = state
	if state.id then
		local npc = Npc(state.id)
		if npc then
			return npc, state
		end
		state.id = nil
	end
	-- O guarda anda pelo raio dele: procura perto da casa com o mesmo nome.
	-- Varios guardas podem ter o mesmo nome: pega o mais perto da casa.
	local best, bestDistance
	for _, creature in ipairs(Game.getSpectators(entry.pos, false, false, 6, 6, 6, 6)) do
		if creature:isNpc() and creature:getName() == entry.name then
			local distance = entry.pos:getDistance(creature:getPosition())
			if not best or distance < bestDistance then
				best, bestDistance = creature, distance
			end
		end
	end
	if best then
		state.id = best:getId()
		return best, state
	end
	return nil, state
end

local function isNative(monster, guardPos)
	local spawn = monster:getSpawnPosition()
	if not spawn or spawn.x == 0 then
		return false -- raid, invocado por GM ou summon de monstro: sem casa
	end
	return spawn.z == guardPos.z
		and math.abs(spawn.x - guardPos.x) <= CITY_GUARD_NATIVE_RADIUS
		and math.abs(spawn.y - guardPos.y) <= CITY_GUARD_NATIVE_RADIUS
end

function CityGuards.isValidTarget(monster, guardPos)
	if not monster or not monster:isMonster() or monster:getHealth() <= 0 then
		return false
	end
	local master = monster:getMaster()
	if master and master:isPlayer() then
		return false
	end
	local mType = monster:getType()
	if mType and not mType:isAttackable() then
		return false
	end
	local pos = monster:getPosition()
	if pos.z ~= guardPos.z
		or math.abs(pos.x - guardPos.x) > CITY_GUARD_RANGE_X
		or math.abs(pos.y - guardPos.y) > CITY_GUARD_RANGE_Y then
		return false
	end
	local tile = Tile(pos)
	if tile and tile:hasFlag(TILESTATE_PROTECTIONZONE) then
		return false
	end
	if isNative(monster, guardPos) then
		return false
	end
	return guardPos:isSightClear(pos, true)
end

local function directionTo(from, to)
	local dx, dy = to.x - from.x, to.y - from.y
	if math.abs(dx) > math.abs(dy) then
		return dx > 0 and DIRECTION_EAST or DIRECTION_WEST
	end
	return dy > 0 and DIRECTION_SOUTH or DIRECTION_NORTH
end

local function strike(npc, monster, state)
	local from, to = npc:getPosition(), monster:getPosition()
	local maxHealth = monster:getMaxHealth()
	local low = math.max(CITY_GUARD_DAMAGE_FLOOR, math.floor(maxHealth * CITY_GUARD_DAMAGE_MIN / 100))
	local high = math.max(low, math.floor(maxHealth * CITY_GUARD_DAMAGE_MAX / 100))
	npc:setDirection(directionTo(from, to))
	if from:getDistance(to) > 1 then
		from:sendDistanceEffect(to, CONST_ANI_SPEAR)
	end
	monster:registerEvent("CityGuardKill")
	CityGuards.struck[monster:getId()] = true
	doTargetCombatHealth(npc, monster, COMBAT_PHYSICALDAMAGE, -low, -high, CONST_ME_DRAWBLOOD)

	local now = os.time()
	if state.target ~= monster:getId() and (state.shout or 0) + CITY_GUARD_SHOUT_COOLDOWN <= now then
		state.shout = now
		npc:say(CITY_GUARD_SHOUTS[math.random(#CITY_GUARD_SHOUTS)], TALKTYPE_SAY)
	end
	state.target = monster:getId()
end

-- Monstros que sumiram sem morrer (despawn, /r) saem da lista.
local function forgetGone()
	for id in pairs(CityGuards.struck) do
		if not Monster(id) then
			CityGuards.struck[id] = nil
		end
	end
end

function CityGuards.think()
	CityGuards.ticks = (CityGuards.ticks or 0) + 1
	if CityGuards.ticks % 30 == 0 then
		forgetGone()
	end
	for index, entry in ipairs(CITY_GUARDS) do
		local npc, state = findGuard(index, entry)
		if npc then
			local guardPos = npc:getPosition()
			local target = state.target and Monster(state.target)
			if not CityGuards.isValidTarget(target, guardPos) then
				target = nil
				local best
				for _, creature in ipairs(Game.getSpectators(guardPos, false, false, CITY_GUARD_RANGE_X, CITY_GUARD_RANGE_X, CITY_GUARD_RANGE_Y, CITY_GUARD_RANGE_Y)) do
					if creature:isMonster() and CityGuards.isValidTarget(creature, guardPos) then
						local distance = guardPos:getDistance(creature:getPosition())
						if not best or distance < best then
							best, target = distance, creature
						end
					end
				end
			end
			if target then
				strike(npc, target, state)
			else
				state.target = nil
			end
		end
	end
end

-- Monstro que um guarda acertou foi trazido para a cidade: sem loot, mesmo que
-- o jogador tenha dado a maior parte do dano (antes bastava passar de 50%
-- para usar os guardas de ajudantes e ficar com o loot).
function CityGuards.onDeath(creature, corpse, killer, mostDamageKiller)
	if CityGuards.wasStruck(creature) or (mostDamageKiller and mostDamageKiller:isNpc()) then
		creature:setDropLoot(false)
	end
	CityGuards.struck[creature:getId()] = nil
	return true
end
