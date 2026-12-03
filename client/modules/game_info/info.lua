-- Info window: what the old "!" commands said in the chat (!time, !uptime,
-- !serverinfo, !frags, !bounty, !fatigue, !spells), plus "Deaths" in the
-- right-click menu of players (!deathlist) and the seconds left of the PZ
-- lock in the condition tooltip (!pz). Extended opcode 139, JSON answers.
local OPCODE = 139
local GOLD_COIN = 3031
local MENU = 'info'

local window, button
local filling = false
local refreshEvent, pzEvent
local pzEnd

local function send(text)
  local protocol = g_game.getProtocolGame()
  if protocol and g_game.isOnline() and g_game.getFeature(GameExtendedOpcode) then
    protocol:sendExtendedOpcode(OPCODE, text)
  end
end

local function formatNumber(value)
  local text = tostring(math.floor(tonumber(value) or 0))
  local formatted = text:reverse():gsub('(%d%d%d)', '%1,'):reverse()
  if formatted:sub(1, 1) == ',' then formatted = formatted:sub(2) end
  return formatted
end

local function addStat(parent, value, label, color, tip)
  local stat = g_ui.createWidget('InfoStat', parent)
  stat.value:setText(value)
  stat.value:setColor(color or '#E8E8E8')
  stat.label:setText(label)
  if tip then stat:setTooltip(tip) end
end

local function addLine(parent, left, right, leftColor, rightColor)
  local line = g_ui.createWidget('InfoLine', parent)
  line.left:setText(left)
  line.left:setColor(leftColor or '#E8E8E8')
  line.right:setText(right)
  line.right:setColor(rightColor or '#E8E8E8')
  return line
end

local PERIOD_COLOR = {day = '#F0C860', dawn = '#E0A070', dusk = '#E0A070', night = '#8FA9FF'}

local function fill(data)
  filling = true
  window.clock:setText(data.time or '--:--')
  window.clock:setColor(PERIOD_COLOR[data.period] or '#F0C860')
  window.period:setText(tr(data.period or ''))
  if data.huntNight then
    window.hunt:setText(tr('Hunting night +%d%%', data.huntPercent or 25))
    window.hunt:setColor('#E07060')
    window.hunt:setTooltip('19:00 to 05:00: more experience and loot,\nmonsters hit 10% harder and respawn faster.')
  else
    window.hunt:setText(tr('Hunt from 19:00'))
    window.hunt:setColor('#8A8A8A')
    window.hunt:setTooltip(tr('Hunting nights run from 19:00 to 05:00 game time.'))
  end
  local up = tonumber(data.uptime) or 0
  window.uptime:setText(tr('Server up %dh %02dm', math.floor(up / 3600), math.floor(up % 3600 / 60)))

  window.rates:destroyChildren()
  local r = data.rates or {}
  addStat(window.rates, 'x' .. (r.exp or '?'), tr('XP'), '#E8E8E8', tr('Experience rate at your level'))
  addStat(window.rates, 'x' .. (r.skill or '?'), tr('Skill'))
  addStat(window.rates, 'x' .. (r.magic or '?'), tr('Magic'))
  addStat(window.rates, 'x' .. (r.loot or '?'), tr('Loot'))

  window.frags:destroyChildren()
  local f = data.frags
  if f then
    local labels = {tr('today'), tr('week'), tr('month')}
    local values = {f.day, f.week, f.month}
    for i = 1, 3 do
      local red = f.red and f.red[i] or 0
      local color = values[i] > 0 and (values[i] + 1 >= red and '#E05050' or '#E0A070') or '#E8E8E8'
      addStat(window.frags, values[i] .. ' / ' .. red, labels[i], color,
        tr('Red skull at %d, banishment at %d', red, f.ban and f.ban[i] or 0))
    end
  end

  window.bountyIcon:setItemId(GOLD_COIN)
  window.bountyIcon:setItemCount(100)
  window.bountyIcon:setShowCount(false)
  local mine = tonumber(data.bounty) or 0
  window.myBounty:setText(mine > 0 and tr('On you: %s', formatNumber(mine)) or '')
  window.bounties:destroyChildren()
  if not data.top or #data.top == 0 then
    addLine(window.bounties, tr('Nobody has a bounty.'), '', '#8A8A8A')
  else
    for i, entry in ipairs(data.top) do
      local line = addLine(window.bounties, i .. '. ' .. entry.name .. ' (' .. entry.level .. ')', formatNumber(entry.gold), '#E8E8E8', '#F0C860')
      line.name = entry.name
    end
  end

  window.fatigue:destroyChildren()
  if not data.fatigue or #data.fatigue == 0 then
    addLine(window.fatigue, tr('Not tired of any creature.'), '', '#8A8A8A')
  else
    for _, entry in ipairs(data.fatigue) do
      addLine(window.fatigue, entry.name, '-' .. entry.percent .. '%', '#E8E8E8', '#E07060')
    end
  end

  window.emote:setChecked(data.emote and true or false)
  filling = false
