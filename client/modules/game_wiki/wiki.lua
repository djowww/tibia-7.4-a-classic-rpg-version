-- Game Wiki: Bestiary (a discovery journal that opens with the kills), Itempedia, Hunting Guide and Houses.
-- The Houses tab reads the live house list of game_houses (opcode 137).
-- The data files are generated from the server files by tools/generate/generate-game-wiki.py.
local catalog = dofile('/modules/game_wiki/data/monsters.lua')
local monsters = catalog.monsters
local items = dofile('/modules/game_wiki/data/items.lua')
local hunts = dofile('/modules/game_wiki/data/hunts.lua')

local BESTIARY_OPCODE = 124
local BESTIARY_MAX_KILLS = 1000
local MAX_ITEM_ROWS = 120
local MAX_HUNT_NEIGHBOURS = 5
local HUNT_MIN_CREATURES = 4
local MAP_FLAG_ICON = 9
local TABS = {'bestiary', 'itempedia', 'hunting', 'houses'}
local MAX_HOUSE_ROWS = 160
local RARITY = {'Very rare', 'Rare', 'Uncommon', 'Common'}
local RARITY_COLOR = {'#F0C040', '#B070E0', '#5AA0E6', '#6E6E6E'}
local VOCATION_NAME = {K = 'knight', P = 'paladin', S = 'sorcerer', D = 'druid'}
local GROUND_FLOOR = 7
local VOCATIONS = {'K', 'P', 'S', 'D'}

local wikiWindow
local activeTab = 'bestiary'
local activeFilter = 'all'
local selectedMonster = 1
local selectedItem = 1
local itemCategory = 'All'
local huntVocation, huntLevel, huntMode = 'K', 20, 'solo'
local huntFromCharacter = false
local huntStatus = ''
local selectedHunt -- name of the creature whose place is open
local huntRows = {}
local houseStatus = ''
local bestiaryProgress = {}
local bestiaryCompletedCount = 0
local monsterRows = {}
local mapDots = {}
local mapFlag
local built = false -- the lists need the sprites, which load with the first login

local monsterByName, itemByName, itemById = {}, {}, {}
for index, monster in ipairs(monsters) do monsterByName[monster.name] = index end
for index, item in ipairs(items) do
	itemByName[item.name] = index
	if not item.fluid and not itemById[item.id] then itemById[item.id] = index end
end

local function formatNumber(value)
	local formatted = tostring(math.floor(value)):reverse():gsub('(%d%d%d)', '%1,'):reverse()
	return formatted:sub(1, 1) == ',' and formatted:sub(2) or formatted
end

local function normalizedName(name)
	return tostring(name or ''):lower():gsub('%s+', ' ')
end

local function getKillCount(name)
	return math.max(0, math.min(BESTIARY_MAX_KILLS, tonumber(bestiaryProgress[normalizedName(name)]) or 0))
end

local function matchesProgress(kills)
	return activeFilter == 'all' or (activeFilter == 'discovered' and kills > 0) or (activeFilter == 'missing' and kills == 0)
end

local function child(id)
	return wikiWindow:recursiveGetChildById(id)
end

local function setCreaturePreview(widget, outfit, limit)
	widget:setOutfit(outfit)
	-- Keep the pixel scale of the south-facing frame, up to the size of the slot.
	local thing = g_things.getThingType(outfit.type, ThingCategoryCreature)
	local pixels = thing and thing:getExactSize(0, 2, 0, 0, 0) or 32
	pixels = math.max(1, math.min(limit, pixels))
	widget:setSize({width = pixels, height = pixels})
end

local function setItemIcon(widget, item)
	widget:setItemId(item.id)
	if item.fluid then widget:setItemSubType(item.fluid) end
end

local function setLine(line, label, value)
	line.label:setText(label)
	line.value:setText(value)
end

local function killText(kills)
	return kills >= BESTIARY_MAX_KILLS and 'complete' or (kills .. ' / ' .. BESTIARY_MAX_KILLS .. ' kills')
end

-- Minimap ---------------------------------------------------------------

-- The wiki owns one temporary flag on the real minimap.
local function removeMapFlag()
	if mapFlag and not mapFlag:isDestroyed() then mapFlag:destroy() end
	mapFlag = nil
end

function showOnMap(x, y, z, description)
	local minimap = modules.game_minimap and modules.game_minimap.minimapWidget
	if not minimap then return end
	local pos = {x = x, y = y, z = z}
	removeMapFlag()
	minimap:setCameraPosition(pos)
	minimap:addFlag(pos, MAP_FLAG_ICON, description, true)
	-- A mark the player made on this very tile stays: only the wiki's own
	-- temporary flag is removed by the next "show on map".
	local flag = minimap:getFlag(pos)
	mapFlag = flag and flag.temporary and flag or nil
	if wikiWindow then
		child('status'):setText('Shown on the minimap: ' .. description .. '. Use Centre on the minimap to go back.')
	end
end

-- Bestiary --------------------------------------------------------------
-- A discovery journal: a creature the character never killed is a shadow
-- named "???", and its entry opens one part at each of these kill counts.

local STAGE_KILLS = {1, 100, 500, BESTIARY_MAX_KILLS}
local STAGES = {
	{id = 'stageStats', title = 'Stats', widgets = {'healthStat', 'expStat', 'speedStat', 'armorStat', 'summonStat'}},
	{id = 'stageWhere', title = 'Where', widgets = {'spotsFrame'}},
	{id = 'stageLoot', title = 'Loot', widgets = {'loot', 'lootScroll', 'lootEmpty'}},
	{id = 'stageRare', title = 'Rare loot', widgets = {'rareLoot', 'rareScroll', 'rareEmpty', 'rareBonus'}},
}
local SHADOW_SIZE, SHADOW_COLUMNS = 48, 16 -- shadows.png, tools/generate/generate-bestiary-shadows.py
local CELL_COLUMNS, CELL_STEP, CELL_PITCH = 6, 88, 114 -- grid of wiki.otui: cells 108x82, spacing 6
local NAME_LIMIT = 14
local LOOT_VISIBLE = 6
local detailKey

