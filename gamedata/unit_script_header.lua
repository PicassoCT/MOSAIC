-- Author: Tobi Vollebregt

-- This is prepended before each actual unitscript, so certain functions and
-- variables can be localized, without copy pasting this into every file.

-- Do not overuse this:
-- there is a limit of 200 locals and 60 upvalues per Lua function!

local unitID = unitID
local unitDefID = unitDefID
local unitDef = UnitDefs[unitDefID]
local teamID = Spring.GetUnitTeam(unitID)

local UnitScript = Spring.UnitScript

local EmitSfx = UnitScript.EmitSfx
local Explode = UnitScript.Explode
local GetUnitValue = UnitScript.GetUnitValue
local SetUnitValue = UnitScript.SetUnitValue
local Hide = UnitScript.Hide
local Show = UnitScript.Show

-- Cloud-enabled units install hooks after their script header has run. Includes
-- receive this header too, so resolve the hook at call time instead of caching
-- a primitive that would bypass cloud registration and show the old mesh.
-- Other unit types retain the original direct functions with no dispatch cost.
if unitDef.customParams and unitDef.customParams.cloud_piece_volumes then
    local env = _G
    Show = function(piece)
        return (env.CloudPieceShow or UnitScript.Show)(piece)
    end
    Hide = function(piece)
        return (env.CloudPieceHide or UnitScript.Hide)(piece)
    end
end

-- The loader opts in members of lib_mosaic's structural-building set before
-- their header runs. Includes also get this header, and must resolve the
-- owning unit's hooks after lib_building_damage installs them.
if buildingDamageEnabled then
    local env = _G
    local fallbackShow, fallbackHide = Show, Hide
    Show = function(piece)
        return (env.BuildingDamageShow or fallbackShow)(piece)
    end
    Hide = function(piece)
        return (env.BuildingDamageHide or fallbackHide)(piece)
    end
end


-- Dune selection must be observed through these local aliases, including in
-- included chunks. Only configured map units receive the wrappers.
if terrainBlendVisibility then
    Show, Hide = terrainBlendVisibility(Show, Hide)
end

-- Keep these helpers local to each compiled unit-script chunk.  The old
-- lib_UnitScript versions stored pieceMap globally and could overwrite the
-- script environment while another thread was using it.
local function hideAll(id)
    local targetID = id or unitID
    local pieceMap = Spring.GetUnitPieceMap(targetID)
    if not pieceMap then return end

    for _, pieceID in pairs(pieceMap) do
        Hide(pieceID)
    end
end

local function showAll(id)
    local targetID = id or unitID
    local pieceMap = Spring.GetUnitPieceMap(targetID)
    if not pieceMap then return end

    for _, pieceID in pairs(pieceMap) do
        Show(pieceID)
    end
end

local Move = UnitScript.Move
local Turn = UnitScript.Turn
local Spin = UnitScript.Spin
local StopSpin = UnitScript.StopSpin

if buildingDamageEnabled then
    local env = _G
    Move = function(...)
        return (env.BuildingDamageMove or UnitScript.Move)(...)
    end
    Turn = function(...)
        return (env.BuildingDamageTurn or UnitScript.Turn)(...)
    end
    Spin = function(...)
        return (env.BuildingDamageSpin or UnitScript.Spin)(...)
    end
end

local StartThread = UnitScript.StartThread
local Signal = UnitScript.Signal
local SetSignalMask = UnitScript.SetSignalMask
local Sleep = UnitScript.Sleep
local WaitForMove = UnitScript.WaitForMove
local WaitForTurn = UnitScript.WaitForTurn

-- Only opted-in holograms dispatch through the coroutine-local FX rate.
-- Includes get this header too, so shared animation helpers use the same rate;
-- the simultaneous Tiglil and other unit-script threads remain at 1x.
if unitDef.customParams and unitDef.customParams.text_fx_speed then
    local env = _G
    local move,turn,spin,stopSpin,sleep = Move,Turn,Spin,StopSpin,Sleep
    local function rate()
        return env.GetHologramTextFxSpeed and env.GetHologramTextFxSpeed() or 1
    end
    Move = function(id,axis,target,speed,...)
        return move(id,axis,target,speed and speed*rate(),...)
    end
    Turn = function(id,axis,target,speed,...)
        return turn(id,axis,target,speed and speed*rate(),...)
    end
    Spin = function(id,axis,speed,acceleration)
        local r=rate()
        return spin(id,axis,speed*r,acceleration and acceleration*r*r)
    end
    StopSpin = function(id,axis,deceleration,...)
        local r=rate()
        return stopSpin(id,axis,deceleration and deceleration*r*r,...)
    end
    Sleep = function(milliseconds)
        return sleep(milliseconds/rate())
    end
end

local x_axis = 1
local y_axis = 3
local z_axis = 2


local EMPTY = {}
