-- Tela cheia sem borda: o jogo abre sem a barra de titulo do Windows e estes tres
-- botoes no canto fazem o papel dela (minimizar, modo janela, sair).
-- O binario (OTCv8) nao tem minimizar e deixa a tela cheia "sempre por cima"; quem
-- resolve isso e o Antigas_window.exe (launcher/AntigasWindow), aberto por aqui.
WindowControls = {}

local HELPER = 'Antigas_window.exe'
local MINIMIZE_MARK = ' #min' -- o ajudante minimiza quando o titulo termina com isso

local controls
local checkEvent
local helperStarted = false
local lastParent

local function baseTitle()
  local player = g_game.isOnline() and g_game.getLocalPlayer()
  if player then return player:getName() .. ' - ' .. g_app.getName() end
  return g_app.getName()
end

-- O cliente nao sabe o caminho real da propria pasta (getWorkDir devolve "/"), entao o
-- ajudante e copiado para a pasta de dados do jogador (getWriteDir, caminho real) e aberto de la.
-- O nome da copia leva a versao para uma copia antiga nunca ser usada no lugar da nova.
local HELPER_COPY = 'Antigas_window_v1.exe'

local function helperPath()
  if g_app.getOs and g_app.getOs() ~= 'windows' then return nil end
  local ok, path = pcall(function()
    if not g_resources.fileExists('/' .. HELPER) then return nil end
    local data = g_resources.readFileContents('/' .. HELPER)
    -- Falha se a copia ja estiver aberta por outro cliente: tudo bem, ela ja existe.
    pcall(function() g_resources.writeFileContents('/' .. HELPER_COPY, data) end)
    -- getWriteDir vem em ANSI (ex.: "Usuário" com byte 225) e o openDir espera UTF-8.
    local dir = g_resources.getWriteDir():gsub('[\128-\255]', function(c)
      local b = c:byte()
      return string.char(0xC0 + math.floor(b / 64), 0x80 + b % 64)
    end)
    return dir .. HELPER_COPY
  end)
  if ok then return path end
  return nil
end

local function startHelper()
  if helperStarted then return end
  local path = helperPath()
  if not path then return end
  helperStarted = true
  -- openDir abre pelo Explorer, que executa o .exe (o proprio openDir ja poe aspas).
  g_platform.openDir(path)
end

local function placeControls()
  local mapPanel = g_game.isOnline() and modules.game_interface and modules.game_interface.getMapPanel()
  local parent = (mapPanel and mapPanel:isVisible()) and mapPanel or rootWidget
  if parent ~= lastParent then
    controls:setParent(parent)
    controls:breakAnchors()
    controls:addAnchor(AnchorTop, 'parent', AnchorTop)
    controls:addAnchor(AnchorRight, 'parent', AnchorRight)
    controls:setMarginTop(4)
    controls:setMarginRight(4)
    lastParent = parent
  end
  controls:raise()
end

local lastFull

-- Os botoes ficam sempre visiveis (tela cheia e modo janela); o do meio alterna os dois modos.
local function update()
  local full = g_window.isFullscreen()
  startHelper()
  placeControls()
  controls:setVisible(true)
  controls:getChildById('minimize'):setVisible(helperStarted)
  if full ~= lastFull then
    lastFull = full
    local middle = controls:getChildById('windowed')
    if full then
      middle:setIcon('/images/ui/window/windowed')
      middle:setTooltip(tr('Windowed mode (Ctrl+F)'))
    else
      middle:setIcon('/images/ui/window/fullscreen')
      middle:setTooltip(tr('Fullscreen (Ctrl+F)'))
    end
  end
end

function WindowControls.init()
  controls = g_ui.loadUI('window', rootWidget)
  controls:hide()
  lastParent = nil
  connect(g_game, { onGameStart = WindowControls.refresh, onGameEnd = WindowControls.refresh })
  checkEvent = cycleEvent(update, 500)
  update()
end

function WindowControls.terminate()
  disconnect(g_game, { onGameStart = WindowControls.refresh, onGameEnd = WindowControls.refresh })
  if checkEvent then removeEvent(checkEvent) checkEvent = nil end
  lastFull = nil
  if controls then controls:destroy() controls = nil end
end

function WindowControls.refresh()
  lastParent = nil
  scheduleEvent(update, 200)
end

function WindowControls.minimize()
  if not helperStarted then return end
  g_window.setTitle(baseTitle() .. MINIMIZE_MARK)
  scheduleEvent(function() g_window.setTitle(baseTitle()) end, 700)
end

function WindowControls.toggleWindowed()
  if modules.client_options and modules.client_options.setOption then
    modules.client_options.setOption('fullscreen', not g_window.isFullscreen())
  else
    g_window.setFullscreen(not g_window.isFullscreen())
  end
end

function WindowControls.close()
  if g_game.isOnline() and modules.game_interface and modules.game_interface.tryExit then
    modules.game_interface.tryExit()
  else
    g_app.exit()
  end
end
