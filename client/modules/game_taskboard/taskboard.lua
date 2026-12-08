-- Task board of the depots. The server draws 3 hunting tasks for the level
-- range of the character and sends them when the board is used (opcode 140);
-- the second tab lists the bounties on player killers.
local OPCODE = 140
local GOLD_COIN, CHEST = 3031, 2472
local POSTER_X, POSTER_Y, POSTER_STEP = 10, 8, 182
local CARD_X, CARD_Y, CARD_STEP_X, CARD_STEP_Y = 6, 7, 184, 67
local DONE_COLOR, TODO_COLOR = '#B08A20', '#0D0D0D'

local window
local state
local wanted
local tab = 'tasks'
local timerEvent
local syncEvent
local resetAt = 0
local tracker

local function formatNumber(value)
  local text = tostring(math.floor(tonumber(value) or 0))
  local formatted = text:reverse():gsub('(%d%d%d)', '%1,'):reverse()
  if formatted:sub(1, 1) == ',' then formatted = formatted:sub(2) end
  return formatted
end

local function send(data)
  local protocol = g_game.getProtocolGame()
  if protocol and g_game.isOnline() then
    protocol:sendExtendedOpcode(OPCODE, json.encode(data))
  end
end

local function outfitOf(look)
  look = type(look) == 'table' and look or {}
  return {type = tonumber(look[1]) or 0, head = tonumber(look[2]) or 0, body = tonumber(look[3]) or 0,
    legs = tonumber(look[4]) or 0, feet = tonumber(look[5]) or 0}
end

local function timeText(seconds)
  seconds = math.max(0, seconds)
  return string.format('%02d:%02d:%02d', math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60)
end

-- Active task counter on the game screen, under the signal plaque: the
-- kills left without opening the board again.
local function refreshTracker()
  local active = state and tonumber(state.active) or 0
  local offer = active > 0 and type(state.offers) == 'table' and state.offers[active] or nil
  if not offer then
    if tracker then tracker:hide() end
    return
  end
  local root = modules.game_interface and modules.game_interface.getRootPanel and modules.game_interface.getRootPanel()
  if not root then return end
  if not tracker or tracker:isDestroyed() then
    tracker = g_ui.createWidget('TaskTracker', root)
    if not tracker then return end
    if root:getChildById('netPlaque') then
      tracker:addAnchor(AnchorTop, 'netPlaque', AnchorBottom)
      tracker:addAnchor(AnchorLeft, 'netPlaque', AnchorLeft)
    else
      tracker:addAnchor(AnchorTop, 'parent', AnchorTop)
      tracker:addAnchor(AnchorLeft, 'gameLeftPanels', AnchorRight)
      tracker:setMarginLeft(4)
    end
  end
  local total, kills = tonumber(offer.kills) or 0, tonumber(state.kills) or 0
  tracker:setText(string.format('Task: %s %d / %d  (%d left)', tostring(offer.name), kills, total, math.max(0, total - kills)))
  tracker:show()
end

local function refreshTimer()
  if window and state then
    window.timer:setText('New day in ' .. timeText(resetAt - os.time()))
  end
end

local function refreshTasks()
  local board = window.board
  board.tasks:destroyChildren()
  local offers = type(state.offers) == 'table' and state.offers or {}
  local active = tonumber(state.active) or 0
  for slot, offer in ipairs(offers) do
    local poster = g_ui.createWidget('TaskPoster', board.tasks)
    poster:setMarginLeft(POSTER_X + (slot - 1) * POSTER_STEP)
    poster:setMarginTop(POSTER_Y)
    poster:addAnchor(AnchorTop, 'parent', AnchorTop)
    poster:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    poster.creature:setOutfit(outfitOf(offer.look))
    poster.name:setText(tostring(offer.name) .. '  x' .. tostring(offer.kills))
    poster.coin:setItemId(GOLD_COIN)
    poster.gold:setText(formatNumber(offer.gold))
    poster.xp:setText('XP ' .. formatNumber(offer.xp))
    poster:setTooltip(string.format('Kill %s x %s\nReward: %s gold and %s experience,\npaid on the last kill.',
      tostring(offer.kills), tostring(offer.name), formatNumber(offer.gold), formatNumber(offer.xp)))
    if slot == active then
      local kills, total = tonumber(state.kills) or 0, math.max(1, tonumber(offer.kills) or 1)
      poster.bar:setVisible(true)
      poster.bar:setPercent(math.floor(kills * 100 / total))
      poster.bar:setText(kills .. ' / ' .. total)
      poster.action:setText('Drop')
      poster.action:setTooltip('Gives up this task. The progress is lost.')
      poster.action.onClick = function() send({a = 'drop'}) end
    elseif active > 0 then
      poster:setOpacity(0.55)
      poster.action:setVisible(false)
    else
      poster.action.onClick = function() send({a = 'take', slot = slot}) end
    end
  end

  local done, limit = tonumber(state.done) or 0, tonumber(state.limit) or 3
  if #offers == 0 then
    board.empty:setText(done >= limit and 'All tasks of today are done.\nNew tasks come with the new day.' or 'No tasks for now.')
  else
    board.empty:setText('')
  end
  window.status:setText('Tasks today')
  for index = 1, 3 do
    local pip = window['pip' .. index]
    pip:setVisible(index <= limit)
    pip:setBackgroundColor(index <= done and DONE_COLOR or TODO_COLOR)
  end
  window.chest:setVisible(true)
  window.chest:setItemId(CHEST)
  window.chest:setTooltip(string.format('Daily bonus: finish %d tasks in one day\nand receive a random ring or amulet.', limit))
  window.timer:setVisible(true)
  local maxLevel = tonumber(state.max) or 0
  window.range:setText(string.format('%s tasks, level %s', tostring(state.range or ''),
    maxLevel > 0 and (tostring(state.min) .. ' to ' .. maxLevel) or (tostring(state.min) .. '+')))
  refreshTimer()
