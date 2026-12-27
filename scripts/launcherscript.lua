include "createCorpse.lua"
include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"
--include "lib_Build.lua"
include "lib_mosaic.lua"

TablesOfPiecesGroups = {}
GameConfig = getGameConfig()
gaiaTeamID= Spring.GetGaiaTeamID()
boolLaunchReady = false
myTeamID = Spring.GetUnitTeam(unitID)
RocketAttach = piece "RocketAttach"
Crane = piece "Crane"
Craddle = piece "Craddle"
Elevator = piece "Elevator"
center = piece "Elevator"
Icon = piece "Icon"
upaxis = y_axis
teamID = Spring.GetUnitTeam(unitID)
stepIndex = 0
rocketHeigth = 3400
stepHeight = rocketHeigth / GameConfig.military.launcher.readySteps
rocket= piece"Step1"
payLoadTypes= getLaunchablePayloadTypes(UnitDefs)
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitTeam = Spring.GetUnitTeam
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local allied = {allied=true}

function moveRocketToPos(height,speed)
    Move(RocketAttach, upaxis, height, speed)
    Move(Elevator, upaxis, height, speed)
    Move(rocket, z_axis, height, speed)
end

function script.Create()
    Spring.SetUnitBlocking(unitID, false, false, false)
    if not GG.Launchers then GG.Launchers = {} end
    if not GG.Launchers[teamID] then GG.Launchers[teamID] = {} end
    GG.Launchers[teamID][unitID] = {steps=0}
    spSetUnitRulesParam(unitID, "launcher_steps", 0, allied)
    spSetUnitRulesParam(unitID, "launcher_steps_required", GameConfig.military.launcher.readySteps, allied)
    spSetUnitRulesParam(unitID, "launcher_payload_loaded", 0, allied)
    moveRocketToPos(-rocketHeigth, 0)
    Hide(RocketAttach)
    generatepiecesTableAndArrayCode(unitID)
    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)

    hideT(TablesOfPiecesGroups["Step"])
    hideT(TablesOfPiecesGroups["WIP"])
    hideT(TablesOfPiecesGroups["Gantry"])
    StartThread(accountForBuiltLauncherSteps)
    StartThread(workCycle)
    Spin(Craddle, y_axis, math.rad(-1), 0.1)
    Spin(RocketAttach, y_axis, math.rad(-1), 0.1)
    Spin(rocket, y_axis, math.rad(-1), 0.1)
    Hide(Icon)
    StartThread(detectArrivingPayload)
end



function updateDescriptionDelayed()
    alreadyBuildStages = 0
    if GG.Launchers and GG.Launchers[myTeamID] and GG.Launchers[myTeamID][unitID] then
        alreadyBuildStages = GG.Launchers[myTeamID][unitID].steps
    end

    description = alreadyBuildStages.." stages completed out of "..(GameConfig.military.launcher.readySteps+1).." stages. Build ICBM-stages to win the game."
    if spGetUnitRulesParam(unitID, 'launcher_fired') == 1 then
        description = description .. ' Permanently exposed: cannot cloak again.'
    end
    Spring.SetUnitTooltip(unitID, description)
end

