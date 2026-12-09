-- Global rate boost started by a GOD with /globalboost exp|skill|magic, percent, hours.
-- The percentage is added to monster experience (exp), to skill tries (skill) and
-- to mana spent for magic level (magic) until the boost ends. It is kept in the
-- server_config table, so the daily restart does not cancel a running boost.

GlobalBoost = GlobalBoost or {}
local G = GlobalBoost

G.KINDS = {exp = true, skill = true, magic = true}
G.MAX_PERCENT = 1000
G.MAX_HOURS = 24 * 30

local function configKey(kind)
	return "global_boost_" .. kind
end

local function load()
	G.cache = {}
	for kind in pairs(G.KINDS) do
		local resultId = db.storeQuery("SELECT `value` FROM `server_config` WHERE `config` = " .. db.escapeString(configKey(kind)))
		if resultId ~= false then
			local percent, untilTime = result.getDataString(resultId, "value"):match("^(%d+):(%d+)$")
			result.free(resultId)
			if percent then
				G.cache[kind] = {percent = tonumber(percent), untilTime = tonumber(untilTime)}
			end
		end
	end
end

-- Percentage currently active for a kind (0 when there is no boost).
function G.percent(kind)
	if not G.cache then
		load()
	end
	local boost = G.cache[kind]
	if not boost then
		return 0
	end
	if os.time() >= boost.untilTime then
		G.cache[kind] = nil
		return 0
	end
	return boost.percent
end

function G.set(kind, percent, untilTime)
	if not G.KINDS[kind] then
		return false
	end
	if not G.cache then
		load()
	end
	local value = string.format("%d:%d", percent, untilTime)
	if not db.query("INSERT INTO `server_config` (`config`, `value`) VALUES (" .. db.escapeString(configKey(kind)) .. ", " ..
			db.escapeString(value) .. ") ON DUPLICATE KEY UPDATE `value` = VALUES(`value`)") then
		return false
	end
	G.cache[kind] = {percent = percent, untilTime = untilTime}
	return true
end

-- Extra amount for a gain, with the fraction rounded to the nearest unit.
function G.extra(kind, amount)
	local percent = G.percent(kind)
	if percent <= 0 or amount <= 0 then
		return 0
	end
	return math.floor(amount * percent / 100 + 0.5)
end
