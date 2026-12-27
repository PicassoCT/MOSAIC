include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"

--include "lib_Build.lua"
include "lib_mosaic.lua"

-- die young- leave a great corpse
GameConfig = getGameConfig()
local civilianWalkingTypeTable = getCultureUnitModelTypes(
                                     GameConfig.game.culture, "civilian",
                                     UnitDefs)



function createCorpseCUnitGeneric(recentDamage)

    if recentDamage == nil or recentDamage > 1 then

        -- This script spawns the rubbleHeap. If you too drunk to understad, just copy and paste into the Killed function
        spx, spy, spz = Spring.GetUnitPosition(unitID)
        -- teamID=Spring.GetUnitTeam(unitID)
        teamID = Spring.GetGaiaTeamID()
        dirx, diry, dirz = Spring.GetUnitDirection(unitID)

        heapID = Spring.CreateUnit("VehicleCorpse", spx, spy, spz, 1, teamID)
        Spring.SetUnitDirection(heapID, dirx, diry, dirz)
        -- Spring.SetUnitNeutral(heapID, true)
    end
end

function createTankCorpse(unitID, recentDamage, turretRotation)
    if recentDamage == nil or recentDamage > 1 then
        if not GG.WreckageTurretTankRotation then  GG.WreckageTurretTankRotation = {} end
        
        spx, spy, spz = Spring.GetUnitPosition(unitID)
        teamID = Spring.GetGaiaTeamID()
        dirx, diry, dirz = Spring.GetUnitDirection(unitID)

        heapID = Spring.CreateUnit("tankcorpse", spx, spy, spz, 1, teamID)
        if not heapID then return end
        GG.WreckageTurretTankRotation[heapID] = turretRotation
        Spring.SetUnitDirection(heapID, dirx, diry, dirz)
    end
end
