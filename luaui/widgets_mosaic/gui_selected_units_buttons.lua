--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  file:    gui_selbuttons.lua
--  brief:   adds a selected units button control panel
--  author:  Dave Rodgers
--
--  Copyright (C) 2007.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
  return {
    name      = "Selected Units Buttons",
    desc      = "Buttons for the current selection",
    author    = "trepan, Floris",
    date      = "28 may 2015",
    license   = "GNU GPL, v2 or later",
    layer     = 0,
    enabled   = true  --  loaded by default?
  }
end



--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

-- Automatically generated local definitions

local fontfile = LUAUI_DIRNAME .. "fonts/" .. Spring.GetConfigString("bar_font", "Poppins-Regular.otf")
local vsx,vsy = Spring.GetViewGeometry()
local fontfileScale = (0.75 + (vsx*vsy / 7000000))
local fontfileSize = 36
local fontfileOutlineSize = 8
local fontfileOutlineStrength = 1.5
local font = gl.LoadFont(fontfile, fontfileSize*fontfileScale, fontfileOutlineSize*fontfileScale, fontfileOutlineStrength)


local GL_ONE                   = GL.ONE
local GL_ONE_MINUS_SRC_ALPHA   = GL.ONE_MINUS_SRC_ALPHA
local GL_SRC_ALPHA             = GL.SRC_ALPHA
local glBlending               = gl.Blending
local glColor                  = gl.Color
local glRect                   = gl.Rect
local glTexRect                = gl.TexRect
local glTexture                = gl.Texture
local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max
local spGetConfigFloat = Spring.GetConfigFloat
local spGetModKeyState         = Spring.GetModKeyState
local spGetMouseState          = Spring.GetMouseState
local spGetMyTeamID            = Spring.GetMyTeamID
local spGetSelectedUnits       = Spring.GetSelectedUnits
local spGetSelectedUnitsCounts = Spring.GetSelectedUnitsCounts
local spGetSelectedUnitsSorted = Spring.GetSelectedUnitsSorted
local spGetTeamUnitsSorted     = Spring.GetTeamUnitsSorted
local spSelectUnitArray        = Spring.SelectUnitArray
local spSelectUnitMap          = Spring.SelectUnitMap
local spSendCommands           = Spring.SendCommands
local spIsGUIHidden            = Spring.IsGUIHidden
local unitHumanNames = {}
for unitDefID, unitDef in pairs(UnitDefs) do
  unitHumanNames[unitDefID] = unitDef.humanName
end

local houseClickSelection = VFS.Include('luaui/widgets_mosaic/include/house_click_selection.lua')(Spring)

-------------------------------------------------------------------------------
-------------------------------------------------------------------------------

local ui_opacityMultiplier = 0.6
local ui_opacity = tonumber(spGetConfigFloat("ui_opacity",0.66) or 0.66) * ui_opacityMultiplier

local bgcorner = ":l:LuaUI/images/bgcorner.png"
local highlightImg = ":l:LuaUI/images/button-highlight.dds"

local uiScale = spGetConfigFloat("ui_scale", 1)
local columns, lastRow, lastRowX = 1, 0, 0
local iconDefs = {}
local layoutDirty = true

local leftmouseColor = {1, 0.72, 0.25, 0.22}
local middlemouseColor = {1, 1, 1, 0.16}
local rightmouseColor = {1, 0.4, 0.4, 0.2}
--local hoverColor = { 1, 1, 1, 0.25 }

local unitTypes = 0
local activePress = false
local mouseIcon = -1
local alternativeUnitpics = false

local hasAlternativeUnitpic = {}
local unitBuildPic = {}
for id, def in pairs(UnitDefs) do
  unitBuildPic[id] = def.buildpicname
  if VFS.FileExists('unitpics/alternative/'..def.name..'.png') then
    hasAlternativeUnitpic[id] = true
  end
end

local iconImgMult = 0.85
local usedIconSizeX, usedIconSizeY = 76, 76
local rectMinX = 0
local rectMaxX = 0
local rectMinY = 0
local rectMaxY = 0

local prevMouseIcon
local hoverClock = nil

local backgroundRect = {}
local iconMargin, fontSize
local picList, dlistGuishader

local playSounds = true
local leftclick = 'LuaUI/sounds/buildbar_add.wav'
local middleclick = 'LuaUI/sounds/buildbar_click.wav'
local rightclick = 'LuaUI/sounds/buildbar_rem.wav'

