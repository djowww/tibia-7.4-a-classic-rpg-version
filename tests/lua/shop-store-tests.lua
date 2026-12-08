-- Store window of the client (client/modules/game_shop): categories, offer
-- list, search, two-click buy and history, driven with a mock of the UI.
local sent, events = {}, {}
local function widget(style)
	local w = {style = style, children = {}, text = '', on = false, visible = true, enabled = true}
	local methods = {
		setText = function(self, t) self.text = tostring(t) end,
		getText = function(self) return self.text end,
		setOn = function(self, v) self.on = v end,
		isOn = function(self) return self.on end,
		setVisible = function(self, v) self.visible = v end,
		isVisible = function(self) return self.visible end,
		show = function(self) self.visible = true end,
		hide = function(self) self.visible = false end,
		setEnabled = function(self, v) self.enabled = v end,
		setColor = function(self, c) self.color = c end,
		setItemId = function(self, id) self.itemId = id end,
		getItem = function(self) return {isFluidContainer = function() return self.itemId == 2873 end} end,
		setItemCount = function(self, count) self.itemCount = count end,
		destroyChildren = function(self) self.children = {} end,
	}
	return setmetatable(w, {__index = function(self, key)
		if methods[key] then return methods[key] end
		if key:match('^set') or key == 'raise' or key == 'focus' or key == 'destroy' then return function() end end
		local child = widget(key)
		rawset(self, key, child)
		return child
	end})
end
local window = widget('shop')
g_ui = {
	displayUI = function() return window end,
	createWidget = function(style, parent) local w = widget(style) table.insert(parent.children, w) return w end,
}
g_game = {
	isOnline = function() return true end,
	getFeature = function() return true end,
	getCharacterName = function() return 'Tester' end,
	getProtocolGame = function() return {sendExtendedJSONOpcode = function(_, _, data) table.insert(sent, data) end} end,
}
g_platform = {openUrl = function() end}
GameExtendedOpcode = 1
ProtocolGame = {registerExtendedJSONOpcode = function() end, unregisterExtendedJSONOpcode = function() end}
modules = {client_topmenu = {addRightGameToggleButton = function() return widget('button') end}}
function connect() end
function disconnect() end
function tr(text) return text end
function scheduleEvent(callback) table.insert(events, callback) return callback end
function removeEvent(event) for i, e in ipairs(events) do if e == event then table.remove(events, i) end end end

local failures = {}
modules.game_textmessage = {displayFailureMessage = function(text) table.insert(failures, text) end}
dofile('client/modules/game_shop/shop.lua')
init()

toggle()
assert(sent[#sent].action == 'init' and sent[#sent].data.open == true and not window.visible, 'the button asks the server before opening')
onExtendedJSONOpcode(nil, 201, {action = 'message', data = {title = 'Error!', msg = 'You can only use the Store inside a protection zone.', pz = true}})
assert(not window.visible and failures[1] == 'You can only use the Store inside a protection zone.', 'outside a protection zone the store stays closed')
toggle()
onExtendedJSONOpcode(nil, 201, {action = 'categories', open = false, data = {}})
assert(not window.visible, 'a late answer to the login request does not open the store')
sent = {}

local function check(name, ok) assert(ok, name) print('ok - ' .. name) end
local function rows() return window.offerPanel.offers.children end
local function names() local list = {} for _, row in ipairs(rows()) do table.insert(list, row.name.text) end return table.concat(list, ',') end

onExtendedJSONOpcode(nil, 201, {action = 'categories', status = {points = 6, buyUrl = 'https://example.org'}, data = {
	{name = 'Premium Points', type = 'item', item = 5130, offers = {{type = 'item', item = 5130, count = 1, cost = 2, title = 'Antigas Coin', description = 'Coin.'}}},
	{name = 'Utilities', type = 'item', item = 3460, offers = {
		{type = 'item', item = 3725, count = 100, cost = 5, title = '100 X Brown Mushroom', description = 'Food.'},
		{type = 'item', item = 3457, count = 1, cost = 10, title = 'Light Shovel', description = 'Shovel.'}}},
}})
check('the store opens with the answer of the server', window.visible)
check('home lists every offer and one row per category', names() == 'Antigas Coin,100 X Brown Mushroom,Light Shovel' and #window.categoryPanel.categories.children == 3)
check('balance and Get points come from the server status', window.points.text == '6' and window.getPoints.visible)
check('first offer is selected', window.detail.title.text == 'Antigas Coin' and rows()[1].on)

selectCategory(2)
check('a category shows only its offers and selects the first', names() == '100 X Brown Mushroom,Light Shovel' and window.detail.title.text == '100 X Brown Mushroom')
check('an offer above the balance is red and cannot be bought', rows()[2].price.color == '#f55e5e')
selectOffer(3)
check('unaffordable offer disables Buy', window.detail.buyButton.enabled == false)
buy()
check('buying it sends nothing', #sent == 0)

window.categoryPanel.search.text = 'mush'
window.categoryPanel.search.onTextChange()
check('search filters by title and moves the selection', names() == '100 X Brown Mushroom' and window.detail.title.text == '100 X Brown Mushroom')

buy()
check('first click only arms the button', #sent == 0 and window.detail.buyButton.text == 'Confirm?')
buy()
local request = sent[1]
check('second click buys with the server indexes', request and request.action == 'buy' and request.data.category == 2 and request.data.offer == 1 and request.data.cost == 5)

onExtendedJSONOpcode(nil, 201, {action = 'message', data = {title = 'Success!', msg = 'You bought it!'}, status = {points = 1}})
check('the answer shows in the window', window.detail.message.text == 'You bought it!' and window.detail.message.color == '#5fd65f' and window.points.text == '1')

toggleHistory()
onExtendedJSONOpcode(nil, 201, {action = 'history', data = {{type = 'item', item = 3725, cost = 5, title = '100 X Brown Mushroom', description = 'Bought on 2026-12-07 21:14:02 for 5 points.'}}})
check('history asks the server and lists the purchases', sent[2].action == 'history' and names() == '100 X Brown Mushroom' and window.detail.title.text == '1 purchase' and window.detail.cost.text == '5')
check('history cannot buy', window.detail.buyButton.enabled == false)
toggleHistory()
check('back to the offers', window.viewButton.text == 'History' and #rows() == 1)
onExtendedJSONOpcode(nil, 201, {action = 'message', data = {title = 'Error!', msg = 'pz', pz = true}})
check('leaving the protection zone closes the store on the next request', not window.visible and failures[2] == 'pz')
print('shop store tests passed')
