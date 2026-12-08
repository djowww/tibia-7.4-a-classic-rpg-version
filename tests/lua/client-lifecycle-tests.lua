-- Lifecycle of the client modules with their own window, driven with a mock of
-- the OTClient API: init, hotkey while offline, login, server messages, show,
-- hide, logout, another character, terminate and reload. A nil error anywhere
-- fails the test, and so does a g_game handler or an opcode that a module
-- leaves behind after terminate.
local function clientFile(relative)
	for _, prefix in ipairs({'client/', 'Servidor/TFS/client/', 'Cliente/', '../../Cliente/'}) do
		local path = prefix .. relative
		local file = io.open(path, 'r')
		if file then file:close(); return path end
	end
	error('Client file not found: ' .. relative)
end

dofile(clientFile('modules/corelib/json.lua'))

-- Widgets -----------------------------------------------------------------
local METHOD = {'^set', '^get', '^is', '^add', '^remove', '^destroy', '^show$', '^hide$', '^raise$', '^focus',
	'^clear', '^ensure', '^center', '^zoom', '^floor', '^break', '^recursive', '^has', '^insert', '^resize', '^lock', '^unlock'}
local knownIds -- ids of the otui files of the module under test; nil = anything goes

local function isMethod(key)
	for _, pattern in ipairs(METHOD) do if key:find(pattern) then return true end end
	return false
end

