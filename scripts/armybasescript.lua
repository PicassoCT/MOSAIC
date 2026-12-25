include "createCorpse.lua"
include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"

local TablesOfPiecesGroups = {}
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local inLos = {inlos = true}
boolBuilding = false

function script.HitByWeapon(x, z, weaponDefID, damage) end
SIG_BLINK = 2
SIG_BUILD = 4

function script.Create()
    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
    StartThread(blinkLights)
    StartThread(ammoCrate)
    StartThread(hideHouse)
    Hide(buildspot)
end

function hideHouse()
    waitTillComplete(unitID)
    Sleep(100)
    myHouseID = getInternalModulesHouse(unitID)
    if myHouseID then return end
    env = Spring.UnitScript.GetScriptEnv(myHouseID)
    if env and env.hideHouse then
        Spring.UnitScript.CallAsUnit(myHouseID, env.hideHouse)
    end
end


BLINK_ACTIVE = 1250
blinkTime= 500
Race1 = piece("Race1")
Race2 = piece("Race002")
racerSize = 275
function blinkLights()
    Signal(SIG_BLINK)
    SetSignalMask(SIG_BLINK)
    local on, off = TablesOfPiecesGroups.LightOn, TablesOfPiecesGroups.LightOff
    local step = 0
    -- The trailing bank starts lit. Never show both copies at startup.
    hideT(off, 4, #on)
    while true do
        -- One bit per LightOn group, independent of the model's piece IDs.
        local mask = 2 ^ #on - 1
        for pass = 1, 2 do
            local extinguish = pass == 1
            showT(extinguish and on or off, 1, 3)
            hideT(extinguish and off or on, 1, 3)
            if not extinguish then mask = 0 end
            for i = 4, #on do
                step = (step + 1) % 13
                Move(Race1, x_axis, step * racerSize, 0)
                Move(Race2, x_axis, step * racerSize, 0)
                if extinguish then
                    Hide(on[i])
                    Show(off[i])
                    mask = mask - 2 ^ (i - 1)
                else
                    Show(on[i])
                    Hide(off[i])
                    mask = mask + 2 ^ (i - 1)
                end
                spSetUnitRulesParam(unitID, "armybase_signal_mask", mask, inLos)
                Sleep(600)
            end
        end
    end
end

function ammoCrate()
    Signal(SIG_BUILD)
    SetSignalMask(SIG_BUILD)
    while true do
        if boolBuilding == true then
            WMove(Ammobox, y_axis, 100, 15)
            WTurn(Crane, z_axis, math.rad(80), 5)
            Hide(Ammobox)
            Sleep(500)
            WTurn(Crane, z_axis, math.rad(0), 5)
            Move(Ammobox, y_axis,0, 0)
            Sleep(5000)
            Show(Ammobox)
        end
        Sleep(1000)
    end
end

function script.Killed(recentDamage, _)

    -- createCorpseCUnitGeneric(recentDamage)
    return 1
end

buildspot = piece("BuildSpot")
Crane = piece("Crane")
Ammobox = piece("Ammobox")
function script.QueryBuildInfo() return buildspot end

Spring.SetUnitNanoPieces(unitID, {Crane})

function script.StartMoving() end

function script.StopMoving() end

-- Recoil waits for the stance before it calls StartBuilding. Hold it
-- through the whole open-yard interval, including consecutive builds.
function script.Activate()
    SetUnitValue(COB.INBUILDSTANCE, 1)
    return 1
end

function script.Deactivate()
    SetUnitValue(COB.INBUILDSTANCE, 0)
    return 0
end

function script.StartBuilding()
    blinkTime = BLINK_ACTIVE
    boolBuilding = true
end

function script.StopBuilding()
    blinkTime = BLINK_PASSIVE
    boolBuilding = false
end