local function updateGuishader()
  local shader = WG.guishader
  if dlistGuishader then
    if shader then shader.RemoveDlist('selectionbuttons') end
    gl.DeleteList(dlistGuishader)
    dlistGuishader = nil
  end
  if shader and picList then
    dlistGuishader = gl.CreateList(function()
      RectRound(backgroundRect[1], backgroundRect[2], backgroundRect[3], backgroundRect[4], usedIconSizeX / 8)
    end)
    shader.InsertDlist(dlistGuishader, 'selectionbuttons')
  end
end

local selectedUnitsCounts
local selectionChanged = true
function widget:SelectionChanged()
  selectionChanged = true
end

function widget:ViewResize()
  vsx,vsy = Spring.GetViewGeometry()
  uiScale = spGetConfigFloat("ui_scale", 1)
  layoutDirty = true
  local newFontfileScale = 0.5 + vsx*vsy / 5700000
  if fontfileScale ~= newFontfileScale then
    fontfileScale = newFontfileScale
    gl.DeleteFont(font)
    font = gl.LoadFont(fontfile, fontfileSize*fontfileScale, fontfileOutlineSize*fontfileScale, fontfileOutlineStrength)
  end
end

-- Menus can be moved or loaded after this widget. Their coordinates are
-- fractions of the viewport, with Y measured up to the top of the panel.
local menuX, menuTop, menuWidth, menuHeight, buildTop
local function menusChanged()
  local x, y, w, h = 0, 0, 0, 0
  local orders, build = WG.ordermenu, WG.buildmenu
  if orders and orders.getPosition then x, y, w, h = orders.getPosition() end
  local bottom = 0
  if build and build.getBottomPosition and build.getBottomPosition() and build.getSize then
    bottom = build.getSize()
  end
  if x == menuX and y == menuTop and w == menuWidth and h == menuHeight and bottom == buildTop then
    return false
  end
  menuX, menuTop, menuWidth, menuHeight, buildTop = x, y, w, h, bottom
  return true
end

local function layoutIcons()
  local gap = max(2, floor(0.0045 * vsy * uiScale))
  local size = max(1, floor((38 + vsx*vsy / 115000) * uiScale))
  local padding = gap + ceil(size / 25 + 0.5)
  local left = 0
  rectMinY = buildTop > 0 and ceil(buildTop*vsy) + gap or 0
  local fullColumns = max(1, floor((vsx - 2*padding) / size))
  local top = rectMinY + ceil(unitTypes / fullColumns)*size + padding
  if menuTop*vsy > rectMinY and (menuTop - menuHeight)*vsy < top then
    left = ceil((menuX + menuWidth)*vsx)
    if vsx - left < size + 2*padding then
      -- A narrow viewport can leave less than one button beside the menu.
      rectMinY = ceil(menuTop*vsy) + gap
      -- A left-hand build menu can continue up beside the order menu.
      left = ceil(menuX*vsx)
      if vsx - left < size + 2*padding then left = 0 end
    end
  end

  -- Wrap upwards and keep the last row centred. Only shrink the buttons if
  -- even the wrapped selection would extend beyond the top of the viewport.
  local width = max(1, vsx - left - 2*padding)
  size = min(size, width)
  while size > 1 and ceil(unitTypes / floor(width / size))*size > vsy - rectMinY - padding do
    size = size - 1
  end
  usedIconSizeX, usedIconSizeY = size, size
  iconMargin, fontSize = size / 25, size * 0.28
  columns = min(unitTypes, floor(width / size))
  lastRow = floor((unitTypes - 1) / columns)
  local center = (left + vsx) / 2
  rectMinX = floor(center - columns*size / 2)
  rectMaxX = rectMinX + columns*size
  rectMaxY = rectMinY + (lastRow + 1)*size
  lastRowX = floor(center - (unitTypes - lastRow*columns)*size / 2)
  backgroundRect = {rectMinX-iconMargin-0.5, rectMinY, rectMaxX+iconMargin+0.5, rectMaxY+iconMargin-1}
end

local function rowLeft(row)
  return row == lastRow and lastRowX or rectMinX
end

local function iconOrigin(icon)
  local row = floor(icon / columns)
  return rowLeft(row) + (icon % columns)*usedIconSizeX, rectMinY + row*usedIconSizeY
end

function cacheUnitIcons()
    if cached == nil then
        glColor(1,1,1,0.001)
        for id, unit in pairs(UnitDefs) do
          if alternativeUnitpics and hasAlternativeUnitpic[id] then
            glTexture(':lcr96,96:unitpics/alternative/'..unitBuildPic[id])
          else
            --glTexture('#' .. id)
            glTexture(':lcr96,96:unitpics/'..unitBuildPic[id])
          end
            glTexRect(-1,-1,0,0)
            glTexture(false)
        end
        glColor(1,1,1,1)
        cached = true
    end
