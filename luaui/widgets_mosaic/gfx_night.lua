local versionNumber = "v1.6.0"
local headlights
local forceHeadlights = false
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function widget:GetInfo()
  return {
    name      = "Night",
    desc      = versionNumber .. " Makes map appear as nighttime and gives units searchlights.\n"
                              .. "toggles: /luaui [night_preunit | night_beam | night_cycle] \n"
                              .. "searchlight strength: /luaui night_setsearchlight [number]; base type: /luaui night_basetype [0-2]",
    author    = "Evil4Zerggin; based on jK's darkening widget, maimed by pica",
    date      = "28 September 2008",
    license   = "GNU LGPL, v2.1 or later",
    layer     = 0,
    enabled   = true  --  loaded by default?
  }
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------


--------------------------------------------------------------------------------
--config
--------------------------------------------------------------------------------

local nightColorMap        = {{0.4, 0.5, 0.6}, --midnight
                              {0.4, 0.5, 0.6},
                              {0.4, 0.5, 0.6},
                              
                              {1, 0.8, 0.6},
                              {1, 1, 1},
                              {1, 1, 1},
                              
                              {1, 1, 1}, --noon
                              {1, 1, 1},
                              {1, 1, 1},
                              
                              {1, 0.8, 0.6},
                              {0.4, 0.5, 0.6},
                              {0.4, 0.5, 0.6}}
                              
local searchlightBeamColor = {1, 1, 0.75, 0.05}  --searchlight beam color
local searchlightStrength  = 0.6                 --searchlight strength; <= 0 to turn off
local searchlightHeightOffset = 0.5              --raises searchlight above unit's middle by this multiple of the unit's radius
local preUnit              = true                --if true, night is applied pre-unit
local drawBeam             = true                --if true, will draw the searchlight beam
local baseType             = 2               --0: off, 1: simple, 2: full

local searchlightVertexCount       = 16          --roughly many vertices to use

local searchlightGroundLeadTime    = 1           --roughly how many seconds ahead the searchlight aims

local dayNightCycle        = true                --enables day/night cycle
local startDayTime         = 0                   --start time, between 0 and 1; 0 = midnight, 0.5 = noon

local function getDayTime()
    local DAYLENGTH = 28800
    local morningOffset = (DAYLENGTH / 2)
    Frame = (Spring.GetGameFrame() + morningOffset) % DAYLENGTH
    local percent = Frame / DAYLENGTH
    local hours = math.floor((Frame / DAYLENGTH) * 24)
    local minutes = math.ceil((((Frame / DAYLENGTH) * 24) - hours) * 60)
    local seconds = 60 - ((24 * 60 * 60 - (hours * 60 * 60) - (minutes * 60)) % 60)
    return hours, minutes, seconds, percent
end
--------------------------------------------------------------------------------
--other vars
--------------------------------------------------------------------------------

local currColor, currColorInverse

local hoursPerDay = #nightColorMap

local currDayTime

local searchlightVertexIncrement = (math.pi * 2) / searchlightVertexCount

local searchlightBuildingAngle = 0

local lightList = {}
local airborneSearchTargets = {}
local spGetUnitRulesParam = Spring.GetUnitRulesParam

local vsx, vsy

--------------------------------------------------------------------------------
-- speedups and constants
--------------------------------------------------------------------------------

local GetMapDrawMode = Spring.GetMapDrawMode
local GetVisibleUnits = Spring.GetVisibleUnits
local GetUnitPosition = Spring.GetUnitPosition
local GetUnitViewPosition = Spring.GetUnitViewPosition or GetUnitPosition
local GetUnitIsDead = Spring.GetUnitIsDead
local GetUnitNoDraw = Spring.GetUnitNoDraw
local IsUnitInLos = Spring.IsUnitInLos
local GetUnitHeight = Spring.GetUnitHeight
local GetGroundHeight = Spring.GetGroundHeight
local GetUnitHeading = Spring.GetUnitHeading
local GetUnitDefID = Spring.GetUnitDefID
local GetUnitVelocity = Spring.GetUnitVelocity
local GetUnitIsCloaked = Spring.GetUnitIsCloaked
local GetUnitHealth = Spring.GetUnitHealth
local GetUnitRadius = Spring.GetUnitRadius
local GetGameSpeed = Spring.GetGameSpeed
local GetCameraPosition = Spring.GetCameraPosition
local GetUnitTransporter = Spring.GetUnitTransporter
local SendMessage = Spring.SendMessage

local glColor = gl.Color
local glTranslate = gl.Translate
local glBeginEnd = gl.BeginEnd
local glVertex = gl.Vertex
local glPolygonMode = gl.PolygonMode
local glDepthTest = gl.DepthTest
local glBlending = gl.Blending

