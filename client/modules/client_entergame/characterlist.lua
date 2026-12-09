CharacterList = { }

-- private variables
local charactersWindow
local loadBox
local characterList
local errorBox
local waitingWindow
local autoReconnectButton
local updateWaitEvent
local resendWaitEvent
local loginEvent
local autoReconnectEvent
local lastLogout = 0
-- entering the game (defined below the character screen code)
local entering
local startEntering, stopEntering, canEnterHere
local idleEvent

-- private functions
local function tryLogin(charInfo, tries)
  tries = tries or 1

  if tries > 50 then
    return
  end

  if g_game.isOnline() then
    if tries == 1 then
      g_game.safeLogout()
    end
    loginEvent = scheduleEvent(function() tryLogin(charInfo, tries+1) end, 100)
    return
  end

  g_game.loginWorld(G.account, G.password, charInfo.worldName, charInfo.worldHost, charInfo.worldPort, charInfo.characterName, G.authenticatorToken, G.sessionKey)
  -- g_logger.info("Login to " .. charInfo.worldHost .. ":" .. charInfo.worldPort)
  local function cancel()
    if g_game.isOnline() then return false end -- already in, the game is opening
    loadBox = nil
    g_game.cancelLogin()
    CharacterList.show()
  end
  if canEnterHere(charInfo) then
    -- loading on the character screen itself: the light closes around the
    -- hero, who then teleports into the game
    loadBox = { destroy = function()
      if g_game.isOnline() then
        if not entering and charactersWindow then charactersWindow:hide() end
        -- the game interface tells us when the map is on screen
        scheduleEvent(function()
          if entering and not entering.ready and g_game.isOnline() then entering.ready = true end
        end, 2500)
      else
        stopEntering()
      end
    end }
    startEntering(charInfo, cancel)
  elseif Transition then
    -- loading screen instead of the small "Please wait" box: the character
    -- screen fades to black and the hero walks while the server connects
    local selected = characterList and characterList:getFocusedChild()
    local details = selected and selected.characterName == charInfo.characterName and selected.details
    loadBox = { destroy = function()
      if g_game.isOnline() then
        -- the game interface opens the curtain when the map is ready
        if charactersWindow then charactersWindow:hide() end
        scheduleEvent(function()
          if Transition and Transition.isHolding() and g_game.isOnline() then Transition.release() end
        end, 2500)
      elseif Transition then
        Transition.release()
      end
    end }
    Transition.hold({ name = charInfo.characterName, outfit = details and details.outfit,
                      status = tr('Entering the world'), onCancel = cancel,
                      whenBlack = function() if loadBox or g_game.isOnline() then CharacterList.hide() end end })
  else
    CharacterList.hide()
    loadBox = displayCancelBox(tr('Please wait'), tr('Connecting to game server...'))
    connect(loadBox, { onCancel = cancel })
  end

  -- save last used character
  g_settings.set('last-used-character', charInfo.characterName)
  g_settings.set('last-used-world', charInfo.worldName)
end

local function updateWait(timeStart, timeEnd)
  if waitingWindow then
    local time = g_clock.seconds()
    if time <= timeEnd then
      local percent = ((time - timeStart) / (timeEnd - timeStart)) * 100
      local timeStr = string.format("%.0f", timeEnd - time)

      local progressBar = waitingWindow:getChildById('progressBar')
      progressBar:setPercent(percent)

      local label = waitingWindow:getChildById('timeLabel')
      label:setText(tr('Trying to reconnect in %s seconds.', timeStr))

      updateWaitEvent = scheduleEvent(function() updateWait(timeStart, timeEnd) end, 1000 * progressBar:getPercentPixels() / 100 * (timeEnd - timeStart))
      return true
    end
  end

  if updateWaitEvent then
    updateWaitEvent:cancel()
    updateWaitEvent = nil
  end
end

