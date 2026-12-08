-- Houses without "!" commands. The server sends the house list (opcode 137);
-- a right click on a house door shows "Buy house" when it is free and
-- "Leave house" when it is yours. The server checks everything again.
local OPCODE = 137
local GOLD_COIN, PLATINUM_COIN = 3031, 3035
local MENU = 'houses'

houses = {}        -- id -> {id, name, town, price, rent, sqm, beds, owned, doors, entry, guildhall, owner}
towns = {}         -- id -> name
local doorIndex = {} -- "x,y,z" -> house id
local myHouse = 0
local myPaidUntil, myWarnings = 0, 0
local refreshWindow -- set below; redraws the Houses window when data changes
local townPending = false -- the window opened before the list: its town is still to be chosen

local window
local pending -- {action = 'buy'|'leave', house = h, pos = position}

local function formatNumber(value)
  local text = tostring(math.floor(tonumber(value) or 0))
  local formatted = text:reverse():gsub('(%d%d%d)', '%1,'):reverse()
  if formatted:sub(1, 1) == ',' then formatted = formatted:sub(2) end
  return formatted
end

local function key(pos)
  return pos.x .. ',' .. pos.y .. ',' .. pos.z
end

local function send(text)
  local protocol = g_game.getProtocolGame()
  if protocol and g_game.isOnline() and g_game.getFeature(GameExtendedOpcode) then
    protocol:sendExtendedOpcode(OPCODE, text)
  end
end

local function reset()
  houses, towns, doorIndex, myHouse = {}, {}, {}, 0
  myPaidUntil, myWarnings = 0, 0
end

local function readPosition(text)
  local x, y, z = (text or ''):match('^(%d+),(%d+),(%d+)$')
  if x then return {x = tonumber(x), y = tonumber(y), z = tonumber(z)} end
end

local function readMine(fields)
  myHouse = tonumber(fields[2]) or 0
  myPaidUntil = tonumber(fields[3]) or 0
  myWarnings = tonumber(fields[4]) or 0
end

local function readHouse(fields)
  local h = {
    id = tonumber(fields[2]), name = fields[3], town = tonumber(fields[4]),
    price = tonumber(fields[5]) or 0, rent = tonumber(fields[6]) or 0,
    sqm = tonumber(fields[7]) or 0, beds = tonumber(fields[8]) or 0,
    owned = fields[9] == '1', doors = {},
    entry = readPosition(fields[11]), guildhall = fields[12] == '1', owner = fields[13] or ''
  }
  if not h.id then return end
  for x, y, z in (fields[10] or ''):gmatch('(%d+),(%d+),(%d+)') do
    local pos = {x = tonumber(x), y = tonumber(y), z = tonumber(z)}
    table.insert(h.doors, pos)
    doorIndex[key(pos)] = h.id
  end
  h.entry = h.entry or h.doors[1] or {x = 0, y = 0, z = 7}
  houses[h.id] = h
end

local function onOpcode(protocol, opcode, buffer)
  if type(buffer) ~= 'string' then return end
  local listChanged = false
  for line in buffer:gmatch('[^\n]+') do
    local fields = {}
    for field in (line .. '|'):gmatch('([^|]*)|') do table.insert(fields, field) end
    local kind = fields[1]
    if kind == 'R' or kind == 'T' or kind == 'H' then listChanged = true end
    if kind == 'R' then
      reset()
      readMine(fields)
    elseif kind == 'T' then
      local id = tonumber(fields[2])
      if id then towns[id] = fields[3] end
    elseif kind == 'H' then
      readHouse(fields)
    elseif kind == 'U' then
      local h = houses[tonumber(fields[2]) or -1]
      if h then
        h.owned = fields[3] == '1'
        h.owner = fields[4] or ''
      end
    elseif kind == 'M' then
      readMine(fields)
      if myHouse > 0 and houses[myHouse] then houses[myHouse].owned = true end
    end
  end
  if refreshWindow then refreshWindow(listChanged) end
  if modules.game_wiki and modules.game_wiki.onHousesChanged then modules.game_wiki.onHousesChanged() end