local GL_TRIANGLE_FAN = GL.TRIANGLE_FAN
local GL_FRONT_AND_BACK = GL.FRONT_AND_BACK
local GL_FILL = GL.FILL
local GL_POLYGON = GL.POLYGON
local GL_DST_COLOR = GL.DST_COLOR
local GL_SRC_ALPHA = GL.SRC_ALPHA
local GL_ONE_MINUS_SRC_ALPHA = GL.ONE_MINUS_SRC_ALPHA
local GL_ONE = GL.ONE

local RADIANS_PER_COBANGLE = math.pi / 32768

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
local function UpdateColors()
  local currHour = math.floor(currDayTime * hoursPerDay) + 1
  local currHourPart = currDayTime * hoursPerDay - currHour + 1
  local startColor = nightColorMap[currHour]
  local endColor
  if (currHour == hoursPerDay) then 
    endColor = nightColorMap[1] 
  else 
    endColor = nightColorMap[currHour+1]
  end
  
  currColor = {(1 - currHourPart) * startColor[1] + currHourPart * endColor[1],
               (1 - currHourPart) * startColor[2] + currHourPart * endColor[2],
               (1 - currHourPart) * startColor[3] + currHourPart * endColor[3],
               1}
  currColorInverse = {(1 / currColor[1] - 1) * searchlightStrength, 
                      (1 / currColor[2] - 1) * searchlightStrength, 
                      (1 / currColor[3] - 1) * searchlightStrength, 
                       1}
end

local function BaseVertices(baseX, baseZ, radius, ecc, heading)
  local theta = heading
  while theta < heading + 2 * math.pi do
    local denom = (1 - ecc * math.cos(theta - heading))
    local vx = baseX + radius * math.cos(theta) / denom
    local vz = baseZ + radius * math.sin(theta) / denom
    local vy = math.max(GetGroundHeight(vx, vz), 0)
    glVertex(vx, vy, vz)
    theta = theta + searchlightVertexIncrement * denom 
  end
  local denom = 1 - ecc
  local vx = baseX + radius * math.cos(heading) / denom
  local vz = baseZ + radius * math.sin(heading) / denom
  local vy = math.max(GetGroundHeight(vx, vz), 0)
  glVertex(vx, vy, vz)
end

local function ConeVertices(baseX, baseZ, radius, ecc, heading, cx, cy, cz)
  local groundy = math.max(GetGroundHeight(baseX, baseZ), 0)
  local dx = cx - baseX
  local dy = cy - groundy
  local dz = cz - baseZ
  local mult = radius / math.sqrt(dx*dx + dy*dy + dz*dz)
  dx = dx * mult
  dy = dy * mult
  dz = dz * mult
  glVertex(baseX + dx, groundy + dy, baseZ + dz)
  BaseVertices(baseX, baseZ, radius, ecc, heading)
end

local function BeamVertices(baseX, baseZ, radius, ecc, heading, px, py, pz)
  glVertex(px, py, pz)
  BaseVertices(baseX, baseZ, radius, ecc, heading)
end


