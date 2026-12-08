-- Antigas Store: the points shop in three columns, like the classic Tibia
-- Store. Categories on the left, the offers of the chosen category in the
-- middle and the chosen offer with its Buy button on the right. The server
-- side is data/creaturescripts/scripts/custom/shop.lua and talks JSON over the
-- extended opcode below.
local SHOP_OPCODE = 201
local CONFIRM_TIME = 3000
local TEXT, TEXT_RED, TEXT_GREEN = '#d8c79a', '#f55e5e', '#5fd65f'

shop = nil
local shopButton = nil
local initEvent = nil
local confirmEvent = nil

local categories = {}
local offers = {}      -- flat list: { category = n, offer = n, data = {...} }
local history = {}
local historyOwner = nil -- character the history belongs to
local points = nil
local buyUrl = nil
local view = 'offers'
local category = 0     -- 0 is Home: every offer
local selected = 1     -- index in offers
local confirming = false
local opening = false    -- asked the server to open; it answers only inside a protection zone
local offerRows = {}     -- rows of the middle column: { row = widget, index = n }

local function sendAction(action, data)
  local protocolGame = g_game.getProtocolGame()
  if protocolGame and g_game.getFeature(GameExtendedOpcode) then
    protocolGame:sendExtendedJSONOpcode(SHOP_OPCODE, {action = action, data = data or {}})
  end
end

local function setMessage(text, color)
  if not shop then return end
  shop.detail.message:setColor(color or TEXT_GREEN)
  shop.detail.message:setText(text or '')
end

local function stopConfirm()
  if confirmEvent then
    removeEvent(confirmEvent)
    confirmEvent = nil
  end
  confirming = false
end

local function canAfford(cost)
  return points == nil or (tonumber(cost) or 0) <= points
end

local function setItem(widget, data)
  if data.type == 'item' and data.item then
    widget:setItemId(data.item)
    widget:setItemCount(data.count or 1)
    -- A bucket or vial is delivered empty: the count would paint a liquid in it.
    local item = widget:getItem()
    if item and item:isFluidContainer() then
      widget:setItemCount(0)
    end
    widget:setShowCount(false)
    widget:show()
  else
    widget:hide()
  end
end

-- "Bought on 2026-12-07 21:14:02 for 5 points." -> "2026-12-07 21:14"
local function purchaseDate(description)
  return (description or ''):match('(%d+%-%d+%-%d+ %d+:%d+)') or ''
end

-- The offers of the chosen category that match the search box, as indexes of `offers`.
local function visibleOffers()
  local filter = shop.categoryPanel.search:getText():lower()
  local list = {}
  for i, entry in ipairs(offers) do
    local title = tostring(entry.data.title or ''):lower()
    if (category == 0 or entry.category == category) and (filter == '' or title:find(filter, 1, true)) then
      table.insert(list, i)
    end
  end
  return list
end

