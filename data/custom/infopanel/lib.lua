-- Info window of the client (game_info, extended opcode 139): what the old
-- "!" commands told in the chat (!time, !fatigue, !bounty, !frags, !uptime,
-- !serverinfo, !spells, !pz, !deathlist), now asked by the client.
--
-- Client -> server: "info" | "pz" | "emote|0/1" | "deaths|name"
-- Server -> client: JSON {action = "info", ...} | {action = "pz", seconds = n}

InfoPanel = InfoPanel or {}
local I = InfoPanel

I.OPCODE = 139
I.EMOTE_STORAGE = 30019
I.MAX_DEATHS = 25
I.lastRequest = I.lastRequest or {}

local function period(minutes)
	if minutes >= 300 and minutes < 420 then
		return "dawn"
	elseif minutes >= 420 and minutes < 1020 then
		return "day"
	elseif minutes >= 1020 and minutes < 1140 then
		return "dusk"
	end
	return "night"
end

local function murders(player)
	local now = os.time()
	local day, week, month = 0, 0, 0
	for _, timestamp in pairs(player:getMurderTimestamps()) do
		if timestamp > now - 24 * 3600 then day = day + 1 end
		if timestamp > now - 7 * 24 * 3600 then week = week + 1 end
		if timestamp > now - 30 * 24 * 3600 then month = month + 1 end
	end
	local n = configManager.getNumber
	return {
		day = day, week = week, month = month,
		red = {n(configKeys.KILLS_DAY_RED_SKULL), n(configKeys.KILLS_WEEK_RED_SKULL), n(configKeys.KILLS_MONTH_RED_SKULL)},
		ban = {n(configKeys.KILLS_DAY_BANISHMENT), n(configKeys.KILLS_WEEK_BANISHMENT), n(configKeys.KILLS_MONTH_BANISHMENT)},
	}
end

function I.pzSeconds(player)
	local condition = player:isPzLocked() and player:getCondition(CONDITION_INFIGHT, CONDITIONID_DEFAULT)
	if not condition then
		return 0
	end
	return math.max(0, math.floor(condition:getEndTime() / 1000) - os.time())
end

function I.info(player)
	local minutes = getWorldTime()
	local top = {}
	for _, entry in ipairs(getTopBounties(10)) do
		top[#top + 1] = {name = entry.name, level = entry.level, gold = entry.gold}
	end
	local fatigue = {}
	for _, entry in ipairs(player:getHuntFatigueList()) do
		fatigue[#fatigue + 1] = {name = entry.name, percent = entry.percent}
	end
	local n = configManager.getNumber
	return {
		action = "info",
		time = getFormattedWorldTime(), minutes = minutes, period = period(minutes),
		huntNight = isHuntNight() and true or false, huntPercent = HUNT_NIGHT_EXP_PERCENT,
		uptime = getWorldUpTime(),
		rates = {exp = Game.getExperienceStage(player:getLevel()), skill = n(configKeys.RATE_SKILL),
			magic = n(configKeys.RATE_MAGIC), loot = n(configKeys.RATE_LOOT)},
		frags = Game.getWorldType() ~= WORLD_TYPE_PVP_ENFORCED and murders(player) or nil,
		bounty = player:getBounty(), top = top, fatigue = fatigue,
		emote = player:getStorageValue(I.EMOTE_STORAGE) == 1,
		pz = I.pzSeconds(player),
	}
end

local function getArticle(str)
	return str:find("[AaEeIiOoUuYy]") == 1 and "an" or "a"
end

function I.deaths(player, name)
	local resultId = db.storeQuery("SELECT `id`, `name` FROM `players` WHERE `name` = " .. db.escapeString(name))
	if resultId == false then
		player:sendCancelMessage("A player with that name does not exist.")
		return
	end
	local guid = result.getDataInt(resultId, "id")
	local realName = result.getDataString(resultId, "name")
	result.free(resultId)

	local lines = {}
	resultId = db.storeQuery("SELECT `time`, `level`, `killed_by`, `is_player` FROM `player_deaths` WHERE `player_id` = " .. guid .. " ORDER BY `time` DESC LIMIT " .. I.MAX_DEATHS)
	if resultId ~= false then
		repeat
			local killer = result.getDataString(resultId, "killed_by")
			if result.getDataInt(resultId, "is_player") == 0 then
				killer = getArticle(killer) .. " " .. killer:lower()
			end
			lines[#lines + 1] = string.format("%s  Level %d, by %s.", os.date("%d %b %Y %H:%M", result.getDataInt(resultId, "time")),
				result.getDataInt(resultId, "level"), killer)
		until not result.next(resultId)
		result.free(resultId)
	end
	if #lines == 0 then
		lines[1] = "No deaths."
	end
	player:popupFYI("Deaths of " .. realName .. "\n\n" .. table.concat(lines, "\n"))
end

local function send(player, data)
	player:sendExtendedOpcode(I.OPCODE, json.encode(data))
end

function I.onExtendedOpcode(player, opcode, buffer)
	if opcode ~= I.OPCODE or type(buffer) ~= "string" or #buffer > 64 then
		return
	end
	local action, param = buffer:match("^(%a+)|?(.*)$")
	if action == "pz" then
		send(player, {action = "pz", seconds = I.pzSeconds(player)})
		return
	end
	-- The rest reads the database or builds lists: once a second at most.
	local guid, now = player:getGuid(), os.time()
	if I.lastRequest[guid] and now - I.lastRequest[guid] < 1 then
		return
	end
	I.lastRequest[guid] = now
	if action == "info" then
		send(player, I.info(player))
	elseif action == "emote" then
		player:setStorageValue(I.EMOTE_STORAGE, param == "1" and 1 or 0)
		send(player, I.info(player))
	elseif action == "deaths" and param ~= "" then
		I.deaths(player, param)
	end
end
