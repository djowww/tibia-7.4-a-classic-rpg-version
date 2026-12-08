-- Tile snapshots arrive directly after the native map update they describe.
-- Bind immediately to actual Item objects; sprite IDs alone are not identity.
local OPCODE, MAX_TILES, CHECK_MS = 129, 256, 150
local MAX_HALOS, HALO_PERIOD_MS = 24, 3000
local tiles, tileCount, sequence = {}, 0, 0
local checkEvent, helloEvent, ready, helloAttempts, lastSnapshotRequest

-- The rare item keeps its original sprite colors: the only ground mark is the
-- small glint frame of its tile widget.
local function itemSeed(position, itemId, stackpos)
  -- Stable for this snapshot's native object; nearby items glint out of phase.
  return (position.x * 31 + position.y * 131 + position.z * 17 + itemId * 7 + stackpos * 53) % 65521
end

local function integer(value, minimum, maximum)
  return type(value) == 'number' and value == math.floor(value) and value >= minimum and value <= maximum
end

local function positionKey(pos)
  return pos.x .. ',' .. pos.y .. ',' .. pos.z
end

local function samePosition(a, b)
  return a and b and a.x == b.x and a.y == b.y and a.z == b.z
end

local function validPosition(pos)
  return type(pos) == 'table' and integer(pos.x, 1, 65534) and integer(pos.y, 1, 65534)
    and integer(pos.z, 0, 15)
end

local function containsItem(tile, entry, position)
  if not tile or not samePosition(entry.item:getPosition(), position) or entry.item:getId() ~= entry.itemId then
    return false
  end
  for _, thing in ipairs(tile:getThings()) do
    if thing == entry.item then return true end
  end
  return false
end

local function clearHalo(entry)
  local widget, tile = entry.haloWidget, entry.haloTile
  entry.haloWidget, entry.haloTile, entry.haloItem = nil, nil, nil
  if not widget then return end
  if widget:isDestroyed() then
    if tile:getWidget() == widget then tile:setWidget(nil) end
    return
  end
  -- A different owner or a reconstructed map tile may now occupy this slot.
  if tile:getWidget() == widget then tile:removeWidget()
  else widget:destroy() end
end

local function haloMark(tile, entry)
  -- One halo belongs to the topmost rare item, never a loot corpse marker.
  local things = tile:getThings()
  -- Native ordinary items are ordered from the top of the stack downward.
  for index = 1, #things do
    for _, mark in ipairs(entry.items) do
      if mark.item == things[index] and not mark.item:isLyingCorpse() then return mark end
    end
  end
end

-- Tile widgets are drawn above the whole map, so the glint must follow the
-- floors the client actually shows (same rule as MapView::calcFirstVisibleFloor):
-- never through a roof or an upper floor the player cannot see past.
-- OTClient binds isDontHide and blockProjectile on ThingType, not on Thing.
local function typeFlag(thing, name)
  local method = thing[name]
  if method then return method(thing) end
  if not thing:isItem() then return false end
  local thingType = g_things.getThingType(thing:getId(), ThingCategoryItem)
  method = thingType and thingType[name]
  return method and method(thingType) or false
end

local function limitsView(tile, freeView)
  local first = tile and tile:getThing(0)
  if not first or typeFlag(first, 'isDontHide') then return false end
  if first:isGround() then return true end
  return first:isOnBottom() and (freeView or typeFlag(first, 'blockProjectile'))
end

local function firstVisibleFloor(camera)
  local first = camera.z > 7 and math.max(camera.z - 2, 8) or 0
  for ix = -1, 1 do
    for iy = -1, 1 do
      if first >= camera.z then return first end
      local pos = {x=camera.x + ix, y=camera.y + iy, z=camera.z}
      local free = g_map.isLookPossible(pos)
      if (ix == 0 and iy == 0) or (math.abs(ix) ~= math.abs(iy) and free) then
        local upper = {x=pos.x, y=pos.y, z=pos.z}
        local covered = {x=pos.x, y=pos.y, z=pos.z}
        while upper.z > 0 and upper.z - 1 >= first do
          upper.z = upper.z - 1
          covered = {x=covered.x + 1, y=covered.y + 1, z=covered.z - 1}
          if limitsView(g_map.getTile(upper), not free) then first = upper.z + 1; break end
          if limitsView(g_map.getTile(covered), free) then first = covered.z + 1; break end
        end
      end
    end
  end
  return first
