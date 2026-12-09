MESSAGE_EVENT_ADVANCE = 19
SKILL_FIST, SKILL_CLUB, SKILL_SWORD, SKILL_AXE = 0, 1, 2, 3
SKILL_DISTANCE, SKILL_SHIELD, SKILL_MAGLEVEL, SKILL_LEVEL = 4, 5, 7, 8
-- Existing milestone behavior for active item types remains unchanged.
ItemType = function() return {isRetired=function() return false end} end
dofile('data/lib/core/json.lua')

-- server_config in memory: the account record of level and skill milestones.
local configRows, configWrites = {}, 0
db = {
	escapeString = function(value) return "'" .. tostring(value):gsub("'", "''") .. "'" end,
	storeQuery = function(sql)
		local key = sql:match("`config` = '([^']+)'")
		return key and configRows[key] ~= nil and key or false
	end,
	query = function(sql)
		local key, value = sql:match("VALUES %('([^']+)', '([01]*)'%)")
		assert(key and value, 'unexpected query: ' .. sql)
		configRows[key] = value
		configWrites = configWrites + 1
		return true
	end
}
result = {getString = function(id) return configRows[id] end, free = function() end}

local realTime, now = os.time, 1000
os.time = function() return now end

dofile('data/custom/achievements/lib.lua')

