local SHOP_EXTENDED_OPCODE = 201
local SHOP_CALLBACKS = {}
local SHOP_CATEGORIES = nil
local SHOP_WIRE = nil -- what the client gets: the offers without server-only fields
-- NetworkMessage.addString cuts a string at 8192 bytes; a cut JSON never
-- reaches the client module and the Store would silently stop opening.
local SHOP_MAX_STRING = 8192
local SHOP_CHUNK = 8000
local SHOP_HISTORY_BYTES = 7400
local SHOP_BUY_URL = "https://tibia74.tech/coins.php"
local SHOP_AD = { -- can be nil
	image = "https://tibia74.tech/antigas-shop-banner.png",
	url = "https://tibia74.tech/coins.php",
	text = ""
}

-- Every helper stays local: this file shares one Lua state with all other
-- scripts, so generic global names such as init or sendMessage could be
-- silently overwritten by (or overwrite) unrelated code.
local init, addCategory, getPoints, getStatus, sendJSON, sendMessage
local processBuy, sendHistory
local inProtectionZone
local SHOP_PZ_TEXT = "You can only use the Store inside a protection zone."
local defaultItemBuyAction

-- Request throttling lives in memory. Player storages are persisted to the
-- database, which made every Shop click produce a storage write.
local STATUS_INTERVAL = 10
local HISTORY_INTERVAL = 10
local THROTTLE_CLEANUP_INTERVAL = 60
local throttles = {}
local lastThrottleCleanup = 0

local function throttleOf(player)
	local now, guid = os.time(), player:getGuid()
	if now - lastThrottleCleanup >= THROTTLE_CLEANUP_INTERVAL then
		lastThrottleCleanup = now
		for id, entry in pairs(throttles) do
			if entry.seen < now - THROTTLE_CLEANUP_INTERVAL then
				throttles[id] = nil
			end
		end
	end
	local entry = throttles[guid]
	if not entry then
		entry = {}
		throttles[guid] = entry
	end
	entry.seen = now
	return entry, now
end

