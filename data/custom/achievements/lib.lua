-- Persistent milestone achievements for Antigas. Storage ids are reserved in
-- the 17800 range; counters are server-owned and never accepted from clients.
AntigasAchievements = {
	OPCODE = 126,
	MAX_PACKET_BYTES = 7000,
	ENTRIES_PER_PAGE = 12,
	STORAGE = {
		STEPS = 17800,
		MONSTER_KILLS = 17801,
		DEATHS = 17802,
		PVP_KILLS = 17803,
		ATTACK_PERCENT = 17804,
		PVP_DAMAGE_PERCENT = 17805,
		DEATH_REDUCTION_PERCENT = 17806,
		SPEED = 17807,
		UNREAD = 17808,
		ACCOUNT_XP_REMAINDER = 17809,
		LEVEL_REWARD_BASE = 17820,
		SKILL_REWARD_BASE = 17840
	},
	COUNTER_MILESTONES = {
		-- +1 speed per tier, at most +5 in all (2.5 levels of natural speed).
		steps = {{100, 1}, {1000, 1}, {10000, 1}, {100000, 1}, {1000000, 1}},
		monsterKills = {{100, 1}, {1000, 1}, {10000, 1}, {100000, 1}, {1000000, 1}},
		deaths = {{1, 1}, {10, 1}, {100, 1}, {1000, 1}, {10000, 1}},
		pvpKills = {{1, 1}, {10, 1}, {100, 1}, {1000, 1}, {10000, 1}}
	},
	LEVEL_MILESTONES = {20, 50, 100, 150, 200},
	-- A PvP kill only counts against a player on another IP, and the same victim
	-- once a day: killing your own second account over and over gives nothing.
	PVP_REPEAT_SECONDS = 24 * 60 * 60,
	-- Steps only count while hunting: up to this many seconds after experience
	-- from a monster. A bot walking around for hours earns nothing.
	HUNT_WINDOW_SECONDS = 60,
	SKILL_MILESTONES = {40, 60, 80, 100, 120},
	-- Level and skill milestones count once per ACCOUNT: the first character
	-- that reaches one completes it for the whole account, and a new character
	-- cannot earn it again. Each completed milestone gives every character of
	-- the account this much extra experience from monsters, in hundredths of
	-- a percent (10 = +0.1%; all 40 milestones = +4%).
	ACCOUNT_XP_PER_MILESTONE = 10,
	ACCOUNT_XP_DENOMINATOR = 10000,
	-- Level, skill and deed (antigasDeeds.lua) experience together: at most +6%.
	ACCOUNT_XP_CAP = 600,
	ACCOUNT_CONFIG_PREFIX = 'achacc_',
}

local A = AntigasAchievements
local progressRequests, lastRequestCleanup = {}, 0
local progressSnapshotId = 0
local counterOrder = {'steps', 'monsterKills', 'deaths', 'pvpKills'}
local pvpRecent = {} -- [killer guid] = {[victim guid] = time of the last counted kill}
local huntingUntil = {} -- [player guid] = os.time() until which steps count
-- Clients that show rooms II and III (they ask with deeds = true). Older
-- clients refuse a catalog of more than 60 entries, so they never get them.
A.deedClients = A.deedClients or {}

-- Called by Player:onGainExperience for experience from monsters.
function A.onHuntExperience(player)
	huntingUntil[player:getGuid()] = os.time() + A.HUNT_WINDOW_SECONDS
end

-- Speed the step milestones give, from the tiers reached (never from an older
-- stored total, so the bigger rewards of before are trimmed to the new cap).
local function stepsSpeed(steps)
	local speed = 0
	for _, milestone in ipairs(A.COUNTER_MILESTONES.steps) do
		if steps >= milestone[1] then speed = speed + milestone[2] end
	end
	return speed
end

local function storage(player, key)
	return math.max(0, tonumber(player:getStorageValue(key)) or 0)
end

local function unlockedTier(value, milestones)
	local tier = 0
	for index, milestone in ipairs(milestones) do
		if value >= milestone[1] then tier = index else break end
	end
	return tier
end

local function notifyCompletion(player, title, reward)
	player:setStorageValue(A.STORAGE.UNREAD, storage(player, A.STORAGE.UNREAD) + 1)
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, string.format('Achievement completed: %s. Reward: %s.', title, reward))
end