local function resendWait()
  if waitingWindow then
    waitingWindow:destroy()
    waitingWindow = nil

    if updateWaitEvent then
      updateWaitEvent:cancel()
      updateWaitEvent = nil
    end

    if charactersWindow then
      local selected = characterList:getFocusedChild()
      if selected then
        local charInfo = { worldHost = selected.worldHost,
                           worldPort = selected.worldPort,
                           worldName = selected.worldName,
                           characterName = selected.characterName }
        tryLogin(charInfo)
      end
    end
  end
end

local function onLoginWait(message, time)
  CharacterList.destroyLoadBox()

  waitingWindow = g_ui.displayUI('waitinglist')

  local label = waitingWindow:getChildById('infoLabel')
  label:setText(message)

  updateWaitEvent = scheduleEvent(function() updateWait(g_clock.seconds(), g_clock.seconds() + time) end, 0)
  resendWaitEvent = scheduleEvent(resendWait, time * 1000)
end

function onGameLoginError(message)
  CharacterList.destroyLoadBox()
  errorBox = displayErrorBox(tr("Login Error"), message)
  errorBox.onOk = function()
    errorBox = nil
    CharacterList.showAgain()
  end
  scheduleAutoReconnect()
end

function onGameLoginToken(unknown)
  CharacterList.destroyLoadBox()
  -- TODO: make it possible to enter a new token here / prompt token
  errorBox = displayErrorBox(tr("Two-Factor Authentification"), 'A new authentification token is required.\nPlease login again.')
  errorBox.onOk = function()
    errorBox = nil
    EnterGame.show()
  end
end

function onGameConnectionError(message, code)
  CharacterList.destroyLoadBox()
  if (not g_game.isOnline() or code ~= 2) and not errorBox then -- code 2 is normal disconnect, end of file
    local text = translateNetworkError(code, g_game.getProtocolGame() and g_game.getProtocolGame():isConnecting(), message)
    errorBox = displayErrorBox(tr("Connection Error"), text)
    errorBox.onOk = function()
      errorBox = nil
      CharacterList.showAgain()
    end
  end
  scheduleAutoReconnect()
end

function onGameUpdateNeeded(signature)
  CharacterList.destroyLoadBox()
  errorBox = displayErrorBox(tr("Update needed"), tr('Enter with your account again to update your client.'))
  errorBox.onOk = function()
    errorBox = nil
    CharacterList.showAgain()
  end  
end

function onGameEnd()
  stopEntering()
  scheduleAutoReconnect()
  if Transition and characterList and characterList:hasChildren() and not errorBox then
    Transition.reveal(500)
  end
  CharacterList.showAgain()
end

function onLogout()
  lastLogout = g_clock.millis()
end

function scheduleAutoReconnect()
  if lastLogout + 2000 > g_clock.millis() then
    return
  end
  if autoReconnectEvent then
    removeEvent(autoReconnectEvent)    
  end
  autoReconnectEvent = scheduleEvent(executeAutoReconnect, 5000)
end

function executeAutoReconnect()  
  if not autoReconnectButton or not autoReconnectButton:isOn() or g_game.isOnline() then
    return
  end
  if errorBox then
    errorBox:destroy()
    errorBox = nil
  end
  CharacterList.doLogin()
end

-- public functions
function CharacterList.init()
  if USE_NEW_ENERGAME then return end
  connect(g_game, { onLoginError = onGameLoginError })
  connect(g_game, { onLoginToken = onGameLoginToken })
  connect(g_game, { onUpdateNeeded = onGameUpdateNeeded })
  connect(g_game, { onConnectionError = onGameConnectionError })
  connect(g_game, { onGameStart = CharacterList.destroyLoadBox })
  connect(g_game, { onLoginWait = onLoginWait })
  connect(g_game, { onGameEnd = onGameEnd })
  connect(g_game, { onLogout = onLogout })

  if G.characters then
    CharacterList.create(G.characters, G.characterAccount)
  end
end

