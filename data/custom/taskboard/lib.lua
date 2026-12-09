-- Task board: a board in every depot. It draws 3 hunting tasks for the level
-- range of the character, who picks one. The reward (gold in the backpack and
-- experience) is paid on the last kill, and the third task of the day adds a
-- bonus item. The second tab of the client window lists the bounties on
-- player killers (data/custom/bounty/lib.lua). Client module game_taskboard.
TaskBoard = {
	OPCODE = 140,
	ACTION_ID = 47120,
	REACH = 3, -- tiles from a board to take or drop a task
	DAILY_LIMIT = 3, -- tasks paid per character per day
	RESET_HOUR = 6, -- the day changes at server save
	EXP_FACTOR = 0.5, -- reward experience = kills * monster experience * factor
	GOLD_FACTOR = 0.12, -- reward gold = kills * monster experience * factor
	OFFERS = 3,
	PK_LIST = 9,
	BURST = 3, -- client requests answered per character per second
	GLOW_EFFECT = CONST_ME_MAGIC_BLUE, -- blue sparkle that marks the task board
	GLOW_INTERVAL_MS = 3000,
	STORAGE = {DAY = 17900, DONE = 17901, ACTIVE = 17902, KILLS = 17903, OFFER = 17904 --[[ 17904-17906 ]], LAST = 17907},
	-- `item` is the board hung on that wall (5365 north wall, 5366 west wall, drawn by
	-- tools/generate/generate-wall-boards.py). A blackboard the map already has there turns into it.
	-- Every board hangs on a wall of the depot hall, never behind a counter: `clear` is where
	-- the map has a blackboard behind the clerk, taken down so nobody mistakes it for the board.
	boards = {
		{town = "Thais", position = Position(32344, 32217, 7), item = 5365, clear = Position(32349, 32217, 7)},
		{town = "Carlin", position = Position(32331, 31781, 7), item = 5366, clear = Position(32331, 31784, 7)},
		{town = "Kazordoon", position = Position(32652, 31903, 8), item = 5365},
		{town = "Ab'Dendriel", position = Position(32682, 31682, 7), item = 2012},
		{town = "Venore", position = Position(32914, 32073, 7), item = 5366},
		{town = "Venore", position = Position(33019, 32045, 7), item = 5365},
		{town = "Edron", position = Position(33160, 31801, 8), item = 5366},
		{town = "Darashia", position = Position(33204, 32458, 8), item = 5366},
		{town = "Ankrahmun", position = Position(33122, 32836, 7), item = 5365},
		{town = "Port Hope", position = Position(32623, 32736, 7), item = 5365},
	},
	BOARD_ITEMS = {[2597] = true, [2598] = true, [2602] = true, [2605] = true, [2012] = true, [5365] = true, [5366] = true},
	ranges = {
		{name = "Novice", min = 1, max = 19},
		{name = "Adept", min = 20, max = 39},
		{name = "Expert", min = 40, max = 69},
		{name = "Master", min = 70, max = 9999},
	},
	-- The index is saved in the character: only add new lines at the end.
	monsters = {
		{name = "Rotworm", kills = 40, ranges = {1}},
		{name = "Troll", kills = 30, ranges = {1}},
		{name = "Orc", kills = 30, ranges = {1}},
		{name = "Orc Spearman", kills = 30, ranges = {1}},
		{name = "Orc Warrior", kills = 30, ranges = {1}},
		{name = "Skeleton", kills = 30, ranges = {1}},
		{name = "Minotaur", kills = 40, ranges = {1}},
		{name = "Dwarf", kills = 40, ranges = {1}},
		{name = "Amazon", kills = 30, ranges = {1}},
		{name = "Elf", kills = 30, ranges = {1}},
		{name = "Ghoul", kills = 40, ranges = {1, 2}},
		{name = "Dwarf Soldier", kills = 40, ranges = {1, 2}},
		{name = "Minotaur Archer", kills = 30, ranges = {1, 2}},
		{name = "Cyclops", kills = 60, ranges = {2}},
		{name = "Dwarf Guard", kills = 50, ranges = {2}},
		{name = "Orc Berserker", kills = 40, ranges = {2}},
		{name = "Minotaur Guard", kills = 40, ranges = {2}},
		{name = "Scarab", kills = 50, ranges = {2}},
		{name = "Mummy", kills = 40, ranges = {2}},
		{name = "Beholder", kills = 40, ranges = {2}},
		{name = "Elf Arcanist", kills = 40, ranges = {2}},
		{name = "Stone Golem", kills = 40, ranges = {2}},
		{name = "Gargoyle", kills = 40, ranges = {2}},
		{name = "Demon Skeleton", kills = 30, ranges = {2, 3}},
		{name = "Crypt Shambler", kills = 40, ranges = {2, 3}},
		{name = "Fire Elemental", kills = 40, ranges = {2, 3}},
		{name = "Orc Leader", kills = 30, ranges = {3}},
		{name = "Vampire", kills = 40, ranges = {3}},
		{name = "Bonebeast", kills = 40, ranges = {3}},
		{name = "Necromancer", kills = 40, ranges = {3}},
		{name = "Dragon", kills = 40, ranges = {3}},
		{name = "Ancient Scarab", kills = 30, ranges = {3, 4}},
		{name = "Giant Spider", kills = 25, ranges = {3, 4}},
		{name = "Green Djinn", kills = 40, ranges = {3}},
		{name = "Blue Djinn", kills = 40, ranges = {3}},
		{name = "Orc Warlord", kills = 20, ranges = {3, 4}},
		{name = "Lich", kills = 25, ranges = {3, 4}},
		{name = "Banshee", kills = 25, ranges = {4}},
		{name = "Hero", kills = 30, ranges = {4}},
		{name = "Black Knight", kills = 15, ranges = {4}},
		{name = "Dragon Lord", kills = 30, ranges = {4}},
		{name = "Behemoth", kills = 30, ranges = {4}},
		{name = "Warlock", kills = 20, ranges = {4}},
		{name = "Hydra", kills = 30, ranges = {4}},
		{name = "Serpent Spawn", kills = 25, ranges = {4}},
		{name = "Demon", kills = 15, ranges = {4}},
	},
	-- Bonus of the third task of the day, per level range: {item id, weight}.
	bonus = {
		{{3052, 4}, {3053, 3}, {3082, 2}, {3084, 2}},
		{{3052, 3}, {3053, 3}, {3049, 3}, {3051, 3}, {3082, 2}, {3081, 1}},
		{{3049, 3}, {3051, 3}, {3091, 2}, {3092, 2}, {3093, 2}, {3097, 2}, {3048, 2}, {3081, 2}},
		{{3048, 4}, {3081, 4}, {3051, 3}, {3091, 2}, {3092, 2}, {3093, 2}, {3057, 1}},
	},
	placed = {}, -- positions of the boards of this boot
	requests = {}, -- player guid -> {at = second, count = requests answered in it}
	byName = {}, -- lower monster name -> index in monsters
}