launcherStepDefID = UnitDefNames["launcherstep"].id
local buildID
function accountForBuiltLauncherSteps()
    while boolLaunchReady == false do
        -- Spring.Echo("Detect Upgrade")
        buildID = Spring.GetUnitIsBuilding(unitID)
        if buildID then
            updateDescriptionDelayed()
            if boolLaunchReady == false then
                buildDefID = Spring.GetUnitDefID(buildID)
                if buildDefID == launcherStepDefID then
                    stepIndex = stepIndex + 1
                    moveRocketToPos(-rocketHeigth + stepIndex * stepHeight, 100)
                   
                    Hide(TablesOfPiecesGroups["WIP"][stepIndex])
                    Show(TablesOfPiecesGroups["WIP"][math.min(
                             #TablesOfPiecesGroups["WIP"], stepIndex + 1)])
                    showT(TablesOfPiecesGroups["Gantry"], 0, math.min(
                              #TablesOfPiecesGroups["Gantry"], stepIndex * 2))
                    waitTillComplete(buildID)
                    if doesUnitExistAlive(buildID) == true then
                        showT(TablesOfPiecesGroups["Step"], 1, math.min(#TablesOfPiecesGroups["Step"],stepIndex + 1))
                        GG.Launchers[teamID][unitID].steps = GG.Launchers[teamID][unitID].steps + 1
                        spSetUnitRulesParam(unitID, "launcher_steps", GG.Launchers[teamID][unitID].steps, allied)
                        --Spring.Echo("Launcherstep Complete")
                        Spring.DestroyUnit(buildID, false, true)
                    end
                end
            elseif boolLaunchReady == true then
                Spring.DestroyUnit(buildID, false, true)
            end
        end

        if stepIndex >= GameConfig.military.launcher.readySteps and boolLaunchReady == false then
            prePareForLaunch()
            boolLaunchReady = true
        end
        Sleep(500)
    end
end

local spAreTeamsAllied = Spring.AreTeamsAllied
function payloadCheck(id)
    local defID = spGetUnitDefID(id)
    if not payLoadTypes[defID] or not GG.WarHeadState or GG.WarHeadState[id] ~= "dormant"
        or spGetUnitRulesParam(id, "standoff_mounted") == 1 then return false end
    local owner = spGetUnitTeam(id)
    if not owner or (owner ~= teamID and not spAreTeamsAllied(owner, teamID)) then return false end
    GG.Launchers[teamID][unitID].payload = defID
    spSetUnitRulesParam(unitID, "launcher_payload_loaded", 1, allied)
    echo("Payload received")
    Spring.DestroyUnit(id, true, false)
    return true
end

function detectArrivingPayload()
    boolPayload= false
    while not boolPayload do
        foreach(
                getAllNearUnit(unitID, 100),
                function(id)
                    if  boolPayload then return end
                    
                    boolPayload = payloadCheck(id)
                    
                    if not boolPayload then
                        loadedUnits = Spring.GetUnitIsTransporting(id)
                        if loadedUnits then
                            for i=1, #loadedUnits do
                                boolPayload = payloadCheck(loadedUnits[i])
                                if boolPayload == true then break end
                            end
                        end
                    end
                end
                ) 
    Sleep(250)
    end
end

boolWorkCycle = true
function prePareForLaunch()
    boolWorkCycle = false
    hideT(TablesOfPiecesGroups["WIP"])
    showT(TablesOfPiecesGroups["Step"])

    StopSpin(Craddle, y_axis, 0.1)
    StopSpin(RocketAttach, y_axis, 0.1)
    StopSpin(rocket, y_axis, 0.1)
    moveRocketToPos(0, 25)
    WaitForTurns(RocketAttach, Elevator, rocket)
    Sleep(2500)
    WTurn(Crane, y_axis, math.rad(95), 5)

end

function WMoveRobotToPos(robotID, JointPos, MSpeed)
    Turn(TablesOfPiecesGroups["AAxis"][robotID], y_axis, math.rad(JointPos[1]),
         MSpeed)
    Turn(TablesOfPiecesGroups["BAxis"][robotID], z_axis, math.rad(JointPos[2]),
         MSpeed)
    Turn(TablesOfPiecesGroups["CAxis"][robotID], z_axis, math.rad(JointPos[3]),
         MSpeed)
    Turn(TablesOfPiecesGroups["DAxis"][robotID], x_axis, math.rad(JointPos[4]),
         MSpeed)
    Turn(TablesOfPiecesGroups["EAxis"][robotID], z_axis, math.rad(JointPos[5]),
         MSpeed)

    WaitForTurns(TablesOfPiecesGroups["AAxis"][robotID],
                 TablesOfPiecesGroups["BAxis"][robotID],
                 TablesOfPiecesGroups["CAxis"][robotID],
                 TablesOfPiecesGroups["DAxis"][robotID],
                 TablesOfPiecesGroups["EAxis"][robotID])
end

function moveToWorkBasePos(i)
    WMoveRobotToPos(i, WorkPos[i], math.rad(4, 12))
    WMoveRobotToPos(i, BasePos[i], math.rad(4, 12))
end

WorkPos = {
    [1] = {[1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0},
    [2] = {[1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0},
    [3] = {[1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0},
    [4] = {[1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0}
}

BasePos = {
    [1] = {[1] = 0, [2] = -45, [3] = 45, [4] = 0, [5] = 0},
    [2] = {[1] = 0, [2] = -45, [3] = 45, [4] = 0, [5] = 0},
    [3] = {[1] = 0, [2] = 45, [3] = -45, [4] = 0, [5] = 0},
    [4] = {[1] = 0, [2] = 45, [3] = -45, [4] = 0, [5] = 0}
}

function workCycle()
    while boolWorkCycle == true do

        if boolBuilding == true then
            for i = 1, 4 do StartThread(moveToWorkBasePos, i) end
        end

        startFrame = Spring.GetGameFrame()
        endFrame = Spring.GetGameFrame() + 1

        while startFrame ~= endFrame do
            startFrame = Spring.GetGameFrame()
            for i = 1, 4 do
                robotID = i
                WaitForTurns(TablesOfPiecesGroups["AAxis"][robotID],
                             TablesOfPiecesGroups["BAxis"][robotID],
                             TablesOfPiecesGroups["CAxis"][robotID],
                             TablesOfPiecesGroups["DAxis"][robotID],
                             TablesOfPiecesGroups["EAxis"][robotID])
            end
            endFrame = Spring.GetGameFrame()
            Sleep(5)
        end
        Sleep(100)
    end
end

function script.Killed(recentDamage, _)
    local launchers = GG.Launchers and GG.Launchers[teamID]
    local data = launchers and launchers[unitID]
    if data then launchers[unitID] = nil end
    local payload = data and data.payload and UnitDefs[data.payload]
    if payload then
        local x, y, z = Spring.GetUnitPosition(unitID)
        if payload.name == "biopayload" then
            local civilians = getMobileCivilianDefIDTypeTable(UnitDefs)
            foreach(getAllNearUnit(unitID, GameConfig.military.payloads.bioWeaponKillRadius, gaiaTeamID),
                function(id)
                    if civilians[Spring.GetUnitDefID(id)] then Spring.DestroyUnit(id, true, false) end
                end)
        elseif payload.name == "physicspayload" and WeaponDefNames.godrod then
            local xOff, zOff = math.random(0, 125)*randSign(), math.random(0, 125)*randSign()
            local projectile = Spring.SpawnProjectile(WeaponDefNames.godrod.id, {
                pos = {x+xOff, y, z+zOff}, ["end"] = {x, y, z},
                speed = {0,0,0}, owner = unitID, team = spGetUnitTeam(unitID) or teamID,
                ttl = 1, gravity = 1.0, maxRange = 9000,
                startAlpha = 0.0, endAlpha = 0.1, model = "emptyObjectIsEmpty.s3o", cegTag = "",
            })
            if projectile then
                if GG.StrikeAftermath then GG.StrikeAftermath.LoadedLauncher(projectile) end
                Spring.SetProjectileAlwaysVisible(projectile, true)
            end
        elseif payload.name == "informationpayload" then
            for i = 1, 3 do
                local id = createUnitAtUnit(gaiaTeamID, "icon_socialengineering", unitID)
                if id then
                    Command(id, "go", {x=x+math.random(512,1024)*randSign(), y=y, z=z+math.random(512,1024)*randSign()})
                end
            end
            GG.SetGameStateTo = GameConfig.game.states.anarchy
        end
    end
    if doesUnitExistAlive(buildID) == true then
        GG.UnitsToKill:PushKillUnit(buildID, true, false)
    end

    return 1
end

boolBuilding = false
function script.Activate()
    boolBuilding = true
    SetUnitValue(COB.YARD_OPEN, 1)
    SetUnitValue(COB.BUGGER_OFF, 1)
    SetUnitValue(COB.INBUILDSTANCE, 1)
    return 1
end

function script.Deactivate()
    boolBuilding = false
    SetUnitValue(COB.YARD_OPEN, 0)
    SetUnitValue(COB.BUGGER_OFF, 0)
    SetUnitValue(COB.INBUILDSTANCE, 0)
    return 0
end

function script.QueryBuildInfo() return center end

Spring.SetUnitNanoPieces(unitID, {center})
boolLocalCloaked = false
function showHideIcon(boolCloaked)
    boolLocalCloaked = boolCloaked
    if boolCloaked == true then

        hideAll(unitID)
        Show(Icon)
    else
        showAll(unitID)
        Hide(Icon)
    end
end