local function stageOf(kills)
	local stage = 0
	for _, needed in ipairs(STAGE_KILLS) do
		if kills >= needed then stage = stage + 1 end
	end
	return stage
end

local function killsLabel(kills)
	return formatNumber(kills) .. (kills == 1 and ' kill' or ' kills')
end

local function shortName(name)
	return #name > NAME_LIMIT and (name:sub(1, NAME_LIMIT - 2) .. '...') or name
end

local function setShadow(widget, index)
	widget:setImageClip({
		x = ((index - 1) % SHADOW_COLUMNS) * SHADOW_SIZE, y = math.floor((index - 1) / SHADOW_COLUMNS) * SHADOW_SIZE,
		width = SHADOW_SIZE, height = SHADOW_SIZE})
end

local function discoveredCount()
	local count = 0
	for _, monster in ipairs(monsters) do
		if getKillCount(monster.name) > 0 then count = count + 1 end
	end
	return count
end

local function updateStatus()
	if not wikiWindow then return end
	child('xpBonus'):setText(string.format('XP +%.1f%%', bestiaryCompletedCount * 0.2))
	local text = ''
	if activeTab == 'bestiary' then
		text = string.format('Discovered %d / %d. Each completed creature grants +0.2%% permanent XP.', discoveredCount(), #monsters)
	elseif activeTab == 'itempedia' then
		text = #items .. ' items in the Itempedia. Click a creature to open it in the Bestiary.'
	elseif activeTab == 'hunting' then
		text = huntStatus
	elseif activeTab == 'houses' then
		text = houseStatus
	end
	child('status'):setText(text)
end

-- The places of a creature become dots on a small map: the surface of the
-- region that holds them all. A click sends the place to the real minimap.
local function showSpots(monster, open)
	local map = child('spotMap')
	for _, dot in ipairs(mapDots) do dot:destroy() end
	mapDots = {}
	local spots = monster.spots
	if not open or #spots == 0 then return end

	local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
	for _, spot in ipairs(spots) do
		minX, maxX = math.min(minX, spot.x), math.max(maxX, spot.x)
		minY, maxY = math.min(minY, spot.y), math.max(maxY, spot.y)
	end
	local width, height = map:getWidth(), map:getHeight()
	if width < 50 or height < 50 then width, height = 104, 86 end -- not laid out yet
	local fit = math.min(width / (maxX - minX + 80), height / (maxY - minY + 80))
	local zoom = math.max(-5, math.min(0, math.floor(math.log(fit) / math.log(2))))
	map:setZoom(zoom)
	map:setCameraPosition({x = math.floor((minX + maxX) / 2), y = math.floor((minY + maxY) / 2), z = GROUND_FLOOR})

	for index = #spots, 1, -1 do -- the largest place stays on top
		local spot = spots[index]
		local dot = g_ui.createWidget('WikiMapDot', map)
		dot:setTooltip(string.format('%s (%d here). Click to see it on the minimap.', spot.area, spot.n))
		dot.onClick = function() showOnMap(spot.x, spot.y, spot.z, monster.name) end
		map:centerInPosition(dot, {x = spot.x, y = spot.y, z = GROUND_FLOOR})
		mapDots[#mapDots + 1] = dot
	end
end

-- Fills one loot box with the drops whose rarity passes the test. Returns how many.
local function fillLoot(panelId, scrollId, emptyId, monster, open, wanted)
	local panel = child(panelId)
	panel:destroyChildren()
	if not open then return 0 end
	local count = 0
	for _, entry in ipairs(monster.loot) do
		if wanted(entry.r) then
			count = count + 1
			local cell = g_ui.createWidget('WikiLootCell', panel)
			cell.item:setItemId(entry.id)
			cell:setBorderColor(RARITY_COLOR[entry.r] or RARITY_COLOR[4])
			local name = entry.max > 1 and (entry.name .. ' (up to ' .. entry.max .. ')') or entry.name
			cell:setTooltip(name .. '\n' .. (RARITY[entry.r] or ''))
			local target = itemById[entry.id]
			if target then cell.onClick = function() openItem(target) end end
		end
	end
	child(emptyId):setVisible(count == 0)
	child(scrollId):setVisible(count > LOOT_VISIBLE)
	return count
end

-- The kill numbers follow every kill; the boxes are only rebuilt when the
-- creature or its stage changes.
local function updateMonsterDetail(force)
	local monster = monsters[selectedMonster]
	if not wikiWindow or not built or not monster then return end
	local kills = getKillCount(monster.name)
	local stage = stageOf(kills)
	local known = stage > 0
	local complete = kills >= BESTIARY_MAX_KILLS

	child('preview'):setVisible(known)
	child('previewShadow'):setVisible(not known)
	child('monsterName'):setText(known and monster.name or '???')
	child('killCount'):setText(killsLabel(kills))
	child('killCount'):setColor(known and '#CFCFCF' or '#929292')
	local nextLabel = child('killNext')
	nextLabel:setText(complete and 'complete' or ('next at ' .. formatNumber(STAGE_KILLS[stage + 1])))
	nextLabel:setColor(complete and '#45D145' or '#929292')
	child('killText'):setText(formatNumber(kills) .. ' / ' .. formatNumber(BESTIARY_MAX_KILLS))
	child('killProgressBar'):setPercent(kills * 100 / BESTIARY_MAX_KILLS)
	child('killProgressBar'):setVisible(kills > 0)
	child('killTrack'):setTooltip(complete and 'Entry complete. +0.2% permanent experience earned.'
		or 'Kill 1,000 to complete this entry and earn +0.2% permanent experience.')

	local key = selectedMonster .. ':' .. stage
	if key == detailKey and not force then return end
	detailKey = key

	for index, info in ipairs(STAGES) do
		local open = stage >= index
		local box = child(info.id)
		box.title:setText(info.title)
		box.title:setColor(open and '#FFFFFF' or '#929292')
		box.title:setBackgroundColor(open and '#333333' or '#222222')
		box:setBackgroundColor(open and '#1F1F1F' or '#1A1A1A')
		box:setBorderColor(open and '#444444' or '#3A3A3A')
		box.lock:setText('?\n' .. killsLabel(STAGE_KILLS[index]))
		box.lock:setVisible(not open)
		for _, id in ipairs(info.widgets) do child(id):setVisible(open) end
	end

	if stage >= 1 then
		child('healthStat').value:setText(formatNumber(monster.health))
		child('expStat').value:setText(formatNumber(monster.experience))
		child('speedStat'):setText('speed ' .. (monster.speed or 0))
		child('armorStat'):setText('armor ' .. (monster.armor or 0))
		local summon = child('summonStat')
		summon:setVisible(monster.manacost > 0)
		if monster.manacost > 0 then
			local ways = {}
			if monster.summon then ways[#ways + 1] = 'summon' end
			if monster.convince then ways[#ways + 1] = 'convince' end
			summon.value:setText(formatNumber(monster.manacost))
			summon:setTooltip('Mana needed to ' .. table.concat(ways, ' or ') .. ' it.')
		end
	end

	local where = child('stageWhere')
	where:setTooltip(stage >= 2 and monster.places > #monster.spots
		and string.format('The %d largest of %d places.', #monster.spots, monster.places) or '')
	showSpots(monster, stage >= 2)
	fillLoot('loot', 'lootScroll', 'lootEmpty', monster, stage >= 3, function(rarity) return rarity >= 3 end)
	local rare = fillLoot('rareLoot', 'rareScroll', 'rareEmpty', monster, stage >= 4, function(rarity) return rarity < 3 end)
	child('rareBonus'):setVisible(stage >= 4 and rare <= 3)
end

local function showMonster(index)
	local monster = monsters[index]
	if not wikiWindow or not monster then return end
	selectedMonster = index
	for _, row in ipairs(monsterRows) do row:setOn(row.monsterId == index) end
	setCreaturePreview(child('preview'), monster.look, 64)
	setShadow(child('previewShadow'), index)
	updateMonsterDetail(true)
end

local function refreshMonsterList(resetScroll)
	if not wikiWindow or not built then return end
	local list, scrollbar = child('bestiaryList'), child('bestiaryScroll')
	local text = child('bestiarySearch'):getText():lower()
	local visible = {}
	local discovered, completed = 0, 0
	for index, monster in ipairs(monsters) do
		local kills = getKillCount(monster.name)
		if kills > 0 then discovered = discovered + 1 end
		if kills >= BESTIARY_MAX_KILLS then completed = completed + 1 end
		-- An undiscovered creature has no name to search for.
		if matchesProgress(kills) and (text == '' or (kills > 0 and monster.name:lower():find(text, 1, true))) then
			visible[#visible + 1] = index
		end
	end
	local rebuild = #monsterRows ~= #visible
	for position, index in ipairs(visible) do
		if rebuild or monsterRows[position].monsterId ~= index then rebuild = true break end
	end
	local oldScroll = scrollbar:getValue()
	if rebuild then
		list:destroyChildren()
		monsterRows = {}
		for _, index in ipairs(visible) do
			local monster = monsters[index]
			local row = g_ui.createWidget('WikiMonsterCell', list)
			row.monsterId = index
			setCreaturePreview(row.art.creature, monster.look, SHADOW_SIZE)
			setShadow(row.art.shadow, index)
			row.onClick = function() showMonster(index) end
			monsterRows[#monsterRows + 1] = row
		end
	end
	for _, row in ipairs(monsterRows) do
		local name = monsters[row.monsterId].name
		local kills = getKillCount(name)
		local stage = stageOf(kills)
		local known = stage > 0
		row.art.creature:setVisible(known)
		row.art.shadow:setVisible(not known)
		row.name:setText(known and shortName(name) or '???')
		row.name:setColor(known and '#FFFFFF' or '#929292')
		for index = 1, #STAGE_KILLS do
			local pip = row.pips['pip' .. index]
			local on = index <= stage
			pip:setBackgroundColor(on and (stage == #STAGE_KILLS and '#3FA63F' or '#B8B8B8') or '#1A1A1A')
			pip:setBorderColor(on and '#000000' or '#555555')
		end
		row:setTooltip(known and (name .. '\n' .. killText(kills)) or 'Not discovered yet.')
		row:setOn(row.monsterId == selectedMonster)
	end
	child('bestiaryCounter'):setText(string.format('Discovered %d / %d', discovered, #monsters))
	child('bestiaryComplete'):setText('Complete ' .. completed)
	child('bestiaryEmpty'):setVisible(#visible == 0)
	for _, filter in ipairs({'all', 'discovered', 'missing'}) do
		child('filter_' .. filter):setOn(activeFilter == filter)
	end
	if resetScroll then scrollbar:setValue(0) elseif rebuild then scrollbar:setValue(oldScroll) end
end

function setProgressFilter(value)
	if value ~= 'all' and value ~= 'discovered' and value ~= 'missing' then return end
	activeFilter = value
	refreshMonsterList(true)
end

function openMonster(index)
	if not monsters[index] then return end
	activeFilter = 'all'
	child('bestiarySearch'):setText('')
	setTab('bestiary')
	refreshMonsterList(false)
	showMonster(index)
	for position, row in ipairs(monsterRows) do
		if row.monsterId == index then
			-- A narrow window has fewer columns, and a list that was just
			-- rebuilt only knows its new height after the layout runs.
			local columns = math.floor((child('bestiaryList'):getWidth() + 6) / CELL_PITCH)
			if columns < 1 then columns = CELL_COLUMNS end
			local value = math.max(0, (math.floor((position - 1) / columns) - 1) * CELL_STEP)
			addEvent(function()
				if wikiWindow and selectedMonster == index then child('bestiaryScroll'):setValue(value) end
			end)
			break
		end
	end
end

function openMonsterByName(name)
	if monsterByName[name] then openMonster(monsterByName[name]) end
end

-- Itempedia -------------------------------------------------------------

local itemRows = {}

local function showItem(index)
	local item = items[index]
	if not wikiWindow or not item then return end
	selectedItem = index
	for _, row in ipairs(itemRows) do row:setOn(row.itemIndex == index) end

	setItemIcon(child('itemIcon'), item)
	child('itemName'):setText(item.name)
	child('itemKind'):setText(item.cat)
	child('itemDescription'):setText(item.desc or '')

	local lines = child('itemLines')
	lines:destroyChildren()
	for _, pair in ipairs(item.lines) do
		setLine(g_ui.createWidget('WikiLine', lines), pair[1], pair[2])
	end
	lines:setHeight(math.max(1, #item.lines * 16))

	local drops = child('drops')
	drops:destroyChildren()
	for _, drop in ipairs(item.drops) do
		local target = monsterByName[drop[1]]
		local row = g_ui.createWidget('WikiMonsterRow', drops)
		if target then
			setCreaturePreview(row.creature, monsters[target].look, 32)
			row:setTooltip('Open ' .. drop[1] .. ' in the Bestiary.')
			row.onClick = function() openMonster(target) end
		end
		row.name:setText(drop[1])
		row.info:setText(RARITY[drop[2]] or '')
	end
	child('dropsEmpty'):setVisible(#item.drops == 0)

	local trades = child('trades')
	trades:destroyChildren()
	for _, trade in ipairs(item.npc) do
		local row = g_ui.createWidget('WikiTradeRow', trades)
		local amount = trade[5] > 1 and (' x' .. trade[5]) or ''
		row.text:setText(string.format('%s %s, %s%s', trade[1] == 'sells' and 'Buy from' or 'Sell to', trade[2], trade[3], amount))
		row.text:setColor(trade[1] == 'sells' and '#CFCFCF' or '#8FE08F')
		row.price:setText(formatNumber(trade[4]) .. ' gp')
	end
	child('tradeEmpty'):setVisible(#item.npc == 0)
end

local function refreshItemList(resetScroll)
	if not wikiWindow or not built then return end
	local list = child('itemList')
	local text = child('itemSearch'):getText():lower()
	local total = 0
	list:destroyChildren()
	itemRows = {}
	for index, item in ipairs(items) do
		if (itemCategory == 'All' or item.cat == itemCategory) and (text == '' or item.name:lower():find(text, 1, true)) then
			total = total + 1
			if #itemRows < MAX_ITEM_ROWS then
				local row = g_ui.createWidget('WikiItemRow', list)
				row.itemIndex = index
				setItemIcon(row.item, item)
				row.name:setText(item.name)
				row:setTooltip(item.name) -- long names do not fit the row
				row.info:setText(item.cat)
				row:setOn(index == selectedItem)
				row.onClick = function() showItem(index) end
				itemRows[#itemRows + 1] = row
			end
		end
	end
	local empty = child('itemEmpty')
	empty:setVisible(total == 0)
	if total > MAX_ITEM_ROWS and activeTab == 'itempedia' then
		child('status'):setText(string.format('Showing %d of %d items. Type a name to narrow the list.', MAX_ITEM_ROWS, total))
	elseif activeTab == 'itempedia' then
		updateStatus()
	end
	if resetScroll then child('itemScroll'):setValue(0) end
end

function openItem(index)
	local item = items[index]
	if not item then return end
	itemCategory = 'All'
	child('itemCategory'):setCurrentOption('All')
	child('itemSearch'):setText(item.name)
	setTab('itempedia')
	refreshItemList(true)
	showItem(index)
end

function openItemByName(name)
	if itemByName[name] then openItem(itemByName[name]) end
end

-- Hunting Guide ---------------------------------------------------------

local RISK = {
	{text = 'Safe', color = '#45D145', skull = 'green'},
	{text = 'Careful', color = '#F0C040', skull = 'yellow'},
	{text = 'Dangerous', color = '#E06060', skull = 'red'},
}
local SKULL_IMG = '/images/game/skulls/skull_'

local function huntBand(hunt)
	if huntMode == 'party' then return hunt.party end
	return hunt[huntVocation]
end

-- 1 safe, 2 careful, 3 dangerous: stronger neighbours count, and so does
-- being at the very start of the level range.
local function huntRisk(hunt, band)
	local risk, names = 1, {}
	local level = huntMode == 'party' and huntLevel * 1.3 or huntLevel
	for _, entry in ipairs(hunt.danger or {}) do
		names[#names + 1] = entry[1]
		risk = math.max(risk, entry[2] > level and 3 or 2)
	end
	if risk == 1 and huntLevel - band[1] < (band[2] - band[1]) * 0.15 then risk = 2 end
	return risk, names
end

local function huntPlace(hunt)
	local area, floor = hunt.area:match('^(.-), floor ([+-])%d+$')
	if not area then return hunt.area end
	return area .. (floor == '-' and ', underground' or ', upstairs')
end

local function huntRiskText(entry)
	local text = RISK[entry.risk].text
	if #entry.danger > 0 then return text .. ': ' .. table.concat(entry.danger, ', ') .. ' nearby' end
	if entry.risk == 2 then return text .. ': start of the level range' end
	return text
end

-- The sheet of one place: numbers, the spot on a small map and who lives there.
local function showHunt(entry)
	child('huntSheet'):setVisible(entry ~= nil)
	child('huntEmpty'):setVisible(entry == nil)
	selectedHunt = entry and entry.hunt.name or nil
	for _, row in ipairs(huntRows) do row:setOn(row.huntName == selectedHunt) end
	if not entry then return end
	local hunt, band = entry.hunt, huntBand(entry.hunt)
	local target = monsterByName[hunt.name]
	if target then child('huntPreview'):setOutfit(monsters[target].look) end
	child('huntName'):setText(hunt.name)
	child('huntPlace'):setText(huntPlace(hunt))
	local risk = RISK[entry.risk]
	child('huntRiskIcon'):setImageSource(SKULL_IMG .. risk.skull)
	child('huntRisk'):setText(huntRiskText(entry))
	child('huntRisk'):setColor(risk.color)

	local function stat(id, value, label)
		local widget = child(id)
		widget.value:setText(value)
		widget.label:setText(label)
	end
	stat('huntStatLevel', band[1] .. ' - ' .. band[2], 'level')
	stat('huntStatExp', formatNumber(hunt.exp), 'xp per kill')
	stat('huntStatGold', formatNumber(hunt.gp or 0), 'gp per kill')
	stat('huntStatSpawns', 'x' .. (hunt.n or 0), 'spawns here')

	local pos = {x = hunt.x, y = hunt.y, z = hunt.z}
	local map = child('huntSpotMap')
	map:setZoom(1)
	map:setCameraPosition(pos)
	map:setCrossPosition(pos)

	local dangerLevel = {}
	for _, danger in ipairs(hunt.danger or {}) do dangerLevel[danger[1]] = danger[2] end
	local list = child('huntNeighbours')
	list:destroyChildren()
	-- Strong neighbours are always listed, even when too few of them live
	-- here to make the list of the place.
	local listed, strangers = {}, {}
	for index, creature in ipairs(hunt.mon) do
		if index <= MAX_HUNT_NEIGHBOURS then listed[creature[1]] = true end
	end
	for _, danger in ipairs(hunt.danger or {}) do
		if not listed[danger[1]] and #strangers < 2 then strangers[#strangers + 1] = danger[1] end
	end
	local shown = {}
	for index, creature in ipairs(hunt.mon) do
		if index <= MAX_HUNT_NEIGHBOURS + 1 - #strangers and index <= MAX_HUNT_NEIGHBOURS then shown[#shown + 1] = creature end
	end
	for _, name in ipairs(strangers) do shown[#shown + 1] = {name} end
	for _, creature in ipairs(shown) do
		local name, count = creature[1], creature[2]
		local row = g_ui.createWidget('WikiHuntNeighbour', list)
		local neighbour = monsterByName[name]
		if neighbour then
			setCreaturePreview(row.frame.creature, monsters[neighbour].look, 32)
			row:setTooltip('Open ' .. name .. ' in the Bestiary.')
			row.onClick = function() openMonster(neighbour) end
		end
		row.name:setText(name)
		if dangerLevel[name] then
			row.name:setColor(RISK[3].color)
			row.count:setText((count and ('x' .. count .. '   ') or '') .. 'Lv ' .. dangerLevel[name] .. '+')
			row.count:setColor(RISK[3].color)
		else
			row.count:setText('x' .. count)
		end
	end

	child('huntShowMap').onClick = function() showOnMap(hunt.x, hunt.y, hunt.z, hunt.name .. ' hunt') end
	local open = child('huntOpenBestiary')
	open:setEnabled(target ~= nil)
	open.onClick = function() if target then openMonster(target) end end
end

local function refreshHunts()
	if not wikiWindow or not built then return end
	for _, vocation in ipairs(VOCATIONS) do child('voc_' .. vocation):setOn(huntVocation == vocation) end
	child('mode_solo'):setOn(huntMode == 'solo')
	child('mode_party'):setOn(huntMode == 'party')
	child('levelLabel'):setText('Level ' .. huntLevel)

	-- One place per creature: the one where most of them live.
	local best, order = {}, {}
	for _, hunt in ipairs(hunts) do
		local band = huntBand(hunt)
		-- Rookgaard is for those who have not left it yet.
		if band and huntLevel >= band[1] and huntLevel <= band[2] and not (hunt.rook and huntLevel >= 8) then
			local current = best[hunt.name]
			if not current then order[#order + 1] = hunt.name end
			if not current or (hunt.n or 0) > (current.n or 0) then best[hunt.name] = hunt end
		end
	end
	local fit = {}
	for _, name in ipairs(order) do
		local hunt = best[name]
		local risk, names = huntRisk(hunt, huntBand(hunt))
		local score = hunt.exp * (risk == 3 and 0.5 or (risk == 2 and 0.85 or 1))
		if (hunt.n or 0) < HUNT_MIN_CREATURES then score = score * 0.4 end
		fit[#fit + 1] = {hunt = hunt, risk = risk, danger = names, score = score}
	end
	table.sort(fit, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.hunt.name < b.hunt.name end)

	local list = child('huntList')
	list:destroyChildren()
	huntRows = {}
	local chosen
	for _, entry in ipairs(fit) do
		local hunt, band = entry.hunt, huntBand(entry.hunt)
		local row = g_ui.createWidget('WikiHuntRow', list)
		row.huntName = hunt.name
		local target = monsterByName[hunt.name]
		if target then setCreaturePreview(row.frame.creature, monsters[target].look, 32) end
		row.name:setText(hunt.name)
		row.level:setText('Lv ' .. band[1] .. '-' .. band[2])
		row.riskIcon:setImageSource(SKULL_IMG .. RISK[entry.risk].skull)
		row.xp:setText(formatNumber(hunt.exp))
		row:setTooltip(huntPlace(hunt) .. '\n' .. huntRiskText(entry))
		row.onClick = function() showHunt(entry) end
		huntRows[#huntRows + 1] = row
		if hunt.name == selectedHunt then chosen = entry end
	end
	showHunt(chosen or fit[1])
	huntStatus = #fit == 0 and 'No hunt for this choice.'
		or string.format('%d hunts for a level %d %s, best first. One place per creature.', #fit, huntLevel,
			huntMode == 'party' and 'party' or VOCATION_NAME[huntVocation])
	if activeTab == 'hunting' then updateStatus() end
end

local function resetHunts()
	selectedHunt = nil
	refreshHunts()
	if wikiWindow and built then child('huntScroll'):setValue(0) end
end

function setHuntVocation(vocation)
	huntVocation = vocation
	resetHunts()
end

function setHuntMode(mode)
	huntMode = mode
	resetHunts()
end

function setHuntLevel(level)
	level = math.max(1, math.min(150, math.floor(tonumber(level) or huntLevel)))
	if level == huntLevel then return end
	huntLevel = level
	resetHunts()
end

function useMyCharacter()
	local player = g_game.getLocalPlayer()
	if player then
		local ok, vocation = pcall(function() return player:getVocation() end)
		vocation = ok and VOCATIONS[(tonumber(vocation) or 0) % 10] or nil
		if vocation then huntVocation = vocation end
		local level = tonumber(player:getLevel()) or 0
		if level > 0 then huntLevel = math.min(150, level) end
	end
	if wikiWindow then
		child('huntLevel'):setValue(huntLevel)
		resetHunts()
	end
end

-- Houses ----------------------------------------------------------------

local HOUSE_IMG = '/images/houses/'
local houseFilter, houseTown, selectedHouse = 'all', 0, nil
local houseRows = {}
local houseTownIds = {}
local houseMarkers = {}
local HOUSE_MAP_ZOOM = 1
local HOUSE_MAP_REACH = 60 -- neighbours drawn around the chosen house, in tiles
local filling = false

local function houseData()
	local module = modules.game_houses
	if not module or not module.getHouses then return {}, {}, 0 end
	return module.getHouses()
end

local function houseState(h, mine)
	if h.id == mine then return 'mine' end
	return h.owned and 'owned' or 'free'
end

local function naturalKey(name)
	return (name:lower():gsub('%d+', function(digits) return string.format('%08d', tonumber(digits)) end))
end

local function houseFloor(z)
	if z == GROUND_FLOOR then return 'ground floor' end
	return z < GROUND_FLOOR and ('floor +' .. (GROUND_FLOOR - z)) or ('basement -' .. (z - GROUND_FLOOR))
end

local function fillHouseTowns()
	local _, towns = houseData()
	local combo = child('houseTown')
	local list = {}
	for id, name in pairs(towns) do list[#list + 1] = {id = id, name = name} end
	table.sort(list, function(a, b) return a.name < b.name end)
	local key = {}
	for _, town in ipairs(list) do key[#key + 1] = town.id end
	if table.concat(key, ',') == table.concat(houseTownIds, ',') and combo:getOptionsCount() > 0 then return end
	filling = true
	combo:clearOptions()
	combo:addOption('All cities')
	houseTownIds = key
	for _, town in ipairs(list) do combo:addOption(town.name) end
	local current = towns[houseTown]
	combo:setCurrentOption(current or 'All cities')
	if not current then houseTown = 0 end
	filling = false
end

-- A piece of the real map around the entrance, with the house and its neighbours.
local function showHouseMap(h, houses, mine)
	local map = child('houseSpotMap')
	for _, marker in ipairs(houseMarkers) do marker:destroy() end
	houseMarkers = {}
	if map.cross then map.cross:destroy() map.cross = nil end
	if not h then return end
	map:setZoom(HOUSE_MAP_ZOOM)
	map:setCameraPosition(h.entry)
	local near = {}
	for _, other in pairs(houses) do
		if other.entry.z == h.entry.z and math.abs(other.entry.x - h.entry.x) <= HOUSE_MAP_REACH
			and math.abs(other.entry.y - h.entry.y) <= HOUSE_MAP_REACH then
			near[#near + 1] = other
		end
	end
	table.sort(near, function(a, b)
		if (a.id == h.id) ~= (b.id == h.id) then return b.id == h.id end
		return a.id < b.id
	end)
	for _, other in ipairs(near) do -- the chosen house is drawn last, on top
		local marker = g_ui.createWidget('WikiHouseMarker', map)
		marker:setImageSource(HOUSE_IMG .. 'marker_' .. houseState(other, mine))
		marker:setTooltip(other.name)
		marker.onClick = function() showHouse(other.id) end
		map:centerInPosition(marker, other.entry)
		houseMarkers[#houseMarkers + 1] = marker
	end
	-- A copy: the minimap writes the floor it shows into the position of its
	-- cross, and h.entry is the house list of game_houses itself.
	map:setCrossPosition({x = h.entry.x, y = h.entry.y, z = h.entry.z})
end

function showHouse(id)
	if not wikiWindow then return end
	local houses, towns, mine = houseData()
	local h = id and houses[id]
	selectedHouse = h and id or nil
	for _, row in ipairs(houseRows) do row:setOn(row.houseId == selectedHouse) end
	local lines = child('houseLines')
	lines:destroyChildren()
	child('houseMap'):setEnabled(h ~= nil)
	child('houseOpen'):setEnabled(h ~= nil)
	showHouseMap(h, houses, mine)
	if not h then
		child('houseName'):setText('Choose a house')
		child('housePlace'):setText('')
		child('houseHint'):setText('To buy a house, right-click its door and choose Buy house. Premium account, one house per character.')
		lines:setHeight(1)
		return
	end
	local state = houseState(h, mine)
	child('houseName'):setText(h.name)
	child('housePlace'):setText(string.format('%s, %s', towns[h.town] or '?', houseFloor(h.entry.z)))
	local owner = state == 'mine' and 'You' or (h.owned and (h.owner ~= '' and h.owner or 'Owned') or 'Free')
	local rows = {
		{'Owner', owner},
		{'Size', h.sqm .. ' sqm'},
		{'Beds', tostring(h.beds)},
		{'Price', formatNumber(h.price) .. ' gp'},
		{'Rent per week', formatNumber(h.rent) .. ' gp'},
	}
	if h.guildhall then table.insert(rows, 2, {'Type', 'Guildhall'}) end
	for _, pair in ipairs(rows) do
		local line = g_ui.createWidget('WikiLine', lines)
		setLine(line, pair[1], pair[2])
		if pair[1] == 'Owner' then line.value:setColor(state == 'free' and '#45D145' or (state == 'mine' and '#F0C040' or '#E06060')) end
	end
	lines:setHeight(#rows * 16)
	if state == 'free' then
		child('houseHint'):setText('Buy it at the door: right-click the door, then Buy house. You pay the price with the money in your backpack; the rent comes from your depot in this town every week.')
	elseif state == 'mine' then
		child('houseHint'):setText('Your house. Keep the weekly rent in your depot in this town. To give it up, right-click the door and choose Leave house.')
	else
		child('houseHint'):setText('This house has an owner. It becomes free if the owner leaves it or stops paying the rent.')
	end
end

function refreshHouseList(resetScroll)
	if not wikiWindow or not built then return end
	fillHouseTowns()
	local houses, towns, mine = houseData()
	local text = child('houseSearch'):getText():lower()
	local fit, free, total = {}, 0, 0
	for _, h in pairs(houses) do
		total = total + 1
		if not h.owned then free = free + 1 end
		local state = houseState(h, mine)
		local passes = houseFilter == 'all' or (houseFilter == 'free' and state == 'free')
			or (houseFilter == 'owned' and state ~= 'free') or (houseFilter == 'guildhall' and h.guildhall)
		if passes and (houseTown == 0 or h.town == houseTown) and (text == '' or h.name:lower():find(text, 1, true)) then
			fit[#fit + 1] = h
		end
	end
	for _, h in ipairs(fit) do h.wikiKey = h.wikiKey or naturalKey(h.name) end
	table.sort(fit, function(a, b)
		if a.town ~= b.town and houseTown == 0 then return (towns[a.town] or '') < (towns[b.town] or '') end
		return a.wikiKey < b.wikiKey
	end)
	local list = child('houseList')
	list:destroyChildren()
	houseRows = {}
	for index = 1, math.min(#fit, MAX_HOUSE_ROWS) do
		local h = fit[index]
		local row = g_ui.createWidget('WikiHouseRow', list)
		row.houseId = h.id
		row.marker:setImageSource(HOUSE_IMG .. 'marker_' .. houseState(h, mine))
		row.name:setText(h.name)
		row.info:setText(formatNumber(h.price) .. ' gp')
		row:setTooltip(string.format('%s\n%s, %d sqm, %d %s', h.name, towns[h.town] or '?', h.sqm, h.beds, h.beds == 1 and 'bed' or 'beds'))
		row:setOn(h.id == selectedHouse)
		row.onClick = function() showHouse(h.id) end
		houseRows[#houseRows + 1] = row
	end
	local empty = child('houseEmpty')
	empty:setText(total == 0 and 'The house list arrives when you are online.' or 'No house matches.')
	empty:setVisible(#fit == 0)
	if #fit > MAX_HOUSE_ROWS then
		houseStatus = string.format('Showing %d of %d houses. Pick a city or type a name.', MAX_HOUSE_ROWS, #fit)
	else
		houseStatus = string.format('%d houses, %d free right now.', total, free)
	end
	if activeTab == 'houses' then updateStatus() end
	if resetScroll then child('houseScroll'):setValue(0) end
	local listed = false
	for _, h in ipairs(fit) do if h.id == selectedHouse then listed = true break end end
	if not listed then selectedHouse = fit[1] and fit[1].id or nil end
	showHouse(selectedHouse)
end

function setHouseFilter(filter)
	houseFilter = filter
	for _, name in ipairs({'all', 'free', 'owned', 'guildhall'}) do child('houseFilter_' .. name):setOn(name == filter) end
	refreshHouseList(true)
end

function showHouseOnMap()
	local houses = houseData()
	local h = selectedHouse and houses[selectedHouse]
	if h then showOnMap(h.entry.x, h.entry.y, h.entry.z, h.name) end
end

function openHouseWindow()
	local module = modules.game_houses
	if selectedHouse and module and module.openWindow then module.openWindow(selectedHouse) end
end

-- game_houses calls this whenever the house list or an owner changes.
function onHousesChanged()
	if wikiWindow and wikiWindow:isVisible() and activeTab == 'houses' then refreshHouseList(false) end
end

-- Window ----------------------------------------------------------------

function setTab(tab)
	if not wikiWindow or not table.contains(TABS, tab) then return end
	activeTab = tab
	for _, name in ipairs(TABS) do
		child('tab_' .. name):setOn(name == tab)
		child(name .. 'Panel'):setVisible(name == tab)
	end
	if tab == 'houses' then refreshHouseList(false) end
	if tab == 'hunting' and not huntFromCharacter then
		huntFromCharacter = true
		useMyCharacter()
	end
	updateStatus()
end

local function updateVisibleProgress()
	if not wikiWindow then return end
	refreshMonsterList(false)
	updateMonsterDetail()
	updateStatus()
end

local function requestProgress()
	if not g_game.isOnline() or not g_game.getFeature(GameExtendedOpcode) then return end
	local protocol = g_game.getProtocolGame()
	if not protocol then return end
	local names = {}
	for _, monster in ipairs(monsters) do names[#names + 1] = monster.name end
	protocol:sendExtendedOpcode(BESTIARY_OPCODE, json.encode({action = 'getProgress', monsters = names}))
end

local function onBestiaryOpcode(protocol, opcode, buffer)
	if opcode ~= BESTIARY_OPCODE or type(buffer) ~= 'string' or #buffer > 16384 then return end
	local decoded, payload = pcall(function() return json.decode(buffer) end)
	if not decoded or type(payload) ~= 'table' then return end

	if payload.action == 'progress' then
		if type(payload.data) ~= 'table' then return end
		bestiaryProgress = {}
		bestiaryCompletedCount = math.max(0, math.min(#monsters, tonumber(payload.completed) or 0))
		for name, kills in pairs(payload.data) do
			if type(name) == 'string' then
				bestiaryProgress[normalizedName(name)] = math.max(0, math.min(BESTIARY_MAX_KILLS, tonumber(kills) or 0))
			end
		end
	elseif payload.action == 'update' and type(payload.monster) == 'string' then
		bestiaryProgress[normalizedName(payload.monster)] = math.max(0, math.min(BESTIARY_MAX_KILLS, tonumber(payload.kills) or 0))
		if payload.completed ~= nil then
			bestiaryCompletedCount = math.max(0, math.min(#monsters, tonumber(payload.completed) or bestiaryCompletedCount))
		end
	else
		return
	end
	updateVisibleProgress()
end

-- The button of the inventory panel was made for the old Bestiary window.
local function renameInventoryButton()
	local inventory = modules.game_inventory
	local button = inventory and inventory.inventoryWindow and inventory.inventoryWindow:recursiveGetChildById('logoutButton')
	if button then
		button:setText('Wiki')
		button:setTooltip('Open the Game Wiki: bestiary, items and hunting places.')
	end
end

local function onGameStart()
	renameInventoryButton()
end

local function onGameEnd()
	bestiaryProgress = {}
	bestiaryCompletedCount = 0
	activeFilter = 'all'
	huntFromCharacter = false
	selectedHunt = nil
	selectedHouse, houseTownIds = nil, {}
	-- The minimap widget outlives the session: a flag left there could never
	-- be removed by the wiki again and would show to the next character.
	removeMapFlag()
	hide()
	updateVisibleProgress()
end

function resizeWiki()
	if not wikiWindow then return end
	local rootSize = rootWidget:getSize()
	wikiWindow:setSize({width = math.min(740, rootSize.width - 16), height = math.min(530, rootSize.height - 16)})
end

function init()
	wikiWindow = g_ui.displayUI('wiki')

	local category = child('itemCategory')
	local seen = {}
	category:addOption('All')
	for _, item in ipairs(items) do
		if not seen[item.cat] then
			seen[item.cat] = true
			category:addOption(item.cat)
		end
	end
	category.onOptionChange = function(_, text)
		itemCategory = text
		refreshItemList(true)
	end
	child('bestiarySearch').onTextChange = function() refreshMonsterList(true) end
	child('itemSearch').onTextChange = function() refreshItemList(true) end
	child('houseSearch').onTextChange = function() refreshHouseList(true) end
	child('houseTown').onOptionChange = function(_, text)
		if filling then return end
		houseTown = 0
		local _, towns = houseData()
		for id, name in pairs(towns) do if name == text then houseTown = id end end
		refreshHouseList(true)
	end
	child('huntLevel').onValueChange = function(_, value) setHuntLevel(value) end
	child('huntLevel'):setValue(huntLevel)

	for index, id in ipairs({'healthStat', 'summonStat', 'expStat'}) do
		child(id).icon:setImageClip({x = 0, y = (index - 1) * 12, width = 12, height = 12})
	end
	-- The small map of the Bestiary only shows places: no walking, no marks of its own.
	local map = child('spotMap')
	map.autowalk = false
	map.guideFlags = nil
	map.onMouseRelease = function() return true end
	if map.onAddAutomapFlag then
		disconnect(g_game, {onAddAutomapFlag = map.onAddAutomapFlag, onRemoveAutomapFlag = map.onRemoveAutomapFlag})
	end
	for _, id in ipairs({'houseSpotMap', 'huntSpotMap'}) do
		map = child(id)
		map.autowalk = false
		map.guideFlags = nil
		map.onMouseRelease = function() return true end
		if map.onAddAutomapFlag then
			disconnect(g_game, {onAddAutomapFlag = map.onAddAutomapFlag, onRemoveAutomapFlag = map.onRemoveAutomapFlag})
		end
	end

	connect(g_game, {onGameStart = onGameStart, onGameEnd = onGameEnd})
	connect(rootWidget, {onGeometryChange = resizeWiki})
	ProtocolGame.registerExtendedOpcode(BESTIARY_OPCODE, onBestiaryOpcode, true)

	setTab(activeTab)
	renameInventoryButton()
end

local function build()
	if built or not g_things.isDatLoaded() then return end
	built = true
	refreshMonsterList(true)
	showMonster(selectedMonster)
	refreshItemList(true)
	showItem(selectedItem)
	refreshHunts()
end

function terminate()
	disconnect(rootWidget, {onGeometryChange = resizeWiki})
	disconnect(g_game, {onGameStart = onGameStart, onGameEnd = onGameEnd})
	ProtocolGame.unregisterExtendedOpcode(BESTIARY_OPCODE)
	removeMapFlag()
	if wikiWindow then wikiWindow:destroy() end
	wikiWindow, monsterRows, itemRows, houseRows, mapDots, mapFlag, built = nil, {}, {}, {}, {}, nil, false
	detailKey = nil
	houseTownIds = {}
end

function show()
	if not wikiWindow then return end
	resizeWiki()
	renameInventoryButton()
	build()
	refreshMonsterList(false)
	if activeTab == 'houses' then refreshHouseList(false) end
	-- A new login with the Hunting Guide already open: setTab is not called again.
	if activeTab == 'hunting' and not huntFromCharacter then
		huntFromCharacter = true
		useMyCharacter()
	end
	updateStatus()
	wikiWindow:show()
	wikiWindow:raise()
	wikiWindow:focus()
	requestProgress()
end

function hide()
	if wikiWindow then wikiWindow:hide() end
end

function toggle()
	if wikiWindow and wikiWindow:isVisible() then
		hide()
	else
		show()
	end
end