-- Storage name of each counter. Walking calls this on every step, so the name
-- is looked up here instead of being rebuilt from the counter key each time.
local counterStorageName = {steps = 'STEPS', monsterKills = 'MONSTER_KILLS', deaths = 'DEATHS', pvpKills = 'PVP_KILLS'}

-- oldValue is optional: callers that already read the counter pass it along.
local function addCounterReward(player, counterKey, newValue, oldValue)
	local milestones = A.COUNTER_MILESTONES[counterKey]
	local key = A.STORAGE[counterStorageName[counterKey]]
	oldValue = oldValue or storage(player, key)
	newValue = math.max(oldValue, math.floor(tonumber(newValue) or 0))
	if newValue == oldValue then return false end
	player:setStorageValue(key, newValue)

	local oldTier, newTier = unlockedTier(oldValue, milestones), unlockedTier(newValue, milestones)
	for tier = oldTier + 1, newTier do
		local bonus = milestones[tier][2]
		if counterKey == 'steps' then
			player:setStorageValue(A.STORAGE.SPEED, storage(player, A.STORAGE.SPEED) + bonus)
			player:changeSpeed(bonus)
			notifyCompletion(player, string.format('%s steps while hunting', milestones[tier][1]), string.format('+%d speed', bonus))
		elseif counterKey == 'monsterKills' then
			player:setStorageValue(A.STORAGE.ATTACK_PERCENT, storage(player, A.STORAGE.ATTACK_PERCENT) + bonus)
			notifyCompletion(player, string.format('%s monster kills', milestones[tier][1]), string.format('+%d%% direct physical and magic damage', bonus))
		elseif counterKey == 'deaths' then
			player:setStorageValue(A.STORAGE.DEATH_REDUCTION_PERCENT, storage(player, A.STORAGE.DEATH_REDUCTION_PERCENT) + bonus)
			notifyCompletion(player, string.format('%s deaths', milestones[tier][1]), string.format('%d%% less death penalty loss', bonus))
		elseif counterKey == 'pvpKills' then
			player:setStorageValue(A.STORAGE.PVP_DAMAGE_PERCENT, storage(player, A.STORAGE.PVP_DAMAGE_PERCENT) + bonus)
			notifyCompletion(player, string.format('%s PvP kills', milestones[tier][1]), string.format('+%d%% PvP damage', bonus))
		end
	end
	return newTier > oldTier
end

local skillNames = {
	[SKILL_FIST] = 'Fist', [SKILL_CLUB] = 'Club', [SKILL_SWORD] = 'Sword', [SKILL_AXE] = 'Axe',
	[SKILL_DISTANCE] = 'Distance', [SKILL_SHIELD] = 'Shielding', [SKILL_MAGLEVEL] = 'Magic'
}
local skillOrder = {SKILL_FIST, SKILL_CLUB, SKILL_SWORD, SKILL_AXE, SKILL_DISTANCE, SKILL_SHIELD, SKILL_MAGLEVEL}
local skillPosition = {}
for position, skill in ipairs(skillOrder) do skillPosition[skill] = position end

-- Account record: one character per milestone ('1' = completed), kept in
-- server_config as "achacc_<account id>" and cached per account.
local accountRecords = {}

local function accountKey(accountId)
	return A.ACCOUNT_CONFIG_PREFIX .. accountId
end

local function accountRecord(player)
	local accountId = player.getAccountId and player:getAccountId() or 0
	if not accountId or accountId <= 0 then return nil, 0 end
	local record = accountRecords[accountId]
	if record == nil then
		record = ''
		local resultId = db.storeQuery('SELECT `value` FROM `server_config` WHERE `config` = ' .. db.escapeString(accountKey(accountId)))
		if resultId ~= false and resultId ~= nil then
			record = (result.getString(resultId, 'value') or ''):gsub('[^01]', '0')
			result.free(resultId)
		end
		accountRecords[accountId] = record
	end
	return record, accountId
end

local function milestoneSlot(skill, index)
	if skill == SKILL_LEVEL then return index end
	return #A.LEVEL_MILESTONES + (skillPosition[skill] - 1) * #A.SKILL_MILESTONES + index
end

local function slotDone(record, slot)
	return record:sub(slot, slot) == '1'
end

local function accountMilestones(record)
	local _, count = record:gsub('1', '')
	return count
