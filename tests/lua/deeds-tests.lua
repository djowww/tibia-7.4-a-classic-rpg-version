-- Achievements of rooms II and III (data/custom/achievements/deeds.lua).
MESSAGE_EVENT_ADVANCE = 19
SKILL_FIST, SKILL_CLUB, SKILL_SWORD, SKILL_AXE = 0, 1, 2, 3
SKILL_DISTANCE, SKILL_SHIELD, SKILL_MAGLEVEL, SKILL_LEVEL = 4, 5, 7, 8
RETURNVALUE_NOERROR = 0
ITEM_ATTRIBUTE_TEXT = 'text'
ITEM_ATTRIBUTE_WRITER = 'writer'
CONST_ME_MAGIC_GREEN = 13
ItemType = function() return {isRetired = function() return false end} end
dofile('data/lib/core/json.lua')

local configRows, storageRows = {}, {}
local playerRows = {}
db = {
	escapeString = function(value) return "'" .. tostring(value):gsub("'", "''") .. "'" end,
	storeQuery = function(sql)
		local key = sql:match("`config` = '([^']+)'")
		if key then return configRows[key] ~= nil and {config = key} or false end
		local a, b = sql:match('IN %((%d+), (%d+)%)')
		if a then
			local rows = {}
			for _, guid in ipairs({tonumber(a), tonumber(b)}) do
				if playerRows[guid] then rows[#rows + 1] = {id = guid, account_id = playerRows[guid].account, lastip = playerRows[guid].ip} end
			end
			return #rows > 0 and {rows = rows, at = 1} or false
		end
		error('unexpected query: ' .. sql)
	end,
	query = function(sql)
		local key, value = sql:match("VALUES %('([^']+)', '([01]*)'%)")
		if key then configRows[key] = value return true end
		local guid, storageKey = sql:match('VALUES %((%d+), (%d+), 1%)')
		if guid then
			local id = tonumber(guid) .. ':' .. storageKey
			storageRows[id] = (storageRows[id] or 0) + 1
			return true
		end
		error('unexpected query: ' .. sql)
	end,
}
result = {
	getString = function(id) return configRows[id.config] end,
	getNumber = function(id, field) return id.rows[id.at][field] end,
	next = function(id) id.at = id.at + 1 return id.rows[id.at] ~= nil end,
	free = function() end,
}

local now = 100000
os.time = function() return now end

local towns = {}
local function town(name, x, y, z)
	return {getName = function() return name end, getTemplePosition = function() return {x = x, y = y, z = z} end, getId = function() return #towns + 1 end}
end
towns[#towns + 1] = town('Thais', 32369, 32241, 7)
towns[#towns + 1] = town('Carlin', 32360, 31782, 7)
Game = {getTowns = function() return towns end}
local created = {}
function Game.createItem(id, count)
	local item = {id = id, count = count}
	function item:remove() self.removed = true end
	created[#created + 1] = item
	return item
end
local bagsFull = false
Economy = {
	addToBags = function(player, item)
		if bagsFull then return 1 end
		player.bag[#player.bag + 1] = item.id
		return RETURNVALUE_NOERROR
	end,
	itemToDepot = function(player, item)
		player.depot[#player.depot + 1] = item.id
		return town('Thais')
	end,
}
AntigasBestiary = {MAX_KILLS = 1000, completed = {}, getCompletedCount = function(player) return player.bestiary or 0 end,
	storageKey = function(name) return name == 'Demon' and 1500000001 or nil end}
local players = {}
-- Like the engine: Player(number) is the creature id (guid + 1000 here), not the guid.
function Player(id) return players[id - 1000] end
function Game.getPlayers()
	local list = {}
	for _, player in pairs(players) do list[#list + 1] = player end
	return list
end

dofile('data/custom/achievements/lib.lua')
dofile('data/custom/achievements/deeds.lua')
local A, D = AntigasAchievements, AntigasDeeds

local function makePlayer(guid, account, ip)
	local player = {guid = guid, account = account, ip = ip or guid, storage = {}, messages = {}, sent = {}, bag = {}, depot = {},
		level = 20, vocation = 1, position = {x = 100, y = 100, z = 7}}
	function player:isPlayer() return true end
	function player:isCreature() return true end
	function player:getId() return self.guid + 1000 end
	function player:getGuid() return self.guid end
	function player:getAccountId() return self.account end
	function player:getIp() return self.ip end
	function player:getLevel() return self.level end
	function player:getVocation() local v = self.vocation return {getId = function() return v end} end
	function player:getStorageValue(key) return self.storage[key] or -1 end
	function player:setStorageValue(key, value) self.storage[key] = value end
	function player:sendTextMessage(_, message) self.messages[#self.messages + 1] = message end
	function player:sendExtendedOpcode(_, payload)
		assert(#payload <= A.MAX_PACKET_BYTES, 'page too big: ' .. #payload)
		self.sent[#self.sent + 1] = payload
	end
	function player:getPosition()
		local p = self.position
		return {x = p.x, y = p.y, z = p.z, sendMagicEffect = function() end}
	end
	function player:getHouse() return self.house end
	function player:getParty() return self.party end
	function player:getMagicLevel() return 0 end
	function player:getSkillLevel() return 10 end
	function player:addItemEx() return RETURNVALUE_NOERROR end
	function player:save() self.saves = (self.saves or 0) + 1 end
	players[guid] = player
	playerRows[guid] = {account = account, ip = player.ip}
	return player
end

local function lastProgress(player)
	local entries = {}
	for _, payload in ipairs(player.sent) do
		local data = json.decode(payload)
		if data.action == 'progress' then
			for _, entry in ipairs(data.entries) do entries[entry.id] = entry end
		end
	end
	return entries
end

-- Catalog: 24 deeds, 40 tiers, ids that never change.
assert(#D.list == 24)
local tiers = 0
for _, deed in ipairs(D.list) do tiers = tiers + #deed.targets end
assert(tiers == 40, tiers)

-- Counters and account-wide completion: an alt never earns the same tier again.
local main = makePlayer(1, 10)
local alt = makePlayer(2, 10)
for _ = 1, 9 do D.add(main, 'contractor') end
assert(configRows['achdeed_10'] == nil)
D.add(main, 'contractor')
assert(D.isDone(D.record(main), D.byKey.contractor, 1))
assert(main.messages[#main.messages]:find('Contractor I', 1, true))
assert(D.experienceTiers(main) == 1 and D.experienceTiers(alt) == 1)
for _ = 1, 10 do D.add(alt, 'contractor') end
assert(#alt.messages == 0, 'the alt does not complete the tier again')
assert(A.accountExperiencePercent(alt) == 0.1)

-- Experience of level, skill and deed milestones together stops at +6%.
local capped = makePlayer(3, 30)
configRows['achacc_30'] = string.rep('1', 40)
for index = 1, #D.list do
	for tier = 1, #D.list[index].targets do D.check(capped, D.list[index], 10 ^ 9) end
end
-- Everything there is today: 40 level/skill milestones and 17 deed tiers = +5.7%.
assert(math.abs(A.accountExperiencePercent(capped) - 5.7) < 1e-9, A.accountExperiencePercent(capped))
-- Milestones added later never pass the cap.
configRows['achacc_31'] = string.rep('1', 60)
local later = makePlayer(31, 31)
for index = 1, #D.list do D.check(later, D.list[index], 10 ^ 9) end
assert(A.accountExperiencePercent(later) == 6, A.accountExperiencePercent(later))

-- Furniture kits: to the backpack, to the depot when it is full, once per account.
local designer = makePlayer(4, 40)
D.check(designer, 'designer', 20)
assert(designer.bag[1] == 5108)
bagsFull = true
local angler = makePlayer(5, 50)
for _ = 1, 1000 do D.add(angler, 'angler') end
assert(angler.depot[1] == 5105 and #angler.bag == 0)
bagsFull = false
local angler2 = makePlayer(6, 50)
for _ = 1, 1000 do D.add(angler2, 'angler') end
assert(#angler2.bag == 0 and #angler2.depot == 0, 'one kit per account')

-- Temples, ports and Rookgaard: found by walking and by the jumps of the travel NPCs.
local traveller = makePlayer(7, 70)
D.onLogin(traveller)
D.onWalk(traveller, {x = 32369, y = 32240, z = 7}, {x = 32369, y = 32241, z = 7})
assert(D.states(traveller, true).wayfarer == 1)
D.onWalk(traveller, {x = 32369, y = 32242, z = 7}, {x = 32369, y = 32243, z = 7})
assert(D.states(traveller, true).wayfarer == 1, 'a temple counts once')
-- A boat from Thais to Venore: the next step starts at the arrival tile.
D.onWalk(traveller, {x = 32958, y = 32022, z = 7}, {x = 32959, y = 32022, z = 7})
assert(D.states(traveller, true).oldSalt == 1)
-- Walking by a port is not travelling.
D.onWalk(traveller, {x = 32959, y = 32022, z = 7}, {x = 32958, y = 32022, z = 7})
D.onWalk(traveller, {x = 32958, y = 32022, z = 7}, {x = 32957, y = 32022, z = 7})
assert(D.states(traveller, true).oldSalt == 1)
-- The oracle: from Rookgaard to a home town at level 8 with a vocation.
local rookie = makePlayer(8, 80)
rookie.level, rookie.vocation = 8, 0
D.onLogin(rookie)
D.onWalk(rookie, {x = 32100, y = 32100, z = 7}, {x = 32101, y = 32100, z = 7})
rookie.vocation = 2
D.onWalk(rookie, {x = 32369, y = 32241, z = 7}, {x = 32369, y = 32242, z = 7})
assert(D.isDone(D.record(rookie), D.byKey.rookie, 1))

-- Books: once per text, never one carried or lying in a house.
local reader = makePlayer(9, 90)
local function book(text, opts)
	opts = opts or {}
	return {
		getAttribute = function(_, key) if key == ITEM_ATTRIBUTE_WRITER then return opts.writer or '' end return text end,
		getTopParent = function() return opts.carried and reader or {} end,
		getTile = function() return {getHouse = function() return opts.house end} end,
	}
end
D.onRead(reader, book('The history of the kingdom of Tibia, volume one.'))
D.onRead(reader, book('The history of the kingdom of Tibia, volume one.'))
D.onRead(reader, book('A book carried by the player cannot be farmed.', {carried = true}))
D.onRead(reader, book('A book written by a player and left in a house.', {house = {}}))
-- A player cannot write new texts and drop them in the street to farm it.
D.onRead(reader, book('Any text a player wrote on a blank book in the street.', {writer = 'Farmer'}))
assert(D.counter(reader, 'bookworm') == 1)

-- Market: only sales to another account on another connection count.
local seller = makePlayer(11, 110, 5555)
local sameAccount = makePlayer(12, 110, 6666)
local sameIp = makePlayer(13, 130, 5555)
local buyer = makePlayer(14, 140, 7777)
D.onMarketSale(11, 12)
D.onMarketSale(11, 13)
assert(D.counter(seller, 'trader') == 0)
D.onMarketSale(11, 14)
assert(D.counter(seller, 'trader') == 1)
players[11] = nil -- offline seller: the counter is saved in player_storage
D.onMarketSale(11, 14)
assert(storageRows['11:' .. (D.PROGRESS_BASE + D.byKey.trader.index)] == 1)
players[11] = seller

-- Raids: a raid counts once; party kills count once per monster for everyone.
local function monster(raid)
	local id = math.random(1, 10 ^ 9)
	return {isMonster = function() return true end, getMaster = function() return nil end,
		getRaidName = function() return raid or '' end, getId = function() return id end}
end
local raider = makePlayer(15, 150)
D.onKill(raider, monster('thaisorcinvasion'))
D.onKill(raider, monster('thaisorcinvasion'))
D.onKill(raider, monster('carlintowerorcs'))
assert(D.states(raider, true).raidBreaker == 2)
local members = {}
for index = 1, 4 do
	local member = makePlayer(20 + index, 200 + index, 9000 + index)
	member.vocation = index + (index == 3 and 4 or 0) -- a promoted druid still counts as a druid
	members[index] = member
end
local party = {isSharedExperienceActive = function() return true end,
	getMembers = function() return {members[2], members[3], members[4]} end, getLeader = function() return members[1] end}
for _, member in ipairs(members) do member.party = party end
local target = monster()
D.onKill(members[1], target)
D.onKill(members[2], target) -- most damage of the same monster
for _, member in ipairs(members) do assert(D.counter(member, 'sharedSpoils') == 1) end
members[4].ip = members[1].ip
D.onKill(members[1], monster())
assert(D.counter(members[1], 'sharedSpoils') == 1, 'two members on one connection: no credit')

-- Rarity: rare 1, epic 2, legendary and mythic 3; only the best one is kept.
local looter = makePlayer(30, 300)
D.onLoot(looter, {getRarityInfo = function() return 4 end})
D.onLoot(looter, {getRarityInfo = function() return 2 end})
assert(D.counter(looter, 'luckyFind') == 3)
assert(D.isDone(D.record(looter), D.byKey.luckyFind, 3))

-- Old clients (no deeds = true) keep the 60 entries they accept.
main.sent = {}
A.sendProgress(main)
assert(lastProgress(main).deed_wayfarer_1 == nil and lastProgress(main).level_1)
-- Offline training counts seconds and completes at 100 hours.
local sleeper = makePlayer(40, 400)
D.add(sleeper, 'ironWill', 12 * 3600)
assert(not D.isDone(D.record(sleeper), D.byKey.ironWill, 1) and D.value(sleeper, D.byKey.ironWill, {}) == 12)
for _ = 1, 8 do D.add(sleeper, 'ironWill', 11 * 3600) end
assert(D.isDone(D.record(sleeper), D.byKey.ironWill, 1))

-- The whole catalog still fits the opcode pages.
main.sent = {}
A.onExtendedOpcode(main, A.OPCODE, json.encode({action = 'getProgress', deeds = true}))
local entries = lastProgress(main)
assert(entries.deed_contractor_1.completed and entries.deed_contractor_2.progress == 10)
assert(entries.deed_wayfarer_1 and entries.level_1 and entries.deed_angler_1.reward:find('water cask', 1, true))

print('PASS Deeds: 24 achievements, account-wide tiers, +6% cap, kits once per account, temples, ports, oracle, books, Market, raids, party and rarity')