local function makePlayer(guid)
	local player = {guid=guid, account=guid, storage={}, messages={}, sent={}, items={}, speed=0, level=1, skills={}, itemAttempts=0}
	function player:isPlayer() return true end
	function player:isCreature() return true end
	function player:getId() return self.guid + 1000 end
	function player:getGuid() return self.guid end
	function player:getAccountId() return self.account end
	function player:getStorageValue(key) return self.storage[key] or -1 end
	function player:setStorageValue(key, value) self.storage[key] = value end
	function player:sendTextMessage(kind, message)
		assert(kind == MESSAGE_EVENT_ADVANCE)
		if self.onMessage then self.onMessage(message) end
		self.messages[#self.messages + 1] = message
	end
	function player:sendExtendedOpcode(opcode, payload)
		assert(opcode == AntigasAchievements.OPCODE)
		assert(type(payload) == 'string', 'wire payloads must use the real JSON encoder')
		assert(#payload <= 7000 and #payload <= 8192, 'payload must fit NetworkMessage.addString')
		self.sent[#self.sent + 1] = payload
	end
	function player:changeSpeed(value) self.speed = self.speed + value end
	function player:addItem(itemId, count, canDropOnMap)
		assert(canDropOnMap == false, 'achievement items may never drop on the map')
		self.itemAttempts = self.itemAttempts + 1
		if self.inventoryFull or self.availableSlots == 0 then return nil end
		if self.availableSlots then self.availableSlots = self.availableSlots - 1 end
		self.items[#self.items + 1] = {id=itemId, count=count}
		return self.items[#self.items]
	end
	function player:getPosition() return self.position end
	function player:getLevel() return self.level end
	function player:getMagicLevel() return self.skills[SKILL_MAGLEVEL] or 0 end
	function player:getSkillLevel(skill) return self.skills[skill] or 0 end
	return player
end

local function readSnapshot(subject)
	assert(#subject.sent == 5, 'one operation must emit exactly one five-page snapshot')
	local entries, snapshotId = {}, nil
	for page, encoded in ipairs(subject.sent) do
		local payload = json.decode(encoded)
		assert(payload.page == page and payload.pages == 5)
		snapshotId = snapshotId or payload.snapshotId
		assert(payload.snapshotId == snapshotId, 'all pages belong to the committed operation')
		for _, entry in ipairs(payload.entries) do entries[entry.id] = entry end
	end
	return entries
end

local function request(subject, action)
	return AntigasAchievements.onExtendedOpcode(subject, AntigasAchievements.OPCODE, json.encode({action=action}))
end

local player = makePlayer(1)
local rat = {isCreature=function() return true end, isPlayer=function() return false end,
	isMonster=function() return true end, getMaster=function() return nil end}
for _ = 1, 100 do AntigasAchievements.onKill(player, rat) end
assert(player:getStorageValue(AntigasAchievements.STORAGE.MONSTER_KILLS) == 100)
assert(player:getStorageValue(AntigasAchievements.STORAGE.ATTACK_PERCENT) == 1)

local opponent = {isCreature=function() return true end, isPlayer=function() return true end, getId=function() return 2000 end}
AntigasAchievements.onKill(player, opponent)
assert(player:getStorageValue(AntigasAchievements.STORAGE.PVP_DAMAGE_PERCENT) == 1)
local pvpMessages, pvpPackets = #player.messages, #player.sent
AntigasAchievements.onKill(player, player)
AntigasAchievements.onKill(player, {isCreature=function() return true end, isPlayer=function() return true end,
	getId=function() return player:getId() end})
assert(player:getStorageValue(AntigasAchievements.STORAGE.PVP_KILLS) == 1,
	'self-inflicted deaths cannot count as PvP kills, including separate wrappers for the same creature')
assert(#player.messages == pvpMessages and #player.sent == pvpPackets)
-- Farming a second account: same IP never counts, the same victim counts once a day.
local farmer = makePlayer(77)
farmer.getIp = function() return 16777343 end
local alt = {isCreature=function() return true end, isPlayer=function() return true end,
	getId=function() return 3001 end, getGuid=function() return 3001 end, getIp=function() return 16777343 end}
for _ = 1, 5 do AntigasAchievements.onKill(farmer, alt) end
assert(farmer:getStorageValue(AntigasAchievements.STORAGE.PVP_KILLS) == -1, 'a kill on the same IP does not count')
local stranger = {isCreature=function() return true end, isPlayer=function() return true end,
	getId=function() return 3002 end, getGuid=function() return 3002 end, getIp=function() return 33554442 end}
for _ = 1, 5 do AntigasAchievements.onKill(farmer, stranger) end
assert(farmer:getStorageValue(AntigasAchievements.STORAGE.PVP_KILLS) == 1, 'the same victim counts once a day')
AntigasAchievements.onDeath(player)
assert(player:getStorageValue(AntigasAchievements.STORAGE.DEATH_REDUCTION_PERCENT) == 1)

-- Level and skill milestones are paid once per account, as an experience bonus.
AntigasAchievements.onAdvance(player, SKILL_LEVEL, 19, 20)
assert(configRows.achacc_1 == '1', 'level 20 completes the first account slot')
AntigasAchievements.onAdvance(player, SKILL_SWORD, 39, 40)
assert(configRows.achacc_1:sub(16, 16) == '1', 'sword 40 completes its slot (level 5 + fist 5 + club 5 + 1)')
AntigasAchievements.onAdvance(player, SKILL_LEVEL, 19, 20)
AntigasAchievements.onAdvance(player, SKILL_SWORD, 39, 40)
local _, doneSlots = configRows.achacc_1:gsub('1', '')
assert(doneSlots == 2 and #player.items == 0, 'milestones give no items and never complete twice')
assert(AntigasAchievements.accountExperiencePercent(player) == 0.2)
-- 2 milestones = +0.2%: 1,000 experience gives 2 more; fractions carry over.
assert(AntigasAchievements.applyExperienceBonus(player, 1000) == 2)
assert(AntigasAchievements.applyExperienceBonus(player, 250) == 0)
assert(AntigasAchievements.applyExperienceBonus(player, 250) == 1, 'the remainder of small kills adds up')
-- A new character of the same account cannot earn them again, but has the bonus.
local twin = makePlayer(50)
twin.account = 1
twin.level = 30
AntigasAchievements.onAdvance(twin, SKILL_LEVEL, 19, 30)
assert(#twin.messages == 0, 'a milestone the account already has is not announced again')
assert(AntigasAchievements.accountExperiencePercent(twin) == 0.2)
assert(AntigasAchievements.applyExperienceBonus(twin, 1000) == 2)
-- Another account starts from nothing.
local other = makePlayer(51)
assert(AntigasAchievements.accountExperiencePercent(other) == 0)
assert(AntigasAchievements.applyExperienceBonus(other, 1000) == 0)

local previous = {x=1,y=1,z=7}
-- Walking without hunting (a bot going around) counts nothing.
for step = 1, 100 do
	AntigasAchievements.onWalk(player, {x=step,y=5,z=7}, {x=step+1,y=5,z=7})
end
assert(player:getStorageValue(AntigasAchievements.STORAGE.STEPS) == -1, 'steps only count while hunting')
AntigasAchievements.onHuntExperience(player)
for step = 1, 100 do
	local destination = {x=step+1,y=1,z=7}
	AntigasAchievements.onWalk(player, previous, destination)
	previous = destination
end
assert(player:getStorageValue(AntigasAchievements.STORAGE.STEPS) == 100)
assert(player:getStorageValue(AntigasAchievements.STORAGE.SPEED) == 1)
assert(player.speed == 1)

AntigasAchievements.onWalk(player, previous, {x=1000,y=1,z=7}) -- Teleports are ignored.
AntigasAchievements.onWalk(player, {x=1000,y=1,z=7}, {x=1001,y=1,z=7})
assert(player:getStorageValue(AntigasAchievements.STORAGE.STEPS) == 101)

AntigasAchievements.onExtendedOpcode(player, AntigasAchievements.OPCODE, json.encode({action='markSeen'}))
assert(player:getStorageValue(AntigasAchievements.STORAGE.UNREAD) == 0)
assert(json.decode(player.sent[#player.sent]).action == 'seen')
player.sent = {}
AntigasAchievements.onExtendedOpcode(player, AntigasAchievements.OPCODE, json.encode({action='getProgress', steps=1000000}))
local found = false
for _, encoded in ipairs(player.sent) do
	for _, entry in ipairs(json.decode(encoded).entries) do
		if entry.id == 'monsterKills_1' then found = entry.completed and entry.progress == 100 end
	end
end
assert(found, 'achievement summary returns server-owned progress')
assert(player:getStorageValue(AntigasAchievements.STORAGE.STEPS) == 101, 'client cannot set progress')
local sentCount = #player.sent
AntigasAchievements.onExtendedOpcode(player, AntigasAchievements.OPCODE, json.encode({action='getProgress'}))
assert(#player.sent == sentCount, 'repeated queries are throttled')
assert(not AntigasAchievements.onExtendedOpcode(player, AntigasAchievements.OPCODE, '{invalid'))
assert(not AntigasAchievements.onExtendedOpcode(player, AntigasAchievements.OPCODE, string.rep('a', 513)))
assert(not AntigasAchievements.onExtendedOpcode(player, 125, '{}'))

local legacy = makePlayer(2)
legacy.storage[3000], legacy.storage[3001] = 10, 10
AntigasAchievements.applySpeed(legacy)
assert(legacy:getStorageValue(AntigasAchievements.STORAGE.PVP_KILLS) == 10)
assert(legacy:getStorageValue(AntigasAchievements.STORAGE.PVP_DAMAGE_PERCENT) == 2)
assert(legacy:getStorageValue(AntigasAchievements.STORAGE.DEATHS) == 10)
assert(legacy:getStorageValue(AntigasAchievements.STORAGE.DEATH_REDUCTION_PERCENT) == 2)
assert(#legacy.sent == 5, 'multiple legacy rewards are batched into one snapshot at login')
local messageCount = #legacy.messages
AntigasAchievements.applySpeed(legacy)
assert(#legacy.messages == messageCount, 'legacy migrations only award each milestone once')
assert(#legacy.sent == 5, 'a login without new rewards does not send redundant snapshots')

-- Reading a high-level character never completes anything; a claim (or the
-- login) completes every milestone it already reached, once, in one snapshot.
local qualified = makePlayer(10)
qualified.level = 200
for _, skill in ipairs({0,1,2,3,4,5,7}) do qualified.skills[skill] = 120 end
local writes = configWrites
assert(request(qualified, 'getProgress'))
local reading = readSnapshot(qualified)
assert(configWrites == writes and configRows.achacc_10 == nil, 'reads never write')
assert(not reading.level_5.completed and not reading.level_5.ready)
now = now + 2
qualified.sent = {}
assert(request(qualified, 'claimRewards'))
local granted = readSnapshot(qualified)
assert(configRows.achacc_10 == string.rep('1', 40), 'all 40 level and skill milestones complete')
assert(configWrites == writes + 8, 'one write per track (level + 7 skills)')
assert(qualified:getStorageValue(AntigasAchievements.STORAGE.UNREAD) == 40)
assert(granted.level_5.completed and not granted.level_5.ready and granted.skill_7_5.completed)
assert(AntigasAchievements.accountExperiencePercent(qualified) == 4, 'all 40 milestones give +4%')
assert(json.decode(qualified.sent[1]).bonuses.accountExperience == 4)
now = now + 2
qualified.sent = {}
assert(request(qualified, 'claimRewards'))
readSnapshot(qualified)
assert(configWrites == writes + 8 and qualified:getStorageValue(AntigasAchievements.STORAGE.UNREAD) == 40,
	'repeated claims change nothing')

-- Losing levels keeps the account milestones; a fresh character of the
-- account sees them completed with full progress.
local fresh = makePlayer(12)
fresh.account = 10
AntigasAchievements.applySpeed(fresh)
assert(#fresh.messages == 0)
fresh.sent = {}
assert(AntigasAchievements.sendProgress(fresh))
local inherited = readSnapshot(fresh)
assert(inherited.level_5.completed and inherited.level_5.progress == inherited.level_5.target)
assert(inherited.skill_2_5.completed)

-- The record survives a restart: a cold cache reads it from server_config.
dofile('data/custom/achievements/lib.lua')
assert(AntigasAchievements.accountExperiencePercent(fresh) == 4)

local previousSnapshotId, largestPacket = 0, 0
local function verifyCatalog(subject, expectedCompleted)
	subject.sent = {}
	assert(AntigasAchievements.sendProgress(subject))
	assert(#subject.sent == 5, 'all 60 achievements are sent in five bounded pages')
	local entries, ids, snapshotId = {}, {}, nil
	for page, encoded in ipairs(subject.sent) do
		assert(#encoded <= AntigasAchievements.MAX_PACKET_BYTES and #encoded <= 8192)
		largestPacket = math.max(largestPacket, #encoded)
		local payload = json.decode(encoded)
		assert(payload.action == 'progress' and payload.page == page and payload.pages == #subject.sent)
		assert(#payload.entries == 12, 'each page carries at most twelve entries')
		assert(type(payload.snapshotId) == 'number' and payload.snapshotId > previousSnapshotId)
		snapshotId = snapshotId or payload.snapshotId
		assert(payload.snapshotId == snapshotId, 'a response must use one coherent snapshot')
		assert(payload.unread == math.max(0, subject:getStorageValue(AntigasAchievements.STORAGE.UNREAD)))
		assert(payload.bonuses.speed >= 0 and payload.bonuses.speed <= 5, 'steps give at most +5 speed')
		for _, entry in ipairs(payload.entries) do
			assert(not ids[entry.id], 'pages cannot duplicate achievements')
			ids[entry.id] = true
			entries[#entries + 1] = entry
			assert(entry.completed == expectedCompleted)
			assert(entry.ready == false, 'initial and paid catalogs have no pending reward flags')
			assert(entry.progress >= 0 and entry.progress <= entry.target)
		end
	end
	assert(#entries == 60 and ids.steps_1 and ids.monsterKills_5 and ids.level_5 and ids.skill_7_5)
	previousSnapshotId = snapshotId
	-- This reproduces the old regression: even a new character's complete
	-- catalog exceeds the engine's 8192-byte string limit when sent at once.
	assert(#json.encode({action='progress', entries=entries}) > 8192)
end

verifyCatalog(makePlayer(3), false)
local maximum = makePlayer(4)
maximum.level = 2147483647
for _, key in pairs(AntigasAchievements.STORAGE) do maximum.storage[key] = 2147483647 end
configRows.achacc_4 = string.rep('1', 40)
for _, skill in ipairs({SKILL_FIST, SKILL_CLUB, SKILL_SWORD, SKILL_AXE, SKILL_DISTANCE, SKILL_SHIELD, SKILL_MAGLEVEL}) do
	maximum.skills[skill] = 2147483647
end
verifyCatalog(maximum, true)

local packetLimit = AntigasAchievements.MAX_PACKET_BYTES
AntigasAchievements.MAX_PACKET_BYTES = 1
maximum.sent = {}
assert(not AntigasAchievements.sendProgress(maximum) and #maximum.sent == 0,
	'an oversized future page cannot send truncated packets or a partial snapshot')
AntigasAchievements.MAX_PACKET_BYTES = packetLimit
os.time = realTime

print(string.format('PASS Achievements: account-wide level and skill milestones with XP bonus, once per account, pure reads, batched claims, cooldown, movement, PvP and real JSON catalogs (largest packet: %d bytes)', largestPacket))
