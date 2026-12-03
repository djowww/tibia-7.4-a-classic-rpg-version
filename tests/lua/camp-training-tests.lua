-- Tournament Camp: rest reserve, offline training paid at login, dummies without skill gain.
SKILL_CLUB, SKILL_SWORD, SKILL_AXE, SKILL_DISTANCE, SKILL_SHIELD, SKILL_MAGLEVEL = 1, 2, 3, 4, 5, 7
CONDITION_INFIGHT, CONDITIONID_DEFAULT, CONST_ME_POFF = 1024, -1, 3
function Position(x, y, z) return {x = x, y = y, z = z, sendMagicEffect = function() end} end
function addEvent(callback) callback() end
local spectators = {}
Game = {getSpectators = function() return spectators end}
local clock = 1000000
local realTime = os.time
os.time = function() return clock end

dofile("data/lib/custom/campTraining.lua")
local C = CampTraining
local S = C.STORAGE

local players = {}
function Player(id) return players[id] end
function Creature(id) return players[id] end

local function makePlayer(id)
	local p = {id = id, storage = {}, tries = {}, mana = 0, sent = {}, cancel = {}, position = Position(100, 100, 7), removed = false, fight = false, pz = false}
	players[id] = setmetatable(p, {__index = {
		getId = function(self) return self.id end,
		isPlayer = function() return true end,
		isMonster = function() return false end,
		getStorageValue = function(self, key) return self.storage[key] or 0 end,
		setStorageValue = function(self, key, value) self.storage[key] = value end,
		getPosition = function(self) return self.position end,
		getSkillLevel = function(self, skill) return 10 + math.floor((self.tries[skill] or 0) / 1000) end,
		getSkillPercent = function(self, skill) return math.floor(((self.tries[skill] or 0) % 1000) / 10) end,
		addSkillTries = function(self, skill, amount) self.tries[skill] = (self.tries[skill] or 0) + amount end,
		getBaseMagicLevel = function(self) return 4 end,
		getManaSpent = function(self) return self.mana end,
		addManaSpent = function(self, amount) self.mana = self.mana + amount end,
		getVocation = function() return {getRequiredManaSpent = function() return 100000 end, getManaGainTicks = function() return 3 end, getManaGainAmount = function() return 2 end} end,
		sendExtendedOpcode = function(self, opcode, text) self.sent[#self.sent + 1] = text end,
		sendCancelMessage = function(self, text) self.cancel[#self.cancel + 1] = text end,
		isPzLocked = function(self) return self.pz end,
		getCondition = function(self) return self.fight or nil end,
		removeCondition = function(self) self.fight = false end,
		getTarget = function(self) return self.target end,
		getMaster = function() return nil end,
		getDamageMap = function(self) return self.damage or {} end,
		remove = function(self) self.removed = true C.onLogout(self) end,
	}})
	return players[id]
end
local function mat(x, y) return {getPosition = function() return Position(x, y, 7) end} end
local function monster(name, master)
	return {isMonster = function() return true end, isPlayer = function() return false end, getName = function() return name end, getMaster = function() return master end, getTarget = function() return nil end}
end
local function check(condition, message) if not condition then error(message, 2) end end

-- A new character starts with the gift reserve; playing fills it at 1 for 2, capped.
local p = makePlayer(1)
C.onLogin(p)
check(C.getReserve(p) == C.START_RESERVE, "start reserve")
clock = clock + 2 * 3600
check(C.accrue(p) == C.START_RESERVE + 3600, "2 h online = 1 h of reserve")
clock = clock + 100 * 3600
check(C.accrue(p) == C.MAX_RESERVE, "reserve is capped")

-- The mat must be next to the character.
C.onUseMat(p, mat(105, 100))
check(#p.sent == 0 and #p.cancel == 1, "a far mat opens nothing")
C.onUseMat(p, mat(101, 101))
check(p.sent[1]:match("^W|43200|43200|50|10|10|10|10|4|10$"), "window line: " .. tostring(p.sent[1]))

-- Requests without a mat, with a PZ lock or with enemies around are refused.
local q = makePlayer(2)
C.onLogin(q)
check(C.startTraining(q, "sword") == false and not q.removed, "no mat, no training")
p.pz = true
check(C.startTraining(p, "sword") == false, "PZ lock blocks the rest")
p.pz, p.fight = false, true
spectators = {monster("Rat")}
check(C.startTraining(p, "sword") == false, "an enemy nearby blocks the rest")
check(C.startTraining(p, "fishing") == false, "unknown skill")

-- A player killer attacking the character (or hurting it a moment ago) blocks the rest too.
local killer = makePlayer(9)
killer.target = p
spectators = {killer}
check(C.startTraining(p, "sword") == false and not p.removed, "a player attacking blocks the rest")
killer.target = nil
p.damage = {[9] = {total = 50, ticks = clock * 1000 - 5000}}
check(C.startTraining(p, "sword") == false and not p.removed, "recent player damage blocks the rest")
p.damage = {[9] = {total = 50, ticks = clock * 1000 - 120000}}
spectators = {}
p.fight = true
check(C.isFixed({getActionId = function() return C.PROP_ACTION_ID end}) and not C.isFixed({getActionId = function() return 0 end}), "camp props are fixed")

-- Only dummies around: the fight mark is cleared and the character logs out.
spectators = {monster("Target Dummy"), monster("Rat", {})}
check(C.startTraining(p, "sword") == true and p.removed and p.fight == false, "training starts")
check(p.storage[S.SKILL] == 1 and p.storage[S.START] == clock, "choice is saved")
local reserveAtLogout = C.getReserve(p)

-- 8 hours away: 8 h trained, sword and shielding get 50% of one try every 2 s.
clock = clock + 8 * 3600
p.sent = {}
C.onLogin(p)
check(p.tries[SKILL_SWORD] == 7200 and p.tries[SKILL_SHIELD] == 7200, "tries for 8 h")
check(C.getReserve(p) == reserveAtLogout - 8 * 3600, "reserve is spent")
check(p.sent[1] == "R|28800|14400|sword|10|17|0|20|10|17|0|20", "report line: " .. tostring(p.sent[1]))
check(p.storage[S.SKILL] == 0, "training is cleared")

-- The next login pays nothing, and time offline gives no reserve.
clock = clock + 5 * 3600
p.removed = false
C.onLogout(p)
C.onLogin(p)
check(p.tries[SKILL_SWORD] == 7200, "nothing is paid twice")

-- More time away than reserve: only the reserve is trained. Magic level uses mana.
C.onUseMat(p, mat(100, 100))
check(C.startTraining(p, "magic") == true, "magic training starts")
local reserve = C.getReserve(p)
clock = clock + 40 * 3600
p.sent = {}
C.onLogin(p)
check(C.getReserve(p) == 0, "reserve ends at zero")
check(p.mana == math.floor(reserve / 3 * 2 * 0.5), "mana for the reserve only")
check(p.tries[SKILL_SHIELD] == 7200, "magic training gives no shielding")
check(p.sent[1]:match("^R|" .. reserve .. "|0|magic|4|4|0|"), "magic report: " .. tostring(p.sent[1]))

-- An empty reserve refuses the rest.
C.onUseMat(p, mat(100, 100))
p.removed = false
check(C.startTraining(p, "axe") == false and not p.removed, "empty reserve")

-- Dummies give no weapon skill, but magic level still comes from the mana spent.
p.target = monster("Sparring Dummy")
check(C.blocksSkillGain(p, SKILL_SWORD) == true and C.blocksSkillGain(p, SKILL_MAGLEVEL) == false, "dummy blocks skill")
p.target = monster("Rat")
check(C.blocksSkillGain(p, SKILL_SWORD) == false, "a rat does not")
p.target = nil
check(C.blocksSkillGain(p, SKILL_SWORD) == false, "no target")

-- A dummy reports each new hit once and heals back.
local healed = 0
local dummy = {health = 99900, getId = function() return 50 end, getMaxHealth = function() return 100000 end,
	getDamageMap = function() return {[1] = {total = 100, ticks = 1}} end}
dummy.getHealth = function(self) return self.health end
dummy.addHealth = function(self, amount) healed = healed + amount self.health = self.health + amount end
p.sent = {}
C.onDummyThink(dummy)
C.onDummyThink(dummy)
check(#p.sent == 1 and p.sent[1] == "D|100|0|43200", "one report per hit: " .. tostring(p.sent[1]))
check(healed == 100 and dummy.health == 100000, "dummy heals back")

os.time = realTime
print("camp-training-tests: ok")