end

-- The house of a door under the mouse, or nil.
local function houseAt(lookThing, useThing)
  for _, thing in ipairs({useThing, lookThing}) do
    if thing and thing.getPosition then
      local pos = thing:getPosition()
      if pos and pos.x ~= 0xffff then
        local id = doorIndex[key(pos)]
        if id then return houses[id], pos end
      end
    end
  end
end

local function hide()
  pending = nil
  if window then window:hide() end
end

local function showConfirm(action, h, pos)
  pending = {action = action, house = h, pos = pos}
  window:setText(h.name)
  window.price.icon:setItemId(GOLD_COIN)
  window.price.icon:setItemCount(100)
  window.price.icon:setShowCount(false)
  window.price.value:setText(formatNumber(h.price))
  window.price.unit:setText('gold')
  window.rent.icon:setItemId(PLATINUM_COIN)
  window.rent.icon:setItemCount(10)
  window.rent.icon:setShowCount(false)
  window.rent.value:setText(formatNumber(h.rent))
  window.rent.unit:setText('/ week')
  window.size:setText(h.sqm .. ' sqm')
  window.beds:setText(h.beds .. (h.beds == 1 and ' bed' or ' beds'))
  window.rent:removeAnchor(AnchorTop)
  if action == 'buy' then
    window.price:setVisible(true)
    window.rent:addAnchor(AnchorTop, 'price', AnchorBottom)
    window.okButton:setText('Buy')
    window.note:setText(towns[h.town] or '')
    window.note:setColor('#9A9A9A')
  else
    window.price:setVisible(false)
    window.rent:addAnchor(AnchorTop, 'parent', AnchorTop)
    window.okButton:setText('Leave')
    window.note:setText('Your items go to the depot.')
    window.note:setColor('#E08A6A')
  end
  window:show()
  window:raise()
  window:focus()
end

function confirm()
  if not pending then return end
  if pending.action == 'buy' then
    local p = pending.pos
    send(string.format('buy|%d|%d|%d|%d', pending.house.id, p.x, p.y, p.z))
  else
    send('leave|' .. pending.house.id)
  end
  hide()
end

function cancel()
  hide()
end

function getHouses() return houses, towns, myHouse end
function showLeave(h) showConfirm('leave', h, h.entry) end

local function canBuy(menuPosition, lookThing, useThing)
  local h = houseAt(lookThing, useThing)
  return h ~= nil and not h.owned and myHouse == 0
end

local function canLeave(menuPosition, lookThing, useThing)
  local h = houseAt(lookThing, useThing)
  return h ~= nil and h.id == myHouse
end

local syncEvent

local function sync()
  reset()
  if syncEvent then removeEvent(syncEvent) end
  syncEvent = scheduleEvent(function()
    syncEvent = nil
    send('sync')
  end, 300)
end

-- A named function: terminate has to take it off g_game again.
local function offline()
  if syncEvent then removeEvent(syncEvent); syncEvent = nil end
  hide()
  closeWindow()
  reset()
end

function init()
  window = g_ui.displayUI('houses')
  window:hide()
  connect(g_game, {onGameStart = sync, onGameEnd = offline})
  ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode, true)
  local gi = modules.game_interface
  gi.addMenuHook(MENU, tr('Buy house'), function(menuPosition, lookThing, useThing)
    local h, pos = houseAt(lookThing, useThing)
    if h then showConfirm('buy', h, pos) end
  end, canBuy)
  gi.addMenuHook(MENU, tr('Leave house'), function(menuPosition, lookThing, useThing)
    local h, pos = houseAt(lookThing, useThing)
    if h then showConfirm('leave', h, pos) end
  end, canLeave)
  gi.addMenuHook(MENU, tr('Show house'), function(menuPosition, lookThing, useThing)
    local h = houseAt(lookThing, useThing)
    if h then openWindow(h.id) end
  end, function(menuPosition, lookThing, useThing) return houseAt(lookThing, useThing) ~= nil end)
  initWindow()
  if g_game.isOnline() then sync() end