local widget
local methods = {
	show = function(self) self._visible = true end,
	hide = function(self) self._visible = false end,
	setVisible = function(self, value) self._visible = value and true or false end,
	isVisible = function(self) return self._visible ~= false end,
	isDestroyed = function(self) return self._destroyed == true end,
	destroy = function(self)
		self._destroyed = true
		if self._parent then
			for index, other in ipairs(self._parent._children) do
				if other == self then table.remove(self._parent._children, index) break end
			end
		end
		if rawget(self, 'onDestroy') then self.onDestroy(self) end
	end,
	destroyChildren = function(self)
		for _, other in ipairs(self._children) do other._destroyed = true end
		self._children = {}
	end,
	getChildren = function(self) return self._children end,
	getChildCount = function(self) return #self._children end,
	getChildById = function(self, id) return self[id] end,
	recursiveGetChildById = function(self, id)
		assert(type(id) == 'string', 'recursiveGetChildById without an id')
		assert(not knownIds or knownIds[id], 'no widget with id "' .. id .. '" in the otui')
		self._byId[id] = self._byId[id] or widget(id, self)
		return self._byId[id]
	end,
	setText = function(self, text)
		assert(text ~= nil, 'setText(nil) on ' .. tostring(self._id))
		self._text = tostring(text)
	end,
	getText = function(self) return self._text or '' end,
	setTooltip = function(self, text) assert(text ~= nil, 'setTooltip(nil) on ' .. tostring(self._id)) end,
	setImageSource = function(self, text) assert(type(text) == 'string', 'setImageSource without a path') end,
	setOn = function(self, value) self._on = value and true or false end,
	isOn = function(self) return self._on == true end,
	setChecked = function(self, value) self._checked = value and true or false end,
	isChecked = function(self) return self._checked == true end,
	setValue = function(self, value)
		assert(type(value) == 'number', 'setValue needs a number')
		if self._value ~= value then
			self._value = value
			if rawget(self, 'onValueChange') then self.onValueChange(self, value) end
		end
	end,
	getValue = function(self) return self._value or 0 end,
	getWidth = function() return 200 end,
	getHeight = function() return 150 end,
	getSize = function() return {width = 800, height = 600} end,
	getTextSize = function() return {width = 10, height = 10} end,
	getPaddingLeft = function() return 0 end,
	getMarginBottom = function() return 0 end,
	getItem = function() return nil end,
	getClassName = function() return 'UIWidget' end,
	-- UIComboBox, as in corelib
	clearOptions = function(self) self._options, self._current = {}, -1 end,
	getOptionsCount = function(self) return #(self._options or {}) end,
	addOption = function(self, text, data)
		assert(type(text) == 'string', 'addOption needs a text')
		self._options = self._options or {}
		table.insert(self._options, {text = text, data = data})
		if #self._options == 1 then self:setCurrentOption(text) end
	end,
	setCurrentOption = function(self, text, dontSignal)
		for index, option in ipairs(self._options or {}) do
			if option.text == text and self._current ~= index then
				self._current = index
				if not dontSignal and rawget(self, 'onOptionChange') then self.onOptionChange(self, text, option.data) end
				return
			end
		end
	end,
	setCurrentOptionByData = function(self, data, dontSignal)
		for index, option in ipairs(self._options or {}) do
			if option.data == data and self._current ~= index then
				self._current = index
				if not dontSignal and rawget(self, 'onOptionChange') then self.onOptionChange(self, option.text, data) end
				return
			end
		end
	end,
	getCurrentOption = function(self) return self._options and self._options[self._current] end,
	-- UIMinimap, as in gamelib
	floorUp = function() end, floorDown = function() end, zoomIn = function() end, zoomOut = function() end,
	setCameraPosition = function(self, pos)
		assert(type(pos) == 'table' and pos.x and pos.y and pos.z, 'setCameraPosition needs a position')
		self._camera = {x = pos.x, y = pos.y, z = pos.z}
		if self.onCameraPositionChange then self.onCameraPositionChange(self, self._camera) end
	end,
	getCameraPosition = function(self) return self._camera or {x = 32369, y = 32241, z = 7} end,
	setCrossPosition = function(self, pos)
		assert(type(pos) == 'table', 'setCrossPosition needs a position')
		rawset(self, 'cross', rawget(self, 'cross') or widget('cross', self))
		pos.z = self:getCameraPosition().z -- the real one writes into the table it gets
		self.cross.pos = pos
	end,
	centerInPosition = function(self, other, pos)
		assert(type(other) == 'table' and type(pos) == 'table' and pos.x and pos.z, 'centerInPosition needs a widget and a position')
	end,
	addFlag = function(self, pos, icon, description, temporary)
		assert(pos and icon ~= nil and description, 'addFlag needs position, icon and description')
		if self:getFlag(pos) then return end
		local flag = widget('flag', self)
		flag.pos, flag.temporary = pos, temporary or false
		self._flags[#self._flags + 1] = flag
	end,
	getFlag = function(self, pos)
		for _, flag in ipairs(self._flags) do
			if not flag._destroyed and flag.pos.x == pos.x and flag.pos.y == pos.y and flag.pos.z == pos.z then return flag end
		end
	end,
	removeFlag = function(self, pos)
		local flag = self:getFlag(pos)
		if flag then flag:destroy() end
	end,
}

function widget(id, parent)
	local w = {_id = id, _parent = parent, _children = {}, _byId = {}, _flags = {}}
	if parent then parent._children[#parent._children + 1] = w end
	return setmetatable(w, {__index = function(self, key)
		if type(key) ~= 'string' or key:sub(1, 1) == '_' then return nil end
		if methods[key] then return methods[key] end
		if key:find('^on%u') then return nil end
		if not (knownIds and knownIds[key]) then
			if isMethod(key) then return function() end end
			if knownIds then return nil end
		end
		if not knownIds and (key == 'cross' or key == 'pos' or key == 'temporary') then return nil end
		local created = widget(key, self)
		rawset(self, key, created)
		return created
	end})
end

local function readIds(...)
	local ids = {}
	for _, relative in ipairs({...}) do
		local file = assert(io.open(clientFile(relative), 'r'))
		for id in file:read('*a'):gmatch('\n%s*id:%s*([%w_]+)') do ids[id] = true end
		file:close()
	end
	return ids
end

-- The client ------------------------------------------------------------------
local online, protocol, sent, events, handlers = false, nil, {}, {}, {}
local opcodes, jsonOpcodes, hooks = {}, {}, {}
local minimap, rootPanel
local displayed = {}

local function handlerCount(object)
	local count = 0
	for _, list in pairs(handlers[object] or {}) do count = count + #list end
	return count
end

local base = {
	json = json, tr = function(text, ...) return select('#', ...) > 0 and string.format(text, ...) or text end,
	AnchorTop = 1, AnchorBottom = 2, AnchorLeft = 3, AnchorRight = 4, KeyboardFocusReason = 1,
	GameExtendedOpcode = 80, ThingCategoryItem = 0, ThingCategoryCreature = 1,
	connect = function(object, signals)
		handlers[object] = handlers[object] or {}
		for name, callback in pairs(signals) do
			assert(type(callback) == 'function', 'connect ' .. name .. ' without a function')
			handlers[object][name] = handlers[object][name] or {}
			table.insert(handlers[object][name], callback)
		end
	end,
	disconnect = function(object, signals)
		for name, callback in pairs(signals) do
			local list = handlers[object] and handlers[object][name] or {}
			for index, other in ipairs(list) do
				if other == callback then table.remove(list, index) break end
			end
		end
	end,
	scheduleEvent = function(callback, delay)
		local event = {callback = callback}
		events[#events + 1] = event
		return event
	end,
	removeEvent = function(event) assert(type(event) == 'table', 'removeEvent without an event'); event.removed = true end,
	displayInfoBox = function() return widget('infoBox') end,
	displayGeneralBox = function() return widget('generalBox') end,
	ProtocolGame = {
		registerExtendedOpcode = function(opcode, callback)
			assert(type(callback) == 'function' and not opcodes[opcode], 'Opcode is already taken.')
			opcodes[opcode] = callback
		end,
		unregisterExtendedOpcode = function(opcode)
			assert(opcodes[opcode], 'Opcode is not registered.')
			opcodes[opcode] = nil
		end,
		registerExtendedJSONOpcode = function(opcode, callback)
			assert(type(callback) == 'function' and not jsonOpcodes[opcode], 'Opcode is already taken.')
			jsonOpcodes[opcode] = callback
		end,
		unregisterExtendedJSONOpcode = function(opcode)
			assert(jsonOpcodes[opcode], 'Opcode is not registered.')
			jsonOpcodes[opcode] = nil
		end,
	},
	NetworkData = {decode = function(buffer) return pcall(json.decode, buffer) end, warn = function() end},
	g_clock = {millis = function() return 1000 end},
	g_platform = {openUrl = function() end},
	g_settings = {getNode = function() return nil end, setNode = function() end, save = function() end,
		getBoolean = function() return true end, set = function() end},
	g_things = {
		isDatLoaded = function() return true end,
		getThingType = function() return {getExactSize = function() return 32 end} end,
		getThingTypes = function() return {{getId = function() return 3031 end, getSprites = function() return {1} end}} end,
	},
	g_sprites = {getSpritesCount = function() return 10 end},
	g_map = {getTile = function() return nil end, isLookPossible = function() return true end},
	g_mouse = {}, g_keyboard = {},
}
base.addEvent = function(callback) return base.scheduleEvent(callback, 0) end
base.cycleEvent = function(callback) return base.scheduleEvent(function() callback() end, 0) end
base.table = setmetatable({contains = function(list, value)
	for _, other in pairs(list) do if other == value then return true end end
	return false
end}, {__index = table})
base.g_game = {
	isOnline = function() return online end,
	getProtocolGame = function() return online and protocol or nil end,
	getFeature = function() return true end,
	getCharacterName = function() return 'Tester' end,
	getLocalPlayer = function()
		if not online then return nil end
		return {getPosition = function() return {x = 32369, y = 32241, z = 7} end,
			getVocation = function() return 1 end, getLevel = function() return 30 end}
	end,
}
base.g_ui = {
	displayUI = function(name)
		displayed[name] = widget(name)
		return displayed[name]
	end,
	createWidget = function(style, parent)
		assert(type(style) == 'string', 'createWidget without a style')
		return widget(style, parent)
	end,
	getRootWidget = function() return base.rootWidget end,
}
base.modules = {
	game_interface = {
		addMenuHook = function(category, name, callback, condition)
			assert(type(callback) == 'function' and type(condition) == 'function', 'menu hook without its functions')
			hooks[category] = hooks[category] or {}
			hooks[category][name] = {callback = callback, condition = condition}
		end,
		removeMenuHook = function(category) hooks[category] = {} end,
		getRootPanel = function() return rootPanel end,
	},
	client_topmenu = {addRightGameToggleButton = function(id) return widget(id) end},
	game_textmessage = {displayFailureMessage = function(text) assert(type(text) == 'string') end},
}

local function reset()
	online, protocol, sent, events, handlers = false, nil, {}, {}, {}
	opcodes, jsonOpcodes, hooks = {}, {}, {}
	minimap, rootPanel = widget('minimap'), widget('root')
	base.rootWidget = widget('rootWidget')
	base.modules.game_minimap = {minimapWidget = minimap}
	base.modules.game_inventory = nil
end

local function load(name, relative, ids)
	knownIds = ids
	local env = setmetatable({}, {__index = function(_, key)
		local value = base[key]
		if value == nil then value = _G[key] end
		return value
	end})
	env.dofile = function(path) return dofile(clientFile(path:gsub('^/', ''))) end
	local chunk = assert(loadfile(clientFile(relative)))
	setfenv(chunk, env)
	chunk()
	base.modules[name] = env
	return env
end

local function runEvents()
	for _ = 1, 20 do -- a timer may arm another one
		local pending = events
		events = {}
		if #pending == 0 then return end
		for _, event in ipairs(pending) do
			if not event.removed then event.removed = true; event.callback() end
		end
	end
end

local function signal(name, ...)
	local list = {}
	for _, callback in ipairs(handlers[base.g_game] and handlers[base.g_game][name] or {}) do list[#list + 1] = callback end
	for _, callback in ipairs(list) do callback(...) end
end

local function login()
	online = true
	sent = {}
	protocol = {
		sendExtendedOpcode = function(_, opcode, buffer)
			assert(type(buffer) == 'string', 'opcode buffer must be a string')
			sent[#sent + 1] = {opcode = opcode, buffer = buffer}
		end,
		sendExtendedJSONOpcode = function(self, opcode, data) self:sendExtendedOpcode(opcode, json.encode(data)) end,
	}
	signal('onGameStart')
	runEvents()
end

local function logout()
	online = false
	signal('onGameEnd')
	runEvents()
end

local function receive(opcode, buffer)
	if opcodes[opcode] then opcodes[opcode](protocol, opcode, buffer) end
	if jsonOpcodes[opcode] then jsonOpcodes[opcode](protocol, opcode, json.decode(buffer)) end
	runEvents()
end

local function sentTo(opcode, pattern)
	for _, entry in ipairs(sent) do
		if entry.opcode == opcode and entry.buffer:find(pattern, 1, true) then return true end
	end
	return false
end

local function assertClean(name)
	assert(handlerCount(base.g_game) == 0, name .. ' leaves a g_game handler behind after terminate')
	assert(handlerCount(base.rootWidget) == 0, name .. ' leaves a root widget handler behind after terminate')
	assert(next(opcodes) == nil and next(jsonOpcodes) == nil, name .. ' leaves an opcode registered after terminate')
	for category, list in pairs(hooks) do
		assert(next(list) == nil, name .. ' leaves the menu hook "' .. category .. '" behind after terminate')
	end
end

-- Runs the same story twice: the second time is a module reload while online.
local function lifecycle(name, relative, ids, story)
	reset()
	local module = load(name, relative, ids)
	module.init()
	story(module, false)
	module.terminate()
	assertClean(name)
	runEvents() -- a timer armed before terminate must not touch the destroyed window

	module = load(name, relative, ids)
	online = true
	module.init()
	runEvents()
	story(module, true)
	logout()
	module.terminate()
	assertClean(name .. ' (reload)')
	runEvents()
end

-- Houses ------------------------------------------------------------------
local HOUSE_LIST = table.concat({
	'H|1|Harbour Place 1|1|5000|250|40|2|0|100,100,7;101,100,7|100,101,7|0|',
	'H|2|' .. string.rep('Very Long House Name ', 5) .. '|1|9000|450|60|3|1|200,100,6|200,101,6|1|Somebody With A Long Name',
	'H|3|Lonely Hut|2|1000|50|10|1|0||300,300,7|0|',
	'H|bad|Broken line',
}, '\n')

local function door(x, y, z)
	return {getPosition = function() return {x = x, y = y, z = z} end, isItem = function() return true end,
		getId = function() return 1630 end}
end

local function houseStory(module)
	module.toggleWindow() -- hotkey before any login
	module.confirm()
	login()
	assert(sentTo(137, 'sync'), 'houses must ask for the list after login')
	module.openWindow() -- opened before the list arrived
	receive(137, 'R|0|0|0')
	receive(137, 'T|1|Thais\nT|2|Carlin')
	receive(137, HOUSE_LIST)
	local houses, towns, mine = module.getHouses()
	assert(houses[1] and houses[2] and houses[3] and towns[2] == 'Carlin' and mine == 0)
	assert(#houses[1].doors == 2 and houses[3].entry.z == 7)
	local buy, leave, show = hooks.houses['Buy house'], hooks.houses['Leave house'], hooks.houses['Show house']
	assert(buy.condition(nil, door(100, 100, 7), door(100, 100, 7)) and not leave.condition(nil, door(100, 100, 7), door(100, 100, 7)))
	assert(not buy.condition(nil, door(200, 100, 6), door(200, 100, 6)), 'an owned house is not for sale')
	assert(not buy.condition(nil, door(5, 5, 5), door(5, 5, 5)) and not buy.condition(nil, nil, nil))
	buy.callback(nil, door(100, 100, 7), door(100, 100, 7))
	sent = {}
	module.confirm()
	assert(sentTo(137, 'buy|1|100|100|7'))
	receive(137, 'M|1|' .. (os.time() + 86400) .. '|0')
	receive(137, 'U|1|1|Tester')
	assert(leave.condition(nil, door(101, 100, 7), door(101, 100, 7)) and not buy.condition(nil, door(300, 300, 7), door(300, 300, 7)))
	show.callback(nil, door(200, 100, 6), door(200, 100, 6))
	module.selectHouse(2, false)
	module.selectHouse(3, true)
	module.floor(-1); module.floor(1); module.zoom(1); module.zoom(-1)
	for _, key in ipairs({'name', 'sqm', 'price', 'price'}) do module.sortBy(key) end
	for _, key in ipairs({'free', 'owned', 'mine', 'free'}) do module.toggleShow(key) end
	module.markSelected(); module.markSelected()
	module.actionSelected() -- "My house"
	module.actionSelected() -- "Leave house"
	sent = {}
	module.confirm()
	assert(sentTo(137, 'leave|1'))
	receive(137, 'M|0|0|0')
	receive(137, 'U|99|0|') -- a house this client does not know
	receive(137, 'R|0|0|0') -- a new list while the window is open
	module.cancel()
	module.closeWindow()
	logout()
	local left = module.getHouses()
	assert(next(left) == nil, 'the house list of the last character must not stay')
	assert(not buy.condition(nil, door(100, 100, 7), door(100, 100, 7)))
	module.toggleWindow() -- hotkey at the character list
	login()
end

-- The town list of the window is filled when the list arrives, not only when it opens.
local function houseTownsStory(module)
	login()
	module.openWindow()
	receive(137, 'R|0|0|0')
	receive(137, 'T|1|Thais\nT|2|Carlin')
	receive(137, 'H|1|Harbour Place 1|1|5000|250|40|2|0|100,100,7|100,101,7|0|')
	local box = displayed.housewindow.townBox
	assert(box:getOptionsCount() == 1, 'the town list must fill when the houses arrive with the window open')
	receive(137, HOUSE_LIST) -- the next packet brings a house of another town
	assert(box:getOptionsCount() == 2 and box:getCurrentOption().data == 2, 'the nearest town is chosen once the list is whole')
	receive(137, 'U|1|1|Somebody')
	box.onOptionChange(box, 'Thais', 1) -- the player picks a town: later packets leave it alone
	receive(137, HOUSE_LIST)
	module.closeWindow(); module.openWindow()
	assert(box:getOptionsCount() == 2)
	logout()
end

-- Furniture ---------------------------------------------------------------
local function furnitureStory(module, reloaded)
	local wrap = hooks.furniture['Wrap']
	local chair = {getPosition = function() return {x = 10, y = 10, z = 7} end, isItem = function() return true end,
		getId = function() return 2775 end}
	local inBackpack = {getPosition = function() return {x = 0xffff, y = 64, z = 0} end, isItem = function() return true end,
		getId = function() return 2775 end}
	assert(not wrap.condition(nil, chair, chair), 'nothing is furniture before the server says so')
	login()
	assert(sentTo(143, 'sync'))
	receive(143, 'ids|2775,2776')
	receive(143, 'ids|x') -- garbage keeps the last list
	assert(wrap.condition(nil, chair, chair))
	assert(not wrap.condition(nil, inBackpack, inBackpack) and not wrap.condition(nil, nil, nil))
	sent = {}
	wrap.callback(nil, chair, chair)
	assert(sentTo(143, 'wrap|10|10|7|2775'))
	-- a house door with furniture on it: both modules answer the same click
	if hooks.houses then
		for _, hook in pairs(hooks.houses) do hook.condition(nil, chair, chair) end
	end
	logout()
	wrap.callback(nil, chair, chair) -- a menu left open across the logout
	login()
	assert(not wrap.condition(nil, chair, chair), 'the list of the last session must not stay')
end

-- Task board --------------------------------------------------------------
local function taskStory(module)
	module.setTab('wanted') -- before any login
	module.hide()
	login()
	assert(sentTo(140, 'sync'))
	local state = {a = 'state', open = 0, range = 'Novice', min = 1, max = 19, offers = {
		{name = string.rep('long name ', 6), kills = 30, gold = 500, xp = 1000, look = {21, 0, 0, 0, 0}},
		{name = 'rat', kills = 20, gold = 50, xp = 100},
	}, active = 1, kills = 3, done = 1, limit = 3, reset = 3600}
	receive(140, json.encode(state))
	receive(140, json.encode({a = 'kill', kills = 4}))
	state.open, state.town = 1, 'Thais'
	receive(140, json.encode(state))
	receive(140, json.encode({a = 'kill', kills = 5}))
	module.setTab('wanted')
	receive(140, json.encode({a = 'wanted', list = {{name = 'Killer', level = 50, gold = 12345, online = 1, look = {128, 1, 2, 3, 4}},
		{name = 'Other', level = 8, gold = 100, online = 0}}, mine = 0, perLevel = 100}))
	receive(140, json.encode({a = 'wanted', list = {}, mine = 500}))
	module.setTab('tasks')
	receive(140, json.encode({a = 'state', open = 0, offers = {}, active = 0, kills = 0, done = 3, limit = 3, reset = 10}))
	receive(140, '{"a":"state"}')
	receive(140, 'not json')
	receive(140, '[1,2]')
	module.hide()
	logout()
	receive(140, json.encode({a = 'kill', kills = 9})) -- a late packet
	login()
end

-- Store -------------------------------------------------------------------
local function shopStory(module)
	module.toggle() -- hotkey before any login
	module.buy()
	module.toggleHistory()
	module.toggleHistory()
	login()
	assert(sentTo(201, '"init"'))
	local categories = {action = 'categories', status = {points = 7, buyUrl = 'https://example.org/coins'}, data = {
		{type = 'item', item = 3003, name = 'Utilities', offers = {
			{type = 'item', item = 3003, count = 1, cost = 2, title = 'Rope', description = 'Climb.'},
			{type = 'item', item = 2873, count = 1, cost = 50, title = string.rep('Very long offer ', 6), description = ''},
		}},
		{type = 'item', item = 2854, name = 'Empty'},
	}}
	receive(201, json.encode(categories))
	assert(not module.shop:isVisible(), 'the answer to the login request must not open the Store')
	sent = {}
	module.toggle()
	assert(sentTo(201, '"open":true'))
	categories.open = true
	receive(201, json.encode(categories))
	assert(module.shop:isVisible())
	module.selectCategory(2); module.selectCategory(1); module.selectCategory(0); module.selectCategory(9)
	module.selectOffer(2); module.buy() -- too expensive
	module.selectOffer(1); module.buy(); sent = {}; module.buy()
	assert(sentTo(201, '"buy"'))
	receive(201, json.encode({action = 'message', data = {title = 'Success!', msg = 'You bought Rope!'}, status = {points = 5}}))
	module.toggleHistory()
	receive(201, json.encode({action = 'history', data = {
		{type = 'item', item = 3003, count = 1, cost = 2, title = 'Rope', description = 'Bought on 2026-12-07 21:14:02 for 2 points.'},
		{type = 'image', title = 'Old', cost = 5},
	}}))
	module.buy()
	module.toggleHistory()
	-- two double clicks in a row on an offer arm the button, they do not buy
	module.selectCategory(0)
	local row = displayed.shop.offerPanel.offers:getChildren()[1]
	sent = {}
	row.onDoubleClick(); row.onDoubleClick()
	assert(not sentTo(201, '"buy"'), 'a double click on the list must never confirm a purchase')
	module.openPointsPage()
	receive(201, json.encode({action = 'categories', data = {}})) -- every offer retired
	module.buy()
	receive(201, json.encode({action = 'message', data = {title = 'Error!', msg = 'Only in town.', pz = true}}))
	assert(not module.shop:isVisible())
	receive(201, '{"action":"message"}')
	receive(201, '[]')
	module.toggle()
	logout()
	module.toggle()
	login()
	assert(not module.shop:isVisible(), 'a Store button pressed at the character list must not open it later')
	-- the same character again: the server does not repeat the History for ten seconds
	categories.open = true
	module.toggle()
	receive(201, json.encode(categories))
	module.toggleHistory()
	assert(#displayed.shop.offerPanel.offers:getChildren() == 2, 'the history of the same character must survive a relog')
	module.toggleHistory()
end

-- Game Wiki ---------------------------------------------------------------
local function wikiStory(module)
	module.toggle() -- hotkey before any login
	module.hide()
	login()
	module.show()
	assert(sentTo(124, 'getProgress'))
	receive(124, json.encode({action = 'progress', completed = 1, data = {Rat = 1000, ['Cave Rat'] = 120, Demon = 1, Troll = 500}}))
	receive(124, json.encode({action = 'update', monster = 'rat', kills = 1000, completed = 2}))
	receive(124, json.encode({action = 'update', monster = 'unknown beast', kills = 5}))
	receive(124, json.encode({action = 'progress'}))
	receive(124, 'not json')
	for _, filter in ipairs({'missing', 'discovered', 'all', 'bogus'}) do module.setProgressFilter(filter) end
	module.openMonsterByName('Rat'); module.openMonsterByName('Demon'); module.openMonsterByName('Nobody')
	for index = 1, 130 do module.openMonster(index) end
	-- every entry of the generated data, fully open
	local catalog = dofile(clientFile('modules/game_wiki/data/monsters.lua'))
	local all = {}
	for _, monster in ipairs(catalog.monsters) do all[monster.name] = 1000 end
	receive(124, json.encode({action = 'progress', completed = #catalog.monsters, data = all}))
	for index = 1, #catalog.monsters do module.openMonster(index) end
	for index = 1, #dofile(clientFile('modules/game_wiki/data/items.lua')) do module.openItem(index) end
	for _, mode in ipairs({'solo', 'party'}) do
		module.setHuntMode(mode)
		for _, vocation in ipairs({'K', 'P', 'S', 'D'}) do
			module.setHuntVocation(vocation)
			for level = 1, 150, 7 do
				module.setHuntLevel(level)
				for _, row in ipairs(displayed.wiki:recursiveGetChildById('huntList'):getChildren()) do row.onClick() end
			end
		end
	end
	module.openItemByName('rope'); module.openItem(1); module.openItem(99999)
	for _, tab in ipairs({'itempedia', 'hunting', 'houses', 'bogus', 'bestiary'}) do module.setTab(tab) end
	for _, vocation in ipairs({'K', 'P', 'S', 'D'}) do
		module.setHuntVocation(vocation)
		for _, level in ipairs({1, 8, 20, 60, 150, 9999, -5}) do module.setHuntLevel(level) end
	end
	module.setHuntMode('party'); module.setHuntLevel(40); module.setHuntMode('solo')
	module.useMyCharacter()
	module.showOnMap(100, 100, 7, 'Rat'); module.showOnMap(200, 200, 8, 'Demon')
	module.setTab('houses')
	for _, filter in ipairs({'free', 'owned', 'guildhall', 'all'}) do module.setHouseFilter(filter) end
	module.showHouseOnMap(); module.openHouseWindow(); module.onHousesChanged()
	module.resizeWiki()
	logout()
	receive(124, json.encode({action = 'update', monster = 'rat', kills = 3})) -- a late packet
	module.toggle() -- hotkey at the character list
	login()
	module.show()
end

-- The Houses tab of the wiki with the live list of game_houses.
local function wikiHousesStory()
	reset()
	local ids = readIds('modules/game_wiki/wiki.otui', 'modules/game_houses/houses.otui', 'modules/game_houses/housewindow.otui')
	local houses = load('game_houses', 'modules/game_houses/houses.lua', ids)
	houses.init()
	local wiki = load('game_wiki', 'modules/game_wiki/wiki.lua', ids)
	wiki.init()
	login()
	wiki.show()
	wiki.setTab('houses')
	receive(137, 'R|2|0|3')
	receive(137, 'T|1|Thais\nT|2|Carlin')
	receive(137, HOUSE_LIST)
	local list = houses.getHouses()
	wiki.showHouse(2)
	-- Ctrl + mouse wheel over the small map changes its floor; the cross follows it.
	local spot = displayed.wiki:recursiveGetChildById('houseSpotMap')
	assert(list[2].entry.z == 6 and spot.cross)
	spot._camera = {x = 200, y = 101, z = 7}
	spot:setCrossPosition(spot.cross.pos) -- UIMinimap:onCameraPositionChange
	assert(list[2].entry.z == 6, 'the small map of the wiki must not write into the house list')
	wiki.showHouseOnMap(); wiki.openHouseWindow()
	for _, filter in ipairs({'free', 'owned', 'guildhall', 'all'}) do wiki.setHouseFilter(filter) end
	receive(137, 'U|2|0|')
	receive(137, 'R|0|0|0')
	logout()
	login()
	wiki.show()
	logout()
	wiki.terminate()
	houses.terminate()
	assertClean('game_wiki + game_houses')
	base.modules.game_wiki, base.modules.game_houses = nil, nil
end

-- Market ------------------------------------------------------------------
local function marketStory(module)
	module.toggle() -- hotkey before any login
	login()
	module.show()
	assert(sentTo(202, '"init"'))
	receive(202, json.encode({action = 'message', data = {ok = false, pz = true, text = 'Only in town.'}}))
	module.show()
	receive(202, json.encode({action = 'init', data = {version = 2, retiredPendingStatus = true,
		categories = {{id = 'all', name = 'All items'}, {id = 'runes', name = 'Runes'}}}}))
	receive(202, json.encode({action = 'balances', data = {bank = 0, wallet = 1234, pending = {count = 1, gold = 10, items = 2, antigas = 0}}}))
	receive(202, json.encode({action = 'balances', data = {bank = 0, wallet = 0}}))
	module.refreshView()
	module.browse()
	module.hide()
	logout()
	module.toggle()
	login()
end

-- Ground rarity ----------------------------------------------------------------
local function groundStory(module)
	module.updateMarks()
	login()
	assert(sentTo(129, 'H|1'))
	receive(129, '{"seq":1,"event":"ready","version":1}')
	receive(129, '{"seq":2,"event":"reset"}')
	receive(129, '{"seq":3,"event":"tile","position":{"x":100,"y":100,"z":7},"items":[{"itemId":3031,"stackpos":1,"tier":2}]}')
	receive(129, '{"seq":4,"event":"tile","position":{"x":100,"y":100,"z":7},"items":[]}')
	receive(129, '{"seq":5,"event":"tile"}')
	receive(129, 'garbage')
	assert(module.restoreMark(nil) == false)
	module.updateMarks()
	logout()
	module.updateMarks()
	login()
end

lifecycle('game_groundrarity', 'modules/game_groundrarity/groundrarity.lua', nil, groundStory)
lifecycle('game_houses', 'modules/game_houses/houses.lua', readIds('modules/game_houses/houses.otui', 'modules/game_houses/housewindow.otui'), houseStory)
lifecycle('game_houses', 'modules/game_houses/houses.lua', readIds('modules/game_houses/houses.otui', 'modules/game_houses/housewindow.otui'), houseTownsStory)
lifecycle('game_furniture', 'modules/game_furniture/furniture.lua', nil, furnitureStory)
lifecycle('game_taskboard', 'modules/game_taskboard/taskboard.lua', readIds('modules/game_taskboard/taskboard.otui'), taskStory)
lifecycle('game_shop', 'modules/game_shop/shop.lua', readIds('modules/game_shop/shop.otui'), shopStory)
lifecycle('game_wiki', 'modules/game_wiki/wiki.lua', readIds('modules/game_wiki/wiki.otui'), wikiStory)
wikiHousesStory()
lifecycle('game_market_antigas', 'modules/game_market_antigas/market.lua', nil, marketStory)

print('client lifecycle tests passed')
