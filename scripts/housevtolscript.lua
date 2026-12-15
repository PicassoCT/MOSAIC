include "createCorpse.lua"
include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"
--include "lib_Build.lua"

TablesOfPiecesGroups = {}

function script.HitByWeapon(x, z, weaponDefID, damage)
    return damage
end


-- A crash owns the remaining lifetime, including any interrupted descent.
local function retire(delay)
    Sleep(delay)
    local gaia = Spring.GetGaiaTeamID()
    -- A captured taxi has left civilian service permanently.
    if Spring.GetUnitTeam(unitID) ~= gaia then return end
    local getRulesParam = Spring.GetUnitRulesParam
    if getRulesParam(unitID, "aircraft_crash_deadline") then return end
    Spring.MoveCtrl.Enable(unitID)
    for i = 1, 200 do
        if getRulesParam(unitID, "aircraft_crash_deadline") then return end
        local x, y, z = Spring.GetUnitPosition(unitID)
        y = y - 3
        if Spring.GetGroundHeight(x,z) + 10 > y then break end
        Spring.MoveCtrl.SetPosition(unitID, x,y,z)
        Sleep(30)
    end
    if getRulesParam(unitID, "aircraft_crash_deadline") then return end
    Spring.MoveCtrl.Disable(unitID)
    Spring.DestroyUnit(unitID, true, false)
end

function script.Create()
    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
    StartThread(retire, math.random(1,2) * 60 * 1000)
end

function script.Killed(recentDamage, _)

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