function init()
	SHOP_CATEGORIES = {}
	
	local premiumCategory = addCategory({
		type="item",
		item=ItemType(5130):getId(),
		name="Premium Points"
	})
   --premiumCategory.addItem(10, 3043, 100, "Crystal Coins", "Enoy Test Server!.")
   --premiumCategory.addItem(1, 3057, 1, "Amulet of Loss", "Enoy Test Server!.")
   premiumCategory.addItem(11, 5128, 1, "Antigas Ticket", "The value of this ticket is 10 premium points.")
   premiumCategory.addItem(2, 5130, 1, "Antigas Coin", "Coin used to get premium points.")
   
   local regenerationCategory = addCategory({
		type="item",
		item=ItemType(5101):getId(),
		name="Regeneration Items"
	})
	regenerationCategory.addItem(80, 5102, 1, "Antigas Ring", "Eternal Light, + 1HP/2s + 2MP/3s.")
   
	local scrollsCategory = addCategory({
		type="item",
		item=ItemType(5100):getId(),
		name="Scrolls"
	})
	scrollsCategory.addItem(25, 5291, 1, "Exp Scroll", "You receive 25% experience for 1 hours.")
	scrollsCategory.addItem(50, 5140, 1, "House Scroll", "Use this item to buy a house.")
	--scrollsCategory.addItem(30, 5098, 1, "Blue Djinn Scroll", "You can complete the Quest or use this Item to talk with the Djinns. (ATTENTION: Only 1 djinn per player).")
	--scrollsCategory.addItem(30, 5099, 1, "Green Djinn Scroll", "You can complete the Quest or use this Item to talk with the Djinns. (ATTENTION: Only 1 djinn per player).")
	scrollsCategory.addItem(30, 5226, 1, "Avar Tar Blessing", "Ability to buy all available blessings at once from Avar Tar.")
	scrollsCategory.addItem(30, 5100, 1, "Postman Scroll", "Access to use mailboxes in hazardous areas and negotiate with rashid.")
	scrollsCategory.addItem(25, 5131, 1, "Blessing Scroll", "Use this item to receive all regular blessings.")
	scrollsCategory.addItem(10, 5129, 1, "Teleport Scroll", "Using it will take you to your city of origin.")
	
	
	local toolsCategory = addCategory({
		type="item",
		item=ItemType(3460):getId(),
		name="Utilities"
	})
	toolsCategory.addItem(40, 5247, 1, "Antigas Amulet", "+10 Speed.")
	toolsCategory.addItem(30, 5246, 1, "Magic Gold Converter", " (Infinite) Use to converter all gold in you inventory.")
	toolsCategory.addItem(10, 5171, 1, "Obsidian Knife", "Sharp and light, this is a useful tool for tanners, doctors and assassins.")
	toolsCategory.addItem(10, 5139, 1, "Light Shovel", "Same purpose as regular Shovels, but 20 oz lighter.")
	toolsCategory.addItem(10, 5138, 1, "Elvenhair Rope", "Light Rope 6.00 oz.")
	toolsCategory.addItem(10, 5154, 1, "Old Backpack", "Weighs 18.00 oz and 20 Slots.")
	toolsCategory.addItem(10, 5132, 1, "Check Blessing", "Click in this item to check your blessings.")
	toolsCategory.addItem(5, 3725, 100, "100 X Brown Mushroom", "So as not to be hungry.")
	-- Everyday tools every shopkeeper sells for a few gold coins: a convenience,
	-- never an advantage.
	toolsCategory.addItem(2, 3003, 1, "Rope", "Climb out of holes and pull things up.")
	toolsCategory.addItem(2, 3457, 1, "Shovel", "Dig open loose stone piles and holes.")
	toolsCategory.addItem(3, 3456, 1, "Pick", "Break through fragile cave floors.")
	toolsCategory.addItem(3, 3308, 1, "Machete", "Cut your way through jungle grass.")
	toolsCategory.addItem(2, 3453, 1, "Scythe", "Harvest wheat in the fields.")
	toolsCategory.addItem(4, 3483, 1, "Fishing Rod", "Catch fish in any water. No worms needed.")
	toolsCategory.addItem(1, 2873, 1, "Bucket", "Carry water and other liquids.")
	toolsCategory.addItem(3, 2906, 1, "Watch", "Tells the time of the day.")
	toolsCategory.addItem(1, 2920, 5, "5 X Torch", "Light for caves and dark nights.")
	toolsCategory.addItem(1, 3293, 1, "Sickle", "Cut sugar cane and wheat.")
	toolsCategory.addItem(1, 3455, 1, "Hoe", "A farmer's tool.")
	toolsCategory.addItem(1, 3452, 1, "Rake", "A farmer's tool.")
	toolsCategory.addItem(1, 3454, 1, "Broom", "Keep your house clean.")
	toolsCategory.addItem(1, 3466, 1, "Pan", "For the kitchen of your house.")
	toolsCategory.addItem(1, 3473, 1, "Rolling Pin", "For the kitchen of your house.")
	toolsCategory.addItem(1, 3472, 1, "Oven Spatula", "For the kitchen of your house.")
	toolsCategory.addItem(2, 3503, 1, "Parcel", "Send items to a friend through any mailbox.")
	toolsCategory.addItem(1, 3507, 1, "Label", "Write the receiver and the town of a parcel.")
	toolsCategory.addItem(1, 3505, 1, "Letter", "Write to a friend and drop it in a mailbox.")
	toolsCategory.addItem(5, 5097, 1, "Dice", "Often used as a way of gambling, usually called casinos.")
	toolsCategory.addItem(40, 5336, 1, "universe scale mail", "armor defence.")
	-- Colours only: every one of them holds what the plain bag or backpack holds.
	local bagsCategory = addCategory({
		type="item",
		item=ItemType(2869):getId(),
		name="Backpacks"
	})
	bagsCategory.addItem(2, 2854, 1, "Backpack", "Holds 20 items.")
	for _, bag in ipairs({{2865, "Green", 6}, {2866, "Yellow", 6}, {2867, "Red", 7}, {2868, "Purple", 8}, {2869, "Blue", 7}, {2870, "Grey", 5}, {2871, "Golden", 10}}) do
		bagsCategory.addItem(bag[3], bag[1], 1, bag[2] .. " Backpack", "Holds 20 items. Only the colour is different.")
	end
	bagsCategory.addItem(1, 2853, 1, "Bag", "Holds 8 items.")
	for _, bag in ipairs({{2857, "Green", 3}, {2858, "Yellow", 3}, {2859, "Red", 3}, {2860, "Purple", 4}, {2861, "Blue", 3}, {2862, "Grey", 2}, {2863, "Golden", 5}}) do
		bagsCategory.addItem(bag[3], bag[1], 1, bag[2] .. " Bag", "Holds 8 items. Only the colour is different.")
	end

	local funCategory = addCategory({
		type="item",
		item=ItemType(2949):getId(),
		name="Music and Toys"
	})
	funCategory.addItem(5, 2949, 1, "Lyre", "Play a tune for your friends.")
	funCategory.addItem(5, 2950, 1, "Lute", "Play a tune for your friends.")
	funCategory.addItem(3, 2948, 1, "Wooden Flute", "Play a tune for your friends.")
	funCategory.addItem(4, 2953, 1, "Panpipes", "Play a tune for your friends.")
	funCategory.addItem(4, 2952, 1, "Drum", "Play a rhythm for your friends.")
	funCategory.addItem(6, 2954, 1, "Simple Fanfare", "Announce yourself in style.")
	funCategory.addItem(3, 2991, 1, "Doll", "A toy for your house.")

	-- Things for the house. The kits are the furniture packages of the
	-- furniture shops: light, and unwrapped with Use inside your own house.
	-- A kit the server does not have yet is skipped by addItem.
	local homeCategory = addCategory({
		type="item",
		item=ItemType(2639):getId(),
		name="House"
	})
	homeCategory.addItem(6, 2639, 1, "Picture (Landscape)", "Hang it on a wall of your house.")
	homeCategory.addItem(6, 2640, 1, "Picture (Still Life)", "Hang it on a wall of your house.")
	homeCategory.addItem(8, 2641, 1, "Picture (Portrait)", "Hang it on a wall of your house.")
	homeCategory.addItem(5, 2812, 1, "Dustbin Kit", "A dustbin for your house: what you throw in is gone.")
	homeCategory.addItem(7, 5111, 1, "Blackboard Kit", "A board for your wall. Write on it whatever you like.")
	homeCategory.addItem(12, 5110, 1, "Mailbox Kit", "Send letters and parcels without leaving home.")
	homeCategory.addItem(15, 5109, 1, "Home Depot Kit", "A locker for your house that opens your depot of this town.")

	-- Keep original offers and callback indexes together; retired-only categories
	-- have no products and must not advertise a blank custom icon.
	for index = #SHOP_CATEGORIES, 1, -1 do
		local category = SHOP_CATEGORIES[index]
		if #category.offers == 0 then
			table.remove(SHOP_CATEGORIES, index)
			table.remove(SHOP_CALLBACKS, index)
		elseif category.type == 'item' and ItemType(category.item):isRetired() then
			category.item = category.offers[1].item or ItemType(3460):getId()
		end
	end

	SHOP_WIRE = {}
	for index, category in ipairs(SHOP_CATEGORIES) do
		local copy = {offers = {}}
		for key, value in pairs(category) do
			if key ~= 'offers' then copy[key] = value end
		end
		for offerIndex, offer in ipairs(category.offers) do
			local wire = {}
			for key, value in pairs(offer) do
				if key ~= 'itemId' then wire[key] = value end
			end
			copy.offers[offerIndex] = wire
		end
		SHOP_WIRE[index] = copy
	end
