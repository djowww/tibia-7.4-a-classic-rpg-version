-- Daily rewards: three seals a day (visit, experience, one task) and the weekly chest.
MESSAGE_STATUS_SMALL = 23
MESSAGE_EVENT_ADVANCE = 19
MESSAGE_INFO_DESCR = 22
CONST_ME_MAGIC_GREEN = 15
CONST_ME_MAGIC_BLUE = 13
RETURNVALUE_NOERROR = 0
CONST_SLOT_BACKPACK = 3
BOUNTY_STORAGE = 17890
BOUNTY_GOLD_PER_LEVEL = 100
json = {encode = function(value) return value end, decode = function(value) return loadstring("return " .. value)() end}
function isInArray(list, value)
	for _, entry in ipairs(list) do if entry == value then return true end end
	return false
end
function Position(x, y, z) return {x = x, y = y, z = z, sendMagicEffect = function() end} end
function MonsterType(name)
	return {getExperience = function() return 150 end, getOutfit = function() return {lookType = 22} end}
end
local created = {}
Game = {
	createItem = function(id, count)
		created[#created + 1] = {id = id, count = count}
		return {id = id, count = count, getName = function() return "ring" end, getArticle = function() return "a" end, remove = function() end}
	end,
	getPlayers = function() return {} end,
}
-- server_config rows of the per-IP limit.
local configRows = {}
db = {
	escapeString = function(value) return "'" .. value .. "'" end,
	storeQuery = function(sql)
		local key = sql:match("`config` = '(.-)'")
		if key and configRows[key] then return key end
		return false
	end,
	query = function(sql)
		local key, value = sql:match("VALUES %('(.-)', '(%d+)'%)")
		if key then configRows[key] = value end
		return true
	end,
}
result = {getString = function(id) return configRows[id] end, free = function() end}
local clock = os.time({year = 2026, month = 12, day = 3, hour = 12})
local realTime = os.time
os.time = function(t) if t then return realTime(t) end return clock end

dofile("data/custom/economy/lib.lua")
dofile("data/custom/taskboard/lib.lua")
dofile("data/custom/dailyrewards/lib.lua")
local D, T = DailyRewards, TaskBoard
D.placed = {Position(100, 100, 7)}

local function makePlayer(level)
	local p = {level = level, storage = {}, sent = {}, messages = {}, position = Position(101, 101, 7), items = {}, depot = {}, full = false, saved = 0}
	return setmetatable(p, {__index = {
		getGuid = function(self) return 1 end,
		getIp = function(self) return self.ip or 0 end,
		getLevel = function(self) return self.level end,
		getStorageValue = function(self, key) return self.storage[key] or -1 end,
		setStorageValue = function(self, key, value) self.storage[key] = value end,
		getPosition = function(self) return self.position end,
		sendExtendedOpcode = function(self, opcode, data) assert(opcode == D.OPCODE) self.sent[#self.sent + 1] = data end,
		sendTextMessage = function(self, _, text) self.messages[#self.messages + 1] = text end,
		sendCancelMessage = function(self, text) self.cancel = text end,
		addItemEx = function(self, item) if self.full then return 1 end self.items[#self.items + 1] = item return RETURNVALUE_NOERROR end,
		-- The ring or amulet of the chest goes inside the backpack, not to an equipment slot.
		getSlotItem = function(self, slot)
			if slot ~= CONST_SLOT_BACKPACK then return nil end
			return {
				isContainer = function() return true end,
				getSize = function() return 0 end,
				addItemEx = function(_, item)
					if self.full then return 1 end
					self.items[#self.items + 1] = item
					self.inBackpack = (self.inBackpack or 0) + 1
					return RETURNVALUE_NOERROR
				end,
			}
		end,
		getTown = function(self) return {getId = function() return 1 end, getName = function() return "Thais" end} end,
		getDepotChest = function(self) return {addItemEx = function(_, item) self.depot[#self.depot + 1] = item return RETURNVALUE_NOERROR end} end,
		save = function(self) self.saved = self.saved + 1 end,
	}})
end
local function last(p) return p.sent[#p.sent] end
local S = D.STORAGE

-- Every range has an experience goal, rewards for the three seals and a chest.
assert(#D.experience == #T.ranges and #D.chest == #T.ranges and #D.seals == 3)
for _, seal in ipairs(D.seals) do assert(#seal.rewards == #T.ranges) end

-- Opening the board: bronze is ready, silver and gold are not.
local p = makePlayer(25)
D.onUse(p, {getPosition = function() return D.placed[1] end})
local state = last(p)
assert(state.a == "state" and state.open == 1 and state.range == "Adept" and #state.seals == 3)
assert(state.seals[1].value == 1 and state.seals[1].claimed == 0)
assert(state.seals[2].value == 0 and state.seals[2].goal == 20000 and state.seals[2].task == "Earn 20,000 experience hunting")
assert(state.seals[3].value == 0 and state.seals[3].goal == 1)
assert(D.hasClaimable(p))

-- Claiming needs the board nearby, pays once and saves.
p.position = Position(200, 200, 7)
D.claim(p, 1)
assert(#p.items == 0 and p.cancel)
p.position = Position(102, 99, 7)
D.claim(p, 1)
assert(#p.items == 2 and p.items[1].id == 3031 and p.items[1].count == 50 and p.items[2].id == 3725 and p.saved == 1)
assert(last(p).seals[1].claimed == 1 and not D.hasClaimable(p))
D.claim(p, 1)
assert(#p.items == 2, "a seal pays once a day")

-- A seal that is not ready pays nothing.
D.claim(p, 2)
D.claim(p, 3)
assert(#p.items == 2)

-- Silver: experience from hunting, capped at the goal.
D.onGainExperience(p, 15000)
assert(p.storage[S.XP] == 15000 and not D.hasClaimable(p))
D.onGainExperience(p, 9000)
assert(p.storage[S.XP] == 20000 and D.hasClaimable(p))
D.claim(p, 2)
assert(#p.items == 6, "3 mana fluids and the platinum coin")
assert(p.items[3].id == 2874 and p.items[3].count == 10 and p.items[6].id == 3035)

-- Gold: one task of the task board paid today.
p.storage[T.STORAGE.DAY] = T.dayKey() - 1
p.storage[T.STORAGE.DONE] = 2
assert(select(1, D.progress(p, 3)) == 0, "tasks of yesterday do not count")
p.storage[T.STORAGE.DAY] = T.dayKey()
assert(select(1, D.progress(p, 3)) == 1)
D.claim(p, 3)
assert(p.items[7].id == 3160 and p.items[7].count == 2, "one rune with 2 charges")
assert(p.storage[S.WEEK] == 1, "the three seals count one day for the weekly chest")

-- New day: seals and experience start again, the week count stays.
clock = clock + 86400
D.state(p, false)
assert(p.storage[S.XP] == 0 and p.storage[S.CLAIMED] == 0 and p.storage[S.WEEK] == 1)
assert(last(p).seals[3].value == 0)

-- The seventh complete day opens the chest and restarts the count.
p.storage[S.WEEK] = 6
p.storage[T.STORAGE.DAY] = T.dayKey()
D.onGainExperience(p, 20000)
local before, inBags = #p.items, p.inBackpack or 0
D.claim(p, 1) D.claim(p, 2) D.claim(p, 3)
assert(p.storage[S.WEEK] == 0)
assert(#p.items == before + 2 + 4 + 2 + 2, "the chest adds platinum and a bonus item")
assert(p.messages[#p.messages]:find("Weekly chest opened", 1, true))
-- Bags first: Player:addItemEx alone would wield coins and runes in an empty hand.
assert(p.inBackpack == inBags + 2 + 4 + 2 + 2, "the rewards and the ring or amulet of the chest go inside the backpack")

-- Without room the rewards go to the depot.
clock = clock + 86400
p.full = true
D.claim(p, 1)
assert(#p.depot == 2 and p.messages[#p.messages]:find("depot in Thais", 1, true))

-- Requests: only known actions; a few per second are served (three claims
-- clicked one after the other all answer), a flood is dropped.
assert(D.onExtendedOpcode(p, D.OPCODE, '{a = "sync"}') == true)
assert(D.onExtendedOpcode(p, 1, '{a = "sync"}') == false)
clock = clock + 1
assert(D.onExtendedOpcode(p, D.OPCODE, '{a = "other"}') == false)
clock = clock + 1
local answered = #p.sent
for _ = 1, D.BURST + 3 do assert(D.onExtendedOpcode(p, D.OPCODE, '{a = "sync"}') == true) end
assert(#p.sent == answered + D.BURST, "a flood in the same second is dropped")

-- A seal that gets ready refreshes an open reward window at once.
local hunter = makePlayer(25)
D.onGainExperience(hunter, 20000)
assert(last(hunter) and last(hunter).a == "state" and last(hunter).open == 0 and last(hunter).seals[2].value == 20000)
-- One IP, one claim per seal a day: a second character (another account on
-- the same connection) sees the seal as claimed and gets nothing.
clock = clock + 86400
local main, alt = makePlayer(25), makePlayer(25)
main.ip, alt.ip = 16777343, 16777343
D.state(main, false) D.state(alt, false)
assert(D.hasClaimable(alt))
D.claim(main, 1)
assert(#main.items == 2)
D.state(alt, false)
assert(last(alt).seals[1].claimed == 1 and not D.hasClaimable(alt), "the IP already took the bronze seal")
D.claim(alt, 1)
assert(#alt.items == 0 and alt.cancel:find("another character", 1, true))
-- It survives a restart (cache gone, read back from server_config).
D.ipClaims, D.ipDay = {}, 0
D.claim(alt, 1)
assert(#alt.items == 0)
-- Another IP is not affected, and the next day the IP can claim again.
local other = makePlayer(25)
other.ip = 33554442
D.claim(other, 1)
assert(#other.items == 2)
clock = clock + 86400
D.claim(alt, 1)
assert(#alt.items == 2, "a new day frees the seal for the IP")
print("daily-rewards-tests: ok")
