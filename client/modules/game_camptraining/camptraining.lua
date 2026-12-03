-- Tournament Camp (server: data/lib/custom/campTraining.lua, extended opcode 141).
-- "W" opens the window of the straw mats, "R" is the report of an offline
-- training shown at login and "D" is one hit on a training dummy.
local OPCODE = 141
local SKILLS = {
  {id = 'sword', name = 'Sword Fighting', item = 3264, detail = '+ Shielding'},
  {id = 'axe', name = 'Axe Fighting', item = 3274, detail = '+ Shielding'},
  {id = 'club', name = 'Club Fighting', item = 3270, detail = '+ Shielding'},
  {id = 'distance', name = 'Distance Fighting', item = 3350, detail = '+ Shielding'},
  {id = 'magic', name = 'Magic Level', item = 3059, detail = 'Magic level only'},
}
local SHIELD_ITEM, WATCH_ITEM = 3412, 2906
local DAMAGE_WINDOW = 60 -- seconds of hits behind "Damage / min"
local DAMAGE_IDLE = 120 -- the numbers start over after this long without a hit

local window
local reportWindow
local damageWindow
local choice
local damage = {hits = {}, count = 0, sum = 0, highest = 0, lastAt = 0}

local function send(text)
  local protocol = g_game.getProtocolGame()
  if protocol and g_game.isOnline() then
    protocol:sendExtendedOpcode(OPCODE, text)
  end
end

-- 29400 -> "08:10:00"
local function clock(seconds)
  seconds = math.max(0, math.floor(tonumber(seconds) or 0))
  return string.format('%02d:%02d:%02d', math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60)
end

-- 29400 -> "08:10"
local function shortClock(seconds)
  seconds = math.max(0, math.floor(tonumber(seconds) or 0))
  return string.format('%02d:%02d', math.floor(seconds / 3600), math.floor(seconds % 3600 / 60))
end

local function skillById(id)
  for _, skill in ipairs(SKILLS) do
    if skill.id == id then return skill end
  end
end

local function refreshChoice()
  for _, skill in ipairs(SKILLS) do
    local option = window[skill.id]
    option:setOn(choice == skill.id)
    option.title:setColor(choice == skill.id and '#FFFFFF' or '#C0C0C0')
  end
  window.trainButton:setEnabled(choice ~= nil)
end

-- ---------------------------------------------------------------- straw mat window

local function openWindow(fields)
  local reserve, max, gain = tonumber(fields[2]) or 0, tonumber(fields[3]) or 0, tonumber(fields[4]) or 0
  for index, skill in ipairs(SKILLS) do
    local option = window[skill.id]
    -- Item ids are set on open: at module load the client has no item data yet.
    option.icon:setItemId(skill.item)
    option.title:setText(skill.name)
    option.detail:setText(skill.detail)
    option.level:setText(fields[4 + index] or '')
  end
  window.reserveValue:setText(shortClock(reserve) .. ' / ' .. shortClock(max))
  window.reserveValue:setColor(reserve >= 60 and '#5FDC5F' or '#F06A5A')
  window.gainValue:setText(gain .. '%')
  choice = choice or 'sword'
  refreshChoice()
  window.trainButton:setEnabled(reserve >= 60)
  window:show()
  window:raise()
  window:focus()
end

function pick(id)
  if not window or not window:isVisible() or not skillById(id) then return end
  choice = id
  refreshChoice()
end

function train()
  if not window or not window:isVisible() or not choice then return end
  send('train|' .. choice)
end

function close()
  if window then window:hide() end
end

-- ---------------------------------------------------------------- report at login

local function progressText(oldLevel, newLevel, oldPercent, newPercent)
  if newLevel > oldLevel then
    return 'Level up! ' .. newPercent .. '% to next'
  end
  return oldPercent .. '% > ' .. newPercent .. '%'
end

