-- $Id: lups_manager.lua 3171 2008-11-06 09:06:29Z det $
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  author:  jK
--
--  Copyright (C) 2007,2008.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------


function gadget:GetInfo()
  return {
    name      = "LupsSyncedManager",
    desc      = "",
    author    = "jK",
    date      = "Apr, 2008",
    license   = "GNU GPL, v2 or later",
    layer     = 10,
    enabled   = true,
  }
end

if (Game.version=="0.76b1") then
	return false
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--  __           _  _  _
-- (_  \ / |\ | /  |_ | \
-- __)  |  | \| \_ |_ |_/
-- 
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

if (gadgetHandler:IsSyncedCode()) then
  VFS.Include("scripts/lib_mosaic.lua")
  local notCloakedLUPSIconTypes =getCloakIconTypes(UnitDefs)
  assert(notCloakedLUPSIconTypes[UnitDefNames["antagonsafehouse"].id])
  
  local spGetUnitIsCloaked = Spring.GetUnitIsCloaked
  function gadget:UnitDamaged(unitID,unitDefID,teamID)
    if (spGetUnitIsCloaked(unitID)) then
      SendToUnsynced("lups_unit_cloakeddamaged", unitID, unitDefID, teamID)
    end
  end

  startFrame = Spring.GetGameFrame()+1
  -- Cache API functions used by callbacks in this scope.
  local spGetGameFrame = Spring.GetGameFrame

  function gadget:Initialize()
    startFrame = spGetGameFrame()+1
  end

  function gadget:UnitCreated(unitID,unitDefID)
    SendToUnsynced("lups_unit_created", unitID, unitDefID)
  end
  function gadget:UnitDestroyed(unitID,unitDefID)
    SendToUnsynced("lups_unit_destroyed", unitID, unitDefID)
  end


  function gadget:UnitCloaked(unitID,unitDefID,teamID)
	if not notCloakedLUPSIconTypes[unitDefID] then
    SendToUnsynced("lups_unit_cloaked", unitID,unitDefID,teamID)
	end
  end
  function gadget:UnitDecloaked(unitID,unitDefID,teamID)
	if not notCloakedLUPSIconTypes[unitDefID] then
		SendToUnsynced("lups_unit_decloaked", unitID,unitDefID,teamID)
	end
  end

  function gadget:RecvLuaMsg(msg, playerID)
    if (msg=="lups running") then
      SendToUnsynced("lups_luaui", playerID, true)
    elseif (msg=="lups shutdown") then
      SendToUnsynced("lups_luaui", playerID, false)
    end
  end

else

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--           __           _  _  _
-- | | |\ | (_  \ / |\ | /  |_ | \
-- |_| | \| __)  |  | \| \_ |_ |_/
-- 
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
-- speed ups + some table functions
--

local tinsert = table.insert
local type  = type
local pairs = pairs

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local Lups  --// Lua Particle System
local particleIDs = {}
local initialized = false --// if LUPS isn't started yet, we try it once a gameframe later

local lups_luaui = false --// lups running as widget?
local nilDispList


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  «« some basic functions »»
--



--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  «« cloaked unit handling »»
--

local CloakedHitEffect = { class='UnitJitter',options={ life=50, pos={0,0,0}, enemyHit=true, repeatEffect=false} }
local CloakEffect      = {
  { class='UnitCloaker',options={ life=60 } },
  { class='UnitJitter',options={ delay=30, life=math.huge } },
  { class='Sound',options={ file="sounds/cloak.wav",volume=90 } },
}
local DecloakEffect    = {
  { class='UnitCloaker',options={ inverse=true, life=60 } },
  { class='UnitJitter',options={ life=30 } },
  { class='Sound',options={ file="sounds/cloak.wav",volume=90 } },
}


-- Cache API functions used by callbacks in this scope.
local glDeleteList = gl and gl.DeleteList
local spGetGameFrameCached = Spring.GetGameFrame
local spGetLocalAllyTeamID = Spring.GetLocalAllyTeamID
local spGetLocalPlayerID = Spring.GetLocalPlayerID
local spGetSpectatingState = Spring.GetSpectatingState
local spGetUnitAllyTeam = Spring.GetUnitAllyTeam
local spGetUnitBasePosition = Spring.GetUnitBasePosition
local spGetUnitIsCloakedCached = Spring.GetUnitIsCloaked

local function UnitDamaged(_,unitID,unitDefID,teamID)
  local allyTeamID = spGetUnitAllyTeam(unitID)

  local LocalAllyTeamID
  local _, specFullView = spGetSpectatingState()
  if (specFullView) then
    LocalAllyTeamID = allyTeamID
  else
    LocalAllyTeamID = spGetLocalAllyTeamID()
  end

  if (spGetUnitIsCloakedCached(unitID))and(allyTeamID~=LocalAllyTeamID) then

    if (particleIDs[unitID]) then
      for _,fxID in ipairs(particleIDs[unitID]) do
        Lups.RemoveParticles(fxID)
      end
    end

    particleIDs[unitID] = {}
    CloakedHitEffect.options.unit = unitID
    CloakedHitEffect.options.team = teamID
    CloakedHitEffect.options.unitDefID = unitDefID
    tinsert( particleIDs[unitID],Lups.AddParticles(CloakedHitEffect.class,CloakedHitEffect.options) )
  end
end