end

function terminate()
  if syncEvent then removeEvent(syncEvent); syncEvent = nil end
  terminateWindow()
  disconnect(g_game, {onGameStart = sync, onGameEnd = offline})
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  local gi = modules.game_interface
  if gi then gi.removeMenuHook(MENU) end
  if window then window:destroy() end
  window = nil
end

-- ---------------------------------------------------------------------------
-- Houses window: the town minimap with a little house on every house (green
-- free, red owned, gold yours), the chosen house on the right and a list.
-- ---------------------------------------------------------------------------
local IMG = '/images/houses/'
local DEED, FLOOR_TILE, PILLOW = 2819, 408, 2487
local FLAG_ICON = 0
local houseWindow, houseButton
local state = {town = nil, show = {free = true, owned = true, mine = true}, sort = 'price', dir = 1, selected = nil}
local markers = {}
local rows = {}
local markerFloor
local filling = false

local function statusOf(h)
  if h.id == myHouse then return 'mine' end
  return h.owned and 'owned' or 'free'
end

local function floorText(z)
  if z == 7 then return '0' end
  return z < 7 and ('+' .. (7 - z)) or ('-' .. (z - 7))
end

local function floorName(z)
  if z == 7 then return tr('ground floor') end
  return z < 7 and tr('floor %s', '+' .. (7 - z)) or tr('basement %s', '-' .. (z - 7))
end

local function townHouses(town)
  local out = {}
  for _, h in pairs(houses) do
    if h.town == town then table.insert(out, h) end
  end
  return out
end

local function counts(town)
  local free, owned = 0, 0
  for _, h in ipairs(townHouses(town)) do
    if h.owned then owned = owned + 1 else free = free + 1 end
  end
  return free, owned
end

local function visibleList()
  local out = {}
  for _, h in ipairs(townHouses(state.town)) do
    if state.show[statusOf(h)] then table.insert(out, h) end
  end
  local key, dir = state.sort, state.dir
  table.sort(out, function(a, b)
    local x, y = a[key], b[key]
    if x == y then return a.name < b.name end
    if dir > 0 then return x < y end
    return x > y
  end)
  return out
end

local function tooltipOf(h)
  local status = statusOf(h)
  local who = status == 'mine' and tr('Your house') or (h.owned and (h.owner ~= '' and h.owner or tr('Owned')) or tr('Free'))
  return string.format('%s\n%s\n%s gp  |  %s gp / week\n%d sqm  |  %d %s', h.name, who,
    formatNumber(h.price), formatNumber(h.rent), h.sqm, h.beds, h.beds == 1 and 'bed' or 'beds')
end

local function clearMarkers()
  for _, m in ipairs(markers) do m:destroy() end
  markers = {}
end

local function rebuildMarkers()
  if not houseWindow then return end
  clearMarkers()
  local map = houseWindow.mapPanel.map
  local camera = map:getCameraPosition()
  if not camera then return end
  markerFloor = camera.z
  houseWindow.mapPanel.floorLabel:setText(floorText(camera.z))
  for _, h in ipairs(visibleList()) do
    if h.entry.z == camera.z then
      local m = g_ui.createWidget('HouseMarker', map)
      m:setImageSource(IMG .. 'marker_' .. statusOf(h))
      m:setTooltip(tooltipOf(h))
      m.onClick = function() selectHouse(h.id, true) end
      map:centerInPosition(m, h.entry)
      table.insert(markers, m)
    end
  end
  if state.selected and houses[state.selected] and houses[state.selected].entry.z == camera.z then
    local entry = houses[state.selected].entry
    map:setCrossPosition({x = entry.x, y = entry.y, z = entry.z}) -- the minimap writes into it
  elseif map.cross then
    map.cross:destroy()
    map.cross = nil
  end
end