local function openReport(fields)
  local skill = skillById(fields[4])
  if not skill then return end
  local function number(index) return tonumber(fields[index]) or 0 end
  local oldLevel, newLevel, oldPercent, newPercent = number(5), number(6), number(7), number(8)
  local shieldOld, shieldNew, shieldOldPercent, shieldNewPercent = number(9), number(10), number(11), number(12)

  reportWindow.clock:setItemId(WATCH_ITEM)
  reportWindow.trainedValue:setText(clock(fields[2]))
  reportWindow.reserveValue:setText(clock(fields[3]))

  reportWindow.skillIcon:setItemId(skill.item)
  reportWindow.skillName:setText(skill.name)
  reportWindow.skillLevels:setText(newLevel > oldLevel and (oldLevel .. ' > ' .. newLevel) or tostring(newLevel))
  reportWindow.skillLevels:setColor(newLevel > oldLevel and '#5FDC5F' or '#FFFFFF')
  reportWindow.skillBar:setPercent(newPercent)
  reportWindow.skillGain:setText(progressText(oldLevel, newLevel, oldPercent, newPercent))

  local withShield = skill.id ~= 'magic'
  for _, id in ipairs({'shieldIcon', 'shieldName', 'shieldLevels', 'shieldBar', 'shieldGain'}) do
    reportWindow[id]:setVisible(withShield)
  end
  if withShield then
    reportWindow.shieldIcon:setItemId(SHIELD_ITEM)
    reportWindow.shieldLevels:setText(shieldNew > shieldOld and (shieldOld .. ' > ' .. shieldNew) or tostring(shieldNew))
    reportWindow.shieldLevels:setColor(shieldNew > shieldOld and '#5FDC5F' or '#FFFFFF')
    reportWindow.shieldBar:setPercent(shieldNewPercent)
    reportWindow.shieldGain:setText(progressText(shieldOld, shieldNew, shieldOldPercent, shieldNewPercent))
  end
  reportWindow:setHeight(withShield and 228 or 168)
  reportWindow:show()
  reportWindow:raise()
  reportWindow:focus()
end

function closeReport()
  if reportWindow then reportWindow:hide() end
end

-- ---------------------------------------------------------------- damage test

local function resetDamage()
  damage = {hits = {}, count = 0, sum = 0, highest = 0, lastAt = 0}
end

local function onDamage(fields)
  local hit, reserve, max = tonumber(fields[2]) or 0, tonumber(fields[3]) or 0, tonumber(fields[4]) or 0
  if hit <= 0 or not damageWindow then return end
  local now = g_clock.millis() / 1000
  if now - damage.lastAt > DAMAGE_IDLE then resetDamage() end
  damage.lastAt = now
  damage.count = damage.count + 1
  damage.sum = damage.sum + hit
  damage.highest = math.max(damage.highest, hit)
  table.insert(damage.hits, {at = now, value = hit})
  while damage.hits[1] and now - damage.hits[1].at > DAMAGE_WINDOW do
    table.remove(damage.hits, 1)
  end
  -- Damage per minute over the hits of the last minute (or since the first hit).
  local total, span = 0, math.max(2, now - damage.hits[1].at + 2)
  for _, entry in ipairs(damage.hits) do total = total + entry.value end

  local contents = damageWindow:getChildById('contentsPanel')
  contents.last.value:setText(tostring(hit))
  contents.average.value:setText(tostring(math.floor(damage.sum / damage.count + 0.5)))
  contents.highest.value:setText(tostring(damage.highest))
  contents.perMinute.value:setText(tostring(math.floor(total * 60 / span + 0.5)))
  contents.reserve.value:setText(clock(reserve))
  contents.reserveBar:setPercent(max > 0 and math.floor(reserve * 100 / max) or 0)
  if not damageWindow:isVisible() then damageWindow:open() end
end

-- ---------------------------------------------------------------- module

local function onOpcode(protocol, opcode, buffer)
  if not window or type(buffer) ~= 'string' then return end
  local fields = {}
  for field in (buffer .. '|'):gmatch('([^|]*)|') do fields[#fields + 1] = field end
  if fields[1] == 'W' then
    openWindow(fields)
  elseif fields[1] == 'R' then
    openReport(fields)
  elseif fields[1] == 'D' then
    onDamage(fields)
  elseif fields[1] == 'X' then
    close()
  end
end

local function offline()
  close()
  closeReport()
  resetDamage()
  if damageWindow then damageWindow:close() end
end

function init()
  window = g_ui.displayUI('camptraining')
  window:hide()
  reportWindow = g_ui.displayUI('campreport')
  reportWindow:hide()
  damageWindow = g_ui.loadUI('campdamage', modules.game_interface.getRightPanel())
  local contents = damageWindow:getChildById('contentsPanel')
  contents.last.name:setText('Last hit')
  contents.average.name:setText('Average')
  contents.highest.name:setText('Highest')
  contents.highest.value:setColor('#FFE060')
  contents.perMinute.name:setText('Damage / min')
  contents.reserve.name:setText('Rest reserve')
  contents.reserve.value:setColor('#5FDC5F')
  contents.reserve.value:setText('')
  damageWindow:setup()
  damageWindow:close()
  connect(g_game, {onGameEnd = offline})
  ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode, true)
end

function terminate()
  disconnect(g_game, {onGameEnd = offline})
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  if window then window:destroy() end
  if reportWindow then reportWindow:destroy() end
  if damageWindow then damageWindow:destroy() end
  window, reportWindow, damageWindow = nil, nil, nil
end