function CharacterList.terminate()
 if USE_NEW_ENERGAME then return end
  disconnect(g_game, { onLoginError = onGameLoginError })
  disconnect(g_game, { onLoginToken = onGameLoginToken })
  disconnect(g_game, { onUpdateNeeded = onGameUpdateNeeded })
  disconnect(g_game, { onConnectionError = onGameConnectionError })
  disconnect(g_game, { onGameStart = CharacterList.destroyLoadBox })
  disconnect(g_game, { onLoginWait = onLoginWait })
  disconnect(g_game, { onGameEnd = onGameEnd })
  disconnect(g_game, { onLogout = onLogout })

  removeEvent(idleEvent)
  idleEvent = nil
  if charactersWindow then
    characterList = nil
    charactersWindow:destroy()
    charactersWindow = nil
  end

  if loadBox then
    g_game.cancelLogin()
    loadBox:destroy()
    loadBox = nil
  end

  if waitingWindow then
    waitingWindow:destroy()
    waitingWindow = nil
  end

  if updateWaitEvent then
    removeEvent(updateWaitEvent)
    updateWaitEvent = nil
  end

  if resendWaitEvent then
    removeEvent(resendWaitEvent)
    resendWaitEvent = nil
  end

  if loginEvent then
    removeEvent(loginEvent)
    loginEvent = nil
  end

  CharacterList = nil
end

-- Character screen "Night Watch": the selected character stands still in the
-- temple of its home town, drawn at the size of the game (no zoom), under the
-- light of the game clock. Scenes are pictures built from the server map
-- (tools/generate/generate-charselect-scenes.py), one per town, with the temple tile
-- at SCENE_TILE of a 62x36 tile picture.
local SCENE_W, SCENE_H = 62, 36
local SCENE_TILE_X, SCENE_TILE_Y = 31, 18
local DEFAULT_SCENE = '/images/charselect/thais'
local LIGHT_SIZE = 540      -- the pool of light around the hero at night
local LIGHT_CLOSED = 170    -- while the game loads
local NIGHT_PARTS = { 'nightTop', 'nightBottom', 'nightLeft', 'nightRight', 'light' }
-- the hero never leaves the tile: now and then it looks around
local LOOK = { 2, 2, 2, 1, 2, 2, 3, 2, 2, 2, 0, 2 }
local LOOK_MS = 1400
local heroDirection = 2
local lookIndex = 1
local lightSize = LIGHT_SIZE
local lastLook = 0

local function sceneFor(town)
  local slug = tostring(town or ''):lower():gsub('[^a-z]', '')
  if slug ~= '' and g_resources.fileExists('/images/charselect/' .. slug .. '.png') then
    return '/images/charselect/' .. slug
  end
  return DEFAULT_SCENE
end

local function townName(details)
  local town = details and details.town or ''
  return town ~= '' and town or 'Thais'
end

local function characterInfoText(details, withTown)
  if not details then return '' end
  local vocation = details.vocation or ''
  if vocation == '' or vocation:lower() == 'none' then vocation = 'No vocation' end
  local text = 'Level ' .. details.level .. ' ' .. vocation
  if withTown and details.town and details.town ~= '' then
    text = text .. '  \183  Temple of ' .. details.town
  end
  return text
end

local function clamp(x, a, b)
  return math.max(a or 0, math.min(b or 1, x))
end

local function ease(x)
  x = clamp(x)
  return x * x * (3 - 2 * x)
end

-- Game clock, the same rule as the server (src/daynight.h): one game day
-- every 4 real hours, counted from the real clock.
local function worldMinute()
  return math.floor((os.time() % 14400) / 10)
end

-- 0 at night, 1 by day; dawn is 05:00-07:00 and dusk 17:00-19:00
local function daylight(minute)
  if minute < 300 or minute >= 1140 then return 0 end
  if minute < 420 then return (minute - 300) / 120 end
  if minute < 1020 then return 1 end
  return (1140 - minute) / 120
end

local function phaseName(minute)
  if minute >= 300 and minute < 420 then return 'Dawn' end
  if minute >= 420 and minute < 1020 then return 'Day' end
  if minute >= 1020 and minute < 1140 then return 'Dusk' end
  return 'Night'
end