end

-- Experience bonus of the account in hundredths of a percent.
local function accountExperienceUnits(player)
	local record = accountRecord(player)
	if not record then return 0 end
	local tiers = accountMilestones(record) + (AntigasDeeds and AntigasDeeds.experienceTiers(player) or 0)
	return math.min(A.ACCOUNT_XP_CAP, tiers * A.ACCOUNT_XP_PER_MILESTONE)
end

function A.accountExperiencePercent(player)
	return accountExperienceUnits(player) / 100
end

local function rewardLabel()
	return string.format('+%g%% XP, whole account', A.ACCOUNT_XP_PER_MILESTONE / 100)
end

-- Extra experience of the completed account milestones, with the fraction
-- carried over between kills like the Bestiary bonus.
function A.applyExperienceBonus(player, amount)
	local units = accountExperienceUnits(player)
	if units <= 0 or amount <= 0 then return 0 end
	local denominator = A.ACCOUNT_XP_DENOMINATOR
	local remainder = math.max(0, math.min(denominator - 1, storage(player, A.STORAGE.ACCOUNT_XP_REMAINDER)))
	local numerator = math.floor(amount * units + remainder + 1e-9)
	local extra = math.floor(numerator / denominator)
	player:setStorageValue(A.STORAGE.ACCOUNT_XP_REMAINDER, numerator - extra * denominator)
	return extra
end