local T = TaskBoard
local S = T.STORAGE

for index, monster in ipairs(T.monsters) do
	T.byName[monster.name:lower()] = index
end

local function stored(player, key)
	return math.max(0, player:getStorageValue(key))
end

function T.dayKey(now)
	return tonumber(os.date("%Y%m%d", (now or os.time()) - T.RESET_HOUR * 3600))
end

function T.secondsToReset(now)
	now = now or os.time()
	local date = os.date("*t", now)
	local passed = date.hour * 3600 + date.min * 60 + date.sec - T.RESET_HOUR * 3600
	if passed < 0 then passed = passed + 86400 end
	return 86400 - passed
end

function T.rangeOf(level)
	for index, range in ipairs(T.ranges) do
		if level <= range.max then
			return index
		end
	end
	return #T.ranges
end

-- Gold and experience of a task, from the experience of the monster.
function T.reward(index)
	local monster = T.monsters[index]
	if not monster.gold then
		local monsterType = MonsterType(monster.name)
		local experience = monsterType and monsterType:getExperience() or 0
		monster.gold = math.max(50, math.floor(monster.kills * experience * T.GOLD_FACTOR / 50 + 0.5) * 50)
		monster.xp = math.max(100, math.floor(monster.kills * experience * T.EXP_FACTOR / 100 + 0.5) * 100)
	end
	return monster.gold, monster.xp