-- The scenery is shown pixel by pixel. Only a window bigger than the picture
-- gets it doubled.
local function sceneZoom(W, H)
  local zoom = 1
  while zoom < 4 and ((SCENE_W - SCENE_TILE_X - 0.5) * 32 * zoom < W / 2 or (SCENE_H - SCENE_TILE_Y - 0.5) * 32 * zoom < H / 2) do
    zoom = zoom + 1
  end
  return zoom
end

local function place(widget, x, y, w, h)
  if w <= 0 or h <= 0 then
    widget:hide()
    return
  end
  widget:show()
  widget:setMarginLeft(x)
  widget:setMarginTop(y)
  widget:setWidth(w)
  widget:setHeight(h)
end

-- Night around a hole of `size` pixels centred on the hero: the picture with
-- the hole and four plain widgets for the rest of the window.
local function placeLight(cx, cy, size)
  local w = charactersWindow
  local W, H = w:getWidth(), w:getHeight()
  size = math.floor(size / 2) * 2
  if size < 8 then
    w:getChildById('light'):hide()
    place(w:getChildById('nightTop'), 0, 0, W, H)
    for _, id in ipairs({ 'nightBottom', 'nightLeft', 'nightRight' }) do w:getChildById(id):hide() end
    return
  end
  local x0, y0 = cx - size / 2, cy - size / 2
  local top, bottom = clamp(y0, 0, H), clamp(y0 + size, 0, H)
  place(w:getChildById('light'), x0, y0, size, size)
  place(w:getChildById('nightTop'), 0, 0, W, top)
  place(w:getChildById('nightBottom'), 0, bottom, W, H - bottom)
  place(w:getChildById('nightLeft'), 0, top, clamp(x0, 0, W), bottom - top)
  place(w:getChildById('nightRight'), clamp(x0 + size, 0, W), top, W - clamp(x0 + size, 0, W), bottom - top)
end

-- Places the scenery, the hero and the light.
local function relayout()
  if not charactersWindow then return end
  local w = charactersWindow
  local W, H = w:getWidth(), w:getHeight()
  local zoom = sceneZoom(W, H)
  local tile = 32 * zoom
  local cx, cy = math.floor(W / 2), math.floor(H / 2)
  local scene = w:getChildById('scene')
  scene:setWidth(SCENE_W * tile)
  scene:setHeight(SCENE_H * tile)
  scene:setMarginLeft(math.floor(cx - (SCENE_TILE_X + 0.5) * tile))
  scene:setMarginTop(math.floor(cy - (SCENE_TILE_Y + 0.5) * tile))
  local heroTile = w:getChildById('heroTile')
  heroTile:setWidth(tile)
  heroTile:setHeight(tile)
  heroTile:setMarginLeft(cx - tile / 2)
  heroTile:setMarginTop(cy - tile / 2)
  -- creatures are drawn 8 pixels up and left of their tile
  for _, id in ipairs({ 'hero', 'teleportFx' }) do
    local widget = w:getChildById(id)
    widget:setWidth(tile)
    widget:setHeight(tile)
  end
  w:getChildById('hero'):setMarginRight(8 * zoom)
  w:getChildById('hero'):setMarginBottom(8 * zoom)
  -- smaller windows keep the card closer to the corner
  local side = W < 1500 and 40 or 72
  w:getChildById('clockTime'):setMarginLeft(side)
  w:getChildById('clockTime'):setMarginTop(W < 1500 and 32 or 52)
  w:getChildById('portrait'):setMarginLeft(side)
  w:getChildById('portrait'):setMarginBottom(H < 900 and 56 or 86)
  placeLight(cx, cy, entering and entering.light or lightSize)
  if entering then entering.cx, entering.cy = cx, cy end
end