end

function widget:RecvLuaMsg(msg, playerID)
  if msg:sub(1,18) == 'LobbyOverlayActive' then
    chobbyInterface = (msg:sub(1,19) == 'LobbyOverlayActive1')
  end
end

function widget:DrawScreen()
  if chobbyInterface then return end
  cacheUnitIcons()    -- else white icon bug happens
  if picList then
    if (spIsGUIHidden()) then return end

    local x,y,lb,mb,rb = spGetMouseState()
    mouseIcon = MouseOverIcon(x, y)
    if mouseIcon ~= prevMouseIcon then
      gl.DeleteList(picList)
      picList = gl.CreateList(DrawPicList)
      prevMouseIcon = mouseIcon
    end
    gl.CallList(picList)

    -- draw the highlights
    if (not widgetHandler:InTweakMode() and (mouseIcon >= 0)) then
      if (lb or mb or rb) then
        if lb then
          DrawIconQuad(mouseIcon, leftmouseColor)  --  click highlight
        elseif mb then
          DrawIconQuad(mouseIcon, middlemouseColor)  --  click highlight
        elseif rb then
          DrawIconQuad(mouseIcon, rightmouseColor)  --  click highlight
        end
      else
        --DrawIconQuad(mouseIcon, hoverColor)  --  hover highlight
      end
      if hoverClock == nil then hoverClock = os.clock() end
      Spring.SetMouseCursor('cursornormal')
      if WG['tooltip'] ~= nil then
        local unitName = unitHumanNames[iconDefs[mouseIcon+1]] or ' --- '
        WG['tooltip'].ShowTooltip('selectedunitbuttons_unit', "\255\215\255\215"..unitName, x, backgroundRect[4]+(usedIconSizeY*0.4))
      end
      if WG['tooltip'] ~= nil and os.clock() - hoverClock > 0.6 then
        local text = "\255\215\255\215Selected units\n \255\255\255\255Left click\255\210\210\210: Select\n \255\255\255\255   + CTRL\255\210\210\210: Select units of this type on map\n \255\255\255\255   + ALT\255\210\210\210: Remove all by 1 unit of this unit type\n \255\255\255\255Right click\255\210\210\210: Remove\n \255\255\255\255    + CTRL\255\210\210\210: Remove only 1 unit from that unit type\n \255\255\255\255Middle click\255\210\210\210: Move to center location\n \255\255\255\255    + CTRL\255\210\210\210: Move to center off whole selection"
        local textHeight, desc, numLines = font:GetTextHeight(text)
        WG['tooltip'].ShowTooltip('selectedunitbuttons', text, vsx, backgroundRect[4]+(usedIconSizeY*1.3) + (textHeight*numLines*15*fontfileScale))
      end
    else
      hoverClock = nil
    end
  end
end