local function DrawSearchlights(hours, minutes)
  if (searchlightVertexCount < 2) then return end
  
  local visibleUnits = GetVisibleUnits(-1, 30, false)
  local cx, cy, cz = GetCameraPosition()
  
  glTranslate(0, 0, 0)
  glPolygonMode(GL_FRONT_AND_BACK, GL_FILL)
  
  for _, unitID in pairs(visibleUnits) do
    local minuteDifference = unitID % 60
    if (hours == 19 and minuteDifference > minutes) or
       (hours == 6 and minuteDifference < minutes)
     then  else
      local _, _, _, _, buildProgress = GetUnitHealth(unitID)
      local unitRadius = GetUnitRadius(unitID)
      local px, py, pz = GetUnitPosition(unitID)
      py = py + searchlightHeightOffset * unitRadius
      local groundy = math.max(GetGroundHeight(px, pz), 0)
      local height = py - groundy
      local unitDefID = GetUnitDefID(unitID)
      local unitDef = UnitDefs[unitDefID]
      local speed = unitDef.speed
      
      if (height > 0
          and (not buildProgress or buildProgress >= 1)
          and  lightList[unitDefID]
          and not GetUnitIsCloaked(unitID)
          and not GetUnitTransporter(unitID)
          and (Spring.GetUnitRulesParam(unitID, 'city_parade_vehicle') or 0) == 0
          and (Spring.GetUnitRulesParam(unitID, 'city_parade_retiring') or 0) == 0
          ) then

        local leadDistance
        local radius
        local ecc
        local heading
        local baseX, baseZ
        
        if (not speed or speed == 0) then
          heading = searchlightBuildingAngle * (0.5 + ((unitID * 137) % 256) / 512)
          leadDistance = unitRadius * 2
          radius = unitRadius
        elseif (unitDef.canFly) then
          heading = -GetUnitHeading(unitID) * RADIANS_PER_COBANGLE + math.pi / 2
          local range = math.max(unitDef.buildDistance, unitDef.maxWeaponRange)
          leadDistance = math.sqrt(math.max(range * range - unitDef.wantedHeight * unitDef.wantedHeight, 0)) * 0.8
          radius = unitRadius * 2
        else
          heading = -GetUnitHeading(unitID) * RADIANS_PER_COBANGLE + math.pi / 2
          leadDistance = searchlightGroundLeadTime * speed
          radius = unitRadius
        end
        
        baseX = px + leadDistance * math.cos(heading)
        baseZ = pz + leadDistance * math.sin(heading)
        ecc = math.min(1 - 2 / (leadDistance / height + 2), 0.75)
        
        --base
        glBlending(GL_DST_COLOR, GL_ONE)
        glColor(currColorInverse)
        
        if (baseType == 2) then
          glDepthTest(true)
          glBeginEnd(GL_TRIANGLE_FAN, ConeVertices, baseX, baseZ, radius, ecc, heading, cx, cy, cz, groundy)
        elseif (baseType == 1) then
          glDepthTest(false)
          glBeginEnd(GL_POLYGON, BaseVertices, baseX, baseZ, radius, ecc, heading)
        end
        
        --beam
        glBlending(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)
        
        if (drawBeam) then
          glColor(searchlightBeamColor)
          glDepthTest(true)
          glBeginEnd(GL_TRIANGLE_FAN, BeamVertices, baseX, baseZ, radius, ecc, heading, px, py, pz)
        end
        
        glColor(1, 1, 1, 1)
        glDepthTest(false)
        
      end
    end
  end  
end

local function SpinnerSearchTarget(id)
  if spGetUnitRulesParam(id,'police_water_searchlight') == 1 then
    return spGetUnitRulesParam(id,'police_water_search_x'), spGetUnitRulesParam(id,'police_water_search_z')
  end
end

local function JoySearchTarget(id)
  local display = spGetUnitRulesParam(id,'blimp_display')
  if not display or display < 0 then return end
  local target = spGetUnitRulesParam(display,'joy_search_target')
  if not target or target < 0 then return end
  if GetUnitIsDead(display) ~= false or GetUnitIsCloaked(display)
    or spGetUnitRulesParam(display,'city_parade_hide_commercial') == 1 then return end
  if GetUnitIsDead(target) ~= false or not IsUnitInLos(target)
    or GetUnitTransporter(target) or GetUnitIsCloaked(target) or GetUnitNoDraw(target) then return end
  local since = spGetUnitRulesParam(target,'joy_subject_since')
  if not since or since ~= spGetUnitRulesParam(display,'joy_subject_since') then return end

  -- Follow the person Joy selected, without repeating her neighbourhood search.
  local x,_,z = GetUnitViewPosition(target)
  local hx,_,hz = GetUnitPosition(display)
  if x and hx and (x-hx)^2 + (z-hz)^2 <= 1024^2 then return x,z end
end

-- Reuse the legacy night beam and surface-pool geometry for airborne searches,
-- including when the newer ground-vehicle headlight renderer is active.
local function DrawAirborneSearchlights(fade)
  if fade <= 0 or searchlightVertexCount < 2 then return end
  local cx,cy,cz = GetCameraPosition()
  for _,id in ipairs(GetVisibleUnits(-1,30,false) or {}) do
    local getTarget = airborneSearchTargets[GetUnitDefID(id)]
    if getTarget then
      local x,z = getTarget(id)
      local px,py,pz
      if x and z and not GetUnitIsCloaked(id) and not GetUnitTransporter(id) then
        px,py,pz = GetUnitPosition(id)
      end
      if px then
        local radius = math.max(25,math.min(120,GetUnitRadius(id)*2))
        local strength = math.min(2,searchlightStrength/0.6)*fade
        glBlending(GL_DST_COLOR,GL_ONE)
        glColor(currColorInverse[1]*fade,currColorInverse[2]*fade,currColorInverse[3]*fade,1)
        if baseType == 2 then
          glDepthTest(true)
          glBeginEnd(GL_TRIANGLE_FAN,ConeVertices,x,z,radius,0,0,cx,cy,cz)
        elseif baseType == 1 then
          glDepthTest(false)
          glBeginEnd(GL_POLYGON,BaseVertices,x,z,radius,0,0)
        end
        glBlending(GL_SRC_ALPHA,GL_ONE_MINUS_SRC_ALPHA)
        if drawBeam then
          glColor(searchlightBeamColor[1],searchlightBeamColor[2],searchlightBeamColor[3],searchlightBeamColor[4]*strength)
          glDepthTest(true)
          glBeginEnd(GL_TRIANGLE_FAN,BeamVertices,x,z,radius,0,0,px,py,pz)
        end
        glColor(1,1,1,1)
        glDepthTest(false)
      end
    end
  end