-- Light of the hour: night closes around the hero, dawn and dusk tint the town.
local function updateAmbient()
  if not charactersWindow then return end
  local w = charactersWindow
  local minute = worldMinute()
  local light = daylight(minute)
  local night, dusk = (1 - light), math.sin(math.pi * light) * 0.34
  if entering then
    night = night + (1 - night) * entering.close
    dusk = dusk * (1 - entering.close)
  end
  for _, id in ipairs(NIGHT_PARTS) do w:getChildById(id):setOpacity(night) end
  w:getChildById('dusk'):setOpacity(dusk)
  if w.clockMinute ~= minute or w.clockTown ~= w.town then
    w.clockMinute, w.clockTown = minute, w.town
    w:getChildById('clockTime'):setText(string.format('%02d:%02d', math.floor(minute / 60), minute % 60))
    w:getChildById('clockText'):setText(phaseName(minute) .. ' in ' .. (w.town or 'Thais'))
  end
end

local function setHeroDirection(direction)
  heroDirection = direction
  if not charactersWindow then return end
  charactersWindow:getChildById('hero'):setDirection(direction)
  charactersWindow:getChildById('portraitHero'):setDirection(direction)
end

local function updateHero()
  if not charactersWindow or not characterList then return end
  local w = charactersWindow
  local selected = characterList:getFocusedChild()
  local details = selected and selected.details
  local hasHero = details ~= nil

  for _, id in ipairs({ 'hero', 'heroName', 'heroHealth', 'portraitHero' }) do
    w:getChildById(id):setVisible(hasHero)
  end
  w:getChildById('scene'):setImageSource(sceneFor(details and details.town))
  w.town = townName(details)
  for _, id in ipairs({ 'portrait', 'cardName', 'cardInfo', 'buttonOk' }) do
    w:getChildById(id):setVisible(selected ~= nil)
  end
  if not selected then return end

  w:getChildById('cardName'):setText(selected.characterName)
  w:getChildById('cardInfo'):setText(hasHero and characterInfoText(details, true) or selected.worldName)
  if hasHero then
    w:getChildById('heroName'):setText(selected.characterName)
    w:getChildById('hero'):setOutfit(details.outfit)
    w:getChildById('portraitHero'):setOutfit(details.outfit)
    lookIndex, lastLook = 1, g_clock.millis()
    setHeroDirection(2)
  end
  updateAmbient()
end

local function updateSwitch()
  if not charactersWindow or not characterList then return end
  local count = characterList:getChildCount()
  local selected = characterList:getFocusedChild()
  local index = selected and characterList:getChildIndex(selected) or 0
  for _, id in ipairs({ 'prevCharacter', 'nextCharacter', 'switchCount' }) do
    charactersWindow:getChildById(id):setVisible(count > 1)
  end
  charactersWindow:getChildById('switchCount'):setText(index .. ' / ' .. count)
end

-- Runs while the character screen exists: the torch flickers, the hero looks
-- around and the clock follows the game.
local function idleTick()
  if not charactersWindow or not charactersWindow:isVisible() or entering then return end
  local now = g_clock.millis()
  if now - lastLook >= LOOK_MS then
    lastLook = now
    lookIndex = lookIndex % #LOOK + 1
    setHeroDirection(LOOK[lookIndex])
  end
  updateAmbient()
  if daylight(worldMinute()) < 1 then
    lightSize = LIGHT_SIZE + math.random(0, 13) * 2
    placeLight(math.floor(charactersWindow:getWidth() / 2), math.floor(charactersWindow:getHeight() / 2), lightSize)
  end
end

-- Entering the game: the character screen does not cut away and nobody
-- walks. The buttons fade, the light closes around the hero while the server
-- answers, and when the game is ready the hero teleports: an iris closes on
-- the temple and opens on the player in the game.
local MIN_LOADING = 900    -- the light needs a moment to close even on a fast login
local CLOSE_MS = 700
local FX_FRAME = 70        -- teleport effect frame
local CHROME = { 'buttonOk', 'prevCharacter', 'nextCharacter', 'switchCount', 'autoReconnect', 'buttonCancel' }

canEnterHere = function(charInfo)
  if not charactersWindow or not charactersWindow:isVisible() or not characterList then return false end
  local selected = characterList:getFocusedChild()
  return selected ~= nil and selected.details ~= nil and selected.characterName == charInfo.characterName
end

