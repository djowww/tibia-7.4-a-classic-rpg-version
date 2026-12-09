-- Furniture shops: the NPCs sell light "kits" (furniture packages). A kit only
-- turns into furniture inside a house its owner (or a subowner) uses it in,
-- and it can never be dropped on the floor outside a house. Built furniture
-- keeps the kit in its action id (40000 + kit id), so it can be wrapped back
-- into the kit by the house owner (right-click "Wrap", opcode 143) and so the
-- server returns it to the owner's depot as a kit when the house changes hands
-- (House::transferToDepot). Furniture placed by the map has no such action id
-- and stays part of the house.
--
-- Client -> server (opcode 143): "wrap|x|y|z|itemId"

Furniture = Furniture or {}
local F = Furniture

F.OPCODE = 143
F.AID_BASE = 40000   -- built furniture: 40000 + kit id
F.AID_PIECE = 39999  -- extra pieces of a big furniture (the kit lives in the main piece)
F.INTERVAL = 1
F.lastRequest = F.lastRequest or {}

-- Layouts: list of variants, each a list of {dx, dy, item id}. "h" variants
-- run east (wall to the north), "v" variants run south (wall to the west).
-- Single pieces just use {{0, 0, id}}.
local function one(id) return {{tag = "h", {0, 0, id}}} end
local function pair(h1, h2, v1, v2)
	return {{tag = "h", {0, 0, h1}, {1, 0, h2}}, {tag = "v", {0, 0, v1}, {0, 1, v2}}}
