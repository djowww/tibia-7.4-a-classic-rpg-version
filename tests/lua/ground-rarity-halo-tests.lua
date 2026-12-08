-- Exercise the real controller with native-shaped userdata identities.
-- Missing ownership checks, reused sprite ids, and uncapped halos must fail.
local checks, now, sequence, packet = 0, 0, 0
local function check(ok, why) assert(ok, why); checks = checks + 1 end
local states, nativeTiles, events, widgets = {}, {}, {}, {}
local function key(pos) return pos.x .. ',' .. pos.y .. ',' .. pos.z end
local function native(state, methods)
  local value = newproxy(true)
  states[value] = state
  getmetatable(value).__index = methods
  return value
end
local widgetMethods = {
  isDestroyed=function(self) return states[self].destroyed end,
  destroy=function(self)
    assert(not states[self].destroyed, 'No second call on destroyed native widget')
    states[self].destroyed = true
  end
}
local function widget()
  local result = native({opacity=0}, widgetMethods)
  widgets[#widgets+1] = result
  return result
end
local itemMethods = {
  isItem=function() return true end,
  getId=function(self) return states[self].id end,
  getPosition=function(self) return states[self].position end,
  isLyingCorpse=function(self) return states[self].corpse or false end,
  isGround=function(self) return states[self].ground or false end,
  isOnBottom=function(self) return states[self].bottom or false end
}
-- Like the real client: isDontHide and blockProjectile exist on ThingType only.
ThingCategoryItem=0
local typeMethods = {
  isDontHide=function(self) return self.id==2 end,
  blockProjectile=function(self) return self.id==3 end
}
g_things={getThingType=function(id) return setmetatable({id=id},{__index=typeMethods}) end}
local tileMethods = {
  getThings=function(self) return states[self].items end,
  getThing=function(self, stack) return states[self].items[stack+1] end,
  getWidget=function(self) return states[self].widget end,
  getGround=function(self)
    local first=states[self].items[1]
    return first and states[first].ground and first or nil
  end,
  setWidget=function(self, value) states[self].widget = value end,
  removeWidget=function(self)
    local state = states[self]
    if state.widget then state.widget:destroy(); state.widget=nil end
  end
}
local function put(x, options)
  local position = {x=x,y=100,z=7}
  local item = native({id=options and options.id or 3264,position=position,corpse=options and options.corpse}, itemMethods)
  local tile = native({items={item}}, tileMethods)
  nativeTiles[key(position)] = tile
  return position, item, tile
end
local protocol = {sendExtendedOpcode=function() end}
local playerPos={x=100,y=100,z=7}
local localPlayer={getPosition=function() return playerPos end}
g_game={isOnline=function() return true end, getProtocolGame=function() return protocol end,
  getFeature=function() return true end, getLocalPlayer=function() return localPlayer end}
g_clock={millis=function() return now end}
g_map={getTile=function(pos) return nativeTiles[key(pos)] end,
  isLookPossible=function() return true end,
  colorizeThing=function(item, color) states[item].color=color end,
  removeThingColor=function(item) states[item].color=nil end}
GameExtendedOpcode=1
function scheduleEvent(callback, delay)
  local result = {callback=callback, delay=delay}; events[#events+1]=result; return result
end
function removeEvent(event) event.removed=true end
function connect() end
function disconnect() end
local callback
ProtocolGame={registerExtendedOpcode=function(_, fn) callback=fn end,
  unregisterExtendedOpcode=function() callback=nil end}
NetworkData={decode=function() return true, packet end}
modules={game_rarityvisuals={createGroundGlint=widget,
  paintGroundGlint=function(value, tier, time, seed)
    assert(not value:isDestroyed(), 'Painting never uses destroyed userdata')
    local state=states[value]; state.opacity=1; state.tier=tier; state.painted=true
    state.time=time; state.seed=seed
  end}}
dofile('client/modules/game_groundrarity/groundrarity.lua')
init()
local function receive(data)
  sequence=sequence+1; data.seq=sequence; packet=data; callback(protocol,129,'packet')
end
receive({event='ready',version=1})
local function snapshot(pos, records) receive({event='tile',position=pos,items=records}) end
local function rare(pos, tier) snapshot(pos, {{itemId=3264,stackpos=0,tier=tier or 3}}) end
local function owned()
  local count, active, attached = 0, 0, {}
  for _, tile in pairs(nativeTiles) do
    local value=tile:getWidget()
    if value and states[value].painted then
      count=count+1; attached[value]=true
      if states[value].opacity>0 then active=active+1 end
    end
  end
  return count, active, attached
end
local pos, item, tile=put(100)
rare(pos); updateMarks()
check(tile:getWidget()~=nil, 'A valid native rare item receives an owned halo')
local first=tile:getWidget()
check(states[first].tier==3, 'Halo receives the item rarity tier')
check(states[item].color==nil, 'A ground rare item keeps its original sprite colors')
now=100; updateMarks()
check(tile:getWidget()==first, 'Controller reuses its existing tile decoration')

local common=native({id=3264,position=pos}, itemMethods)
states[tile].items={common}; updateMarks()
check(first:isDestroyed() and tile:getWidget()==nil, 'Same-sprite replacement clears stale item decoration')
check(states[common].color==nil, 'A common replacement does not inherit sprite rarity')

local foreign=widget(); states[tile].widget=foreign; rare(pos); updateMarks()
check(tile:getWidget()==foreign and not foreign:isDestroyed(), 'Foreign widget ownership is respected')
snapshot(pos,{})
check(tile:getWidget()==foreign, 'Empty snapshot never removes foreign widget')
states[tile].widget=nil; rare(pos); updateMarks()
local own=tile:getWidget()
states[tile].widget=foreign; updateMarks()
check(own:isDestroyed() and not foreign:isDestroyed(), 'Foreign replacement releases only the orphan owned decoration')
states[tile].widget=nil; updateMarks()
own=tile:getWidget()
tile:removeWidget(); updateMarks()
check(own:isDestroyed() and tile:getWidget()~=own, 'Native tile clean handles an already destroyed widget')
own=tile:getWidget()
own:destroy(); updateMarks()
check(own:isDestroyed() and tile:getWidget()~=own, 'Externally destroyed decoration releases the tile slot without double destruction')
own=tile:getWidget()
local replacementTile=native({items={common}}, tileMethods)
nativeTiles[key(pos)]=replacementTile; updateMarks()
check(own:isDestroyed() and tile:getWidget()==nil, 'Tile replacement detaches its old tile owner')
check(replacementTile:getWidget()~=nil, 'Same tracked native item can attach to its current tile')

receive({event='reset'})
check(replacementTile:getWidget()==nil, 'Map reset releases every owned decoration')
local stackPos, topRare, stackTile=put(102)
local bottomRare=native({id=3264,position=stackPos}, itemMethods)
states[stackTile].items={topRare,bottomRare}
snapshot(stackPos,{{itemId=3264,stackpos=1,tier=5},{itemId=3264,stackpos=0,tier=2}})
updateMarks()
check(states[stackTile:getWidget()].tier==2, 'Native top-to-bottom order chooses the upper rare item tier')
local topHalo=stackTile:getWidget()
states[stackTile].items={bottomRare}; updateMarks()
check(topHalo:isDestroyed() and states[stackTile:getWidget()].tier==5, 'Picking up the top item transfers the halo to the remaining rare item')
receive({event='reset'})
-- A roof (ground one floor up, drawn over the tile) hides the halo while the
-- player stands outside; under the same roof the floor above is not drawn.
local roofed,_,roofedTile=put(110)
rare(roofed); updateMarks()
check(roofedTile:getWidget()~=nil, 'Uncovered rare item on the player floor shows its halo')
local roofPos={x=111,y=101,z=6}
nativeTiles[key(roofPos)]=native({items={native({id=1,position=roofPos,ground=true},itemMethods)}},tileMethods)
now=now+150; updateMarks()
check(roofedTile:getWidget()==nil, 'Halo is never drawn through a roof the player sees from outside')
playerPos={x=110,y=100,z=7}
nativeTiles[key({x=110,y=100,z=6})]=native({items={native({id=1,position={x=110,y=100,z=6},ground=true},itemMethods)}},tileMethods)
now=now+150; updateMarks()
check(roofedTile:getWidget()~=nil, 'Under the same roof the upper floor is hidden and the halo returns')
nativeTiles[key(roofPos)]=nil; nativeTiles[key({x=110,y=100,z=6})]=nil
playerPos={x=100,y=100,z=6}
now=now+150; updateMarks()
check(roofedTile:getWidget()==nil, 'Halo is not drawn for items on another floor')
playerPos={x=100,y=100,z=7}
receive({event='reset'})
local corpsePos,_,corpseTile=put(101,{corpse=true})
rare(corpsePos); updateMarks()
check(corpseTile:getWidget()==nil, 'Corpse marks do not add the item halo')
receive({event='reset'})
nativeTiles={}
local seen={}
for index=1,40 do
  local densePos, denseItem=put(1000+index)
  rare(densePos, (index%5)+1); seen[denseItem]=false
end
local maxOwned=0
for time=0,3000*8,150 do
  now=time; updateMarks()
  local count,active=owned()
  maxOwned=math.max(maxOwned,count)
  check(count<=24 and active==count, 'Dense viewport caps owned halos and keeps each one lit')
  for _,denseTile in pairs(nativeTiles) do
    local value=denseTile:getWidget()
    if value then
      check(states[value].time==time and type(states[value].seed)=='number', 'Glint is painted with the controller clock and the item seed')
      seen[states[denseTile].items[1]]=true
    end
  end
end
check(maxOwned==24, 'Dense viewport fills the bounded glint set')
for _,shown in pairs(seen) do check(shown, 'Deterministic rotation reaches every dense rare item') end
local pending=0
for _,event in ipairs(events) do if not event.removed then pending=pending+1 end end
check(pending==1, 'Existing controller timer serves all ground decorations')
reset()
local count=owned(); check(count==0, 'Logout reset detaches all owned ground widgets')
pending=0
for _,event in ipairs(events) do if not event.removed then pending=pending+1 end end
check(pending==0, 'Reset cancels controller and handshake timers')
terminate()
check(callback==nil, 'Terminate unregisters opcode ownership')
print('ground-rarity-halo-tests: '..checks..' assertions passed')