end

-- The seconds left of the PZ lock go into the tooltip of the PZ icon.
local function pzIcon()
  local inventory = modules.game_inventory
  local panel = inventory and inventory.inventoryWindow and inventory.inventoryWindow:recursiveGetChildById('conditionPanel')
  return panel and panel:getChildById('condition_protection_zone_block')
end

local function pzTick()
  pzEvent = nil
  local icon = pzIcon()
  if not icon or not pzEnd then return end
  local left = math.max(0, pzEnd - os.time())
  icon:setTooltip(tr('You may not logout or enter a protection zone') .. '\n' .. tr('%d seconds left', left))
  if left > 0 then pzEvent = scheduleEvent(pzTick, 1000) end
end

local function onStatesChange(localPlayer, now, old)
  if bit32.band(now or 0, PlayerStates.PzBlock) ~= 0 then
    -- The fight timer restarts on every hit: ask again a moment later.
    scheduleEvent(function() send('pz') end, 200)
  else
    pzEnd = nil
  end
end

local function onOpcode(protocol, opcode, buffer)
  if type(buffer) ~= 'string' then return end
  local ok, data = pcall(json.decode, buffer)
  if not ok or type(data) ~= 'table' then return end
  if data.action == 'info' then
    if window and window:isVisible() then fill(data) end
  elseif data.action == 'pz' then
    local seconds = tonumber(data.seconds) or 0
    pzEnd = seconds > 0 and (os.time() + seconds) or nil
    if pzEvent then removeEvent(pzEvent) end
    pzTick()
  end
end

local function scheduleRefresh()
  if refreshEvent then removeEvent(refreshEvent) end
  refreshEvent = scheduleEvent(function()
    refreshEvent = nil
    if window and window:isVisible() then
      send('info')
      scheduleRefresh()
    end
  end, 10000)
end

function open()
  if not window or not g_game.isOnline() then return end
  window:show()
  window:raise()
  window:focus()
  if button then button:setOn(true) end
  send('info')
  scheduleRefresh()
end

function close()
  if window then window:hide() end
  if button then button:setOn(false) end
  if refreshEvent then removeEvent(refreshEvent) refreshEvent = nil end
end

function toggle()
  if window and window:isVisible() then close() else open() end
end

function setEmote(checked)
  if filling then return end
  send('emote|' .. (checked and '1' or '0'))
end

function init()
  window = g_ui.displayUI('info')
  window:hide()
  button = modules.client_topmenu.addRightGameToggleButton('infoButton', tr('Info'), '/images/topbuttons/motd', toggle, false)
  connect(g_game, {onGameEnd = close})
  connect(LocalPlayer, {onStatesChange = onStatesChange})
  ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode, true)
  modules.game_interface.addMenuHook(MENU, tr('Deaths'), function(menuPosition, lookThing, useThing, creatureThing)
    send('deaths|' .. creatureThing:getName())
  end, function(menuPosition, lookThing, useThing, creatureThing)
    return creatureThing ~= nil and creatureThing:isPlayer()
  end)
end

function terminate()
  close()
  disconnect(g_game, {onGameEnd = close})
  disconnect(LocalPlayer, {onStatesChange = onStatesChange})
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  if modules.game_interface then modules.game_interface.removeMenuHook(MENU) end
  if pzEvent then removeEvent(pzEvent) pzEvent = nil end
  if button then button:destroy() button = nil end
  if window then window:destroy() window = nil end
end