local function setOpacities(ids, value)
  for _, id in ipairs(ids) do
    local widget = charactersWindow:recursiveGetChildById(id)
    if widget then widget:setOpacity(value) end
  end
end

local function enteringArrival(e)
  local w = charactersWindow
  local fx = w:getChildById('teleportFx')
  local frame = math.floor(e / FX_FRAME)
  fx:setVisible(frame < 8)
  if frame < 8 then fx:setImageClip({ x = frame * 32, y = 0, width = 32, height = 32 }) end
  if e >= 3 * FX_FRAME then
    w:getChildById('hero'):hide()
    w:getChildById('heroName'):hide()
    w:getChildById('heroHealth'):hide()
  end
  -- the light goes out with the hero
  entering.light = LIGHT_CLOSED * (1 - clamp((e - 3 * FX_FRAME) / 240))
  if not Transition then
    if e >= 500 then entering.done = true end
    return
  end
  local CLOSE0, CLOSE1, OPEN0, OPEN1 = 200, 480, 540, 980
  if e >= CLOSE0 and e < CLOSE1 then
    local q = clamp((e - CLOSE0) / (CLOSE1 - CLOSE0))
    local full = Transition.irisFullSize(entering.cx, entering.cy)
    Transition.iris(entering.cx, entering.cy, full * (1 - q * q))
  elseif e >= CLOSE1 then
    if not entering.inGame then
      -- black: the game is already drawn underneath
      entering.inGame = true
      Transition.iris(entering.cx, entering.cy, 0)
      w:hide()
      local map = modules.game_interface and modules.game_interface.getMapPanel and modules.game_interface.getMapPanel()
      local rect = map and map:getRect()
      if rect and rect.width > 0 then
        entering.gx, entering.gy = rect.x + rect.width / 2, rect.y + rect.height / 2
      else
        entering.gx, entering.gy = rootWidget:getWidth() / 2, rootWidget:getHeight() / 2
      end
    end
    local q = clamp((e - OPEN0) / (OPEN1 - OPEN0))
    Transition.iris(entering.gx, entering.gy, Transition.irisFullSize(entering.gx, entering.gy) * (1 - (1 - q) * (1 - q)))
    if e >= OPEN1 then entering.done = true end
  end
end

local function enteringTick()
  if not entering or not charactersWindow then return end
  local now = g_clock.millis()
  local u = now - entering.start
  local w = charactersWindow

  -- the buttons give way to one line of status
  setOpacities(CHROME, 1 - clamp(u / 220))
  local shown = clamp((u - 220) / 260)
  local status
  if entering.ready then status = tr('Entering %s', entering.town)
  elseif u < 700 then status = tr('Connecting to Antigas 7.4')
  else status = tr('Receiving the world map') end
  local label = w:getChildById('loadStatus')
  label:setText(status)
  label:setOpacity(shown)
  w:getChildById('loadEsc'):setOpacity(entering.arrive and 0 or shown * 0.85)

  -- the light closes around the hero, at any hour
  entering.close = ease(u / CLOSE_MS)
  if not entering.arrive then
    local flicker = math.floor(now / 110) % 3 * 4
    entering.light = entering.from + (LIGHT_CLOSED + flicker - entering.from) * entering.close
  end

  if not entering.arrive and entering.ready and u >= MIN_LOADING then
    entering.arrive = now
  end
  if entering.arrive then
    enteringArrival(now - entering.arrive)
  end
  if entering and w:isVisible() then
    updateAmbient()
    relayout()
  end
  if entering and entering.done then
    stopEntering()
  end
end

-- a broken frame must not leave the player stuck on the loading screen
local function safeEnteringTick()
  local ok, err = pcall(enteringTick)
  if not ok then
    g_logger.error('[CharacterList] loading screen: ' .. tostring(err))
    stopEntering()
    if g_game.isOnline() and charactersWindow then charactersWindow:hide() end
  end
end