end

local function haloVisible(position, firstFloor)
  -- A ground on any shown floor above, at the spot drawn over this tile, hides it.
  local pos = {x=position.x, y=position.y, z=position.z}
  while pos.z > firstFloor do
    pos = {x=pos.x + 1, y=pos.y + 1, z=pos.z - 1}
    local tile = g_map.getTile(pos)
    if tile and tile:getGround() then return false end
  end
  return true
end

local function updateHalos(candidates, now)
  local visuals = modules.game_rarityvisuals
  local selected, chosen = {}, {}
  table.sort(candidates, function(a, b) return a.key < b.key end)
  -- Rotate the bounded set once per cycle so dense scenes do not starve items.
  local count = #candidates
  local offset = count > MAX_HALOS and (math.floor(now / HALO_PERIOD_MS) * MAX_HALOS) % count or 0
  for index = 1, math.min(count, MAX_HALOS) do
    local candidate = candidates[(offset + index - 1) % count + 1]
    selected[candidate.entry], chosen[#chosen + 1] = true, candidate
  end
  for _, entry in pairs(tiles) do
    if not selected[entry] then clearHalo(entry) end
  end
  for index = 1, #chosen do
    local candidate = chosen[index]
    local entry, tile, mark = candidate.entry, candidate.tile, candidate.mark
    local widget = entry.haloWidget
    if widget and (widget:isDestroyed() or entry.haloTile ~= tile
        or entry.haloItem ~= mark.item or tile:getWidget() ~= widget) then
      clearHalo(entry)
      widget = nil
    end
    if not widget and not tile:getWidget() then
      widget = visuals.createGroundGlint()
      if widget then
        entry.haloWidget, entry.haloTile, entry.haloItem = widget, tile, mark.item
        tile:setWidget(widget)
      end
    end
    if widget then
      visuals.paintGroundGlint(widget, mark.tier, now, mark.seed)
    end
  end
end

local function removeTile(key)
  local entry = tiles[key]
  if not entry then return end
  tiles[key], tileCount = nil, tileCount - 1
  clearHalo(entry)
end

local function clearTiles()
  if checkEvent then removeEvent(checkEvent); checkEvent = nil end
  for key in pairs(tiles) do removeTile(key) end
  tiles, tileCount, sequence = {}, 0, 0
end

local function requestSnapshot()
  if not ready or not g_game.isOnline() then return end
  local now = g_clock.millis()
  if lastSnapshotRequest and now - lastSnapshotRequest < 5000 then return end
  local protocol = g_game.getProtocolGame()
  if protocol and g_game.getFeature(GameExtendedOpcode) then
    lastSnapshotRequest = now
    protocol:sendExtendedOpcode(OPCODE, 'S|1')
  end
end

-- Cursor highlight and loot code ask whether a ground rare item is tracked.
-- There is no sprite color to put back any more.
function restoreMark(item)
  local pos = item and item:getPosition()
  local entry = pos and tiles[positionKey(pos)]
  if not entry then return false end
  local tile = g_map.getTile(entry.position)
  for _, mark in ipairs(entry.items) do
    if mark.item == item and containsItem(tile, mark, entry.position) then return true end
  end
  return false
end

function updateMarks()
  if checkEvent then removeEvent(checkEvent); checkEvent = nil end
  if not ready or not g_game.isOnline() then return end
  local now = g_clock.millis()
  local missingNativeItem = false
  local candidates = {}
  local visuals = modules.game_rarityvisuals
  local halosEnabled = visuals and visuals.createGroundGlint and visuals.paintGroundGlint
  local player = g_game.getLocalPlayer and g_game.getLocalPlayer()
  local playerPosition = player and player:getPosition()
  local firstFloor = playerPosition and firstVisibleFloor(playerPosition)
  for key, entry in pairs(tiles) do
    local tile = g_map.getTile(entry.position)
    for index = #entry.items, 1, -1 do
      local mark = entry.items[index]
      if not containsItem(tile, mark, entry.position) then
        table.remove(entry.items, index)
        missingNativeItem = true
      end
    end
    if #entry.items == 0 then removeTile(key)
    elseif halosEnabled and playerPosition and playerPosition.z == entry.position.z
        and haloVisible(entry.position, firstFloor) then
      local mark = haloMark(tile, entry)
      if mark then candidates[#candidates + 1] = {entry=entry, tile=tile, mark=mark, key=key} end
    end
  end
  updateHalos(candidates, now)
  if missingNativeItem then requestSnapshot() end
  -- One timer for the whole viewport, regardless of the number of rare items.
  if tileCount > 0 then checkEvent = scheduleEvent(updateMarks, CHECK_MS) end
end

local function validSnapshot(data)
  if not integer(data.seq, 1, 9007199254740991) or not validPosition(data.position)
      or type(data.items) ~= 'table' or #data.items > 10 then return false end
  local stacks = {}
  for index, item in pairs(data.items) do
    if not integer(index, 1, #data.items) or type(item) ~= 'table'
        or not integer(item.itemId, 1, 65535) or not integer(item.stackpos, 0, 9)
        or not integer(item.tier, 1, 5) or stacks[item.stackpos] then return false end
    stacks[item.stackpos] = true
  end
  return true
end

local function applySnapshot(data)
  if data.seq <= sequence then return end
  sequence = data.seq
  local key = positionKey(data.position)
  removeTile(key)
  if #data.items == 0 then return end
  local tile = g_map.getTile(data.position)
  if not tile then return end
  local entry = {position=data.position, items={}, seq=data.seq}
  for _, record in ipairs(data.items) do
    local item = tile:getThing(record.stackpos)
    if item and item:isItem() and item:getId() == record.itemId
        and samePosition(item:getPosition(), data.position) then
      entry.items[#entry.items+1] = {item=item, itemId=record.itemId, tier=record.tier,
        seed=itemSeed(data.position, record.itemId, record.stackpos)}
    end
  end
  if #entry.items == 0 then return end
  if tileCount >= MAX_TILES then
    local oldestKey, oldestSequence
    for candidate, current in pairs(tiles) do
      if not oldestSequence or current.seq < oldestSequence then oldestKey, oldestSequence = candidate, current.seq end
    end
    removeTile(oldestKey)
  end
  tiles[key], tileCount = entry, tileCount + 1
  -- The periodic replay rebinds every tile: repaint in this same cycle, so the
  -- glint of an unchanged item does not blink until the next check.
  if checkEvent then removeEvent(checkEvent) end
  checkEvent = scheduleEvent(updateMarks, 0)
end

function onOpcode(protocol, opcode, buffer)
  if opcode ~= OPCODE or not g_game.isOnline() or protocol ~= g_game.getProtocolGame()
      or type(buffer) ~= 'string' or #buffer > 4096 then return end
  local ok, data = NetworkData.decode(buffer)
  if not ok or type(data) ~= 'table' then return end
  if data.event == 'ready' and data.version == 1 then
    if not integer(data.seq, 1, 9007199254740991) or data.seq <= sequence then return end
    sequence = data.seq
    ready = true
    if helloEvent then removeEvent(helloEvent); helloEvent = nil end
    return
  end
  if not ready then return end
  if data.event == 'reset' then
    if not integer(data.seq, 1, 9007199254740991) or data.seq <= sequence then return end
    clearTiles()
    sequence = data.seq
  elseif data.event == 'tile' and validSnapshot(data) then
    applySnapshot(data)
  end
end

local function sendHello()
  helloEvent = nil
  if ready or not g_game.isOnline() or helloAttempts >= 12 then return end
  helloAttempts = helloAttempts + 1
  local protocol = g_game.getProtocolGame()
  if protocol and g_game.getFeature(GameExtendedOpcode) then protocol:sendExtendedOpcode(OPCODE, 'H|1') end
  if not ready then helloEvent = scheduleEvent(sendHello, 250) end
end

function reset()
  clearTiles()
  if helloEvent then removeEvent(helloEvent); helloEvent = nil end
  ready, helloAttempts, lastSnapshotRequest = false, 0, nil
end

function online()
  reset()
  helloEvent = scheduleEvent(sendHello, 250)
end

function init()
  reset()
  ProtocolGame.registerExtendedOpcode(OPCODE, onOpcode, true)
  connect(g_game, {onGameStart=online, onGameEnd=reset})
  if g_game.isOnline() then online() end
end

function terminate()
  reset()
  disconnect(g_game, {onGameStart=online, onGameEnd=reset})
  ProtocolGame.unregisterExtendedOpcode(OPCODE)
end
