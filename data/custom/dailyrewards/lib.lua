-- Daily rewards: a reward board hangs in every depot, next to the task board.
-- Every day it has three seals. Bronze: come to the board. Silver: earn
-- experience hunting. Gold: finish one task of the task board. Each seal pays
-- its reward when claimed at the board, and a day with the three seals claimed
-- counts for the weekly chest (7 days, not necessarily in a row).
-- Each seal pays once a day per IP: other characters (and accounts) on the same
-- connection see it as claimed, so extra accounts cannot farm the board.
-- Client module game_dailyrewards.
DailyRewards = {
	OPCODE = 142,
	ACTION_ID = 47140,
	REACH = 3, -- tiles from a board to claim
	BURST = 4, -- client requests answered per character per second
	WEEK_DAYS = 7,
	GLOW_EFFECT = CONST_ME_MAGIC_GREEN, -- only shown to who has a seal to claim
	GLOW_INTERVAL_MS = 3000,
	STORAGE = {DAY = 17920, XP = 17921, CLAIMED = 17922, WEEK = 17923},
	BOARD_NORTH = 5367, -- drawn by tools/generate/generate-wall-boards.py
	BOARD_WEST = 5368,
	SIGN = 2012, -- where there is no wall to hang a board
	boards = {
		{town = "Thais", position = Position(32347, 32217, 7), item = 5367},
		{town = "Carlin", position = Position(32331, 31783, 7), item = 5368},
		{town = "Kazordoon", position = Position(32654, 31903, 8), item = 5367},
		{town = "Ab'Dendriel", position = Position(32684, 31682, 7), item = 2012},
		{town = "Venore", position = Position(32914, 32071, 7), item = 5368},
		{town = "Venore", position = Position(33017, 32045, 7), item = 5367},
		{town = "Edron", position = Position(33160, 31809, 8), item = 5368},
		{town = "Darashia", position = Position(33204, 32462, 8), item = 5368},
		{town = "Ankrahmun", position = Position(33124, 32836, 7), item = 5367},
		{town = "Port Hope", position = Position(32625, 32736, 7), item = 5367},
	},
	-- Experience from monsters that fills the silver seal, per level range of the task board.
	experience = {2000, 20000, 60000, 150000},
	-- Rewards per level range (Novice, Adept, Expert, Master): {item id, amount[, kind]}.
	-- kind "fluid": that many vials of the fluid in `fluid`; "charges": one rune with that many charges.
	seals = {
		{name = "Bronze seal", task = "Come to a reward board", rewards = {
			{{3031, 30}, {3725, 3}},
			{{3031, 50}, {3725, 5}},
			{{3031, 100}, {3725, 10}},
			{{3035, 2}, {3725, 15}},
		}},
		{name = "Silver seal", task = "Earn %s experience hunting", rewards = {
			{{2874, 1, "fluid", fluid = 10}, {3031, 50}},
			{{2874, 3, "fluid", fluid = 10}, {3035, 1}},
			{{2874, 5, "fluid", fluid = 10}, {3035, 3}},
			{{2874, 8, "fluid", fluid = 10}, {3035, 5}},
		}},
		{name = "Gold seal", task = "Finish 1 task of the task board", rewards = {
			{{3160, 1, "charges"}, {3035, 1}},
			{{3160, 2, "charges"}, {3035, 3}},
			{{3160, 3, "charges"}, {3035, 5}},
			{{3160, 5, "charges"}, {3035, 10}},
		}},
	},
	-- Weekly chest: platinum coins per level range, plus a ring or amulet of the task board bonus list.
	chest = {5, 10, 20, 30},
	placed = {},
	requests = {},
	ipClaims = {}, -- [ip] = seals claimed today from that IP (cache of server_config)
	ipDay = 0,
}

local D = DailyRewards
local S = D.STORAGE
local ALL = 2 ^ #D.seals - 1

local function stored(player, key)
	return math.max(0, player:getStorageValue(key))
end

local function hasBit(mask, index)
	return math.floor(mask / 2 ^ (index - 1)) % 2 == 1
end