local function setCell(cell, itemId, count, value, tip)
  cell.item:setItemId(itemId)
  if count then
    cell.item:setItemCount(count)
    cell.item:setShowCount(false)
  end
  cell.value:setText(value)
  cell:setTooltip(tip)
end

local function fillCard()
  local card = houseWindow.card
  local h = state.selected and houses[state.selected]
  card:setVisible(true)
  if not h then
    card.facadePanel.facade:setImageSource(IMG .. 'facade_free')
    card.marker:setImageSource('')
    card.name:setText(tr('Choose a house on the map'))
    card.status:setText('')
    card.floor:setText('')
    for _, id in ipairs({'price', 'rent', 'size', 'beds'}) do card[id]:setVisible(false) end
    card.markButton:setEnabled(false)
  else
    local status = statusOf(h)
    for _, id in ipairs({'price', 'rent', 'size', 'beds'}) do card[id]:setVisible(true) end
    card.facadePanel.facade:setImageSource(IMG .. 'facade_' .. status)
    card.facadePanel:setTooltip(status == 'free' and tr('Free: the door is open.') or
      (status == 'mine' and tr('This is your house.') or tr('Owned by %s.', h.owner ~= '' and h.owner or '?')))
    card.marker:setImageSource(IMG .. 'marker_' .. status)
    card.name:setText(h.name)
    card.name:setColor(status == 'mine' and '#F0C860' or '#E8E8E8')
    if status == 'free' then
      card.status:setText(tr('Free'))
      card.status:setColor('#5FCF5F')
    elseif status == 'mine' then
      local text
      if myPaidUntil > os.time() then
        local days = math.ceil((myPaidUntil - os.time()) / 86400)
        text = tr('Yours, rent due in %d %s', days, days == 1 and 'day' or 'days')
      else
        text = tr('Yours, rent due at server save')
      end
      if myWarnings > 0 then text = text .. ' (' .. myWarnings .. '/7)' end
      card.status:setText(text)
      card.status:setColor(myWarnings > 0 and '#E05050' or '#F0C860')
    else
      card.status:setText(h.owner ~= '' and h.owner or tr('Owned'))
      card.status:setColor('#E07060')
    end
    card.floor:setText(floorName(h.entry.z) .. (h.guildhall and ', GH' or ''))
    setCell(card.price, GOLD_COIN, 100, formatNumber(h.price), tr('Price: %s gp', formatNumber(h.price)))
    setCell(card.rent, DEED, nil, formatNumber(h.rent), tr('Rent: %s gp per week', formatNumber(h.rent)))
    setCell(card.size, FLOOR_TILE, nil, tostring(h.sqm), tr('Size: %d square meters', h.sqm))
    setCell(card.beds, PILLOW, nil, tostring(h.beds), h.beds .. (h.beds == 1 and ' bed' or ' beds'))
    local flagged = modules.game_minimap and modules.game_minimap.minimapWidget and
      modules.game_minimap.minimapWidget:getFlag(h.entry)
    card.markButton:setEnabled(true)
    card.markButton:setText(flagged and tr('Marked') or tr('Mark on map'))
    card.markButton:setTooltip(flagged and tr('Removes the marker from your minimap.') or
      tr('Leaves a marker on your minimap\nso you can walk to this house.'))
  end
  local action = card.actionButton
  if h and statusOf(h) == 'mine' then
    action:setText(tr('Leave house'))
    action:setColor('#E07060')
    action:setEnabled(true)
    action:setTooltip(tr('Your items go to the depot.'))
  else
    action:setText(tr('My house'))
    action:setColor('#DFDFDF')
    action:setEnabled(myHouse > 0 and houses[myHouse] ~= nil)
    action:setTooltip(myHouse > 0 and houses[myHouse] and tooltipOf(houses[myHouse]) or tr('You have no house.'))
  end
end