end

function T.offers(player)
	local list = {}
	for slot = 1, T.OFFERS do
		local index = stored(player, S.OFFER + slot - 1)
		if T.monsters[index] then
			list[#list + 1] = index
		end
	end
	return list
end

-- Draws 3 different tasks of the character's level range, never the one just done.
function T.draw(player)
	local range = T.rangeOf(player:getLevel())
	local last = stored(player, S.LAST)
	local pool = {}
	for index, monster in ipairs(T.monsters) do
		if index ~= last and isInArray(monster.ranges, range) then
			pool[#pool + 1] = index
		end
	end
	for slot = 1, T.OFFERS do
		local picked = 0
		if #pool > 0 then
			picked = table.remove(pool, math.random(#pool))
		end
		player:setStorageValue(S.OFFER + slot - 1, picked)
	end
end

local function clearOffers(player)
	for slot = 1, T.OFFERS do
		player:setStorageValue(S.OFFER + slot - 1, 0)
	end
end

-- New day: the counter restarts. Without a task in progress, tasks are drawn
-- whenever the character has none to pick and may still do one today.
function T.refresh(player)
	local day = T.dayKey()
	local newDay = stored(player, S.DAY) ~= day
	if newDay then
		player:setStorageValue(S.DAY, day)
		player:setStorageValue(S.DONE, 0)
	end
	if not T.monsters[stored(player, S.ACTIVE)] then
		if stored(player, S.DONE) >= T.DAILY_LIMIT then
			clearOffers(player)
		elseif newDay or #T.offers(player) == 0 then
			T.draw(player)
		end
	end
end

local function send(player, data)
	player:sendExtendedOpcode(T.OPCODE, json.encode(data))
end

local function lookOf(outfit)
	return {outfit.lookType or 0, outfit.lookHead or 0, outfit.lookBody or 0, outfit.lookLegs or 0, outfit.lookFeet or 0}
end

function T.state(player, open, town)
	T.refresh(player)
	local active = stored(player, S.ACTIVE)
	local range = T.ranges[T.rangeOf(player:getLevel())]
	local data = {
		a = "state", open = open and 1 or 0, town = town,
		range = range.name, min = range.min, max = range.max < 9999 and range.max or 0,
		offers = {}, active = 0, kills = stored(player, S.KILLS),
		done = stored(player, S.DONE), limit = T.DAILY_LIMIT, reset = T.secondsToReset(),
	}
	for slot, index in ipairs(T.offers(player)) do
		local monster = T.monsters[index]
		local gold, xp = T.reward(index)
		local monsterType = MonsterType(monster.name)
		data.offers[slot] = {
			name = monster.name, kills = monster.kills, gold = gold, xp = xp,
			look = lookOf(monsterType and monsterType:getOutfit() or {}),
		}
		if index == active then
			data.active = slot
		end
	end
	send(player, data)
end

function T.nearBoard(player)
	local from = player:getPosition()
	for _, position in ipairs(T.placed) do
		if from.z == position.z and math.abs(from.x - position.x) <= T.REACH and math.abs(from.y - position.y) <= T.REACH then
			return true
		end
	end
	return false
end

function T.take(player, slot)
	T.refresh(player)
	if T.monsters[stored(player, S.ACTIVE)] then
		player:sendCancelMessage("You already have a task.")
		return
	end
	if stored(player, S.DONE) >= T.DAILY_LIMIT then
		player:sendCancelMessage("You have done all your tasks of today.")
		return
	end
	local index = T.offers(player)[slot]
	if not index then
		return
	end
	if not T.nearBoard(player) then
		player:sendCancelMessage("You are too far away from the task board.")
		return
	end
	local monster = T.monsters[index]
	player:setStorageValue(S.ACTIVE, index)
	player:setStorageValue(S.KILLS, 0)
	player:sendTextMessage(MESSAGE_INFO_DESCR, string.format("Task taken: kill %d x %s.", monster.kills, monster.name))
	T.state(player, false)
end

function T.drop(player)
	if not T.monsters[stored(player, S.ACTIVE)] then
		return
	end
	if not T.nearBoard(player) then
		player:sendCancelMessage("You are too far away from the task board.")
		return
	end
	player:setStorageValue(S.ACTIVE, 0)
	player:setStorageValue(S.KILLS, 0)
	player:sendTextMessage(MESSAGE_INFO_DESCR, "Task dropped. Your progress was lost.")
	T.state(player, false)
end

-- A ring or amulet won goes into the backpack (or a bag inside it), never
-- straight to the ring or necklace slot: put on by the reward it would start
-- wearing out before the player noticed. Without room or capacity it goes to
-- the depot of the home town. Returns whether it was delivered and whether it
-- went to the depot.
function T.deliverBonus(player, item)
	local backpack = player:getSlotItem(CONST_SLOT_BACKPACK)
	if backpack and backpack:isContainer() then
		if backpack:addItemEx(item) == RETURNVALUE_NOERROR then
			return true, false
		end
		for index = 0, backpack:getSize() - 1 do
			local inside = backpack:getItem(index)
			if inside and inside:isContainer() and inside:addItemEx(item) == RETURNVALUE_NOERROR then
				return true, false
			end
		end
	end
	if Economy.itemToDepot(player, item) then
		return true, true
	end
	-- No depot to reach (Rookgaard, unknown town): at the feet, never lost.
	if player:addItemEx(item, true) == RETURNVALUE_NOERROR then
		return true, false
	end
	item:remove()
	return false, false
end

function T.giveBonus(player)
	local list = T.bonus[T.rangeOf(player:getLevel())]
	local total = 0
	for _, entry in ipairs(list) do total = total + entry[2] end
	local roll, itemId = math.random(total), list[1][1]
	for _, entry in ipairs(list) do
		roll = roll - entry[2]
		if roll <= 0 then
			itemId = entry[1]
			break
		end
	end
	local item = Game.createItem(itemId, 1)
	if not item then
		return
	end
	local article = item:getArticle()
	local name = (article ~= "" and article .. " " or "") .. item:getName()
	local ok, toDepot = T.deliverBonus(player, item)
	if not ok then
		return
	end
	local where = toDepot and (" It was sent to your depot in " .. Economy.depotTown(player):getName() .. ".") or ""
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format(
		"Daily bonus: %d tasks done today. You received %s.%s", T.DAILY_LIMIT, name, where))
end

function T.complete(player, index)
	local monster = T.monsters[index]
	local gold, xp = T.reward(index)
	-- The day may have turned since the board was last read (the server stays up
	-- a few minutes after 06:00): the task counts for the day it is paid in.
	local day = T.dayKey()
	if stored(player, S.DAY) ~= day then
		player:setStorageValue(S.DAY, day)
		player:setStorageValue(S.DONE, 0)
	end
	local done = stored(player, S.DONE) + 1
	player:setStorageValue(S.ACTIVE, 0)
	player:setStorageValue(S.KILLS, 0)
	player:setStorageValue(S.LAST, index)
	player:setStorageValue(S.DONE, done)
	clearOffers(player)
	player:addMoney(gold)
	player:addExperience(xp, true)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format(
		"Task paid: %s. You received %d gold and gained %d experience.", monster.name, gold, xp))
	player:getPosition():sendMagicEffect(CONST_ME_MAGIC_GREEN)
	if done == T.DAILY_LIMIT then
		T.giveBonus(player)
	end
	if AntigasDeeds then AntigasDeeds.add(player, 'contractor') end
	if done == 1 and DailyRewards then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Gold seal ready: claim it at a reward board in any depot.")
		DailyRewards.state(player, false) -- an open reward window shows the seal at once
	end
	-- Gold, experience and counters are saved together: a crash cannot pay twice.
	player:save()
	T.state(player, false)
end

function T.onKill(player, target)
	local index = stored(player, S.ACTIVE)
	local monster = T.monsters[index]
	if not monster or T.byName[target:getName():lower()] ~= index then
		return
	end
	-- A beast the town guards hit was lured into town: it does not count.
	if CityGuards and CityGuards.wasStruck(target) then
		return
	end
	local kills = stored(player, S.KILLS) + 1
	if kills >= monster.kills then
		T.complete(player, index)
		return
	end
	player:setStorageValue(S.KILLS, kills)
	player:sendTextMessage(MESSAGE_STATUS_SMALL, string.format("Task: %s %d / %d", monster.name, kills, monster.kills))
	send(player, {a = "kill", kills = kills})
end

function T.onUse(player, item)
	if not T.nearBoard(player) then
		player:sendCancelMessage("Get closer to the board.")
		return true
	end
	local position = item:getPosition()
	local town
	for _, board in ipairs(T.boards) do
		if board.position == position then
			town = board.town
			break
		end
	end
	T.state(player, true, town or "")
	return true
end

-- Wanted player killers, with their outfit for the posters.
function T.sendWanted(player)
	local list = {}
	local seen = {}
	-- Offline killers come from a shared list read at most every 30 s (bounty.lua).
	for _, row in ipairs(getStoredBounties()) do
		if not Player(row.name) then
			seen[row.name] = true
			list[#list + 1] = {name = row.name, level = row.level, gold = row.gold, online = 0, look = row.look}
		end
	end
	-- Online, the value in memory is the newest one.
	for _, online in ipairs(Game.getPlayers()) do
		local gold = online:getBounty()
		if gold > 0 and not seen[online:getName()] then
			list[#list + 1] = {name = online:getName(), level = online:getLevel(), gold = gold, online = 1, look = lookOf(online:getOutfit())}
		end
	end
	table.sort(list, function(a, b) return a.gold > b.gold end)
	while #list > T.PK_LIST do
		table.remove(list)
	end
	send(player, {a = "wanted", list = list, mine = player:getBounty(), perLevel = BOUNTY_GOLD_PER_LEVEL})
end

function T.onExtendedOpcode(player, opcode, buffer)
	if opcode ~= T.OPCODE or type(buffer) ~= "string" or #buffer > 64 then
		return false
	end
	-- A few requests a second: taking a task and opening the other tab right
	-- after it must both answer; a flood is dropped.
	local guid, now = player:getGuid(), os.time()
	local last = T.requests[guid]
	if last and last.at == now then
		if last.count >= T.BURST then
			return true
		end
		last.count = last.count + 1
	else
		T.requests[guid] = {at = now, count = 1}
	end
	local ok, request = pcall(json.decode, buffer)
	if not ok or type(request) ~= "table" then
		return false
	end
	if request.a == "take" then
		T.take(player, math.floor(tonumber(request.slot) or 0))
	elseif request.a == "drop" then
		T.drop(player)
	elseif request.a == "wanted" then
		T.sendWanted(player)
	elseif request.a == "sync" then
		T.state(player, false)
	else
		return false
	end
	return true
end

function T.onLogout(player)
	T.requests[player:getGuid()] = nil
end

function T.glow()
	for _, position in ipairs(T.placed) do
		position:sendMagicEffect(T.GLOW_EFFECT)
	end
	addEvent(T.glow, T.GLOW_INTERVAL_MS)
end

function T.placeAll()
	local placed = 0
	for _, board in ipairs(T.boards) do
		local tile = Tile(board.position)
		local item
		local behindCounter = board.clear and Tile(board.clear)
		for _, tileItem in ipairs(behindCounter and behindCounter:getItems() or {}) do
			if T.BOARD_ITEMS[tileItem:getId()] then
				tileItem:remove()
				break
			end
		end
		if tile then
			for _, tileItem in ipairs(tile:getItems() or {}) do
				if T.BOARD_ITEMS[tileItem:getId()] then
					item = tileItem
					break
				end
			end
			if item and item:getId() ~= board.item then
				item:transform(board.item)
			end
			item = item or Game.createItem(board.item, 1, board.position)
		end
		if item then
			item:setActionId(T.ACTION_ID)
			item:setAttribute(ITEM_ATTRIBUTE_NAME, "task board")
			item:setAttribute(ITEM_ATTRIBUTE_DESCRIPTION, "Hunting tasks and wanted player killers. Use it to read the board.")
			T.placed[#T.placed + 1] = board.position
			placed = placed + 1
		else
			print(string.format("[TaskBoard] could not place the board of %s", board.town))
		end
	end
	if placed > 0 then
		addEvent(T.glow, T.GLOW_INTERVAL_MS)
	end
	print(string.format(">> Task boards placed: %d of %d", placed, #T.boards))
end
