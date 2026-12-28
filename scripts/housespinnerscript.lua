include "createCorpse.lua"
include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_debug.lua"

local TablesOfPiecesGroups = {}
function script.HitByWeapon(x, z, weaponDefID, damage) end
Aimspot = piece("Aimspot")
local lifetime = include("lib_police_spinner_lifetime.lua")(unitID)
local SIG_LIFETIME = 1
local function serviceLife()
    SetSignalMask(SIG_LIFETIME)
    lifetime.Run()
end

function script.Create()
    Hide(Aimspot)
    Spring.SetUnitAlwaysVisible(unitID, true)
    Spring.SetUnitNeutral(unitID, false)
    -- generatepiecesTableAndArrayCode(unitID)
    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
    StartThread(serviceLife)

    -- Spring.MoveCtrl.Enable(unitID,true)
    -- x,y,z =Spring.GetUnitPosition(unitID)
    -- Spring.MoveCtrl.SetPosition(unitID, x,y+500,z)
    StartThread(PieceLight, unitID, Aimspot,  "policelight", 1000)
end

function script.Killed(recentDamage, _)
    Signal(SIG_LIFETIME)
    lifetime.Shutdown()

    -- createCorpseCUnitGeneric(recentDamage)
    return 1
end



function script.StartMoving() end

function script.StopMoving() end

function script.Activate() return 1 end

function script.Deactivate() return 0 end

-- function script.QueryBuildInfo()
-- return center
-- end

-- Spring.SetUnitNanoPieces(unitID, { center })

--- -aimining & fire weapon
function script.AimFromWeapon1() return Aimspot end

function script.QueryWeapon1() return Aimspot end

function script.AimWeapon1(Heading, pitch)
    return Spring.GetUnitRulesParam(unitID,"police_water_search") ~= 1
        and Spring.GetUnitRulesParam(unitID,"police_spinner_retiring") ~= 1
end

function script.BlockShot1(targetID)
    if GG.BlockPoliceShot and GG.BlockPoliceShot(unitID, targetID) then return true end
    return Spring.GetUnitRulesParam(unitID,"police_water_search") == 1
        or Spring.GetUnitRulesParam(unitID,"police_spinner_retiring") == 1
end

function script.FireWeapon1() return true end