local uiOpacitySec = 0
local selChangedSec = 0
function widget:Update(dt)
  houseClickSelection:Update()
  uiOpacitySec = uiOpacitySec + dt
  if uiOpacitySec > 0.5 then
    uiOpacitySec = 0
    local opacity = spGetConfigFloat("ui_opacity", 0.66) * ui_opacityMultiplier
    local scale = spGetConfigFloat("ui_scale", 1)
    if ui_opacity ~= opacity or uiScale ~= scale then
      ui_opacity, uiScale = opacity, scale
      layoutDirty = true
    end
  end

  selChangedSec = selChangedSec + dt
  if selectionChanged and selChangedSec > 0.1 then
    selChangedSec = 0
    selectionChanged = false
    selectedUnitsCounts = spGetSelectedUnitsCounts()
    iconDefs = {}
    for id in pairs(selectedUnitsCounts) do
      if type(id) == 'number' then iconDefs[#iconDefs+1] = id end
    end
    unitTypes = #iconDefs
    layoutDirty = true
  end
  if unitTypes > 0 and menusChanged() then layoutDirty = true end
  if not layoutDirty then return end
  layoutDirty = false
  mouseIcon, prevMouseIcon, hoverClock = -1, -1, nil
  if picList then
    gl.DeleteList(picList)
    picList = nil
  end
  if unitTypes > 0 then
    layoutIcons()
    picList = gl.CreateList(DrawPicList)
  end
  updateGuishader()
end

function widget:Initialize()
  Spring.Echo("gui selected units buttons")
  WG['selunitbuttons'] = {}
  WG['selunitbuttons'].getAlternativeIcons = function()
    return alternativeUnitpics
  end
  WG['selunitbuttons'].setAlternativeIcons = function(value)
    alternativeUnitpics = value
    layoutDirty = true
  end
  widget:ViewResize()
end

function widget:Shutdown()
  if picList then
    gl.DeleteList(picList)
    picList = nil
  end
  gl.DeleteFont(font)
  WG['selunitbuttons'] = nil
  enabled = false
  updateGuishader()
end

function DrawPicList()
  glColor(0,0,0,ui_opacity)
  RectRound(backgroundRect[1],backgroundRect[2],backgroundRect[3],backgroundRect[4],usedIconSizeX / 8)
  local borderPadding = iconMargin*1.4
  glColor(1,1,1,ui_opacity*0.055)
  RectRound(backgroundRect[1]+borderPadding, backgroundRect[2]+borderPadding, backgroundRect[3]-borderPadding, backgroundRect[4]-borderPadding, usedIconSizeX / 14)

  for i = 1, unitTypes do
    local id = iconDefs[i]
    DrawUnitDefTexture(id, i-1, selectedUnitsCounts[id])
  end
end

function DrawUnitDefTexture(unitDefID, iconPos, count)
  local usedIconImgMult = iconImgMult
  local ypad2 = -usedIconSizeY/50
  local color = {1, 1, 1, 0.9 }
  if (not WG['topbar'] or not WG['topbar'].showingQuit()) then
    if mouseIcon ~= -1 then
      color = {1, 1, 1, 0.7}
    end
    if iconPos == mouseIcon then
      usedIconImgMult = iconImgMult*1.1
      color = {1, 1, 1, 1}
      ypad2 = 0
    end
  end
  local yPad = (usedIconSizeY*(1-usedIconImgMult)) / 3
  local xPad = (usedIconSizeX*(1-usedIconImgMult)) / 3
  
  local x, y = iconOrigin(iconPos)
  local xmin = x + xPad
  local xmax = xmin + usedIconSizeX - xPad - xPad
  if ((xmax < 0) or (xmin > vsx)) then return end  -- bail
  
  local ymin = y + yPad
  local ymax = y + usedIconSizeY - yPad

  glColor(color)
  if alternativeUnitpics and hasAlternativeUnitpic[unitDefID] then
    glTexture(':lcr96,96:unitpics/alternative/'..unitBuildPic[unitDefID])
  else
    --glTexture('#' .. unitDefID)
    glTexture(':lcr96,96:unitpics/'..unitBuildPic[unitDefID])
  end
  glTexRect(floor(xmin+iconMargin), floor(ymin+iconMargin+ypad2), ceil(xmax-iconMargin), ceil(ymax-iconMargin+ypad2))
  glTexture(false)
  
  if count > 1 then
    -- draw the count text
    local offset = ceil((ymax - (ymin+iconMargin+iconMargin)) / 20)
    font:Begin()
    font:SetTextColor(0.85,0.85,0.85,1)
    font:Print(count, xmax-(iconMargin*1.3)-offset, ymin+(iconMargin*2.2)+offset+(fontSize/16)-(yPad/2) , fontSize, "or")
    font:End()
  end
end


function RectRound(px,py,sx,sy,cs)
  
  local px,py,sx,sy,cs = floor(px),floor(py),ceil(sx),ceil(sy),floor(cs)
  
  glTexture(false)
  glRect(px+cs, py, sx-cs, sy)
  glRect(sx-cs, py+cs, sx, sy-cs)
  glRect(px+cs, py+cs, px, sy-cs)
  
  if py <= 0 or px <= 0 then glTexture(false) else glTexture(bgcorner) end
  glTexRect(px, py+cs, px+cs, py)   -- top left
  
  if py <= 0 or sx >= vsx then glTexture(false) else glTexture(bgcorner) end
  glTexRect(sx, py+cs, sx-cs, py)   -- top right
  
  if sy >= vsy or px <= 0 then glTexture(false) else glTexture(bgcorner) end
  glTexRect(px, sy-cs, px+cs, sy)   -- bottom left
  
  if sy >= vsy or sx >= vsx then glTexture(false) else glTexture(bgcorner) end
  glTexRect(sx, sy-cs, sx-cs, sy)   -- bottom right
  
  glTexture(false)
end

function DrawIconQuad(iconPos, color)

  local usedIconImgMult = iconImgMult*1.08

  local yPad = (usedIconSizeY*(1-usedIconImgMult)) / 2
  local xPad = (usedIconSizeX*(1-usedIconImgMult)) / 2

  local x, y = iconOrigin(iconPos)
  local xmin = x + xPad
  local xmax = xmin + usedIconSizeX - xPad - xPad
  if ((xmax < 0) or (xmin > vsx)) then return end  -- bail

  local ymin = y
  local ymax = y + usedIconSizeY - yPad

  glTexture(highlightImg)
  glColor(color)
  glTexRect(xmin+iconMargin, ymin+iconMargin+iconMargin, xmax-iconMargin, ymax-iconMargin)
  glTexture(false)
  
  RectRound(xmin+iconMargin, ymin+iconMargin+iconMargin, xmax-iconMargin, ymax-iconMargin, (xmax-xmin)/15)
  glBlending(GL_SRC_ALPHA, GL_ONE)
  glColor(color[1],color[2],color[3],color[4]/2)
  RectRound(xmin+iconMargin, ymin+iconMargin+iconMargin, xmax-iconMargin, ymax-iconMargin, (xmax-xmin)/15)
  glBlending(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)
end


-------------------------------------------------------------------------------
-------------------------------------------------------------------------------

function widget:MousePress(x, y, button)
  mouseIcon = MouseOverIcon(x, y)
  activePress = (mouseIcon >= 0)
  if not activePress then houseClickSelection:MousePress(x, y, button) end
  return activePress
end

-------------------------------------------------------------------------------

local function LeftMouseButton(unitDefID, unitTable)
  local alt, ctrl, meta, shift = spGetModKeyState()
  local acted = false
  if (not ctrl) then
    -- select units of icon type
    if (alt or meta) then
      acted = true
      spSelectUnitArray({ unitTable[1] })  -- only 1
    else
      acted = true
      spSelectUnitArray(unitTable)
    end
  else
    -- select all units of the icon type
    local sorted = spGetTeamUnitsSorted(spGetMyTeamID())
    local units = sorted[unitDefID]
    if (units) then
      acted = true
      spSelectUnitArray(units, shift)
    end
  end
  if acted and playSounds then
    Spring.PlaySoundFile(leftclick, 0.75, 'ui')
  end
end


local function MiddleMouseButton(unitDefID, unitTable)
  local alt, ctrl, meta, shift = spGetModKeyState()
  -- center the view
  if (ctrl) then
    -- center the view on the entire selection
    spSendCommands({"viewselection"})
  else
    -- center the view on this type on unit
    local selUnits = spGetSelectedUnits()
    spSelectUnitArray(unitTable)
    spSendCommands({"viewselection"})
    spSelectUnitArray(selUnits)
  end
  if playSounds then
    Spring.PlaySoundFile(middleclick, 0.75, 'ui')
  end
end


local function RightMouseButton(unitDefID, unitTable)
  local alt, ctrl, meta, shift = spGetModKeyState()
  -- remove selected units of icon type
  local selUnits = spGetSelectedUnits()
  local map = {}
  for i=1,#selUnits do
    map[selUnits[i]] = true
  end
  for _,uid in ipairs(unitTable) do
    map[uid] = nil
    if (ctrl) then break end -- only remove 1 unit
  end
  spSelectUnitMap(map)
  if playSounds then
    Spring.PlaySoundFile(rightclick, 0.75, 'ui')
  end
end


-------------------------------------------------------------------------------


function widget:MouseRelease(x, y, button)
  if WG['smartselect'] and not WG['smartselect'].updateSelection then return end
  if (not activePress) then
    return -1
  end
  activePress = false
  local icon = MouseOverIcon(x, y)

  local unitDefID = iconDefs[icon+1]
  if not unitDefID then return -1 end
  local units = spGetSelectedUnitsSorted()
  local unitTable = units[unitDefID]
  if units.n ~= unitTypes or not unitTable then return -1 end

  if (button == 1) then
    LeftMouseButton(unitDefID, unitTable)
  elseif (button == 2) then
    MiddleMouseButton(unitDefID, unitTable)
  elseif (button == 3) then
    RightMouseButton(unitDefID, unitTable)
  end

  return -1
end


function MouseOverIcon(x, y)
  if unitTypes == 0 or y < rectMinY or y >= rectMaxY or x >= rectMaxX then return -1 end
  local row = floor((y - rectMinY) / usedIconSizeY)
  local column = floor((x - rowLeft(row)) / usedIconSizeX)
  local icon = row*columns + column
  if column < 0 or column >= columns or icon >= unitTypes then return -1 end
  return icon
end

function widget:GetConfigData()
  return {alternativeUnitpics=alternativeUnitpics}
end

function widget:SetConfigData(data) --load config
  if (data.alternativeUnitpics ~= nil) then
    alternativeUnitpics = data.alternativeUnitpics
  end
end

-------------------------------------------------------------------------------
-------------------------------------------------------------------------------
