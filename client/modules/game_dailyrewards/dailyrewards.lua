-- Reward board of the depots. Three seals a day: come to the board, earn
-- experience hunting and finish one task of the task board. The server sends
-- the seals when the board is used (opcode 142) and pays the one claimed.
local OPCODE = 142
local CHEST = 2472
local READY_COLOR, DONE_COLOR, TODO_COLOR = '#3FA33F', '#4A4A4A', '#B08A30'
local PIP_ON, PIP_OFF = '#B02A20', '#0D0D0D'

local window
local state
local timerEvent
local resetAt = 0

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

local function timeText(seconds)
  seconds = math.max(0, seconds)
  return string.format('%02d:%02d:%02d', math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60)
end

local function refreshTimer()
  if window and state then
    window.timer:setText('New seals in ' .. timeText(resetAt - os.time()))
  end
end

local function refreshItem(widget, entry, claimed)
  if type(entry) ~= 'table' then
    widget:setVisible(false)
    return
  end
  local amount = tonumber(entry.n) or 1
  widget:setVisible(true)
  widget:setItemId(tonumber(entry.id) or 0)
  widget:setItemCount(tonumber(entry.sub) or 1)
  -- Stackable items draw their own amount; vials and runes need it written.
  widget.amount:setText(tonumber(entry.stack) ~= 1 and amount > 1 and tostring(amount) or '')
  widget:setOpacity(claimed and 0.45 or 1)
end

local function refresh()
  if not window or not state then return end
  local seals = type(state.seals) == 'table' and state.seals or {}
  for index = 1, 3 do
    local row, seal = window['seal' .. index], seals[index]
    row:setVisible(type(seal) == 'table')
    if type(seal) == 'table' then
      local value, goal = tonumber(seal.value) or 0, math.max(1, tonumber(seal.goal) or 1)
      local ready, claimed = value >= goal, tonumber(seal.claimed) == 1
      row.medal:setImageClip({x = (index - 1) * 26, y = ready and 0 or 36, width = 26, height = 36})
      row.name:setText(tostring(seal.name or ''))
      row.name:setColor(ready and '#FFFFFF' or '#C0C0C0')
      row.task:setText(tostring(seal.task or ''))
      row.bar:setPercent(math.floor(value * 100 / goal))
      row.bar:setBackgroundColor(claimed and DONE_COLOR or (ready and READY_COLOR or TODO_COLOR))
      row.value:setText(formatNumber(value) .. ' / ' .. formatNumber(goal))
      row.value:setColor(ready and '#5FDC5F' or '#C0C0C0')
      local items = type(seal.items) == 'table' and seal.items or {}
      refreshItem(row.item1, items[1], claimed)
      refreshItem(row.item2, items[2], claimed)
      row.action:setText(claimed and 'Claimed' or (ready and 'Claim' or 'Locked'))
      row.action:setEnabled(ready and not claimed)
      row.action.onClick = function() send({a = 'claim', seal = index}) end
    end
  end

  local week, days = tonumber(state.week) or 0, tonumber(state.days) or 7
  window.pips:destroyChildren()
  for index = 1, days do
    local pip = g_ui.createWidget('DailyWeekPip', window.pips)
    pip:setBackgroundColor(index <= week and PIP_ON or PIP_OFF)
  end
  window.chest:setItemId(CHEST)
  window.chest:setTooltip(string.format('Weekly chest: %s platinum coins and a random ring or amulet.\nOpens on the day you claim the three seals for the %dth time.',
    formatNumber(state.chest), days))
  window.weekText:setText(string.format('%d of %d days with the three seals', week, days))
  local maxLevel = tonumber(state.max) or 0
  window.range:setText(string.format('%s rewards, level %s', tostring(state.range or ''),
    maxLevel > 0 and (tostring(state.min) .. ' to ' .. maxLevel) or (tostring(state.min) .. '+')))
  refreshTimer()
end

function hide()
  if timerEvent then
    removeEvent(timerEvent)
    timerEvent = nil
  end
  if window then window:hide() end
end

local function show()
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
  if not ok or type(data) ~= 'table' or data.a ~= 'state' then return end
  state = data
  resetAt = os.time() + (tonumber(data.reset) or 0)
  if tonumber(data.open) == 1 then
    if data.town and data.town ~= '' then
      window:setText('Daily rewards of ' .. tostring(data.town))
    end
    show()
  elseif window:isVisible() then
    refresh()
  end
end

local function reset()
  hide()
  state = nil
end

function init()
  window = g_ui.displayUI('dailyrewards')
  window:hide()
  connect(g_game, {onGameEnd = reset})
  ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode, true)
end

function terminate()
  disconnect(g_game, {onGameEnd = reset})
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  hide()
  if window then window:destroy() end
  window = nil
end