local function updateDetail()
  local detail = shop.detail
  local buyButton = detail.buyButton
  buyButton:setText(tr('Buy'))
  if view == 'history' then
    local spent = 0
    for _, entry in ipairs(history) do
      spent = spent + (tonumber(entry.cost) or 0)
    end
    detail.picture.item:hide()
    detail.title:setText(#history .. (#history == 1 and ' purchase' or ' purchases'))
    detail.description:setText('')
    detail.cost:setColor(TEXT)
    detail.cost:setText(spent)
    buyButton:setEnabled(false)
    return
  end
  local entry = offers[selected]
  if not entry then
    detail.picture.item:hide()
    detail.title:setText('')
    detail.description:setText('')
    detail.cost:setText('-')
    buyButton:setEnabled(false)
    return
  end
  local data = entry.data
  setItem(detail.picture.item, data)
  detail.title:setText(data.title or '')
  detail.description:setText(data.description or '')
  detail.cost:setColor(canAfford(data.cost) and TEXT or TEXT_RED)
  detail.cost:setText(data.cost)
  buyButton:setEnabled(canAfford(data.cost))
  if confirming then
    buyButton:setText(tr('Confirm?'))
  end
end

local function addCategoryRow(index, name, data)
  local row = g_ui.createWidget('ShopCategory', shop.categoryPanel.categories)
  row.name:setText(name)
  if data then
    setItem(row.icon, data)
  else
    row.icon:hide()
    row.name:setMarginLeft(8)
  end
  row:setOn(view == 'offers' and category == index)
  row.name:setOn(row:isOn())
  row.onClick = function() selectCategory(index) end
end

local function updateCategories()
  local panel = shop.categoryPanel.categories
  panel:destroyChildren()
  addCategoryRow(0, tr('Home'))
  for index, data in ipairs(categories) do
    addCategoryRow(index, data.name or '', data)
  end
end

local function updateList()
  local panel = shop.offerPanel
  panel.offers:destroyChildren()
  offerRows = {}
  local count = 0
  if view == 'history' then
    panel.heading:setText(tr('Transaction history'))
    for _, data in ipairs(history) do
      local row = g_ui.createWidget('ShopOffer', panel.offers)
      setItem(row.item, data)
      row.name:setText(data.title or '')
      row.price:setText(data.cost)
      row:setTooltip(purchaseDate(data.description))
      count = count + 1
    end
    panel.empty:setText(tr('No purchases yet.'))
  else
    local data = categories[category]
    panel.heading:setText(data and (data.name or '') or tr('All offers'))
    local list = visibleOffers()
    -- Keep an offer of the visible list selected, so the right column never
    -- shows something the middle column does not have.
    local found = false
    for _, i in ipairs(list) do
      if i == selected then found = true break end
    end
    if not found and list[1] then
      selected = list[1]
      stopConfirm()
    end
    for _, i in ipairs(list) do
      local offer = offers[i].data
      local row = g_ui.createWidget('ShopOffer', panel.offers)
      setItem(row.item, offer)
      row.name:setText(offer.title or '')
      row.price:setText(offer.cost)
      row.price:setColor(canAfford(offer.cost) and TEXT or TEXT_RED)
      row:setOn(i == selected)
      row.onClick = function() selectOffer(i) end
      -- A double click only arms the Buy button. It never confirms: two double
      -- clicks in a row on the list would spend the points without the button.
      row.onDoubleClick = function()
        selectOffer(i)
        if not confirming then buy() end
      end
      table.insert(offerRows, {row = row, index = i})
      count = count + 1
    end
    panel.empty:setText(tr('Nothing for sale.'))
  end
  panel.empty:setVisible(count == 0)
end

local function update()
  if not shop then return end
  updateCategories()
  updateList()
  updateDetail()
  shop.viewButton:setText(view == 'history' and tr('Offers') or tr('History'))
end

-- public functions
function init()
  connect(g_game, { onGameStart = check, onGameEnd = hide })
  ProtocolGame.registerExtendedJSONOpcode(SHOP_OPCODE, onExtendedJSONOpcode)
  shop = g_ui.displayUI('shop')
  shop:hide()
  shop.categoryPanel.search.onTextChange = function()
    if view == 'offers' then
      updateList()
      updateDetail()
    end
  end
  shopButton = modules.client_topmenu.addRightGameToggleButton('shopButton', tr('Shop'), '/images/topbuttons/shop', toggle, false, 8)
  update()
  if g_game.isOnline() then
    check()
  end
end

function terminate()
  disconnect(g_game, { onGameStart = check, onGameEnd = hide })
  ProtocolGame.unregisterExtendedJSONOpcode(SHOP_OPCODE, onExtendedJSONOpcode)
  stopConfirm()
  if initEvent then
    removeEvent(initEvent)
    initEvent = nil
  end
  if shopButton then
    shopButton:destroy()
    shopButton = nil
  end
  if shop then
    shop:destroy()
    shop = nil
  end
end

-- Asks the server for the offers shortly after login and whenever the store opens.
function check()
  -- Another character may be of another account: nothing of the last one stays.
  -- The same character keeps its list: the server answers History once in ten
  -- seconds, and a quick relog would show "No purchases yet." until then.
  local name = g_game.getCharacterName()
  if name ~= historyOwner then history = {} end
  historyOwner = name
  points = nil
  opening = false
  if initEvent then removeEvent(initEvent) end
  local protocol = g_game.getProtocolGame()
  initEvent = scheduleEvent(function()
    initEvent = nil
    if g_game.isOnline() and g_game.getProtocolGame() == protocol then
      sendAction('init')
    end
  end, 300)
end

function hide()
  stopConfirm()
  opening = false
  if not g_game.isOnline() and initEvent then
    removeEvent(initEvent)
    initEvent = nil
  end
  if shop then
    shop:hide()
  end
end

function show()
  if not shop then return end
  view = 'offers'
  setMessage('')
  update()
  shop:show()
  shop:raise()
  shop:focus()
end

-- The store opens when the server answers: it only does inside a protection zone.
function toggle()
  if not shop then return end
  if shop:isVisible() then
    return hide()
  end
  opening = true
  sendAction('init', {open = true})
end

function selectCategory(index)
  stopConfirm()
  setMessage('')
  view = 'offers'
  category = index
  update()
end

function selectOffer(index)
  if view ~= 'offers' or not offers[index] then return end
  if index ~= selected then
    stopConfirm()
    setMessage('')
  end
  selected = index
  -- Only the highlight moves. Rebuilding the list here destroyed the clicked
  -- row, and with it the click timer its double click depends on.
  for _, entry in ipairs(offerRows) do
    entry.row:setOn(entry.index == selected)
  end
  updateDetail()
end

function toggleHistory()
  stopConfirm()
  setMessage('')
  view = view == 'history' and 'offers' or 'history'
  if view == 'history' then
    sendAction('history')
  end
  update()
end

function openPointsPage()
  if buyUrl then
    local url = buyUrl
    scheduleEvent(function() g_platform.openUrl(url) end, 50)
  end
end

-- First click arms the button ("Confirm?"), the second one within three seconds buys.
function buy()
  local entry = offers[selected]
  if view ~= 'offers' or not entry or not canAfford(entry.data.cost) then return end
  if not confirming then
    confirming = true
    setMessage('')
    confirmEvent = scheduleEvent(function()
      confirmEvent = nil
      confirming = false
      if shop then updateDetail() end
    end, CONFIRM_TIME)
    updateDetail()
    return
  end
  stopConfirm()
  sendAction('buy', {category = entry.category, offer = entry.offer, title = entry.data.title, cost = entry.data.cost})
  updateDetail()
end

function onExtendedJSONOpcode(protocol, code, json_data)
  if not shop or type(json_data) ~= 'table' then return end
  local action, data, status = json_data['action'], json_data['data'], json_data['status']
  if not action or not data then
    return false
  end
  if type(status) == 'table' then
    points = tonumber(status.points) or points
    if type(status.buyUrl) == 'string' and status.buyUrl:sub(1, 4):lower() == 'http' then
      buyUrl = status.buyUrl
    else
      buyUrl = nil
    end
    shop.points:setText(points or '-')
    shop.getPoints:setVisible(buyUrl ~= nil)
  end
  if action == 'categories' and type(data) == 'table' then
    categories = data
    offers = {}
    for c, entry in ipairs(categories) do
      for o, offer in ipairs(entry.offers or {}) do
        table.insert(offers, {category = c, offer = o, data = offer})
      end
    end
    selected = math.max(1, math.min(selected, #offers))
    if not categories[category] then
      category = 0
    end
    -- Only the answer to the button opens the window: a late answer to the
    -- login request must not (an older server sends no `open` at all).
    if opening and json_data['open'] ~= false then
      opening = false
      show()
    end
  elseif action == 'history' and type(data) == 'table' then
    history = data
  elseif action == 'message' and type(data) == 'table' and data.pz then
    -- Outside a protection zone: close and say why in the game window.
    hide()
    modules.game_textmessage.displayFailureMessage(data.msg or '')
    return
  elseif action == 'message' and type(data) == 'table' then
    local failed = tostring(data.title or ''):lower():find('error') ~= nil
    setMessage(data.msg or '', failed and TEXT_RED or TEXT_GREEN)
  end
  update()
end