startEntering = function(charInfo, cancel)
  stopEntering()
  local selected = characterList:getFocusedChild()
  entering = {
    start = g_clock.millis(), close = 0, from = lightSize, light = lightSize,
    town = townName(selected.details), cancel = cancel,
  }
  setHeroDirection(2)
  charactersWindow:getChildById('teleportFx'):hide()
  charactersWindow:focus()
  entering.event = cycleEvent(safeEnteringTick, 16)
  safeEnteringTick()
end

-- Back to the plain character screen (login error, cancel, end of the teleport).
stopEntering = function()
  if not entering then return end
  removeEvent(entering.event)
  entering = nil
  if Transition then Transition.irisOff() end
  if not charactersWindow then return end
  setOpacities(CHROME, 1)
  charactersWindow:getChildById('loadStatus'):setOpacity(0)
  charactersWindow:getChildById('loadEsc'):setOpacity(0)
  charactersWindow:getChildById('teleportFx'):hide()
  updateHero()
  relayout()
end

-- game_interface calls this when the game is on screen
function CharacterList.onGameShown()
  if entering then entering.ready = true end
end

function CharacterList.isLoading()
  return entering ~= nil
end

function CharacterList.switchCharacter(step)
  if entering then return end
  if not characterList or characterList:getChildCount() < 2 then return end
  local count = characterList:getChildCount()
  local selected = characterList:getFocusedChild()
  local index = selected and characterList:getChildIndex(selected) or 1
  local nextIndex = (index - 1 + step) % count + 1
  characterList:focusChild(characterList:getChildByIndex(nextIndex), KeyboardFocusReason)
end

function CharacterList.create(characters, account, otui)
  otui = 'characterlist' -- UI resources are selected locally, never by the server.
  if charactersWindow then
    charactersWindow:destroy()
  end

  charactersWindow = g_ui.displayUI(otui)
  characterList = charactersWindow:recursiveGetChildById('characters')
  autoReconnectButton = charactersWindow:recursiveGetChildById('autoReconnect')
  charactersWindow.onGeometryChange = relayout
  heroDirection = 2
  removeEvent(idleEvent)
  idleEvent = cycleEvent(idleTick, 140)

  -- characters
  G.characters = characters
  G.characterAccount = account

  characterList:destroyChildren()
  local accountStatusLabel = charactersWindow:recursiveGetChildById('accountStatusLabel')
  local focusLabel
  for i,characterInfo in ipairs(characters) do
    local widget = g_ui.createWidget('CharSelectRow', characterList)
    widget:getChildById('name'):setText(characterInfo.name)

    -- these are used by login
    widget.characterName = characterInfo.name
    widget.worldName = characterInfo.worldName
    widget.worldHost = characterInfo.worldIp
    widget.worldPort = characterInfo.worldPort

    -- level, vocation, outfit and town: only servers that support the
    -- detailed list send them; without them the row shows the world name.
    local details = characterInfo.details
    widget.details = details
    if details then
      widget:getChildById('info'):setText(characterInfoText(details, false))
      widget:getChildById('creature'):setOutfit(details.outfit)
    else
      widget:getChildById('info'):setText(characterInfo.worldName)
      widget:getChildById('creature'):hide()
    end

    connect(widget, { onDoubleClick = function () CharacterList.doLogin() return true end } )

    if i == 1 or (g_settings.get('last-used-character') == widget.characterName and g_settings.get('last-used-world') == widget.worldName) then
      focusLabel = widget
    end
  end

  if focusLabel then
    characterList:focusChild(focusLabel, KeyboardFocusReason)
    addEvent(function() if characterList then characterList:ensureChildVisible(focusLabel) end end)
  end

  characterList.onChildFocusChange = function(self, focusedChild)
    removeEvent(autoReconnectEvent)
    autoReconnectEvent = nil
    if focusedChild then
      characterList:ensureChildVisible(focusedChild)
    end
    updateHero()
    updateSwitch()
  end

  relayout()
  updateHero()
  updateSwitch()

  -- the scrollbar only shows when the rows do not fit
  local scrollBar = charactersWindow:recursiveGetChildById('characterListScrollBar')
  scrollBar:hide()
  addEvent(function()
    if characterList and scrollBar then
      scrollBar:setVisible(characterList:getChildCount() * 46 > characterList:getHeight())
    end
  end)

  -- account
  local status = ''
  if account.status == AccountStatus.Frozen then
    status = tr(' (Frozen)')
  elseif account.status == AccountStatus.Suspended then
    status = tr(' (Suspended)')
  end

  if account.subStatus == SubscriptionStatus.Free then
    accountStatusLabel:setText(('%s%s'):format(tr('Free Account'), status))
  elseif account.subStatus == SubscriptionStatus.Premium then
    if account.premDays == 0 or account.premDays == 65535 then
      accountStatusLabel:setText(('%s%s'):format(tr('Free Premium Account'), status))
    else
      accountStatusLabel:setText(('%s%s'):format(tr('Premium Account (%s) days left', account.premDays), status))
    end
  end

  if account.premDays > 0 and account.premDays <= 7 then
    accountStatusLabel:setOn(true)
  else
    accountStatusLabel:setOn(false)
  end

  autoReconnectButton.onClick = function(widget)
    local autoReconnect = not g_settings.getBoolean('autoReconnect', true)
    autoReconnectButton:setOn(autoReconnect)
    g_settings.set('autoReconnect', autoReconnect)
  end