end

local function TogglePreUnit()
  preUnit = not preUnit
  if (preUnit) then
    SendMessage("Night preunit turned on.")
  else
    SendMessage("Night preunit turned off.")
  end
end

local function SetBaseType(_,_,words)
  baseType = tonumber(words[1]) or 0
  if (baseType == 2) then
    SendMessage("Full searchlight bases.")
  elseif (baseType == 1) then
    SendMessage("Simple searchlight bases.")
  else
    SendMessage("No searchlight bases.")
  end
end

local function ToggleBeam()
  drawBeam = not drawBeam
  if (drawBeam) then
    SendMessage("Night beams turned on.")
  else
    SendMessage("Night beams turned off.")
  end
end

local function SetSearchlightStrength(_,_,words)
  searchlightStrength = tonumber(words[1])
  UpdateColors()
end

local function ToggleDayNightCycle()
  dayNightCycle = not dayNightCycle
  if (dayNightCycle) then
    SendMessage("Day/night cycle turned on.")
  else
    SendMessage("Day/night cycle turned off.")
  end
end

--------------------------------------------------------------------------------
--callins
--------------------------------------------------------------------------------

function widget:Initialize()
  headlights = VFS.Include("luaui/widgets_mosaic/include/vehicle_headlights.lua")()
  currDayTime = startDayTime
  UpdateColors()
  vsx, vsy = widgetHandler:GetViewSizes()
  
  local searchByName = {house_spinner = SpinnerSearchTarget, advertising_blimp = JoySearchTarget}
  for unitDefID, unitDef in pairs(UnitDefs) do
    airborneSearchTargets[unitDefID] = searchByName[unitDef.name]
    if (string.find(unitDef.name, "truck")) and not string.find(unitDef.name, "payload")then
      lightList[unitDefID] = true
    end
  end
  
  widgetHandler:AddAction("night_preunit", TogglePreUnit, nil, "t")
  widgetHandler:AddAction("night_basetype", SetBaseType, nil, "t")
  widgetHandler:AddAction("night_beam", ToggleBeam, nil, "t")
  widgetHandler:AddAction("night_setsearchlight", SetSearchlightStrength, nil, "t")
  widgetHandler:AddAction("night_cycle", ToggleDayNightCycle, nil, "t")
end

function widget:Shutdown()
  if headlights then headlights:Shutdown(); headlights = nil end
  widgetHandler:RemoveAction("night_preunit")
  widgetHandler:RemoveAction("night_basetype")
  widgetHandler:RemoveAction("night_beam")
  widgetHandler:RemoveAction("night_setsearchlight")
  widgetHandler:RemoveAction("night_cycle")
end

function widget:ViewResize(viewSizeX, viewSizeY)
  if headlights then headlights:Resize() end
  vsx = viewSizeX
  vsy = viewSizeY
end

local hours = 0
local minutes = 0
function widget:Update(dt)
  if headlights then headlights:SetEmissionOptions(lightList, math.min(2,searchlightStrength/0.6), baseType>0) end
  hours, minutes = getDayTime()  
  local _, speedFactor, paused = GetGameSpeed()
  if (not paused) then
  end
end

function widget:UnitDestroyed(unitID)
  if headlights then headlights:Forget(unitID) end
end

function widget:TextCommand(command)
  if command == "headlights test on" or command == "headlights test off" then
    forceHeadlights = command == "headlights test on"
    return true
  end
end

function widget:DrawWorld()
  if searchlightStrength <= 0 then return end
  local _, _, _, searchPercent = getDayTime()
  local searchHour = searchPercent*24
  local searchFade = searchHour < 7 and math.min(1,7-searchHour) or
      (searchHour > 17 and math.min(1,searchHour-17) or 0)
  if forceHeadlights then searchFade=1 end
  if headlights then
    local _, _, _, percent = getDayTime()
    -- Match the extended neon lighting window, with full headlights at night.
    local hour = percent * 24
    local fade = hour < 7 and math.min(1, 7-hour) or
        (hour > 17 and math.min(1, hour-17) or 0)
    if forceHeadlights then fade = 1 end
    headlights:Draw(lightList, math.min(2, searchlightStrength / 0.6) * fade, drawBeam, baseType > 0)
  elseif hours < 7 or hours > 18 then
    DrawSearchlights(hours, minutes)
  end
  DrawAirborneSearchlights(searchFade)
end

