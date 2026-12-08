-- Furniture packages. The server sends the ids that a package can build
-- (opcode 143, "ids|a,b,c"); a right click on one of them shows "Wrap" and
-- sends "wrap|x|y|z|id". The server decides if it really came from a package
-- and if this player may pack it.
local OPCODE = 143
local MENU = 'furniture'

local pieces = {}
local syncEvent

local function send(text)
  local protocol = g_game.getProtocolGame()
  if protocol and g_game.isOnline() and g_game.getFeature(GameExtendedOpcode) then
    protocol:sendExtendedOpcode(OPCODE, text)
  end
end

local function onOpcode(protocol, opcode, buffer)
  if type(buffer) ~= 'string' then return end
  local list = buffer:match('^ids|([%d,]*)$')
  if not list then return end
  pieces = {}
  for id in list:gmatch('%d+') do pieces[tonumber(id)] = true end
end

-- The clicked thing can be a loose item lying on the furniture (or a rug under
-- it), so look at every item of that tile.
local function furnitureAt(lookThing, useThing)
  for _, thing in ipairs({useThing, lookThing}) do
    if thing and thing.getPosition then
      local pos = thing:getPosition()
      if pos and pos.x ~= 0xffff then
        if thing.isItem and thing:isItem() and pieces[thing:getId()] then return thing, pos end
        local tile = g_map.getTile(pos)
        for _, item in ipairs(tile and tile:getItems() or {}) do
          if pieces[item:getId()] then return item, pos end
        end
      end
    end
  end
end

local function sync()
  pieces = {}
  if syncEvent then removeEvent(syncEvent) end
  syncEvent = scheduleEvent(function()
    syncEvent = nil
    send('sync')
  end, 500)
end

function init()
  connect(g_game, {onGameStart = sync})
  ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode, true)
  modules.game_interface.addMenuHook(MENU, tr('Wrap'), function(menuPosition, lookThing, useThing)
    local thing, pos = furnitureAt(lookThing, useThing)
    if thing then
      send(string.format('wrap|%d|%d|%d|%d', pos.x, pos.y, pos.z, thing:getId()))
    end
  end, function(menuPosition, lookThing, useThing)
    return furnitureAt(lookThing, useThing) ~= nil
  end)
  if g_game.isOnline() then sync() end
end

function terminate()
  if syncEvent then removeEvent(syncEvent); syncEvent = nil end
  disconnect(g_game, {onGameStart = sync})
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
  local gi = modules.game_interface
  if gi then gi.removeMenuHook(MENU) end
end