local function UnitCloaked(_,unitID,unitDefID,teamID)
  if (not Lups) then
    return
  end

  local allyTeamID = spGetUnitAllyTeam(unitID)

  local LocalAllyTeamID
  local _, specFullView = spGetSpectatingState()
  if (specFullView) then
    LocalAllyTeamID = allyTeamID
  else
    LocalAllyTeamID = spGetLocalAllyTeamID()
  end

  if (particleIDs[unitID]) then
    for _,fxID in ipairs(particleIDs[unitID]) do
      Lups.RemoveParticles(fxID)
    end
  end
  particleIDs[unitID] = {}
  for i=1,#CloakEffect do
    local fx = CloakEffect[i]
    if (fx.class~="UnitJitter")or(allyTeamID==LocalAllyTeamID) then
      if (fx.class=="UnitCloaker") then
        fx.options.unit      = unitID
        fx.options.unitDefID = unitDefID
        fx.options.team      = teamID
      else
        fx.options.unit      = unitID
        fx.options.unitDefID = unitDefID
        fx.options.pos       = {spGetUnitBasePosition(unitID)}
        fx.options.team      = teamID
      end
      tinsert( particleIDs[unitID],Lups.AddParticles(fx.class,fx.options) )
    end
  end

end


local function UnitDecloaked(_,unitID,unitDefID,teamID)
  if (not Lups) then
	assert(true==false, "No Lups instance in widget part")
    return
  end

  local allyTeamID = spGetUnitAllyTeam(unitID)

  local LocalAllyTeamID
  local _, specFullView = spGetSpectatingState()
  if (specFullView) then
    LocalAllyTeamID = allyTeamID
  else
    LocalAllyTeamID = spGetLocalAllyTeamID()
  end

  if (particleIDs[unitID]) then
    for _,fxID in ipairs(particleIDs[unitID]) do
      Lups.RemoveParticles(fxID)
    end
  end
  particleIDs[unitID] = {}
  for i=1,#DecloakEffect do
    local fx = DecloakEffect[i]
    if (fx.class~="UnitJitter")or(allyTeamID==LocalAllyTeamID) then
      if (fx.class=="UnitCloaker") then
        fx.options.unit      = unitID
        fx.options.unitDefID = unitDefID
        fx.options.team      = teamID
      else
        fx.options.unit      = unitID
        fx.options.unitDefID = unitDefID
        fx.options.pos       = {spGetUnitBasePosition(unitID)}
        fx.options.team      = teamID
      end
      tinsert( particleIDs[unitID],Lups.AddParticles(fx.class,fx.options) )
    end
  end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  «« Unit Destroyed handling »»
--

local function UnitDestroyed(_,unitID,unitDefID)
  if (particleIDs[unitID]) then
    local effects = particleIDs[unitID]
    for i=1,#effects do
      Lups.RemoveParticles(effects[i])
    end
    particleIDs[unitID] = nil
  end
end


local function UnitCreated(_,unitID,unitDefID)
  --[[if (lups_luaui)and(corfusdefid == unitDefID) then
    Spring.UnitRendering.SetLODCount(unitID,1)
    Spring.UnitRendering.SetLODLength(unitID,1,1)
    Spring.UnitRendering.SetMaterial(unitID,1,"default3do",{shader="3do"})
    for pieceID,pieceName in pairs(Spring.GetUnitPieceList(unitID)) do
      if (pieceID~="n") then
        if (pieceName=="globetop")or(pieceName=="globebottom") then
          Spring.UnitRendering.SetPieceList(unitID,1,pieceID,nilDispList)
        else
          Spring.UnitRendering.SetPieceList(unitID,1,pieceID)
        end
      end
    end
  end]]
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local function LupsLuaUI(_,playerID,enabled)
  if (playerID==spGetLocalPlayerID()) then
    lups_luaui = enabled
  end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function gadget:Update()
  if (spGetGameFrameCached()<1) then
    return
  end

  gadgetHandler:RemoveCallIn("Update")

  Lups  = GG['Lups']

  if (Lups) then
    initialized=true
  else
    return
  end
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

function gadget:Initialize()
  gadgetHandler:AddSyncAction("lups_unit_cloakeddamaged", UnitDamaged)
  gadgetHandler:AddSyncAction("lups_unit_cloaked",        UnitCloaked)
  gadgetHandler:AddSyncAction("lups_unit_decloaked",      UnitDecloaked)
  gadgetHandler:AddSyncAction("lups_unit_destroyed",      UnitDestroyed)

  gadgetHandler:AddSyncAction("lups_luaui",               LupsLuaUI)
  gadgetHandler:AddSyncAction("lups_unit_created",        UnitCreated)
  gadgetHandler:AddSyncAction("lups_unit_sendcloakiconunits",   setCloakIconUnit)

  nilDispList = gl.CreateList(function() end)
end

function gadget:Shutdown()
  gadgetHandler:RemoveSyncAction("lups_unit_cloakeddamaged")
  gadgetHandler:RemoveSyncAction("lups_unit_cloaked")
  gadgetHandler:RemoveSyncAction("lups_unit_decloaked")
  gadgetHandler:RemoveSyncAction("lups_unit_destroyed")

  gadgetHandler:RemoveSyncAction("lups_luaui")
  gadgetHandler:RemoveSyncAction("lups_unit_created")
  gadgetHandler:RemoveSyncAction("lups_unit_sendcloakiconunits")

  if (initialized) then
    for _,unitFxIDs in pairs(particleIDs) do
      for _,fxID in ipairs(unitFxIDs) do
        Lups.RemoveParticles(fxID)
      end
    end
    particleIDs = {}
  end

  glDeleteList(nilDispList)
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
end