local function checkAdvanceRewards(player, skill, newLevel)
	if skill ~= SKILL_LEVEL and not skillPosition[skill] then return false end
	local record, accountId = accountRecord(player)
	if not record then return false end
	local milestones = skill == SKILL_LEVEL and A.LEVEL_MILESTONES or A.SKILL_MILESTONES
	local completed = {}
	for index, threshold in ipairs(milestones) do
		local slot = milestoneSlot(skill, index)
		if newLevel >= threshold and not slotDone(record, slot) then
			if #record < slot then record = record .. string.rep('0', slot - #record) end
			record = record:sub(1, slot - 1) .. '1' .. record:sub(slot + 1)
			completed[#completed + 1] = threshold
		end
	end
	if #completed == 0 then return false end
	-- Saved before announcing: a crash never shows a reward that is not kept.
	accountRecords[accountId] = record
	db.query(string.format("INSERT INTO `server_config` (`config`, `value`) VALUES (%s, %s) ON DUPLICATE KEY UPDATE `value` = %s",
		db.escapeString(accountKey(accountId)), db.escapeString(record), db.escapeString(record)))
	for _, threshold in ipairs(completed) do
		local title = skill == SKILL_LEVEL and string.format('Level %d', threshold)
			or string.format('%s level %d', skillNames[skill], threshold)
		notifyCompletion(player, title, rewardLabel())
	end
	return true
end

function A.grantPendingRewards(player)
	local changed = checkAdvanceRewards(player, SKILL_LEVEL, player:getLevel())
	for _, skill in ipairs(skillOrder) do
		local current = skill == SKILL_MAGLEVEL and player:getMagicLevel() or player:getSkillLevel(skill)
		changed = checkAdvanceRewards(player, skill, current) or changed
	end
	-- The calling operation emits one snapshot after every storage is settled.
	return changed
end

function A.sendProgress(player)
	if not player or not player:isPlayer() then return end
	local milestones = {}
	local counters = {
		steps = {key=A.STORAGE.STEPS, name='Steps walked', rewards=A.COUNTER_MILESTONES.steps},
		monsterKills = {key=A.STORAGE.MONSTER_KILLS, name='Monsters defeated', rewards=A.COUNTER_MILESTONES.monsterKills},
		deaths = {key=A.STORAGE.DEATHS, name='Deaths', rewards=A.COUNTER_MILESTONES.deaths},
		pvpKills = {key=A.STORAGE.PVP_KILLS, name='PvP kills', rewards=A.COUNTER_MILESTONES.pvpKills}
	}
	for _, category in ipairs(counterOrder) do
		local definition = counters[category]
		local value = storage(player, definition.key)
		for tier, reward in ipairs(definition.rewards) do
			local target = reward[1]
			milestones[#milestones + 1] = {id=category .. '_' .. tier, category=definition.name,
				title=string.format('%s: %d', definition.name, target), progress=math.min(value, target), target=target,
				completed=value >= target, ready=false, reward=category == 'steps' and string.format('+%d speed', reward[2])
					or category == 'monsterKills' and '+1% direct physical and magic damage'
					or category == 'deaths' and '1% less death penalty loss' or '+1% PvP damage'}
		end
	end
	local record = accountRecord(player) or ''
	for index, target in ipairs(A.LEVEL_MILESTONES) do
		local completed = slotDone(record, milestoneSlot(SKILL_LEVEL, index))
		milestones[#milestones + 1] = {id='level_' .. index, category='Character level',
			title=string.format('Reach level %d', target), progress=completed and target or math.min(player:getLevel(), target), target=target,
			completed=completed, ready=false, reward=rewardLabel()}
	end
	for _, skill in ipairs(skillOrder) do
		local name = skillNames[skill]
		local current = skill == SKILL_MAGLEVEL and player:getMagicLevel() or player:getSkillLevel(skill)
		for index, target in ipairs(A.SKILL_MILESTONES) do
			local completed = slotDone(record, milestoneSlot(skill, index))
			milestones[#milestones + 1] = {id='skill_' .. skill .. '_' .. index, category=name .. ' skill',
				title=string.format('Reach %s %s %d', name:lower(), skill == SKILL_MAGLEVEL and 'level' or 'skill', target),
				progress=completed and target or math.min(current, target), target=target,
				completed=completed, ready=false, reward=rewardLabel()}
		end
	end
	if AntigasDeeds and A.deedClients[player:getGuid()] then
		for _, entry in ipairs(AntigasDeeds.entries(player)) do milestones[#milestones + 1] = entry end
	end
	-- NetworkMessage.addString rejects strings above 8192 bytes. A complete
	-- catalog exceeds that limit, so send bounded pages from one snapshot.
	progressSnapshotId = progressSnapshotId % 2147483647 + 1
	local pages = math.ceil(#milestones / A.ENTRIES_PER_PAGE)
	local packets = {}
	local unread = storage(player, A.STORAGE.UNREAD)
	local bonuses = {speed=stepsSpeed(storage(player,A.STORAGE.STEPS)), attack=storage(player,A.STORAGE.ATTACK_PERCENT),
		pvp=storage(player,A.STORAGE.PVP_DAMAGE_PERCENT), deathReduction=storage(player,A.STORAGE.DEATH_REDUCTION_PERCENT),
		accountExperience=accountExperienceUnits(player) / 100}
	for page = 1, pages do
		local entries = {}
		local first = (page - 1) * A.ENTRIES_PER_PAGE + 1
		for index = first, math.min(first + A.ENTRIES_PER_PAGE - 1, #milestones) do
			entries[#entries + 1] = milestones[index]
		end
		local encoded = json.encode({action='progress', snapshotId=progressSnapshotId, page=page, pages=pages,
			entries=entries, unread=unread, bonuses=bonuses})
		-- Validate every page before sending any, preventing a partial snapshot
		-- or malformed opcode packet if a future catalog change grows a page.
		if #encoded > A.MAX_PACKET_BYTES then
			print('[AntigasAchievements] Progress page exceeds the safe packet size.')
			return false
		end
		packets[#packets + 1] = encoded
	end
	for _, encoded in ipairs(packets) do player:sendExtendedOpcode(A.OPCODE, encoded) end
	return true
end

function A.onWalk(player, fromPosition, toPosition)
	local dx = math.abs(toPosition.x - fromPosition.x)
	local dy = math.abs(toPosition.y - fromPosition.y)
	local dz = math.abs(toPosition.z - fromPosition.z)
	if AntigasDeeds then AntigasDeeds.onWalk(player, fromPosition, toPosition) end
	-- Adjacent tiles (including stairs) are a step; teleports and jumps are not.
	local hunting = huntingUntil[player:getGuid()]
	if not hunting or os.time() > hunting then return true end
	if dx <= 1 and dy <= 1 and dz <= 1 and dx + dy + dz > 0 then
		local steps = storage(player, A.STORAGE.STEPS)
		if addCounterReward(player, 'steps', steps + 1, steps) then A.sendProgress(player) end
	end
	return true
end

function A.onKill(killer, target)
	if not killer or not killer:isPlayer() or not target or not target:isCreature() then return true end
	local changed = false
	if target:isPlayer() then
		if killer:getId() == target:getId() then return true end
		local killerIp, targetIp = killer.getIp and killer:getIp() or 0, target.getIp and target:getIp() or 0
		if killerIp ~= 0 and killerIp == targetIp then return true end
		local now, victims = os.time(), pvpRecent[killer:getGuid()]
		local targetGuid = target.getGuid and target:getGuid() or target:getId()
		if not victims then victims = {} pvpRecent[killer:getGuid()] = victims end
		if victims[targetGuid] and now - victims[targetGuid] < A.PVP_REPEAT_SECONDS then return true end
		victims[targetGuid] = now
		local kills = storage(killer, A.STORAGE.PVP_KILLS)
		changed = addCounterReward(killer, 'pvpKills', kills + 1, kills)
	elseif target:isMonster() then
		-- Summons never count (a monster that calls them is an endless source).
		if not target:getMaster() then
			local kills = storage(killer, A.STORAGE.MONSTER_KILLS)
			changed = addCounterReward(killer, 'monsterKills', kills + 1, kills)
			if AntigasDeeds then AntigasDeeds.onKill(killer, target) end
		end
	end
	if changed then A.sendProgress(killer) end
	return true
end

function A.onDeath(player, corpse, killer, mostDamageKiller, unjustified, mostDamageUnjustified)
	if player and player:isPlayer() then
		if addCounterReward(player, 'deaths', storage(player, A.STORAGE.DEATHS) + 1) then A.sendProgress(player) end
	end
	return true
end

function A.onAdvance(player, skill, oldLevel, newLevel)
	if newLevel <= oldLevel then return true end
	if checkAdvanceRewards(player, skill, newLevel) then A.sendProgress(player) end
	return true
end

function A.onExtendedOpcode(player, opcode, buffer)
	if opcode ~= A.OPCODE or type(buffer) ~= 'string' or #buffer > 512 then return false end
	local ok, request = pcall(json.decode, buffer)
	if not ok or type(request) ~= 'table' then return false end
	if request.deeds == true then A.deedClients[player:getGuid()] = true end
	if request.action == 'getProgress' or request.action == 'claimRewards' then
		local now, guid = os.time(), player:getGuid()
		local previous = progressRequests[guid]
		if previous and now - previous < 2 then return true end
		progressRequests[guid] = now
		if now - lastRequestCleanup >= 60 then
			lastRequestCleanup = now
			for playerGuid, timestamp in pairs(progressRequests) do
				if timestamp < now - 120 then progressRequests[playerGuid] = nil end
			end
		end
		if request.action == 'claimRewards' then A.grantPendingRewards(player) end
		A.sendProgress(player)
	elseif request.action == 'markSeen' then
		if storage(player, A.STORAGE.UNREAD) > 0 then player:setStorageValue(A.STORAGE.UNREAD, 0) end
		player:sendExtendedOpcode(A.OPCODE, json.encode({action='seen'}))
	else
		return false
	end
	return true
end

function A.applySpeed(player)
	-- The previous kill/death counter already persisted PvP credits and deaths.
	-- Seed those two achievements once so existing characters keep their history.
	local legacyPvPKills = storage(player, 3000)
	local legacyDeaths = storage(player, 3001)
	local changed = false
	if legacyPvPKills > storage(player, AntigasAchievements.STORAGE.PVP_KILLS) then
		changed = addCounterReward(player, 'pvpKills', legacyPvPKills) or changed
	end
	if legacyDeaths > storage(player, AntigasAchievements.STORAGE.DEATHS) then
		changed = addCounterReward(player, 'deaths', legacyDeaths) or changed
	end
	-- Speed of the steps, recomputed with the current cap (+1 per tier).
	local speed = stepsSpeed(storage(player, AntigasAchievements.STORAGE.STEPS))
	player:setStorageValue(AntigasAchievements.STORAGE.SPEED, speed)
	if speed > 0 then player:changeSpeed(speed) end
	changed = A.grantPendingRewards(player) or changed
	if AntigasDeeds then
		AntigasDeeds.checkCounters(player)
		AntigasDeeds.onLogin(player)
	end
	if changed then A.sendProgress(player) end
end

function A.onLogout(player)
	if AntigasDeeds then AntigasDeeds.onLogout(player) end
	huntingUntil[player:getGuid()] = nil
	A.deedClients[player:getGuid()] = nil
	return true
end