local function fillList()
  local panel = houseWindow.card.listPanel
  local list = panel.list
  filling = true
  list:destroyChildren()
  rows = {}
  local valueKey = state.sort == 'sqm' and 'sqm' or 'price'
  for _, h in ipairs(visibleList()) do
    local row = g_ui.createWidget('HouseRow', list)
    local status = statusOf(h)
    local color = status == 'mine' and '#F0C860' or (status == 'owned' and '#8A8A8A' or '#E8E8E8')
    row.marker:setImageSource(IMG .. 'marker_' .. status)
    row.name:setText(h.name)
    row.name:setColor(color)
    row.value:setText(valueKey == 'sqm' and (h.sqm .. ' sqm') or formatNumber(h.price))
    row.value:setColor(color)
    row:setTooltip(tooltipOf(h))
    row.house = h.id
    row.onFocusChange = function(widget, focused)
      if focused and not filling then selectHouse(widget.house, false) end
    end
    rows[h.id] = row
  end
  if state.selected and rows[state.selected] then
    list:focusChild(rows[state.selected], KeyboardFocusReason)
    list:ensureChildVisible(rows[state.selected])
  end
  filling = false
  for key, label in pairs({name = panel.sortName, sqm = panel.sortSize, price = panel.sortPrice}) do
    local on = state.sort == key
    label:setColor(on and '#F0C860' or '#9A9A9A')
    local base = key == 'name' and tr('House') or (key == 'sqm' and tr('Size') or tr('Price'))
    label:setText(on and (base .. (state.dir > 0 and ' ^' or ' v')) or base)
  end
end

local function fillFilters()
  local free, owned = counts(state.town)
  local w = houseWindow
  w.showFree:setText(tostring(free))
  w.showOwned:setText(tostring(owned))
  w.showMine:setText('')
  for key, button in pairs({free = w.showFree, owned = w.showOwned, mine = w.showMine}) do
    button.marker:setImageSource(IMG .. 'marker_' .. key)
    button.marker:setOpacity(state.show[key] and 1 or 0.35)
    button:setOn(state.show[key])
  end
  w.showFree:setTooltip(tr('Free houses\nClick to show or hide them on the map.'))
  w.showOwned:setTooltip(tr('Owned houses\nClick to show or hide them on the map.'))
  w.showMine:setTooltip(tr('Your house\nClick to show or hide it on the map.'))
end

local function townCenter(town)
  local sx, sy, n = 0, 0, 0
  for _, h in ipairs(townHouses(town)) do
    if h.entry.z == 7 then
      sx, sy, n = sx + h.entry.x, sy + h.entry.y, n + 1
    end
  end
  if n == 0 then return nil end
  return {x = math.floor(sx / n), y = math.floor(sy / n), z = 7}
end

local function fillTowns()
  local box = houseWindow.townBox
  filling = true
  box:clearOptions()
  local ids = {}
  for id in pairs(towns) do
    if #townHouses(id) > 0 then table.insert(ids, id) end
  end
  table.sort(ids)
  for _, id in ipairs(ids) do box:addOption(towns[id], id) end
  if state.town and towns[state.town] then box:setCurrentOptionByData(state.town, true) end
  filling = false
end

-- The town of the player's house, or of the house nearest to the player; nil
-- while no house is known.
local function nearestTown()
  local player = g_game.getLocalPlayer()
  local pos = player and player:getPosition()
  if myHouse > 0 and houses[myHouse] then return houses[myHouse].town end
  local best, bestDistance, any
  for _, h in pairs(houses) do
    any = any or h.town
    if pos then
      local d = math.abs(h.entry.x - pos.x) + math.abs(h.entry.y - pos.y)
      if not bestDistance or d < bestDistance then best, bestDistance = h.town, d end
    end
  end
  return best or any
end

refreshWindow = function(listChanged)
  if not houseWindow or not houseWindow:isVisible() then return end
  -- The window can open before the list arrives (it comes in several packets
  -- after the login): the towns are filled, and one is chosen, as they come.
  if listChanged then
    fillTowns()
    if townPending and next(houses) ~= nil then
      local town = nearestTown()
      if town ~= state.town then
        state.town = town
        local pos = townCenter(town)
        if pos then houseWindow.mapPanel.map:setCameraPosition(pos) end
      end
      filling = true
      houseWindow.townBox:setCurrentOptionByData(town, true)
      filling = false
    end
  end
  fillFilters()
  fillList()
  fillCard()
  rebuildMarkers()
