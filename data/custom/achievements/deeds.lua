-- Deeds: the achievements of rooms II and III of the Trophy Hall.
--
-- Each deed counts on the character (player storages 18100-18199) and is
-- completed for the whole ACCOUNT: the first character of an account that
-- reaches a tier completes it, and other characters of the account see it
-- completed and cannot earn its reward again. Completion is kept in
-- server_config as "achdeed_<account id>" (one character per tier, '1' done).
--
-- Rewards are small on purpose: a trophy in the hall (nothing but the picture),
-- +0.1% experience for the whole account (counted with the level and skill
-- milestones, all of them capped at +6%) or one furniture kit of the shops.
-- No gold and no tradable equipment. What involves another player only counts
-- when that player is on another account and another connection.
AntigasDeeds = AntigasDeeds or {}
local D = AntigasDeeds

D.CONFIG_PREFIX = 'achdeed_'
D.PROGRESS_BASE = 18100 -- 18100 + deed index: counter of the deed on this character
D.STORAGE = {
	TEMPLES = 18125,     -- bit per town temple visited
	RAIDS = 18126,       -- 18126-18127: bit per raid (order of data/raids/raids.xml)
	PORTS = 18128,       -- bit per port reached by boat, ship or carpet
	CLOSE_CALL = 18129,  -- set by the engine (Game::combatChangeHealth)
	HOUSE_SINCE = 18130, -- day (os.time / 86400) the character was first seen owning its house
	HOUSE_ID = 18131,
	BOOKS = 18140,       -- 18140-18172: 33 x 31 bits of books read (by text)
}
D.BOOK_BUCKETS = 33 * 31
D.REFRESH_SECONDS = 60
D.MAX_TIERS = 5

-- The order is part of the saved data (account record and storages): new deeds go at the end.
-- reward per tier: 'xp' (+0.1% XP, whole account), 'trophy' or a furniture kit {kit = item id, name = ...}.
D.list = {
	{key = 'wayfarer', name = 'Wayfarer', targets = {10}, rewards = {'xp'}},
	{key = 'oldSalt', name = 'Old Salt', targets = {8}, rewards = {'trophy'}},
	{key = 'rookie', name = 'Rookie No More', targets = {1}, rewards = {'trophy'}},
	{key = 'treasure', name = 'Treasure Seeker', targets = {1, 5, 10}, rewards = {'xp', 'xp', 'xp'}},
	{key = 'bookworm', name = 'Bookworm', targets = {25, 100}, rewards = {'xp', {'xp', kit = 5092, name = 'a bookcase kit'}}},
	{key = 'naturalist', name = 'Naturalist', targets = {10, 50, 100}, rewards = {'xp', 'xp', 'xp'}},
	{key = 'demonbane', name = 'Demonbane', targets = {1}, rewards = {'trophy'}},
	{key = 'nightHunter', name = 'Night Hunter', targets = {1000}, rewards = {'trophy'}},
	{key = 'raidBreaker', name = 'Raid Breaker', targets = {3, 10}, rewards = {'trophy', 'xp'}},
	{key = 'luckyFind', name = 'Lucky Find', targets = {1, 2, 3}, rewards = {'trophy', 'trophy', 'trophy'}},
	{key = 'closeCall', name = 'Close Call', targets = {1}, rewards = {'trophy'}},
	{key = 'contractor', name = 'Contractor', targets = {10, 50, 200}, rewards = {'xp', 'xp', 'xp'}},
	{key = 'headhunter', name = 'Headhunter', targets = {1, 10}, rewards = {'trophy', 'trophy'}},
	{key = 'faithful', name = 'Faithful', targets = {1, 4, 12}, rewards = {'trophy', 'trophy', {'trophy', kit = 2801, name = 'a pendulum clock kit'}}},
	{key = 'questor', name = 'Questor', targets = {5, 15, 30}, rewards = {'xp', 'xp', 'xp'}},
	{key = 'annihilator', name = 'Annihilator', targets = {1}, rewards = {'trophy'}},
	{key = 'legend', name = 'Legend of 7.4', targets = {3}, rewards = {'trophy'}},
	{key = 'homeowner', name = 'Homeowner', targets = {30}, rewards = {{'trophy', kit = 5107, name = 'a flag of Tibia kit'}}},
	{key = 'designer', name = 'Interior Designer', targets = {20}, rewards = {{'trophy', kit = 5108, name = 'a throne kit'}}},
	{key = 'trader', name = 'Trader', targets = {25}, rewards = {'trophy'}},
	{key = 'disciplined', name = 'Disciplined', targets = {10, 50}, rewards = {'trophy', 'trophy'}},
	{key = 'ironWill', name = 'Iron Will', targets = {100}, rewards = {'trophy'}, scale = 3600}, -- counted in seconds, shown in hours
	{key = 'sharedSpoils', name = 'Shared Spoils', targets = {500}, rewards = {'xp'}},
	{key = 'angler', name = 'Patient Angler', targets = {1000}, rewards = {{'trophy', kit = 5105, name = 'a water cask kit'}}},
}
D.byKey = {}
for index, deed in ipairs(D.list) do
	deed.index = index
	D.byKey[deed.key] = deed