end

local function refreshWanted()
  local board = window.board
  board.wanted:destroyChildren()
  local list = wanted and type(wanted.list) == 'table' and wanted.list or {}
  for index, entry in ipairs(list) do
    local card = g_ui.createWidget('WantedCard', board.wanted)
    card:setMarginLeft(CARD_X + ((index - 1) % 3) * CARD_STEP_X)
    card:setMarginTop(CARD_Y + math.floor((index - 1) / 3) * CARD_STEP_Y)
    card:addAnchor(AnchorTop, 'parent', AnchorTop)
    card:addAnchor(AnchorLeft, 'parent', AnchorLeft)
    card.creature:setOutfit(outfitOf(entry.look))
    card.name:setText(tostring(entry.name))
    card.level:setText('Level ' .. tostring(entry.level) .. (tonumber(entry.online) == 1 and ', online' or ''))
    card.coin:setItemId(GOLD_COIN)
    card.gold:setText(formatNumber(entry.gold))
    card:setTooltip(string.format('%s\nBounty: %s gold\nKill this player to receive it in your backpack.',
      tostring(entry.name), formatNumber(entry.gold)))
  end
  board.empty:setText(wanted and #list == 0 and 'Nobody is wanted right now.' or '')
  local mine = wanted and tonumber(wanted.mine) or 0
  window.status:setText(mine > 0 and ('Bounty on your head: ' .. formatNumber(mine) .. ' gold')
    or 'Kill a wanted player to receive the bounty.')
  for index = 1, 3 do window['pip' .. index]:setVisible(false) end
  window.chest:setVisible(false)
  window.timer:setVisible(false)
  window.range:setText(string.format('An unjustified kill costs %s gold per level',
    formatNumber(wanted and wanted.perLevel or 100)))
end

local function refresh()
  if not window then return end
  window.tasksTab:setOn(tab == 'tasks')
  window.wantedTab:setOn(tab == 'wanted')
  window.board.tasks:setVisible(tab == 'tasks')
  window.board.wanted:setVisible(tab == 'wanted')
  if tab == 'tasks' then
    if state then refreshTasks() end
  else
    refreshWanted()
  end
end

function setTab(name)
  tab = name
  if name == 'wanted' then send({a = 'wanted'}) end
  refresh()
end

function hide()
  if timerEvent then
    removeEvent(timerEvent)
    timerEvent = nil
  end
  if window then window:hide() end
end

local function show()
  tab = 'tasks'
  refresh()
  window:show()
  window:raise()
  window:focus()
  if not timerEvent then
    timerEvent = cycleEvent(refreshTimer, 1000)
  end
end

local function onOpcode(protocol, opcode, buffer)
  if not window or type(buffer) ~= 'string' then return end
  local ok, data = pcall(json.decode, buffer)
  if not ok or type(data) ~= 'table' then return end
  if data.a == 'state' then
    state = data
    resetAt = os.time() + (tonumber(data.reset) or 0)
    refreshTracker()
    if tonumber(data.open) == 1 then
      if data.town and data.town ~= '' then
        window:setText('Task board of ' .. tostring(data.town))
      end
      show()
    elseif window:isVisible() then
      refresh()
    end
  elseif data.a == 'kill' then
    if state then
      state.kills = tonumber(data.kills) or state.kills
      refreshTracker()
      if window:isVisible() and tab == 'tasks' then refreshTasks() end
    end
  elseif data.a == 'wanted' then
    wanted = data
    if window:isVisible() and tab == 'wanted' then refreshWanted() end
  end
end

local function reset()
  hide()
  state, wanted = nil, nil
  if syncEvent then removeEvent(syncEvent); syncEvent = nil end
  if tracker then tracker:destroy(); tracker = nil end
end

-- After login the server sends the active task (if any) for the counter.
local function online()
  if syncEvent then removeEvent(syncEvent) end
  syncEvent = scheduleEvent(function()
    syncEvent = nil
    send({a = 'sync'})
  end, 1500)
end

function init()
  window = g_ui.displayUI('taskboard')
  window:hide()
  connect(g_game, {onGameStart = online, onGameEnd = reset})
  ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode, true)
  if g_game.isOnline() then online() end
end

function terminate()
  disconnect(g_game, {onGameStart = online, onGameEnd = reset})
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  reset()
  if window then window:destroy() end
  window = nil
end