end

function CharacterList.destroy()
  CharacterList.hide(true)
  removeEvent(idleEvent)
  idleEvent = nil

  if charactersWindow then
    characterList = nil
    charactersWindow:destroy()
    charactersWindow = nil
  end
end

function CharacterList.show()
  if loadBox or errorBox or not charactersWindow then return end
  charactersWindow:show()
  charactersWindow:raise()
  charactersWindow:focus()
  
  local autoReconnect = g_settings.getBoolean('autoReconnect', true)
  autoReconnectButton:setOn(autoReconnect)
end

function CharacterList.hide(showLogin)
  removeEvent(autoReconnectEvent)
  autoReconnectEvent = nil

  showLogin = showLogin or false
  charactersWindow:hide()

  if showLogin and EnterGame and not g_game.isOnline() then
    EnterGame.show()
  end
end

-- Logout button and Escape: fade back to the login window.
function CharacterList.logout()
  if entering then
    -- Esc while loading cancels the login, unless the game is already in
    if not g_game.isOnline() and not entering.arrive and entering.cancel then
      local cancel = entering.cancel
      stopEntering()
      cancel()
    end
    return
  end
  if Transition then
    Transition.fadeThrough(function() CharacterList.hide(true) end)
  else
    CharacterList.hide(true)
  end
end

function CharacterList.showAgain()
  if characterList and characterList:hasChildren() then
    CharacterList.show()
  end
end

function CharacterList.isVisible()
  if charactersWindow and charactersWindow:isVisible() then
    return true
  end
  return false
end

function CharacterList.doLogin()
  if entering then return end
  removeEvent(autoReconnectEvent)
  autoReconnectEvent = nil

  local selected = characterList:getFocusedChild()
  if selected then
    local charInfo = { worldHost = selected.worldHost,
                       worldPort = selected.worldPort,
                       worldName = selected.worldName,
                       characterName = selected.characterName }
    if not Transition then charactersWindow:hide() end
    if loginEvent then
      removeEvent(loginEvent)
      loginEvent = nil
    end
    tryLogin(charInfo)
  else
    displayErrorBox(tr('Error'), tr('You must select a character to login!'))
  end
end

function CharacterList.destroyLoadBox()
  if loadBox then
    loadBox:destroy()
    loadBox = nil
  end
end

function CharacterList.cancelWait()
  if waitingWindow then
    waitingWindow:destroy()
    waitingWindow = nil
  end

  if updateWaitEvent then
    removeEvent(updateWaitEvent)
    updateWaitEvent = nil
  end

  if resendWaitEvent then
    removeEvent(resendWaitEvent)
    resendWaitEvent = nil
  end

  CharacterList.destroyLoadBox()
  CharacterList.showAgain()
end