end

local function storage(player, key)
	return math.max(0, tonumber(player:getStorageValue(key)) or 0)
end

local function hasBit(mask, bit)
	return math.floor(mask / 2 ^ bit) % 2 == 1
end

local function bitCount(mask)
	local count = 0
	while mask > 0 do
		count = count + mask % 2
		mask = math.floor(mask / 2)
	end
	return count
end

-- Sets bit `bit` (0-30) of a storage; true when it was not set yet.
local function setBit(player, key, bit)
	local mask = storage(player, key)
	if hasBit(mask, bit) then return false end
	player:setStorageValue(key, mask + 2 ^ bit)
	return true
end

local function rewardKind(reward)
	return type(reward) == 'table' and reward[1] or reward
end

function D.rewardLabel(reward)
	local parts = {}
	if rewardKind(reward) == 'xp' then
		parts[#parts + 1] = '+0.1% XP, whole account'
	end
	if type(reward) == 'table' and reward.kit then
		parts[#parts + 1] = reward.name:gsub('^an? ', '')
	end
	return #parts > 0 and table.concat(parts, ' + ') or 'Trophy'
end

-- ------------------------------------------------------------ account record

local records = {}

local function slotOf(deed, tier)
	return (deed.index - 1) * D.MAX_TIERS + tier
end

function D.record(player)
	local accountId = player.getAccountId and player:getAccountId() or 0
	if not accountId or accountId <= 0 then return nil, 0 end
	local record = records[accountId]
	if record == nil then
		record = ''
		local resultId = db.storeQuery('SELECT `value` FROM `server_config` WHERE `config` = ' .. db.escapeString(D.CONFIG_PREFIX .. accountId))
		if resultId ~= false and resultId ~= nil then
			record = (result.getString(resultId, 'value') or ''):gsub('[^01]', '0')
			result.free(resultId)
		end
		records[accountId] = record
	end
	return record, accountId
end

function D.isDone(record, deed, tier)
	local slot = slotOf(deed, tier)
	return record ~= nil and record:sub(slot, slot) == '1'
end

-- Tiers with an experience reward completed by the account.
function D.experienceTiers(player)
	local record = D.record(player)
	if not record then return 0 end
	local count = 0
	for _, deed in ipairs(D.list) do
		for tier, reward in ipairs(deed.rewards) do
			if rewardKind(reward) == 'xp' and D.isDone(record, deed, tier) then count = count + 1 end
		end
	end
	return count
end

local function deliverKit(player, reward)
	local item = Game.createItem(reward.kit, 1)
	if not item then return '' end
	if Economy.addToBags(player, item) == RETURNVALUE_NOERROR then
		return ' ' .. reward.name:gsub('^%l', string.upper) .. ' is in your backpack.'
	end
	local town = Economy.itemToDepot(player, item)
	if town then
		return string.format(' %s went to your depot in %s.', reward.name:gsub('^%l', string.upper), town:getName())
	end
	if player:addItemEx(item, true) == RETURNVALUE_NOERROR then
		return ' ' .. reward.name:gsub('^%l', string.upper) .. ' is at your feet.'
	end
	item:remove()
	return ''
end

-- Marks every tier `value` reaches. Saved before anything is announced or
-- given, so a crash never gives a reward twice.
function D.check(player, deed, value)
	if type(deed) == 'string' then deed = D.byKey[deed] end
	if not deed or not player or not player:isPlayer() then return false end
	local record, accountId = D.record(player)
	if not record then return false end
	local reached = {}
	for tier, target in ipairs(deed.targets) do
		if value >= target and not D.isDone(record, deed, tier) then
			local slot = slotOf(deed, tier)
			if #record < slot then record = record .. string.rep('0', slot - #record) end
			record = record:sub(1, slot - 1) .. '1' .. record:sub(slot + 1)
			reached[#reached + 1] = tier
		end
	end
	if #reached == 0 then return false end
	records[accountId] = record
	db.query(string.format("INSERT INTO `server_config` (`config`, `value`) VALUES (%s, %s) ON DUPLICATE KEY UPDATE `value` = %s",
		db.escapeString(D.CONFIG_PREFIX .. accountId), db.escapeString(record), db.escapeString(record)))
	local delivered = false
	for _, tier in ipairs(reached) do
		local reward = deed.rewards[tier]
		local extra = type(reward) == 'table' and reward.kit and deliverKit(player, reward) or ''
		if extra ~= '' then delivered = true end
		player:setStorageValue(AntigasAchievements.STORAGE.UNREAD, storage(player, AntigasAchievements.STORAGE.UNREAD) + 1)
		local title = #deed.targets > 1 and string.format('%s %s', deed.name, ({'I', 'II', 'III', 'IV', 'V'})[tier]) or deed.name
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format('Achievement completed: %s. Reward: %s.%s', title, D.rewardLabel(reward), extra))
	end
	player:getPosition():sendMagicEffect(CONST_ME_MAGIC_GREEN)
	-- A kit is saved with the character at once: the account record is already
	-- marked, so a crash before the next save would lose the kit for good.
	if delivered then player:save() end
	AntigasAchievements.sendProgress(player)
	return true
end

-- ------------------------------------------------------------ counters

function D.counter(player, key)
	return storage(player, D.PROGRESS_BASE + D.byKey[key].index)
end

function D.add(player, key, amount)
	local deed = D.byKey[key]
	local value = D.counter(player, key) + (amount or 1)
	player:setStorageValue(D.PROGRESS_BASE + deed.index, value)
	D.check(player, deed, math.floor(value / (deed.scale or 1)))
	return value
end

-- Keeps the highest value seen (rarity found).
function D.raise(player, key, value)
	local deed = D.byKey[key]
	if value > D.counter(player, key) then
		player:setStorageValue(D.PROGRESS_BASE + deed.index, value)
		D.check(player, deed, value)
	end
end

-- ------------------------------------------------------------ places

D.TEMPLE_TOWNS = {"Rookgaard", "Thais", "Carlin", "Kazordoon", "Ab'Dendriel", "Venore", "Edron", "Darashia", "Ankrahmun", "Port Hope"}
D.TEMPLE_RADIUS = 4
local temples

local function templeList()
	if temples then return temples end
	temples = {}
	local positions = {}
	for _, town in ipairs(Game.getTowns() or {}) do
		positions[town:getName():lower()] = town:getTemplePosition()
	end
	for bit, name in ipairs(D.TEMPLE_TOWNS) do
		local position = positions[name:lower()]
		if position then temples[#temples + 1] = {bit = bit - 1, x = position.x, y = position.y, z = position.z} end
	end
	return temples
end

-- Arrival tiles of the paid travel (boats, ships, the steamship, carpets and the ferries), from data/npc.
D.PORTS = {
	{32313, 32212, 7}, {32390, 31821, 7}, {32734, 31663, 7}, {32958, 32022, 7}, {32530, 32784, 6},
	{33181, 31764, 7}, {33292, 32481, 7}, {33091, 32881, 7}, {33288, 31956, 7}, {33326, 32154, 5},
	{32204, 31755, 7}, {32188, 31953, 7}, {32025, 31692, 7}, {32048, 31582, 7}, {32126, 31667, 7},
	{32236, 31677, 7}, {32658, 31957, 15}, {33309, 31989, 15}, {33269, 32441, 6}, {33193, 31784, 3},
	{32535, 31837, 4}, {32558, 32780, 7}, {32628, 32771, 7}, {32679, 32777, 7},
}
D.PORT_RADIUS = 2

local function inRookgaard(position)
	return position.x >= 31900 and position.x <= 32250 and position.y >= 32000 and position.y <= 32330
end

local lastPosition, lastRefresh = {}, {}

-- Called after every step (Player:onMoveCreature). A step that starts away
-- from where the last one ended means the character was moved by the server:
-- a boat, a carpet or the oracle.
function D.onWalk(player, fromPosition, toPosition)
	local guid = player:getGuid()
	local last = lastPosition[guid]
	lastPosition[guid] = {x = toPosition.x, y = toPosition.y, z = toPosition.z}
	if last and (last.z ~= fromPosition.z or math.abs(last.x - fromPosition.x) > 1 or math.abs(last.y - fromPosition.y) > 1) then
		D.onArrival(player, last, fromPosition)
	end
	for _, temple in ipairs(templeList()) do
		if toPosition.z == temple.z and math.abs(toPosition.x - temple.x) <= D.TEMPLE_RADIUS
				and math.abs(toPosition.y - temple.y) <= D.TEMPLE_RADIUS then
			if setBit(player, D.STORAGE.TEMPLES, temple.bit) then
				D.check(player, 'wayfarer', bitCount(storage(player, D.STORAGE.TEMPLES)))
			end
			break
		end
	end
	local now = os.time()
	if (lastRefresh[guid] or 0) + D.REFRESH_SECONDS <= now then
		lastRefresh[guid] = now
		D.refresh(player)
	end
end

function D.onArrival(player, from, to)
	for bit, port in ipairs(D.PORTS) do
		if to.z == port[3] and math.abs(to.x - port[1]) <= D.PORT_RADIUS and math.abs(to.y - port[2]) <= D.PORT_RADIUS then
			if setBit(player, D.STORAGE.PORTS, bit - 1) then
				D.check(player, 'oldSalt', bitCount(storage(player, D.STORAGE.PORTS)))
			end
			break
		end
	end
	-- The oracle sends a level 8 character from Rookgaard to its new home town.
	if inRookgaard(from) and not inRookgaard(to) and player:getVocation():getId() ~= 0 and player:getLevel() <= 8 then
		D.add(player, 'rookie')
	end
end

function D.onLogin(player)
	local position = player:getPosition()
	lastPosition[player:getGuid()] = {x = position.x, y = position.y, z = position.z}
	lastRefresh[player:getGuid()] = os.time()
	D.refresh(player)
end

function D.onLogout(player)
	lastPosition[player:getGuid()] = nil
	lastRefresh[player:getGuid()] = nil
end

-- ------------------------------------------------------------ states read from other systems

local questCatalog
local function quests()
	if questCatalog == nil then
		local ok, catalog = pcall(dofile, 'data/custom/questlog/catalog.lua')
		questCatalog = ok and type(catalog) == 'table' and catalog or {}
	end
	return questCatalog
end

local function questDone(player, quest)
	if #quest.steps == 0 and #quest.complete == 0 then return false end
	for _, rule in ipairs(quest.steps) do
		if player:getStorageValue(rule.key) < rule.target then
			if #quest.complete == 0 then return false end
			break
		end
	end
	for _, rule in ipairs(quest.complete) do
		if player:getStorageValue(rule[1]) < rule[2] then return false end
	end
	return true
end

function D.questsDone(player)
	local count = 0
	for _, quest in ipairs(quests()) do
		if questDone(player, quest) then count = count + 1 end
	end
	return count
end

D.ANNIHILATOR_KEY = 203
D.DEMON_HELMET_KEY = 187
D.PARADOX_KEYS = {41, 42, 43, 44}

function D.legendCount(player)
	local count = (player:getStorageValue(D.ANNIHILATOR_KEY) >= 1 and 1 or 0)
		+ (player:getStorageValue(D.DEMON_HELMET_KEY) >= 1 and 1 or 0)
	for _, key in ipairs(D.PARADOX_KEYS) do
		if player:getStorageValue(key) >= 1 then return count + 1 end
	end
	return count
end

function D.demonDone(player)
	local key = AntigasBestiary.storageKey('Demon')
	return key and player:getStorageValue(key) >= AntigasBestiary.MAX_KILLS and 1 or 0
end

-- Days the character has owned its current house, counted from the first
-- time it was seen as the owner. Losing or leaving the house starts over.
function D.houseDays(player)
	local house = player:getHouse()
	if not house then
		if storage(player, D.STORAGE.HOUSE_ID) ~= 0 then
			player:setStorageValue(D.STORAGE.HOUSE_ID, 0)
			player:setStorageValue(D.STORAGE.HOUSE_SINCE, 0)
		end
		return 0
	end
	local today = math.floor(os.time() / 86400)
	if storage(player, D.STORAGE.HOUSE_ID) ~= house:getId() then
		player:setStorageValue(D.STORAGE.HOUSE_ID, house:getId())
		player:setStorageValue(D.STORAGE.HOUSE_SINCE, today)
	end
	return today - storage(player, D.STORAGE.HOUSE_SINCE)
end

-- Different furniture kits built in the character's house.
function D.furnitureKinds(player)
	local house = player:getHouse()
	if not house or not Furniture then return 0 end
	local kinds, count = {}, 0
	for _, tile in ipairs(house:getTiles() or {}) do
		for _, item in ipairs(tile:getItems() or {}) do
			local kit = item:getActionId() - Furniture.AID_BASE
			if kit > 0 and Furniture.kits[kit] and not kinds[kit] then
				kinds[kit] = true
				count = count + 1
			end
		end
	end
	return count
end

-- Values the deeds read from elsewhere; `cheap` leaves out the house scan.
function D.states(player, cheap)
	local states = {
		wayfarer = bitCount(storage(player, D.STORAGE.TEMPLES)),
		oldSalt = bitCount(storage(player, D.STORAGE.PORTS)),
		treasure = ExplorationChests and (ExplorationChests.counts(player)) or 0,
		naturalist = AntigasBestiary.getCompletedCount(player),
		demonbane = D.demonDone(player),
		raidBreaker = bitCount(storage(player, D.STORAGE.RAIDS)) + bitCount(storage(player, D.STORAGE.RAIDS + 1)),
		closeCall = storage(player, D.STORAGE.CLOSE_CALL) > 0 and 1 or 0,
		questor = D.questsDone(player),
		annihilator = player:getStorageValue(D.ANNIHILATOR_KEY) >= 1 and 1 or 0,
		legend = D.legendCount(player),
		homeowner = D.houseDays(player),
	}
	if not cheap then states.designer = D.furnitureKinds(player) end
	return states
end

function D.refresh(player)
	for key, value in pairs(D.states(player)) do
		D.check(player, key, value)
	end
end

function D.checkQuests(player)
	D.check(player, 'questor', D.questsDone(player))
	D.check(player, 'annihilator', player:getStorageValue(D.ANNIHILATOR_KEY) >= 1 and 1 or 0)
	D.check(player, 'legend', D.legendCount(player))
end

-- Value shown in the hall for each deed.
function D.value(player, deed, states)
	if states[deed.key] ~= nil then return states[deed.key] end
	return math.floor(D.counter(player, deed.key) / (deed.scale or 1))
end

-- Entries for AntigasAchievements.sendProgress.
function D.entries(player)
	local record = D.record(player) or ''
	local states = D.states(player)
	local entries = {}
	for _, deed in ipairs(D.list) do
		local value = D.value(player, deed, states)
		for tier, target in ipairs(deed.targets) do
			local completed = D.isDone(record, deed, tier)
			entries[#entries + 1] = {id = 'deed_' .. deed.key .. '_' .. tier, category = deed.name,
				title = deed.name, progress = completed and target or math.max(0, math.min(value, target)),
				target = target, completed = completed, ready = false, reward = D.rewardLabel(deed.rewards[tier])}
		end
	end
	return entries
end

-- ------------------------------------------------------------ hooks of the other systems

local raidBits
local function raidBit(name)
	if not raidBits then
		raidBits = {}
		local file = io.open('data/raids/raids.xml', 'r')
		if file then
			local text = file:read('*a')
			file:close()
			local index = 0
			for raidName in text:gmatch('<raid%s+name="([^"]+)"') do
				if not raidBits[raidName:lower()] and index < 62 then
					raidBits[raidName:lower()] = index
					index = index + 1
				end
			end
		end
	end
	return raidBits[name:lower()]
end

local function baseVocation(player)
	local vocation = player:getVocation()
	local id = vocation:getId()
	return id > 4 and id - 4 or id
end

-- Party with the four vocations, shared experience on, every member on its own connection.
local function fullParty(player)
	local party = player:getParty()
	if not party or not party:isSharedExperienceActive() then return nil end
	local members = party:getMembers() or {}
	members[#members + 1] = party:getLeader()
	local vocations, ips, count = {}, {}, 0
	for _, member in ipairs(members) do
		local ip = member:getIp()
		if ip == 0 or ips[ip] then return nil end
		ips[ip] = true
		local vocation = baseVocation(member)
		if vocation > 0 and not vocations[vocation] then
			vocations[vocation] = true
			count = count + 1
		end
	end
	return count == 4 and members or nil
end

local partyCredited, partyCreditedCount = {}, 0

function D.onKill(player, target)
	if not target:isMonster() or target:getMaster() then return end
	if CampTraining and CampTraining.isDummy(target) then return end
	if isHuntNight and isHuntNight() then D.add(player, 'nightHunter') end
	local raidName = target.getRaidName and target:getRaidName() or ''
	if raidName ~= '' then
		local bit = raidBit(raidName)
		if bit and setBit(player, D.STORAGE.RAIDS + math.floor(bit / 31), bit % 31) then
			D.check(player, 'raidBreaker', D.states(player, true).raidBreaker)
		end
	end
	-- The last hit and the most damage both call onKill: a monster counts once.
	local members = not partyCredited[target:getId()] and fullParty(player)
	if members then
		partyCredited[target:getId()] = true
		partyCreditedCount = partyCreditedCount + 1
		if partyCreditedCount > 5000 then partyCredited, partyCreditedCount = {}, 0 end
		for _, member in ipairs(members) do D.add(member, 'sharedSpoils') end
	end
end

-- Loot taken out of a corpse (Player:onMoveItem): rare = 1, epic = 2, legendary or mythic = 3.
function D.onLoot(player, item)
	if not item.getRarityInfo then return end
	local tier = item:getRarityInfo()
	tier = tonumber(tier) or 0
	if tier >= 2 then D.raise(player, 'luckyFind', math.min(3, tier - 1)) end
end

-- A book of the map read (action script of the books): counted once per text.
function D.onRead(player, item)
	local text = item:getAttribute(ITEM_ATTRIBUTE_TEXT)
	if type(text) ~= 'string' or #text < 20 then return end
	-- Only the texts of the map: a book or parchment a player wrote (and dropped
	-- in the street) has a writer, so new texts cannot be written to farm it.
	local writer = item:getAttribute(ITEM_ATTRIBUTE_WRITER)
	if type(writer) == 'string' and writer ~= '' then return end
	local top = item:getTopParent()
	-- Only books lying in the world: not one carried by a player.
	if not top or (top.isCreature and top:isCreature()) then return end
	local tile = item:getTile()
	if not tile or tile:getHouse() then return end
	local hash = 5381
	for index = 1, #text do hash = (hash * 33 + text:byte(index)) % 1000003 end
	local bucket = hash % D.BOOK_BUCKETS
	if setBit(player, D.STORAGE.BOOKS + math.floor(bucket / 31), bucket % 31) then
		D.add(player, 'bookworm')
	end
end

-- Player(number) looks up the creature id, never the guid: the online
-- character of a guid is found in the list of players.
local function onlinePlayer(guid)
	for _, player in ipairs(Game.getPlayers()) do
		if player:getGuid() == guid then return player end
	end
	return nil
end

-- Market: a sale counts for the seller when the buyer is on another account and another connection.
function D.onMarketSale(sellerGuid, buyerGuid)
	local resultId = db.storeQuery(string.format('SELECT `id`, `account_id`, `lastip` FROM `players` WHERE `id` IN (%d, %d)', sellerGuid, buyerGuid))
	if not resultId then return end
	local info = {}
	repeat
		info[result.getNumber(resultId, 'id')] = {account = result.getNumber(resultId, 'account_id'), ip = result.getNumber(resultId, 'lastip')}
	until not result.next(resultId)
	result.free(resultId)
	local seller, buyer = info[sellerGuid], info[buyerGuid]
	if not seller or not buyer then return end
	local sellerPlayer, buyerPlayer = onlinePlayer(sellerGuid), onlinePlayer(buyerGuid)
	if sellerPlayer then seller.ip = sellerPlayer:getIp() end
	if buyerPlayer then buyer.ip = buyerPlayer:getIp() end
	if seller.account == buyer.account or seller.ip == 0 or seller.ip == buyer.ip then return end
	local deed = D.byKey.trader
	if sellerPlayer then
		D.add(sellerPlayer, 'trader')
	else
		-- Offline seller: the counter is saved now and checked when it logs in.
		local key = D.PROGRESS_BASE + deed.index
		db.query(string.format('INSERT INTO `player_storage` (`player_id`, `key`, `value`) VALUES (%d, %d, 1) ON DUPLICATE KEY UPDATE `value` = `value` + 1', sellerGuid, key))
	end
end

-- Counters that only change while the character is offline are checked at login.
function D.checkCounters(player)
	for _, deed in ipairs(D.list) do
		local value = math.floor(D.counter(player, deed.key) / (deed.scale or 1))
		if value > 0 then D.check(player, deed, value) end
	end
end