end

local function setTown(town, center)
  state.town = town
  if center then
    local pos = townCenter(town)
    if pos then houseWindow.mapPanel.map:setCameraPosition(pos) end
  end
  local current = houseWindow.townBox:getCurrentOption()
  if not filling and (not current or current.data ~= town) then
    filling = true
    houseWindow.townBox:setCurrentOptionByData(town, true)
    filling = false
  end
  refreshWindow()
end

function selectHouse(id, fromMap)
  local h = houses[id]
  if not h or not houseWindow then return end
  townPending = false
  state.selected = id
  if not state.show[statusOf(h)] then state.show[statusOf(h)] = true end
  local map = houseWindow.mapPanel.map
  if h.town ~= state.town then
    setTown(h.town, false)
  end
  if not fromMap then map:setCameraPosition(h.entry) end
  refreshWindow()
end

function openWindow(houseId)
  if not houseWindow or not g_game.isOnline() then return end
  if next(houses) == nil then send('sync') end
  houseWindow:show()
  houseWindow:raise()
  houseWindow:focus()
  if houseButton then houseButton:setOn(true) end
  fillTowns()
  if houseId and houses[houseId] then
    state.town = houses[houseId].town
    selectHouse(houseId, false)
  elseif not state.town and nearestTown() then
    setTown(nearestTown(), true)
  else
    townPending = not state.town
    refreshWindow()
  end
end

function closeWindow()
  townPending = false
  if houseWindow then houseWindow:hide() end
  if houseButton then houseButton:setOn(false) end
  clearMarkers()
end

function toggleWindow()
  if houseWindow and houseWindow:isVisible() then closeWindow() else openWindow() end
end

function toggleShow(key)
  state.show[key] = not state.show[key]
  refreshWindow()
end

function sortBy(key)
  if state.sort == key then state.dir = -state.dir else state.sort, state.dir = key, key == 'name' and 1 or 1 end
  refreshWindow()
end

function zoom(direction)
  local map = houseWindow.mapPanel.map
  if direction > 0 then map:zoomIn() else map:zoomOut() end
end

function floor(dz)
  local map = houseWindow.mapPanel.map
  if dz < 0 then map:floorUp(1) else map:floorDown(1) end
end

function markSelected()
  local h = state.selected and houses[state.selected]
  local minimap = modules.game_minimap and modules.game_minimap.minimapWidget
  if not h or not minimap then return end
  if minimap:getFlag(h.entry) then
    minimap:removeFlag(h.entry)
  else
    minimap:addFlag(h.entry, FLAG_ICON, h.name)
  end
  fillCard()
end

function actionSelected()
  local h = state.selected and houses[state.selected]
  if h and statusOf(h) == 'mine' then
    showLeave(h)
  elseif myHouse > 0 and houses[myHouse] then
    selectHouse(myHouse, false)
  end
end

function initWindow()
  houseWindow = g_ui.displayUI('housewindow')
  houseWindow:hide()
  local map = houseWindow.mapPanel.map
  map:setZoom(1)
  -- The house map has its own markers: no guide marks, no cross reset.
  map.onCameraPositionChange = function(self, pos)
    if pos and pos.z ~= markerFloor then rebuildMarkers() end
  end
  map.onZoomChange = function() end
  houseWindow.townBox.onOptionChange = function(widget, text, data)
    if not filling and data then
      townPending = false
      state.selected = nil
      setTown(data, true)
    end
  end
  houseButton = modules.client_topmenu.addRightGameToggleButton('housesButton', tr('Houses'),
    IMG .. 'marker_mine', toggleWindow, false)
end

function terminateWindow()
  clearMarkers()
  if houseButton then houseButton:destroy() houseButton = nil end
  if houseWindow then houseWindow:destroy() houseWindow = nil end
end
