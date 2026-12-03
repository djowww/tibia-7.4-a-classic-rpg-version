-- Recompensa pela cabeca de quem mata sem justificativa.
-- Cada morte injusta cobra do assassino (banco primeiro, depois a mochila)
-- 100 gold por level dele e poe esse ouro na cabeca dele. Quem matar o
-- assassino leva tudo direto no banco. O ouro so troca de mao: nao nasce ouro novo.

BOUNTY_STORAGE = 17890
BOUNTY_GOLD_PER_LEVEL = 100

function Player:getBounty()
	return math.max(0, self:getStorageValue(BOUNTY_STORAGE))
end

function Player:setBounty(value)
	self:setStorageValue(BOUNTY_STORAGE, math.max(0, math.min(2000000000, value)))
end

-- Tira o valor do banco e, se faltar, do dinheiro carregado. Devolve quanto tirou.
function Player:chargeBounty(amount)
	local bank = self:getBankBalance()
	local fromBank = math.min(bank, amount)
	if fromBank > 0 then
		self:setBankBalance(bank - fromBank)
	end
	local missing = amount - fromBank
	local fromBag = math.min(self:getMoney(), missing)
	if fromBag > 0 and not self:removeMoney(fromBag) then
		fromBag = 0
	end
	return fromBank + fromBag
end

-- Dono real de um ataque (jogador ou dono do summon).
function bountyPlayerOf(creature)
	if not creature then
		return nil
	end
	if creature:isPlayer() then
		return creature
	end
	local master = creature:getMaster()
	if master and master:isPlayer() then
		return master
	end
	return nil
end

-- Recompensas gravadas no banco (quem esta offline). A consulta varre a
-- player_storage inteira e a janela Info e a aba Bounty Hunter pedem a lista
-- toda hora: o resultado fica guardado BOUNTY_CACHE_SECONDS e serve todo mundo.
BOUNTY_CACHE_SECONDS = 30
BOUNTY_CACHE_ROWS = 20
BountyCache = BountyCache or {at = 0, rows = {}}

function getStoredBounties()
	local now = os.time()
	if BountyCache.at > 0 and now - BountyCache.at < BOUNTY_CACHE_SECONDS then
		return BountyCache.rows
	end
	local rows = {}
	local resultId = db.storeQuery("SELECT `p`.`name`, `p`.`level`, `p`.`looktype`, `p`.`lookhead`, `p`.`lookbody`, `p`.`looklegs`, `p`.`lookfeet`, `s`.`value` FROM `player_storage` `s` JOIN `players` `p` ON `p`.`id` = `s`.`player_id` WHERE `s`.`key` = " .. BOUNTY_STORAGE .. " AND `s`.`value` > 0 ORDER BY `s`.`value` DESC LIMIT " .. BOUNTY_CACHE_ROWS)
	if resultId then
		repeat
			rows[#rows + 1] = {
				name = result.getDataString(resultId, "name"),
				level = result.getDataInt(resultId, "level"),
				gold = result.getDataInt(resultId, "value"),
				look = {result.getDataInt(resultId, "looktype"), result.getDataInt(resultId, "lookhead"), result.getDataInt(resultId, "lookbody"),
					result.getDataInt(resultId, "looklegs"), result.getDataInt(resultId, "lookfeet")},
			}
		until not result.next(resultId)
		result.free(resultId)
	end
	BountyCache.at, BountyCache.rows = now, rows
	return rows
end

-- Maiores recompensas, inclusive de quem esta offline.
function getTopBounties(limit)
	local list = {}
	for _, row in ipairs(getStoredBounties()) do
		-- Online, o valor da memoria e o mais novo.
		if not Player(row.name) then
			list[#list + 1] = {name = row.name, level = row.level, gold = row.gold}
		end
	end
	for _, online in ipairs(Game.getPlayers()) do
		local gold = online:getBounty()
		if gold > 0 then
			list[#list + 1] = {name = online:getName(), level = online:getLevel(), gold = gold}
		end
	end
	table.sort(list, function(a, b) return a.gold > b.gold end)
	while #list > limit do
		table.remove(list)
	end
	return list
end
