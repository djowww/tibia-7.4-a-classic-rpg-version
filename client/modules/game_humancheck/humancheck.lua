-- Anti-bot check: the server asks a small sum (opcode 138) and the answer is
-- typed here instead of the old "!human <number>" chat command.
local OPCODE = 138

local window
local deadline
local tickEvent

local function hide()
  if tickEvent then removeEvent(tickEvent) tickEvent = nil end
  deadline = nil
  if window then window:hide() end
end

local function tick()
  tickEvent = nil
  if not deadline or not window:isVisible() then return end
  local left = math.max(0, deadline - os.time())
  window.timer:setText(string.format('%d:%02d', math.floor(left / 60), left % 60))
  if left <= 0 then hide() return end
  tickEvent = scheduleEvent(tick, 1000)
end

local function ask(question, seconds)
  window.question:setText(question .. ' = ?')
  window.answer:setText('')
  window.answer:setColor('#FFFFFF')
  deadline = os.time() + (tonumber(seconds) or 180)
  window:show()
  window:raise()
  window:focus()
  window.answer:focus()
  tick()
end

function submit()
  if not window or not window:isVisible() then return end
  local text = window.answer:getText():match('^%s*(%-?%d+)%s*$')
  if not text then return end
  local protocol = g_game.getProtocolGame()
  if protocol and g_game.isOnline() then
    protocol:sendExtendedOpcode(OPCODE, 'answer|' .. text)
  end
end

local function onOpcode(protocol, opcode, buffer)
  if not window or type(buffer) ~= 'string' then return end
  local action, question, seconds = buffer:match('^(%a+)|?([^|]*)|?(%d*)$')
  if action == 'ask' then
    ask(question, seconds)
  elseif action == 'wrong' then
    window.answer:setText('')
    window.answer:setColor('#E05050')
    window.answer:focus()
  elseif action == 'done' then
    hide()
  end
end

function init()
  window = g_ui.displayUI('humancheck')
  window:hide()
  connect(g_game, {onGameEnd = hide})
  ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode, true)
end

function terminate()
  disconnect(g_game, {onGameEnd = hide})
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  hide()
  if window then window:destroy() end
  window = nil
end