local function formatNumber(value)
	local text = tostring(math.floor(value)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (text:gsub("^,", ""))
end

-- The day changes with the task board (server save), so both boards turn together.
function D.dayKey()
	return TaskBoard.dayKey()
end

function D.rangeOf(player)
	return TaskBoard.rangeOf(player:getLevel())
end

function D.refresh(player)
	local day = D.dayKey()
	if stored(player, S.DAY) ~= day then
		player:setStorageValue(S.DAY, day)
		player:setStorageValue(S.XP, 0)
		player:setStorageValue(S.CLAIMED, 0)
	end
end

-- Seals already claimed today from the IP of the player, by any character.
-- Kept in server_config ("dailyip_<day>_<ip>") so a restart does not reopen them.
local function ipKey(day, ip)
	return string.format("dailyip_%d_%d", day, ip)
end

function D.ipMask(player)
	local ip = player:getIp()
	if not ip or ip == 0 then
		return 0
	end
	local day = D.dayKey()
	if D.ipDay ~= day then
		D.ipDay, D.ipClaims = day, {}
	end
	local cached = D.ipClaims[ip]
	if cached then
		return cached
	end
	local mask = 0
	local resultId = db.storeQuery("SELECT `value` FROM `server_config` WHERE `config` = " .. db.escapeString(ipKey(day, ip)))
	if resultId ~= false then
		mask = tonumber(result.getString(resultId, "value")) or 0
		result.free(resultId)
	end
	D.ipClaims[ip] = mask
	return mask
end

local function markIp(player, mask)
	local ip = player:getIp()
	if not ip or ip == 0 then
		return
	end
	local day = D.dayKey()
	if D.ipDay ~= day then
		D.ipDay, D.ipClaims = day, {}
	end
	D.ipClaims[ip] = mask
	db.query(string.format("INSERT INTO `server_config` (`config`, `value`) VALUES (%s, '%d') ON DUPLICATE KEY UPDATE `value` = '%d'",
		db.escapeString(ipKey(day, ip)), mask, mask))
end

-- Rows of past days are useless: drop them when the server starts.
function D.cleanIpClaims()
	db.query("DELETE FROM `server_config` WHERE `config` LIKE 'dailyip\\_%' AND `config` NOT LIKE "
		.. db.escapeString("dailyip\\_" .. D.dayKey() .. "\\_%"))
end

-- Seals this character cannot take today: its own claims and those of its IP.
local function takenMask(player)
	local own = stored(player, S.DAY) == D.dayKey() and stored(player, S.CLAIMED) or 0
	local ipMask = D.ipMask(player)
	local mask = 0
	for index = 1, #D.seals do
		if hasBit(own, index) or hasBit(ipMask, index) then
			mask = mask + 2 ^ (index - 1)
		end
	end
	return mask, own
end

-- Tasks paid today, read from the task board without changing it.
local function tasksToday(player)
	local T = TaskBoard.STORAGE
	if stored(player, T.DAY) ~= D.dayKey() then
		return 0
	end
	return stored(player, T.DONE)
end

-- Progress and goal of a seal: bronze is done by being at the board.
function D.progress(player, index)
	if index == 2 then
		local goal = D.experience[D.rangeOf(player)]
		local today = stored(player, S.DAY) == D.dayKey() and stored(player, S.XP) or 0
		return math.min(goal, today), goal
	elseif index == 3 then
		return math.min(1, tasksToday(player)), 1
	end
	return 1, 1
end

-- True when a seal is ready and not claimed yet. Changes nothing (used by the glow).
function D.hasClaimable(player)
	local claimed = takenMask(player)
	for index = 1, #D.seals do
		if not hasBit(claimed, index) then
			local value, goal = D.progress(player, index)
			if value >= goal then
				return true
			end
		end
	end
	return false
end

function D.onGainExperience(player, experience)
	if experience <= 0 then
		return
	end
	D.refresh(player)
	local goal = D.experience[D.rangeOf(player)]
	local before = stored(player, S.XP)
	if before >= goal then
		return
	end
	player:setStorageValue(S.XP, math.min(goal, before + experience))
	if before + experience >= goal then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Silver seal ready: claim it at a reward board in any depot.")
		D.state(player, false) -- an open reward window shows the seal at once
	end
end

local function send(player, data)
	player:sendExtendedOpcode(D.OPCODE, json.encode(data))
end

function D.state(player, open, town)
	D.refresh(player)
	local range = TaskBoard.ranges[D.rangeOf(player)]
	local claimed = takenMask(player)
	local data = {
		a = "state", open = open and 1 or 0, town = town,
		range = range.name, min = range.min, max = range.max < 9999 and range.max or 0,
		reset = TaskBoard.secondsToReset(), week = stored(player, S.WEEK), days = D.WEEK_DAYS,
		chest = D.chest[D.rangeOf(player)], seals = {},
	}
	for index, seal in ipairs(D.seals) do
		local value, goal = D.progress(player, index)
		local items = {}
		for slot, reward in ipairs(seal.rewards[D.rangeOf(player)]) do
			-- sub: what the client item needs to draw the right picture (fluid colour or amount)
			items[slot] = {id = reward[1], n = reward[2], sub = reward[3] == "fluid" and 7 or (reward[3] and 1 or reward[2]), stack = reward[3] and 0 or 1}
		end
		data.seals[index] = {
			name = seal.name, task = string.format(seal.task, formatNumber(goal)),
			value = value, goal = goal, claimed = hasBit(claimed, index) and 1 or 0, items = items,
		}
	end
	send(player, data)
end

function D.nearBoard(player)
	local from = player:getPosition()
	for _, position in ipairs(D.placed) do
		if from.z == position.z and math.abs(from.x - position.x) <= D.REACH and math.abs(from.y - position.y) <= D.REACH then
			return true
		end
	end
	return false
end

-- To the backpack; without room or capacity, to the depot of the home town.
-- Returns whether it was delivered and whether it went to the depot.
local function deliver(player, item)
	if Economy.addToBags(player, item) == RETURNVALUE_NOERROR then
		return true, false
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

local NAMES = {[3031] = "gold coin", [3035] = "platinum coin", [3725] = "brown mushroom", [2874] = "mana fluid"}

local function give(player, reward)
	local id, amount, kind = reward[1], reward[2], reward[3]
	local toDepot = false
	for _ = 1, kind == "fluid" and amount or 1 do
		local item = Game.createItem(id, kind == "fluid" and reward.fluid or amount)
		if item then
			local ok, depot = deliver(player, item)
			toDepot = toDepot or (ok and depot)
		end
	end
	if kind == "charges" then
		return "an ultimate healing rune" .. (amount > 1 and (" with " .. amount .. " charges") or ""), toDepot
	end
	return amount .. " " .. NAMES[id] .. (amount > 1 and "s" or ""), toDepot
end

local function giveChest(player)
	local range = D.rangeOf(player)
	local text, toDepot = give(player, {3035, D.chest[range]})
	local list = TaskBoard.bonus[range]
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
	if item then
		local article = item:getArticle()
		local name = (article ~= "" and article .. " " or "") .. item:getName()
		local ok, depot = TaskBoard.deliverBonus(player, item)
		if ok then
			text = text .. " and " .. name
			toDepot = toDepot or depot
		end
	end
	return text, toDepot
end

function D.claim(player, index)
	local seal = D.seals[index]
	if not seal then
		return
	end
	D.refresh(player)
	local claimed = stored(player, S.CLAIMED)
	if hasBit(claimed, index) then
		player:sendCancelMessage("You already claimed this seal today.")
		return
	end
	local ipMask = D.ipMask(player)
	if hasBit(ipMask, index) then
		player:sendCancelMessage("This seal was already claimed today by another character on your connection.")
		return
	end
	local value, goal = D.progress(player, index)
	if value < goal then
		player:sendCancelMessage("This seal is not ready yet.")
		return
	end
	if not D.nearBoard(player) then
		player:sendCancelMessage("You are too far away from the reward board.")
		return
	end
	claimed = claimed + 2 ^ (index - 1)
	player:setStorageValue(S.CLAIMED, claimed)
	markIp(player, ipMask + 2 ^ (index - 1))
	local parts, anyDepot = {}, false
	for _, reward in ipairs(seal.rewards[D.rangeOf(player)]) do
		local text, toDepot = give(player, reward)
		parts[#parts + 1] = text
		anyDepot = anyDepot or toDepot
	end
	local message = string.format("%s claimed. You received %s.", seal.name, table.concat(parts, " and "))
	local weeklyChest = false
	if claimed == ALL then
		local week = stored(player, S.WEEK) + 1
		if week >= D.WEEK_DAYS then
			week = 0
			local text, toDepot = giveChest(player)
			anyDepot = anyDepot or toDepot
			weeklyChest = true
			message = message .. " Weekly chest opened: " .. text .. "."
		else
			message = message .. string.format(" Weekly chest: %d of %d days.", week, D.WEEK_DAYS)
		end
		player:setStorageValue(S.WEEK, week)
	end
	if anyDepot then
		message = message .. " What did not fit was sent to your depot in " .. Economy.depotTown(player):getName() .. "."
	end
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, message)
	player:getPosition():sendMagicEffect(CONST_ME_MAGIC_GREEN)
	if weeklyChest and AntigasDeeds then AntigasDeeds.add(player, 'faithful') end
	-- Items and the claimed seal are saved together: a crash cannot pay twice.
	player:save()
	D.state(player, false)
end

function D.onUse(player, item)
	if not D.nearBoard(player) then
		player:sendCancelMessage("Get closer to the board.")
		return true
	end
	local position = item:getPosition()
	local town = ""
	for _, board in ipairs(D.boards) do
		if board.position == position then
			town = board.town
			break
		end
	end
	D.state(player, true, town)
	return true
end

function D.onExtendedOpcode(player, opcode, buffer)
	if opcode ~= D.OPCODE or type(buffer) ~= "string" or #buffer > 64 then
		return false
	end
	-- A few requests a second: claiming the three seals one click after the
	-- other must pay the three; a flood is dropped.
	local guid, now = player:getGuid(), os.time()
	local last = D.requests[guid]
	if last and last.at == now then
		if last.count >= D.BURST then
			return true
		end
		last.count = last.count + 1
	else
		D.requests[guid] = {at = now, count = 1}
	end
	local ok, request = pcall(json.decode, buffer)
	if not ok or type(request) ~= "table" then
		return false
	end
	if request.a == "claim" then
		D.claim(player, math.floor(tonumber(request.seal) or 0))
	elseif request.a == "sync" then
		D.state(player, false)
	else
		return false
	end
	return true
end

function D.onLogout(player)
	D.requests[player:getGuid()] = nil
end

-- The board sparkles only for the characters near it that have a seal to claim.
function D.glow()
	for _, position in ipairs(D.placed) do
		for _, spectator in ipairs(Game.getSpectators(position, false, true, 8, 8, 6, 6)) do
			if D.hasClaimable(spectator) then
				position:sendMagicEffect(D.GLOW_EFFECT, spectator)
			end
		end
	end
	addEvent(D.glow, D.GLOW_INTERVAL_MS)
end

function D.placeAll()
	D.cleanIpClaims()
	local placed = 0
	for _, board in ipairs(D.boards) do
		local item = Tile(board.position) and Game.createItem(board.item, 1, board.position)
		if item then
			item:setActionId(D.ACTION_ID)
			item:setAttribute(ITEM_ATTRIBUTE_NAME, "reward board")
			item:setAttribute(ITEM_ATTRIBUTE_DESCRIPTION, "Three seals a day, each with its reward. Use it to see your seals.")
			D.placed[#D.placed + 1] = board.position
			placed = placed + 1
		else
			print(string.format("[DailyRewards] could not place the board of %s", board.town))
		end
	end
	if placed > 0 then
		addEvent(D.glow, D.GLOW_INTERVAL_MS)
	end
	print(string.format(">> Reward boards placed: %d of %d", placed, #D.boards))
end
