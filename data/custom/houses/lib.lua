-- Houses without "!" commands: the client gets the house list (doors, price,
-- size, beds, owned or free) and shows "Buy house" / "Leave house" on the
-- right-click menu of a house door. Extended opcode 137, plain text lines.
--
-- Client -> server: "sync" | "buy|houseId|x|y|z" | "leave|houseId"
-- Server -> client: "R|myHouseId|paidUntil|warnings" (reset), "T|townId|name",
--   chunks of "H|id|name|townId|price|weeklyRent|sqm|beds|owned|doors|entry|guildhall|owner"
--   (doors "x,y,z;x,y,z", entry "x,y,z", guildhall 0/1, owner name or empty),
--   "U|houseId|owned|owner" (one house changed), "M|myHouseId|paidUntil|warnings".

HouseMenu = HouseMenu or {}
local H = HouseMenu

H.OPCODE = 137
H.CHUNK = 8000
H.BUY_DISTANCE = 5
H.INTERVAL = 1
H.SYNC_INTERVAL = 10 -- the full list is ~70 KB: a client asking every second floods the server
H.lastSync = H.lastSync or {} -- creature id (new every login) -> time of the last full list
H.lastRequest = H.lastRequest or {}
H.ownerNames = H.ownerNames or {} -- guid -> name
H.guildhalls = H.guildhalls or nil

-- houses.xml is the only place with the guildhall flag.
local function loadGuildhalls()
	if H.guildhalls then
		return H.guildhalls
	end
	H.guildhalls = {}
	local file = io.open("data/world/houses.xml", "r")
	if file then
		for line in file:lines() do
			local id = line:match('houseid="(%d+)"')
			if id and line:find('guildhall="true"', 1, true) then
				H.guildhalls[tonumber(id)] = true
			end
		end
		file:close()
	end
	return H.guildhalls
end

