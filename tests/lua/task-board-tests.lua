-- Task board: 3 tasks drawn per level range, one taken, paid on the last kill.
MESSAGE_STATUS_SMALL = 23
MESSAGE_EVENT_ADVANCE = 19
MESSAGE_INFO_DESCR = 22
CONST_ME_MAGIC_GREEN = 13
RETURNVALUE_NOERROR = 0
CONST_SLOT_BACKPACK = 3
BOUNTY_STORAGE = 17890
BOUNTY_GOLD_PER_LEVEL = 100
json = {encode = function(value) return value end, decode = function(value) return loadstring("return " .. value)() end}
function isInArray(list, value)
	for _, entry in ipairs(list) do if entry == value then return true end end
	return false
end
function Position(x, y, z) return {x = x, y = y, z = z} end
function MonsterType(name)
	return {getExperience = function() return 150 end, getOutfit = function() return {lookType = 22} end}
end
local created = {}
Game = {
	createItem = function(id) created[#created + 1] = id return {getName = function() return "ring" end, getArticle = function() return "a" end, remove = function() end} end,
	getPlayers = function() return {} end,
}
local clock = os.time({year = 2026, month = 12, day = 3, hour = 12})
local realTime = os.time
os.time = function(t) if t then return realTime(t) end return clock end

dofile("data/custom/economy/lib.lua")
dofile("data/custom/taskboard/lib.lua")
local T = TaskBoard
T.placed = {Position(100, 100, 7)}

local function makePlayer(level)
	local p = {level = level, storage = {}, bank = 0, exp = 0, sent = {}, messages = {}, position = Position(101, 101, 7), items = 0, worn = 0, depot = 0, bagFull = false}
	-- The backpack: a bonus item goes inside it, or to the depot when it is full.
	local backpack = {
		isContainer = function() return true end,
		getSize = function() return 0 end,
		addItemEx = function() if p.bagFull then return 1 end p.items = p.items + 1 return RETURNVALUE_NOERROR end,
	}
	return setmetatable(p, {__index = {
		getGuid = function(self) return 1 end,
		getLevel = function(self) return self.level end,
		getStorageValue = function(self, key) return self.storage[key] or -1 end,
		setStorageValue = function(self, key, value) self.storage[key] = value end,
		getBankBalance = function(self) return self.bank end,
		setBankBalance = function(self, value) self.bank = value end,
		addMoney = function(self, value) self.money = (self.money or 0) + value return true end,
		addExperience = function(self, value) self.exp = self.exp + value end,
		sendTextMessage = function(self, _, text) self.messages[#self.messages + 1] = text end,
		sendCancelMessage = function(self, text) self.cancel = text end,
		sendExtendedOpcode = function(self, _, data) self.sent[#self.sent + 1] = data end,
		getPosition = function(self) return setmetatable(self.position, {__index = {sendMagicEffect = function() end}}) end,
		-- Adding to the character itself would put a ring straight on the finger.
		addItemEx = function(self) self.worn = self.worn + 1 return RETURNVALUE_NOERROR end,
		getSlotItem = function(self, slot) return slot == CONST_SLOT_BACKPACK and backpack or nil end,
		getTown = function(self) return {getId = function() return 1 end, getName = function() return "Thais" end} end,
		getDepotChest = function(self) return {addItemEx = function() self.depot = self.depot + 1 return RETURNVALUE_NOERROR end} end,
		save = function(self) self.saved = (self.saved or 0) + 1 end,
		getBounty = function() return 0 end,
	}})
end
local monsterIds = 0
local function monster(name)
	monsterIds = monsterIds + 1
	local id = monsterIds
	return {getName = function() return name end, getId = function() return id end}
end
local function last(player) return player.sent[#player.sent] end

-- Level ranges.
assert(T.rangeOf(8) == 1 and T.rangeOf(19) == 1 and T.rangeOf(20) == 2 and T.rangeOf(39) == 2)
assert(T.rangeOf(40) == 3 and T.rangeOf(69) == 3 and T.rangeOf(70) == 4 and T.rangeOf(500) == 4)
for range = 1, #T.ranges do
	local count = 0
	for _, entry in ipairs(T.monsters) do if isInArray(entry.ranges, range) then count = count + 1 end end
	assert(count >= 6, "range " .. range .. " needs enough monsters to draw from")
	assert(#T.bonus[range] > 0)
end

-- The board draws 3 different tasks of the character's range.
local p = makePlayer(25)
T.state(p, true, "Thais")
local state = last(p)
assert(state.a == "state" and state.open == 1 and #state.offers == 3 and state.active == 0 and state.done == 0)
assert(state.range == "Adept" and state.min == 20 and state.max == 39)
local offers = T.offers(p)
assert(offers[1] ~= offers[2] and offers[2] ~= offers[3] and offers[1] ~= offers[3])
for _, index in ipairs(offers) do assert(isInArray(T.monsters[index].ranges, 2)) end
-- Reading the board again does not draw again.
T.state(p, true, "Thais")
local again = T.offers(p)
assert(again[1] == offers[1] and again[2] == offers[2] and again[3] == offers[3])

-- Taking needs the board nearby.
p.position = Position(200, 200, 7)
T.take(p, 2)
assert(p.storage[T.STORAGE.ACTIVE] == nil and p.cancel)
p.position = Position(102, 99, 7)
T.take(p, 2)
assert(p.storage[T.STORAGE.ACTIVE] == offers[2] and last(p).active == 2)
-- Only one task at a time.
T.take(p, 1)
assert(p.storage[T.STORAGE.ACTIVE] == offers[2])

-- Only kills of the task monster count.
local task = T.monsters[offers[2]]
T.onKill(p, monster("Rat"))
assert(p.storage[T.STORAGE.KILLS] == 0)
T.onKill(p, monster(task.name:upper()))
assert(p.storage[T.STORAGE.KILLS] == 1 and last(p).a == "kill" and last(p).kills == 1)

-- Dropping loses the progress and keeps the same 3 tasks (no reroll).
T.drop(p)
assert(p.storage[T.STORAGE.ACTIVE] == 0 and p.storage[T.STORAGE.KILLS] == 0)
local kept = T.offers(p)
assert(kept[1] == offers[1] and kept[2] == offers[2] and kept[3] == offers[3])

-- The last kill pays gold (backpack, no bank in 7.4) and experience, then 3 new tasks are drawn.
T.take(p, 2)
for _ = 1, task.kills do T.onKill(p, monster(task.name)) end
local gold, xp = T.reward(offers[2])
assert(gold == math.floor(task.kills * 150 * 0.12 / 50 + 0.5) * 50 and xp == math.max(100, math.floor(task.kills * 150 * 0.5 / 100 + 0.5) * 100))
assert(p.money == gold and p.bank == 0 and p.exp == xp and p.saved == 1)
assert(p.storage[T.STORAGE.ACTIVE] == 0 and p.storage[T.STORAGE.DONE] == 1 and p.storage[T.STORAGE.LAST] == offers[2])
local fresh = T.offers(p)
assert(#fresh == 3)
for _, index in ipairs(fresh) do assert(index ~= offers[2], "the task just done is not drawn again") end
-- More kills after the payment pay nothing.
T.onKill(p, monster(task.name))
assert(p.money == gold)

-- A monster the town guards hit (lured into town) gives no task kill.
CityGuards = {struck = {}}
function CityGuards.wasStruck(target) return CityGuards.struck[target:getId()] == true end
T.take(p, 1)
local lured = monster(T.monsters[T.offers(p)[1]].name)
CityGuards.struck[lured:getId()] = true
T.onKill(p, lured)
assert(p.storage[T.STORAGE.KILLS] == 0, "a lured monster does not count")
T.onKill(p, monster(T.monsters[T.offers(p)[1]].name))
assert(p.storage[T.STORAGE.KILLS] == 1, "a normal kill counts")
T.drop(p)
CityGuards = nil

-- Third task of the day: bonus item, then nothing more until the new day.
for round = 2, 3 do
	T.take(p, 1)
	local index = p.storage[T.STORAGE.ACTIVE]
	for _ = 1, T.monsters[index].kills do T.onKill(p, monster(T.monsters[index].name)) end
	assert(p.storage[T.STORAGE.DONE] == round)
end
assert(p.items == 1 and #created == 1, "one bonus item on the third task")
assert(p.worn == 0, "the bonus ring goes into the backpack, never straight to the ring slot")
assert(#T.offers(p) == 0 and #last(p).offers == 0)
T.take(p, 1)
assert(p.storage[T.STORAGE.ACTIVE] == 0)

-- New day at server save (06:00): counter restarts and tasks are drawn again.
clock = os.time({year = 2026, month = 12, day = 4, hour = 5, min = 59})
T.state(p, true, "Thais")
assert(#last(p).offers == 0 and last(p).reset == 60)
clock = clock + 120
T.state(p, true, "Thais")
assert(#last(p).offers == 3 and last(p).done == 0)

-- A task in progress survives the new day.
T.take(p, 3)
local running = p.storage[T.STORAGE.ACTIVE]
T.onKill(p, monster(T.monsters[running].name))
clock = clock + 86400
T.state(p, false)
assert(p.storage[T.STORAGE.ACTIVE] == running and p.storage[T.STORAGE.KILLS] == 1 and last(p).active == 3 and last(p).done == 0)

-- A task paid after the day turned (the server stays up a few minutes after
-- 06:00) counts for the new day, even if the board was not read in between.
local late = makePlayer(25)
T.state(late, true, "Thais")
T.take(late, 1)
local lateIndex = late.storage[T.STORAGE.ACTIVE]
late.storage[T.STORAGE.DONE] = 2
late.storage[T.STORAGE.KILLS] = T.monsters[lateIndex].kills - 1
clock = clock + 86400
T.onKill(late, monster(T.monsters[lateIndex].name))
assert(late.storage[T.STORAGE.DAY] == T.dayKey() and late.storage[T.STORAGE.DONE] == 1, "first task of the new day")
assert(late.items == 0, "no bonus: it was not the third task of this day")
assert(#T.offers(late) == 3)

-- With the backpack full the bonus goes to the depot.
late.bagFull = true
T.giveBonus(late)
assert(late.items == 0 and late.worn == 0 and late.depot == 1 and late.messages[#late.messages]:find("depot in Thais", 1, true))

-- Requests: bad data is refused and a few requests per second are served.
assert(T.onExtendedOpcode(p, 1, "{}") == false)
assert(T.onExtendedOpcode(p, T.OPCODE, string.rep("x", 100)) == false)
clock = clock + 1
local answered = #p.sent
for _ = 1, T.BURST + 3 do assert(T.onExtendedOpcode(p, T.OPCODE, '{a = "sync"}') == true) end
assert(#p.sent == answered + T.BURST, "a flood in the same second is dropped")
clock = clock + 1
T.onExtendedOpcode(p, T.OPCODE, '{a = "sync"}')
assert(#p.sent == answered + T.BURST + 1)

print("task-board-tests: ok")