end
local function grid(first, width, height)
	local layout, id = {tag = "h"}, first
	for dy = 0, height - 1 do
		for dx = 0, width - 1 do
			layout[#layout + 1] = {dx, dy, id}
			id = id + 1
		end
	end
	return {layout}
end

-- kit id -> {name = furniture name, layout = variants, floor = true for rugs,
--            wall = {vertical id, horizontal id} for hanging furniture,
--            facing = ids for a player looking north, east, south, west: the front of
--            the furniture is turned to the player (throne 2354 looks east, 2355 south,
--            2356 west, 2357 north; a locker 3497 is opened from the north, 3498 east,
--            3499 south, 3500 west - that is how the map uses them)}
F.kits = {
	[2775] = {name = "red cushioned chair", layout = one(2374)},
	[2776] = {name = "green cushioned chair", layout = one(2378)},
	[2777] = {name = "wooden chair", layout = one(2358)},
	[2778] = {name = "rocking chair", layout = one(2382)},
	[2779] = {name = "sofa chair", layout = one(2366)},
	[2780] = {name = "tusk chair", layout = one(2418)},
	[2781] = {name = "ivory chair", layout = one(2422)},
	[2782] = {name = "small table", layout = one(2319)},
	[2783] = {name = "round table", layout = one(2316)},
	[2784] = {name = "square table", layout = one(2315)},
	[2785] = {name = "big table", layout = one(2314)},
	[2786] = {name = "stone table", layout = one(2346)},
	[2787] = {name = "tusk table", layout = one(2349)},
	[2788] = {name = "bamboo table", layout = one(2351)},
	[2789] = {name = "drawers", layout = one(2433)},
	[2790] = {name = "dresser", layout = one(2441)},
	[2791] = {name = "locker", layout = one(2449)},
	[2792] = {name = "trough", layout = one(2524)},
	[2793] = {name = "barrel", layout = one(2523)},
	[2794] = {name = "trunk", layout = one(2483)},
	[2795] = {name = "bamboo drawer", layout = one(2465)},
	[2796] = {name = "birdcage", layout = one(2976)},
	[2797] = {name = "globe", layout = one(2979)},
	[2798] = {name = "table lamp", layout = one(2934)},
	[2799] = {name = "telescope", layout = one(3485)},
	[2800] = {name = "rocking horse", layout = one(2998)},
	[2801] = {name = "pendulum clock", layout = one(2445)},
	[2802] = {name = "knight statue", layout = one(2025)},
	[2803] = {name = "minotaur statue", layout = one(2029)},
	[2804] = {name = "goblin statue", layout = one(2030)},
	[2805] = {name = "large amphora", layout = one(2904)},
	[2806] = {name = "coal basin", layout = one(3510)},
	[2807] = {name = "piano", layout = one(2959)},
	[2808] = {name = "harp", layout = one(2963)},
	[2809] = {name = "trunk chair", layout = one(2426)},
	[2810] = {name = "trunk table", layout = one(2352)},
	[2811] = {name = "indoor plant", layout = one(2982)},
	-- asked for by the players' wishes list (08/12)
	[2812] = {name = "dustbin", layout = one(2526)},
	[5086] = {name = "bed", layout = {{tag = "v", {0, 0, 2487}, {0, 1, 2488}}, {tag = "h", {0, 0, 2493}, {1, 0, 2494}}}},
	[5087] = {name = "cot", layout = {{tag = "h", {0, 0, 2489}, {1, 0, 2490}}, {tag = "v", {0, 0, 2491}, {0, 1, 2492}}}},
	[5088] = {name = "red carpet", layout = grid(2572, 3, 3), floor = true},
	[5285] = {name = "oriental carpet", layout = grid(2581, 3, 2), floor = true},
	[5286] = {name = "brown bear rug", layout = grid(2587, 2, 2), floor = true},
	[5287] = {name = "polar bear rug", layout = grid(2591, 2, 2), floor = true},
	[5288] = {name = "straw mat", layout = pair(2515, 2516, 2517, 2518), floor = true},
	[5289] = {name = "grass mat", layout = pair(2511, 2512, 2513, 2514), floor = true},
	[5092] = {name = "bookcase", layout = {{tag = "h", {0, 0, 2435}, {1, 0, 2436}, {2, 0, 2437}}, {tag = "v", {0, 0, 2438}, {0, 1, 2439}, {0, 2, 2440}}}},
	[5093] = {name = "wardrobe", layout = pair(2427, 2428, 2429, 2430)},
	[5094] = {name = "bamboo wardrobe", layout = pair(2456, 2455, 2457, 2458)},
	[5095] = {name = "oven", layout = one(2535)},
	[5096] = {name = "bench", layout = pair(2370, 2371, 2372, 2373)},
	[5104] = {name = "wall lamp", wall = {2907, 2909}},
	[5105] = {name = "water cask", layout = one(2520)},
	[5106] = {name = "dragon flag", layout = one(2018)},
	[5107] = {name = "flag of Tibia", layout = one(2020)},
	[5108] = {name = "throne", facing = {2355, 2356, 2357, 2354}},
	-- asked for on 08/12 for the Store and the shops: depot, mailbox and a writable board at home
	[5109] = {name = "home depot", facing = {3499, 3500, 3497, 3498}},
	[5110] = {name = "mailbox", layout = one(3501)},
	[5111] = {name = "blackboard", wall = {2605, 2598}},
}

-- Every item a kit can build (all states of it: lit lamps, turned furniture, beds in use).
-- F.baseOf maps each state back to the id the kit builds; F.rugs are the pieces of the rugs.
F.pieces = {}
F.baseOf = {}
F.rugs = {}
do
	local extra = {[2907] = {2908}, [2909] = {2910}, [2535] = {2536}, [2487] = {2495}, [2488] = {2496},
		[2493] = {2497}, [2494] = {2498}, [2489] = {2501}, [2490] = {2502}, [2491] = {2499}, [2492] = {2500},
		-- "rotateto" and "changetarget" of data/items/items.xml: the furniture keeps its
		-- action id when it is turned or lit, so it must still offer "Wrap"
		[2374] = {2375, 2376, 2377}, [2378] = {2379, 2380, 2381}, [2358] = {2359, 2360, 2361},
		[2382] = {2383, 2384, 2385}, [2366] = {2367, 2368, 2369}, [2418] = {2419, 2420, 2421},
		[2422] = {2423, 2424, 2425}, [2346] = {2347}, [2349] = {2348}, [2351] = {2350},
		[2433] = {2431, 2432, 2434}, [2441] = {2442, 2443, 2444}, [2449] = {2450, 2451, 2452},
		[2483] = {2484, 2485, 2486}, [2465] = {2466, 2467, 2468}, [2934] = {2935},
		[3485] = {3484, 3486, 3487}, [2998] = {2997, 2999, 3000}, [2445] = {2446, 2447, 2448},
		[2025] = {2059, 2060, 2061}, [2029] = {2043, 2044, 2045}, [2030] = {2046, 2047, 2048},
		[2959] = {2960, 2961, 2962}, [2963] = {2964},
		-- others/birdcage.lua: once in a while the bird dies and the cage becomes 2975 for good
		[2976] = {2975}}
	local function add(id, rug)
		F.pieces[id] = true
		F.baseOf[id] = id
		if rug then F.rugs[id] = true end
		for _, other in ipairs(extra[id] or {}) do
			F.pieces[other] = true
			F.baseOf[other] = id
		end
	end
	for _, kit in pairs(F.kits) do
		for _, variant in ipairs(kit.layout or {}) do
			for _, piece in ipairs(variant) do add(piece[3], kit.floor) end
		end
		for _, id in ipairs(kit.wall or {}) do add(id) end
		for _, id in ipairs(kit.facing or {}) do add(id) end
	end
end

-- Stairs, ramps, holes and ladders: the floorchange movement throws whatever lands on
-- them to another floor, so neither furniture nor packages may be put there.
F.floorChange = {}
do
	local file = io.open("data/movements/movements.xml", "r")
	if file then
		for line in file:lines() do
			local id = line:match('itemid="(%d+)"[^>]*script="others/floorchange%.lua"')
			if id then F.floorChange[tonumber(id)] = true end
		end
		file:close()
	end
end

local function changesFloor(tile)
	if tile:hasFlag(TILESTATE_TELEPORT) then
		return true
	end
	local ground = tile:getGround()
	if ground and F.floorChange[ground:getId()] then
		return true
	end
	for _, item in ipairs(tile:getItems() or {}) do
		if F.floorChange[item:getId()] then
			return true
		end
	end
	return false
end

-- A dustbin destroys whatever is put on its tile (movements: others/dustbin.lua).
local function hasDustbin(tile)
	for _, item in ipairs(tile:getItems() or {}) do
		if item:getId() == 2526 then
			return true
		end
	end
	return false
end

local function isBuilt(item)
	local aid = item:getActionId()
	return aid == F.AID_PIECE or (aid > F.AID_BASE and F.kits[aid - F.AID_BASE] ~= nil)
end
F.isBuilt = isBuilt

F.occupiedBeds = {[2495] = true, [2496] = true, [2497] = true, [2498] = true, [2499] = true, [2500] = true, [2501] = true, [2502] = true}

function F.isKit(itemId)
	return F.kits[itemId] ~= nil
end

-- Owner and subowners may build and wrap furniture.
function F.canDecorate(player, house)
	if not house then
		return false
	end
	if house:getOwnerGuid() == player:getGuid() then
		return true
	end
	local list = house:getAccessList(SUBOWNER_LIST) or ""
	local name = player:getName():lower()
	for line in list:gmatch("[^\n]+") do
		if line:lower():gsub("^%s+", ""):gsub("%s+$", "") == name then
			return true
		end
	end
	return false
end

local function sameHouse(a, b)
	return a and b and a:getId() == b:getId()
end

local function hasDoor(tile)
	for _, item in ipairs(tile:getItems() or {}) do
		if ItemType(item:getId()):isDoor() then
			return true
		end
	end
	return false
end

-- Blocking furniture must leave the doors free, so nobody can lock a house up.
local function nextToDoor(position)
	for _, offset in ipairs({{0, -1}, {1, 0}, {0, 1}, {-1, 0}}) do
		local tile = Tile(Position(position.x + offset[1], position.y + offset[2], position.z))
		if tile and hasDoor(tile) then
			return true
		end
	end
	return false
end

-- tile ignoring the kit itself (it is removed before the furniture appears)
local function tileFree(tile, house, floor, kit)
	if not tile or not tile:getGround() or not sameHouse(tile:getHouse(), house) or hasDoor(tile) or changesFloor(tile) then
		return false
	end
	for _, item in ipairs(tile:getItems() or {}) do
		if item ~= kit then
			if floor then
				if item:getId() == 2526 then
					return false -- a dustbin would swallow the piece of the rug
				end
				if F.rugs[item:getId()] and isBuilt(item) then
					return false -- one rug per tile (main piece or any other piece of a rug)
				end
				if not F.pieces[item:getId()] and item:hasProperty(CONST_PROP_IMMOVABLEBLOCKSOLID) then
					-- walls, windows and pillars are tiles of the house too: no rug under them
					-- (it may lie under the furniture, of a kit or of the map)
					return false
				end
			elseif not ItemType(item:getId()):isPickupable()
					and (item:hasProperty(CONST_PROP_BLOCKSOLID) or item:hasProperty(CONST_PROP_BLOCKPATH)) then
				-- loose things (other packages, bags) never take the room of a piece of furniture
				return false
			end
		end
	end
	if not floor then
		if tile:getCreatureCount() > 0 or nextToDoor(tile:getPosition()) then
			return false
		end
	end
	return true
end

local function directionOrder(player, layout)
	local dir = player:getDirection()
	local prefer = (dir == DIRECTION_EAST or dir == DIRECTION_WEST) and "v" or "h"
	local ordered = {}
	for _, variant in ipairs(layout) do
		if variant.tag == prefer then table.insert(ordered, 1, variant) else ordered[#ordered + 1] = variant end
	end
	return ordered
end

local function placeItem(position, itemId, actionId)
	local item = Game.createItem(itemId, 1, position)
	if item then
		item:setActionId(actionId)
	end
	return item
end

-- Builds the furniture of kit `kit` (an item) at `anchor`. Returns true or an error text.
function F.build(player, kit, anchor)
	local def = F.kits[kit:getId()]
	local tile = Tile(anchor)
	local house = tile and tile:getHouse()
	if not house then
		return "You can only unwrap furniture inside a house."
	end
	if not F.canDecorate(player, house) then
		return "You can only unwrap furniture in your own house."
	end
	local mainAid = F.AID_BASE + kit:getId()

	if def.wall then
		-- hang on the wall west (vertical wall) or north (horizontal wall) of the kit
		local options = {
			{Position(anchor.x - 1, anchor.y, anchor.z), CONST_PROP_ISVERTICAL, def.wall[1]},
			{Position(anchor.x, anchor.y - 1, anchor.z), CONST_PROP_ISHORIZONTAL, def.wall[2]},
		}
		for _, option in ipairs(options) do
			local wallTile = Tile(option[1])
			local other = wallTile and wallTile:getHouse()
			if wallTile and (not other or sameHouse(other, house)) and wallTile:hasFlag(TILESTATE_SUPPORTS_HANGABLE) then
				local fits = false
				for _, item in ipairs(wallTile:getItems() or {}) do
					if item:hasProperty(option[2]) then fits = true end
				end
				local ground = wallTile:getGround()
				if ground and ground:hasProperty(option[2]) then fits = true end
				local busy = false
				for _, item in ipairs(wallTile:getItems() or {}) do
					if F.pieces[item:getId()] or ItemType(item:getId()):isHangable() then busy = true end
				end
				if fits and not busy then
					kit:remove()
					placeItem(option[1], option[3], mainAid)
					return true
				end
			end
		end
		return "Put the package on the floor right next to a free wall (to its west or north) to hang the " .. def.name .. "."
	end

	local layout = def.layout
	if def.facing then
		local dir = player:getDirection() -- 0 north, 1 east, 2 south, 3 west
		layout = {{tag = "h", {0, 0, def.facing[dir + 1] or def.facing[1]}}}
	end

	for _, variant in ipairs(directionOrder(player, layout)) do
		local fits = true
		for _, piece in ipairs(variant) do
			if not tileFree(Tile(Position(anchor.x + piece[1], anchor.y + piece[2], anchor.z)), house, def.floor, kit) then
				fits = false
				break
			end
		end
		if fits then
			kit:remove()
			for index, piece in ipairs(variant) do
				placeItem(Position(anchor.x + piece[1], anchor.y + piece[2], anchor.z), piece[3], index == 1 and mainAid or F.AID_PIECE)
			end
			return true
		end
	end

	if #layout[1] > 1 then
		return "There is not enough free room here for the " .. def.name .. ". It needs " .. #layout[1] .. " free tiles of your house, starting here and going east or south, away from the doors."
	end
	return "There is not enough free room here for the " .. def.name .. ". Keep it off the doors and their entrances."
end

-- Use on a kit: on the floor it is built where it lies; in a bag it is built on the
-- tile the player is facing.
function F.onUseKit(player, item)
	local anchor
	if item:getParent() and item:getParent():isTile() then
		anchor = item:getPosition()
		if player:getPosition():getDistance(anchor) > 1 then
			return false
		end
	else
		anchor = player:getPosition()
		anchor:getNextPosition(player:getDirection())
	end
	local result = F.build(player, item, anchor)
	if result ~= true then
		player:sendTextMessage(MESSAGE_STATUS_SMALL, result)
		player:getPosition():sendMagicEffect(CONST_ME_POFF)
		return true
	end
	anchor:sendMagicEffect(CONST_ME_POFF)
	return true
end

-- All pieces of the furniture whose main piece is `main` (same layout, same action ids).
local function findPieces(main)
	local kitId = main:getActionId() - F.AID_BASE
	local def = F.kits[kitId]
	local position = main:getPosition()
	local result = {main}
	if not def or not def.layout or def.facing then
		return result, kitId
	end
	for _, variant in ipairs(def.layout) do
		if variant[1][3] == F.baseOf[main:getId()] then
			for index = 2, #variant do
				local piece = variant[index]
				local tile = Tile(Position(position.x + piece[1], position.y + piece[2], position.z))
				if tile then
					for _, item in ipairs(tile:getItems() or {}) do
						-- the piece of this furniture, not a piece of a rug lying on the same tile
						if item:getActionId() == F.AID_PIECE and F.baseOf[item:getId()] == piece[3] then
							result[#result + 1] = item
							break
						end
					end
				end
			end
			break
		end
	end
	return result, kitId
end

-- Finds the main piece for an item the player clicked (main piece or an extra piece).
local function mainPiece(item)
	local aid = item:getActionId()
	if aid > F.AID_BASE and F.kits[aid - F.AID_BASE] then
		return item
	end
	if aid ~= F.AID_PIECE then
		return nil
	end
	local position = item:getPosition()
	for dx = -2, 0 do
		for dy = -2, 0 do
			local tile = Tile(Position(position.x + dx, position.y + dy, position.z))
			if tile then
				for _, other in ipairs(tile:getItems() or {}) do
					local otherAid = other:getActionId()
					if otherAid > F.AID_BASE and F.kits[otherAid - F.AID_BASE] then
						local pieces = findPieces(other)
						for _, piece in ipairs(pieces) do
							if piece == item then
								return other
							end
						end
					end
				end
			end
		end
	end
	return nil
end

function F.wrap(player, position, itemId)
	local tile = Tile(position)
	if not tile then
		return
	end
	if player:getPosition().z ~= position.z or player:getPosition():getDistance(position) > 7 then
		player:sendCancelMessage("You are too far away.")
		return
	end
	if not F.pieces[itemId] then
		return -- not furniture (a forged request, or the debris of destroyed furniture)
	end
	-- the furniture of a kit comes first: the map can have the same item on this tile
	local clicked
	for _, item in ipairs(tile:getItems() or {}) do
		if item:getId() == itemId and (not clicked or (isBuilt(item) and not isBuilt(clicked))) then
			clicked = item
		end
	end
	if not clicked then
		return
	end
	local main = mainPiece(clicked)
	if not main then
		player:sendCancelMessage("This furniture belongs to the house and cannot be wrapped.")
		return
	end
	local kitPosition = main:getPosition()
	if F.kits[main:getActionId() - F.AID_BASE].wall then
		-- hanging furniture belongs to the house tile it faces (east of a vertical wall,
		-- south of a horizontal one): that is where its package lay and goes back to
		local vertical = F.baseOf[main:getId()] == F.kits[main:getActionId() - F.AID_BASE].wall[1]
		kitPosition = Position(kitPosition.x + (vertical and 1 or 0), kitPosition.y + (vertical and 0 or 1), kitPosition.z)
	end
	local kitTile = Tile(kitPosition)
	local house = kitTile and kitTile:getHouse()
	if not house or not F.canDecorate(player, house) then
		player:sendCancelMessage("Only the owner of this house can wrap its furniture.")
		return
	end
	if main:getId() ~= 2526 and hasDustbin(kitTile) then
		-- the package would fall into the dustbin and be gone
		player:sendCancelMessage("Wrap the dustbin first.")
		return
	end
	local pieces, kitId = findPieces(main)
	for _, piece in ipairs(pieces) do
		local container = ItemType(piece:getId()):isContainer() and Container(piece:getUniqueId())
		if container and container:getSize() > 0 then
			player:sendCancelMessage("Empty it first.")
			return
		end
	end
	for _, piece in ipairs(pieces) do
		if F.occupiedBeds[piece:getId()] then
			player:sendCancelMessage("Somebody is sleeping there.")
			return
		end
	end
	-- the main piece goes first: if the server refuses to take it away, nothing
	-- else is touched and no package is made
	if not main:remove() then
		player:sendCancelMessage("Sorry, not possible.")
		return
	end
	for index = 2, #pieces do -- findPieces puts the main piece first
		pieces[index]:remove()
	end
	local kit = Game.createItem(kitId, 1, kitPosition)
	if not kit then
		player:addItem(kitId, 1)
	end
	kitPosition:sendMagicEffect(CONST_ME_POFF)
end

function F.onExtendedOpcode(player, opcode, buffer)
	if opcode ~= F.OPCODE then
		return
	end
	local now = os.time()
	local id = player:getId()
	if (F.lastRequest[id] or 0) + F.INTERVAL > now then
		if buffer ~= "sync" then
			player:sendCancelMessage("Please wait a moment before you wrap another piece of furniture.")
		end
		return
	end
	F.lastRequest[id] = now
	if buffer == "sync" then
		-- the client shows "Wrap" only on these ids; the server checks everything again
		local ids = {}
		for pieceId in pairs(F.pieces) do ids[#ids + 1] = pieceId end
		table.sort(ids)
		player:sendExtendedOpcode(F.OPCODE, "ids|" .. table.concat(ids, ","))
		return
	end
	local x, y, z, itemId = buffer:match("^wrap|(%d+)|(%d+)|(%d+)|(%d+)$")
	if x then
		F.wrap(player, Position(tonumber(x), tonumber(y), tonumber(z)), tonumber(itemId))
	end
end

-- data/world/map.otbm still has two backpacks of an old version in Thais whose ids
-- (5110, 5111) are the mailbox kit and the blackboard kit now: without this, every
-- restart would leave two free kits on the street.
F.mapLeftovers = {{32380, 32198, 7, 5110}, {32380, 32199, 7, 5111}}

function F.onStartup()
	for _, entry in ipairs(F.mapLeftovers) do
		local tile = Tile(Position(entry[1], entry[2], entry[3]))
		local item = tile and not tile:getHouse() and tile:getItemById(entry[4])
		if item then
			item:remove()
		end
	end
end

-- A package inside this bag or backpack (or inside a bag in it).
local function holdsKit(item, depth)
	local container = ItemType(item:getId()):isContainer() and Container(item:getUniqueId())
	if not container then
		return false
	end
	for index = 0, container:getSize() - 1 do
		local inside = container:getItem(index)
		if inside and (F.isKit(inside:getId()) or (depth < 8 and holdsKit(inside, depth + 1))) then
			return true
		end
	end
	return false
end

-- A bag, a box or a dead body lying on the floor outside a house is the street too
-- (what a player carries and what is kept in a depot is not).
local function liesOutside(cylinder)
	for _ = 1, 32 do
		if not cylinder then
			return false
		end
		if cylinder:isTile() then
			return not cylinder:getHouse()
		end
		if not cylinder:isItem() or ItemType(cylinder:getId()):getType() == ITEM_TYPE_DEPOT then
			return false
		end
		cylinder = cylinder:getParent()
	end
	return false
end

-- Player:onMoveItem: kits stay off the floor outside houses; furniture stays inside.
function F.onMoveItem(player, item, fromPosition, toPosition, toCylinder)
	if toPosition.x == CONTAINER_POSITION then
		if toCylinder and liesOutside(toCylinder) and (F.isKit(item:getId()) or holdsKit(item, 0)) then
			-- an open bag on the street is no way around the rule below
			player:sendCancelMessage("Furniture packages can only be put down inside a house.")
			return false
		end
		return true
	end
	local toTile = Tile(toPosition)
	local toHouse = toTile and toTile:getHouse()
	if (not toHouse or changesFloor(toTile)) and not (toTile and toTile:hasFlag(TILESTATE_MAILBOX)) and holdsKit(item, 0) then
		-- a bag is no way around the rule below (a parcel in a mailbox goes to a depot, not to the floor)
		player:sendCancelMessage("There is a furniture package in it: it can only be put down inside a house.")
		return false
	end
	if F.isKit(item:getId()) and (not toHouse or changesFloor(toTile)) then
		-- stairs of a house would drop the package on another floor, maybe outside
		player:sendCancelMessage("Furniture packages can only be put down inside a house.")
		return false
	end
	if (F.isKit(item:getId()) or isBuilt(item)) and toTile and hasDoor(toTile) then
		-- a package or a chair in the doorway would block the door
		player:sendCancelMessage("Keep the doors free.")
		return false
	end
	if fromPosition.x ~= CONTAINER_POSITION and not ItemType(item:getId()):isPickupable() then
		local fromTile = Tile(fromPosition)
		local fromHouse = fromTile and fromTile:getHouse()
		if fromHouse and (not sameHouse(fromHouse, toHouse) or (isBuilt(item) and changesFloor(toTile))) then
			-- (stairs would drop it on another floor, maybe outside the house)
			player:sendCancelMessage("You cannot move furniture out of the house.")
			return false
		end
		if toHouse and not sameHouse(fromHouse, toHouse) and not F.canDecorate(player, toHouse)
				and not player:getGroup():getAccess() then
			-- furniture never leaves a house again (rule above): a table of the street pushed
			-- through an open door by anybody would stay in the doorway of the owner for good
			player:sendCancelMessage("Only the owner of this house can bring furniture in.")
			return false
		end
		if toTile and hasDustbin(toTile) then
			-- a chair or a trunk (with all it holds) dragged over a dustbin would be destroyed
			player:sendCancelMessage("Furniture does not fit in a dustbin.")
			return false
		end
	end
	return true
end