end

function addCategory(data)
  data['offers'] = {}
  table.insert(SHOP_CATEGORIES, data)
  table.insert(SHOP_CALLBACKS, {})
  local index = #SHOP_CATEGORIES
  return {
    addItem = function(cost, itemId, count, title, description, callback)      
      if ItemType(itemId):isRetired() then return false end
      if not callback then
        callback = defaultItemBuyAction
      end
      table.insert(SHOP_CATEGORIES[index]['offers'], {
        cost=cost,
        type="item",
        item=ItemType(itemId):getId(), -- displayed
        itemId=itemId,
        count=count,
        title=title,
        description=description
      })
      table.insert(SHOP_CALLBACKS[index], callback)
    end,
  }
end

function getPoints(player)
  local points = 0
  local resultId = db.storeQuery("SELECT `premium_points` FROM `accounts` WHERE `id` = " .. player:getAccountId())
  if resultId ~= false then
    points = result.getDataInt(resultId, "premium_points")
    result.free(resultId)
  end
  return points
end

function getStatus(player)
  local status = {
    ad = SHOP_AD,
    points = getPoints(player),
    buyUrl = SHOP_BUY_URL
  }
  return status
end

function sendJSON(player, action, data, forceStatus, open)
	local status = nil
	local throttle, now = throttleOf(player)
	if not throttle.status or throttle.status + STATUS_INTERVAL < now or forceStatus then
		status = getStatus(player)
	end
	throttle.status = now

	-- open: true only on the answer to the Store button, so a late answer to the
	-- login request never opens the window by itself (outside a protection zone).
	local buffer = json.encode({action = action, data = data, status = status, open = open})
	local parts = {buffer}
	if #buffer > SHOP_MAX_STRING then
		-- Too long for one string: the JSON opcodes of the client join the parts
		-- marked S(tart), P(art) and E(nd).
		parts = {}
		for i = 1, #buffer, SHOP_CHUNK do
			parts[#parts + 1] = buffer:sub(i, i + SHOP_CHUNK - 1)
		end
		for i = 1, #parts do
			parts[i] = (i == 1 and 'S' or i == #parts and 'E' or 'P') .. parts[i]
		end
	end
	for _, part in ipairs(parts) do
		local msg = NetworkMessage()
		msg:addByte(50)
		msg:addByte(SHOP_EXTENDED_OPCODE)
		msg:addString(part)
		msg:sendToPlayer(player)
	end
end

function sendMessage(player, title, msg, forceStatus)
  sendJSON(player, "message", {title=title, msg=msg}, forceStatus)
end

function onExtendedOpcode(player, opcode, buffer)
	if opcode ~= SHOP_EXTENDED_OPCODE then
		return false
	end
  
	if type(buffer) ~= 'string' or #buffer > 4096 then return false end
	local status, json_data = pcall(function() return json.decode(buffer) end)
	if not status or type(json_data) ~= 'table' then
		return false
	end

	local action = json_data['action']
	local data = json_data['data']
	if not action or not data then
		return false
	end
	local opening = action == 'init' and type(data) == 'table' and data.open == true
	-- At most one request of each kind per second. One shared counter dropped
	-- the History or the Store button pressed in the second of another request:
	-- an empty history, or a window that only opened with a later answer.
	local throttle, now = throttleOf(player)
	local key = action == 'buy' and 'buy' or action == 'history' and 'list' or opening and 'open' or 'read'
	if throttle[key] == now then return false end
	throttle[key] = now

	if SHOP_CATEGORIES == nil then
		init()    
	end

	-- The login request only caches the offers. Opening the window, buying and
	-- the history are for protection zones only, like a shop counter in town.
	if (opening or action == 'buy' or action == 'history') and not inProtectionZone(player) then
		sendJSON(player, "message", {title = "Error!", msg = SHOP_PZ_TEXT, pz = true})
		return true
	end

	if action == 'init' then
		sendJSON(player, "categories", SHOP_WIRE, opening, opening)
	elseif action == 'buy' then
		processBuy(player, data)
	elseif action == "history" then
		sendHistory(player)
	end
return true
end

function inProtectionZone(player)
	local tile = Tile(player:getPosition())
	return tile ~= nil and tile:hasFlag(TILESTATE_PROTECTIONZONE)
end

function processBuy(player, data)
  if type(data) ~= 'table' then
    return sendMessage(player, "Error!", "Invalid offer")
  end
  local categoryId = tonumber(data["category"])
  local offerId = tonumber(data["offer"])
  local category = categoryId and SHOP_CATEGORIES[categoryId]
  local callbacks = categoryId and SHOP_CALLBACKS[categoryId]
  local offer = category and offerId and category.offers[offerId]
  local callback = callbacks and offerId and callbacks[offerId]
  if not offer or not callback or data["title"] ~= offer["title"] or data["cost"] ~= offer["cost"] then
    sendJSON(player, "categories", SHOP_WIRE, false, false) -- refresh categories, maybe invalid
    return sendMessage(player, "Error!", "Invalid offer")      
  end
  if offer.type == 'item' and ItemType(offer.itemId):isRetired() then
    return sendMessage(player, "Error!", "This offer is unavailable.")
  end
  local points = getPoints(player)
  if not offer['cost'] or offer['cost'] > points or points < 1 then
    return sendMessage(player, "Error!", "You don't have enough points to buy " .. offer['title'] .."!", true)    
  end
  -- All currently registered offers are ordinary items. Do not run arbitrary
  -- callbacks inside a transaction without a matching memory rollback.
  if offer.type ~= 'item' or callback ~= defaultItemBuyAction then
    return sendMessage(player,'Error!','This offer is unavailable.',true)
  end
  local ok=Economy.run(player,function(ctx)
    if not Economy.changed('UPDATE accounts SET premium_points=premium_points-'..offer.cost..' WHERE id='..player:getAccountId()..' AND premium_points>='..offer.cost) then return false end
    if not ctx:give(offer.itemId,offer.count) then return false end
    return db.query('INSERT INTO shop_history (account,player,date,title,cost,details) VALUES ('..player:getAccountId()..','..player:getGuid()..',NOW(),'..db.escapeString(offer.title)..','..offer.cost..','..db.escapeString(json.encode(offer))..')')
  end)
  if ok then
    throttleOf(player).history = nil -- the next History shows this purchase
    return sendMessage(player,'Success!','You bought '..offer.title..'!',true)
  end
  return sendMessage(player,'Error!','Purchase not completed. Check inventory space; your points were not charged.',true)
end

function sendHistory(player)
  local throttle, now = throttleOf(player)
  if throttle.history and throttle.history + HISTORY_INTERVAL > now then
    return -- min 10s delay
  end
  throttle.history = now

  local history, bytes = {}, 0
	local resultId = db.storeQuery("SELECT `details`, `title`, `cost`, `date` FROM `shop_history` WHERE `account` = " .. player:getAccountId() .. " order by `id` DESC LIMIT 50")

	if resultId ~= false then
    repeat
      local details = result.getDataString(resultId, "details")
      local status, json_data = pcall(function() return json.decode(details) end)
      if not status or type(json_data) ~= 'table' then
        json_data = {
          type = "image",
          title = result.getDataString(resultId, "title"),
          cost = result.getDataInt(resultId, "cost")
        }
      end
      json_data["itemId"] = nil
      json_data["description"] = "Bought on " .. result.getDataString(resultId, "date") .. " for " .. result.getDataInt(resultId, "cost") .. " points."
      -- Newest first; what does not fit in one string is left out.
      local ok, encoded = pcall(json.encode, json_data)
      if ok then
        bytes = bytes + #encoded + 1
        if bytes > SHOP_HISTORY_BYTES then break end
        table.insert(history, json_data)
      end
    until not result.next(resultId)
    result.free(resultId)
	end

  sendJSON(player, "history", history)
end

-- Marks the plain item offers. processBuy delivers them itself inside
-- Economy.run, so the points and the item are saved together or not at all.
function defaultItemBuyAction()
  return false
end