-- Owner names of every owned house, one query per sync.
local function loadOwnerNames()
	local guids = {}
	for _, house in ipairs(Game.getHouses()) do
		local guid = house:getOwnerGuid()
		if guid > 0 and not H.ownerNames[guid] then
			guids[#guids + 1] = guid
		end
	end
	if #guids == 0 then
		return
	end
	local resultId = db.storeQuery("SELECT `id`, `name` FROM `players` WHERE `id` IN (" .. table.concat(guids, ",") .. ")")
	if resultId ~= false then
		repeat
			H.ownerNames[result.getDataInt(resultId, "id")] = result.getDataString(resultId, "name")
		until not result.next(resultId)
		result.free(resultId)
	end
end

function H.ownerName(house)
	local guid = house:getOwnerGuid()
	if guid <= 0 then
		return ""
	end
	return H.ownerNames[guid] or ""
end

-- "id|paidUntil|warnings" of the player's own house (0|0|0 without one).
function H.mine(player)
	local house = player:getHouse()
	if not house then
		return "0|0|0"
	end
	local paid, warnings = 0, 0
	local resultId = db.storeQuery("SELECT `paid`, `warnings` FROM `houses` WHERE `id` = " .. house:getId())
	if resultId ~= false then
		paid = result.getDataInt(resultId, "paid")
		warnings = result.getDataInt(resultId, "warnings")
		result.free(resultId)
	end
	return house:getId() .. "|" .. paid .. "|" .. warnings
end

local function clean(text)
	return (tostring(text or ""):gsub("[|;\n\r]", " "))
end

-- The price goes by the size of the house: gold per square meter (tile).
H.PRICE_PER_SQM = 400 -- about what the old price (5 months of rent) was for an average house

function H.price(house)
	return house:getTileCount() * H.PRICE_PER_SQM
end

-- Rent is charged weekly: a quarter of the monthly value (house.cpp payHouses).
function H.weeklyRent(house)
	return math.max(1, math.floor(house:getRent() / 4))
end

function H.send(player, text)
	player:sendExtendedOpcode(H.OPCODE, text)
end

function H.myHouseId(player)
	local house = player:getHouse()
	return house and house:getId() or 0
end

function H.line(house)
	local doors = {}
	for _, door in ipairs(house:getDoors() or {}) do
		local p = door:getPosition()
		doors[#doors + 1] = p.x .. "," .. p.y .. "," .. p.z
	end
	local town = house:getTown()
	local entry = house:getExitPosition()
	return table.concat({"H", house:getId(), clean(house:getName()), town and town:getId() or 0,
		H.price(house), H.weeklyRent(house), house:getTileCount(), house:getBedCount(),
		house:getOwnerGuid() > 0 and 1 or 0, table.concat(doors, ";"),
		entry.x .. "," .. entry.y .. "," .. entry.z, loadGuildhalls()[house:getId()] and 1 or 0,
		clean(H.ownerName(house))}, "|")
end

-- Towns no ship or road reaches in 7.4 (Port Hope routes are commented out in
-- the captains): their houses cannot be reached, so they are not offered.
H.HIDDEN_TOWNS = {[13] = true}

local function hidden(house)
	local town = house:getTown()
	return town and H.HIDDEN_TOWNS[town:getId()] or false
end

function H.sync(player)
	loadOwnerNames()
	H.send(player, "R|" .. H.mine(player))
	local towns = {}
	for _, town in ipairs(Game.getTowns()) do
		if not H.HIDDEN_TOWNS[town:getId()] then
			towns[#towns + 1] = "T|" .. town:getId() .. "|" .. clean(town:getName())
		end
	end
	H.send(player, table.concat(towns, "\n"))

	local chunk, size = {}, 0
	for _, house in ipairs(Game.getHouses()) do
		if hidden(house) then
			goto continue
		end
		local line = H.line(house)
		if size + #line + 1 > H.CHUNK and #chunk > 0 then
			H.send(player, table.concat(chunk, "\n"))
			chunk, size = {}, 0
		end
		chunk[#chunk + 1] = line
		size = size + #line + 1
		::continue::
	end
	if #chunk > 0 then
		H.send(player, table.concat(chunk, "\n"))
	end
end

-- Tells every online player that a house changed owner.
function H.broadcast(house)
	local guid = house:getOwnerGuid()
	if guid > 0 and not H.ownerNames[guid] then
		-- Player(number) is the creature id, not the guid: look in the online list.
		local owner
		for _, online in ipairs(Game.getPlayers()) do
			if online:getGuid() == guid then owner = online break end
		end
		if owner then
			H.ownerNames[guid] = owner:getName()
		else
			loadOwnerNames()
		end
	end
	local text = "U|" .. house:getId() .. "|" .. (guid > 0 and 1 or 0) .. "|" .. clean(H.ownerName(house))
	for _, player in ipairs(Game.getPlayers()) do
		H.send(player, text)
	end
end

local function fail(player, text)
	player:sendCancelMessage(text)
	return false
end

-- Paid with the money the player carries (Tibia 7.4 has no bank).
local function charge(player, price)
	if player:getMoney() < price then
		return false
	end
	return player:removeMoney(price)
end

local function isDoorOf(house, position)
	for _, door in ipairs(house:getDoors() or {}) do
		local p = door:getPosition()
		if p.x == position.x and p.y == position.y and p.z == position.z then
			return true
		end
	end
	return false
end

function H.buy(player, houseId, position)
	local house = House(houseId)
	if not house then
		return fail(player, "This house does not exist.")
	end
	if not isDoorOf(house, position) then
		return fail(player, "You have to use the door of the house you would like to buy.")
	end
	local here = player:getPosition()
	if here.z ~= position.z or math.max(math.abs(here.x - position.x), math.abs(here.y - position.y)) > H.BUY_DISTANCE then
		return fail(player, "Walk closer to the door first.")
	end
	if player:getPremiumDays() <= 0 then
		return fail(player, "You need a premium account.")
	end
	if house:getOwnerGuid() > 0 then
		return fail(player, "This house already has an owner.")
	end
	if player:getHouse() then
		return fail(player, "You are already the owner of a house.")
	end
	local price = H.price(house)
	if not charge(player, price) then
		return fail(player, "You do not have enough money.")
	end

	house:setOwnerGuid(player:getGuid())
	-- The purchase pays the first week: the rent is charged only from the next one.
	house:setPaidUntil(os.time() + 7 * 24 * 60 * 60)
	-- The new owner is written to the database at once; save the payment too,
	-- or a crash before the next autosave gives the house back for free.
	player:save()
	player:sendTextMessage(MESSAGE_INFO_DESCR, string.format("You bought %s for %d gold, the first week included. From next week on, the weekly rent of %d gold is taken from your depot in the town of the house.",
		house:getName(), price, H.weeklyRent(house)))
	position:sendMagicEffect(CONST_ME_MAGIC_BLUE)
	H.ownerNames[player:getGuid()] = player:getName()
	H.send(player, "M|" .. H.mine(player))
	H.broadcast(house)
	return true
end

function H.leave(player, houseId)
	local house = player:getHouse()
	if not house or house:getId() ~= houseId then
		return fail(player, "You are not the owner of this house.")
	end

	house:setOwnerGuid(0)
	-- The house items went to the depot: save both sides now. Otherwise a crash
	-- before the next autosave could leave them in the depot and in the house.
	player:save()
	saveHouses()
	player:sendTextMessage(MESSAGE_INFO_DESCR, "You left " .. house:getName() .. ". Your items are in the depot.")
	player:getPosition():sendMagicEffect(CONST_ME_POFF)
	H.send(player, "M|0|0|0")
	H.broadcast(house)
	return true
end

function H.onExtendedOpcode(player, opcode, buffer)
	if opcode ~= H.OPCODE or type(buffer) ~= "string" or #buffer > 64 then
		return
	end
	local guid, now = player:getGuid(), os.time()
	if H.lastRequest[guid] and now - H.lastRequest[guid] < H.INTERVAL then
		if buffer ~= "sync" then
			player:sendCancelMessage("Please wait a moment.")
		end
		return
	end
	H.lastRequest[guid] = now

	local parts = {}
	for part in buffer:gmatch("[^|]+") do
		parts[#parts + 1] = part
	end
	local action = parts[1]
	if action == "sync" then
		if H.lastSync[player:getId()] and now - H.lastSync[player:getId()] < H.SYNC_INTERVAL then
			return
		end
		H.lastSync[player:getId()] = now
		H.sync(player)
	elseif action == "buy" then
		local id, x, y, z = tonumber(parts[2]), tonumber(parts[3]), tonumber(parts[4]), tonumber(parts[5])
		if id and x and y and z then
			H.buy(player, id, Position(x, y, z))
		end
	elseif action == "leave" then
		local id = tonumber(parts[2])
		if id then
			H.leave(player, id)
		end
	end
end
