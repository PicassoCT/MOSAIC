include "createCorpse.lua"
include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"
include "lib_mosaic.lua"

--include "lib_Build.lua"

myTeamID = Spring.GetUnitTeam(unitID)
GameConfig = getGameConfig()
TablesOfPiecesGroups = {}
whirl = {}
ring = {}
Blue = {}
Red = {}
step = {}
Wall = {}
OutPost = {}
DoorPost = {}
Door = {}
raidStates = getRaidStates()
raidResultStates = getRaidResultStates()
ecmIconTypes =  getECMIconTypes(UnitDefs)     
Grid = piece("Grid")

function script.HitByWeapon(x, z, weaponDefID, damage) end

Progresscenter = piece "Progresscenter"
talk={
    ["protagon"] = {
        "Team Standby", "Team Ready", "Go Go Go","Datastreams Isolated",
        "SkyCastle Ready", "Retro-Observation-Results", "TAC Plan has go",
        "<dart sounds>", "away from the window", "to the wall", "drop it",
        "Defeat device removed", "Subjects are dosed and stable",
        "Conversation Mimicry in Progress",
        "System subverted", "Observation, Neutralization",
        "Encapsulated Cloud Interrogation ", "Individual Deprecation ",
        "Sampling Artefacts", "FragPellets in Sit, HiSpeedCam, Upload. Now.", "Drug-Injections. Go.", "Memory-formation prevented", 
        "Virtual Interrogation started", "Suspect is drained, deprecating.",
        "Investigating Distribution", "Systemic Coordination Scenario 9", 
        "Deadmans Killswitch Defused", "Allah al Akbar", "Communication jammed. Fallback to Pre-Scenariotrees",
        "Extraction. Complete."
    },

    ["antagon"] = {
        "Empire instead of the empire", "Allah al Akbar", "Jamming engaged",
        "Death to the West", "Jamal, take them out-","Traitors and Treason to every word they say",
        "Living the dream of sucking billionaire cock-", "Die Motherfuckers, die..",
        "-your guests torture people", "kings things, puppets and strings",
        "I m a old friend, i need the key for one day, to throw a suprise party..",
        "Suprise, Motherfuckers", "God is greater", "This must hurt so much ?",
        "Suffer like they did", "Talk, talk - your life depends on it",
        "Your side simply gave you up..",
        "Though i walk through the valley of shadows",
        "we, we are your own shadow, thats what you fight",
        "you would never betray them, but they already betrayed you",
        "You shouldnt have fucked her-", "And though i walk in the valley of death",
        "Fighting your fellow men, for mindcontrolling machines and stranger things.."
    }
}

DefenderWin = piece("DefenderWin")
RaidSuccess = piece("RaidSuccess")
RaidAborted = piece("RaidAborted")
RaidEmpty = piece("RaidEmptz")
raidNoUplink = piece("raidNoUplink")
PlacementPhase = piece("PlacementPhase")
EvaluationPhase = piece("EvaluationPhase")
Satellite = piece("Satellite")

local satelliteTypeTable = getSatteliteTypes(UnitDefs)

function script.Create()
    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
    Spring.SetUnitAlwaysVisible(unitID, true)
    Spring.SetUnitStealth(unitID, false)
    Spring.SetUnitNeutral(unitID, true)
    --The unit must be selectable, to appear to a screen trace ray. 
    Spring.SetUnitNoSelect(unitID,false)
    Spring.MoveCtrl.Enable(unitID, true)
  
    showAll(unitID)
    hideT(TablesOfPiecesGroups["RaidLayout"])
    Hide(DefenderWin)
    Hide(RaidSuccess)
    Hide(RaidAborted)
    Hide(RaidEmpty)
    Hide(raidNoUplink)
    Hide(PlacementPhase)
    Hide(EvaluationPhase)
    Hide(Satellite)
    Spin(EvaluationPhase,z_axis,math.rad(-42),0)
    Spin(PlacementPhase,z_axis,math.rad(42),0)


    hideT(TablesOfPiecesGroups["RaidUploadInProgress"])
    hideT(TablesOfPiecesGroups["RaidUploadRotor"])
    StartThread(raidAnimationLoop)
    StartThread(raidConversationLoop)
    -- StartThread(raidPercentage)
    whirl = TablesOfPiecesGroups["Whirl"]
    ring = TablesOfPiecesGroups["Ring"]
    Blue = TablesOfPiecesGroups["Blue"]
    Red = TablesOfPiecesGroups["Red"]
    step = TablesOfPiecesGroups["Step"]

    Wall = TablesOfPiecesGroups["Wall"]
    OutPost = TablesOfPiecesGroups["OutPost"]
    DoorPost = TablesOfPiecesGroups["DoorPost"]
    Door = TablesOfPiecesGroups["Door"]

    hideT(Wall)
    hideT(OutPost)
    hideT(DoorPost)
    hideT(Door)

    StartThread(setAffiliatedHouseInvisible)
    StartThread(shoveAllNonCombatantsOut)
    StartThread(ringringUpOffset)
    updateShownPoints(GameConfig.espionage.sniping.aggressorStartPoints, GameConfig.espionage.sniping.defenderStartPoints)
    hideT(TablesOfPiecesGroups["Corner"])
    StartThread(watchRaidIconTable)
end

function raidConversationLoop()
    mySide  = string.lower(getUnitSideString(unitID))
    while true do
        line = talk[mySide][math.random(1,#talk[mySide])]
        say(line, 2500, { r = 1.0, g = 1.0, b = 1.0 }, { r = 1.0, g = 1.0, b = 1.0 }, "", unitID)
        Sleep(5000)
    end
end

function watchRaidIconTable()
    while not GG.raidStatus or GG.raidStatus[unitID] == nil do
        Sleep(10)
    end

    -- The gadget owns the round state. The icon only animates a terminal
    -- result once the public state leaves OnGoing.
    while GG.raidStatus[unitID] and
        GG.raidStatus[unitID].state == raidStates.OnGoing do
        Sleep(50)
    end

    local status = GG.raidStatus[unitID]
    if not status then
        showRaidAbortedAnimation()
        return
    end

    local result = status.result or raidResultStates.Unknown
    local needsUplink =
        status.state == raidStates.WaitingForUplink and
        (result == raidResultStates.AggressorWins or
         result == raidResultStates.DefenderWins)

    if needsUplink then
        Show(raidNoUplink)
        Sleep(350)
        Hide(raidNoUplink)
        StartThread(UplinkAnimation)
    end

    hideAll(unitID)
    StartThread(playEndAnimation)

    if result == raidResultStates.DefenderWins then
        showDefenderSuccesAnimation()
    elseif result == raidResultStates.AggressorWins then
        showRaidSuccesAnimation()
    elseif result == raidResultStates.HouseEmpty then
        showHouseEmptyAnimation()
    else
        showRaidAbortedAnimation()
    end

    if needsUplink then
        Sleep(GameConfig.military.satellites.uploadTimeMs)
        boolRaidUploadInProgress = false
    else
        Sleep(1000)
    end

    status = GG.raidStatus[unitID]
    if status then
        if status.state ~= raidStates.Aborted then
            status.state = raidStates.VictoryStateSet
        end
        status.boolAnimationComplete = true
    end

    while true do
        Sleep(100)
    end
end

boolRaidUploadInProgress = false

function UplinkAnimation()
    Show(Satellite)
    boolRaidUploadInProgress = true
    showT(TablesOfPiecesGroups["RaidUploadRotor"])    
    spinT(TablesOfPiecesGroups["RaidUploadRotor"], z_axis, 42, 0, 0)  

   while boolRaidUploadInProgress == true do
        hideT(TablesOfPiecesGroups["RaidUploadInProgress"])
         for i=1,# TablesOfPiecesGroups["RaidUploadInProgress"] do
            Move(TablesOfPiecesGroups["RaidUploadInProgress"][i],z_axis,  -100*i, 0)
        end
        WaitForMoves(TablesOfPiecesGroups["RaidUploadInProgress"])
        showT(TablesOfPiecesGroups["RaidUploadInProgress"])
        for i=1,# TablesOfPiecesGroups["RaidUploadInProgress"] do
            Move(TablesOfPiecesGroups["RaidUploadInProgress"][i],z_axis, 1500, 700)
            Sleep(250)
        end
        WaitForMoves(TablesOfPiecesGroups["RaidUploadInProgress"])
        Sleep(250)  
        spawnCegAtPiece(unitID, Satellite, "paperflying")
    end
    hideT(TablesOfPiecesGroups["RaidUploadRotor"])
    hideT(TablesOfPiecesGroups["RaidUploadInProgress"])
end

function popPieceUp(pieceID, speed)
    axis = z_axis
    val= math.random(25,50)
    Spin(pieceID,y_axis, math.rad(val),0)
    Move(pieceID, axis, -800, 0)
    Show(pieceID)
    WMove(pieceID, axis, 50, speed)
    WMove(pieceID, axis, 0, speed)
end

function showDefenderSuccesAnimation()
    popPieceUp(DefenderWin, 500)
    Sleep(2000)
end

function showRaidAbortedAnimation()
    popPieceUp(RaidAborted, 500)
    Sleep(2000)
end

function showHouseEmptyAnimation()
    popPieceUp(RaidEmpty, 300)
    Sleep(2000)
end

function showRaidSuccesAnimation()
    popPieceUp(RaidSuccess, 600)
    Sleep(4000)
end

myHouseID = nil
boolRoundEnd = false

function setAffiliatedHouseInvisible()
    Sleep(100)
    boolFoundHouse  = false
    for  houseID, raidIconID in pairs(GG.HouseRaidIconMap) do
        if doesUnitExistAlive(houseID) and raidIconID and raidIconID == unitID then
            myHouseID = houseID
            boolFoundHouse = true

            StartThread(mortallyDependant, unitID, myHouseID, 15, false, true)
            env = Spring.UnitScript.GetScriptEnv(myHouseID)
            if env and env.hideHouse then
                Spring.UnitScript.CallAsUnit(myHouseID, env.hideHouse)
            end
            ox, oy, oz = Spring.GetUnitPosition(myHouseID)
            min, avg, max = getGroundHeigthGrid(ox,oz, 75) 

            moveUnitToUnit(unitID, myHouseID,0, max - oy, 0)
        end
    end
end

function setAffiliatedHouseVisible()
    if doesUnitExistAlive(myHouseID) == true then
        env = Spring.UnitScript.GetScriptEnv(myHouseID)
        if env and env.showHouse then
            Spring.UnitScript.CallAsUnit(myHouseID, env.showHouse)
        end
    end
end

figures = {Red = "red", Blue = "blue"}

-- Exposed Functions

function updateShownPoints(redPoints, bluePoints)
    hideT(Red)
    hideT(Blue)
    if redPoints > 0 then
     showT(Red, 1, redPoints)
    end
    if bluePoints > 0 then
        showT(Blue, 1, bluePoints)
    end
end

-- //not exposed functions
function showPercent(percent)
    if percent >= 100 then
        boolRoundEnd = true
    else
        boolRoundEnd = false
    end
    percent = math.ceil(math.max(1, percent) / 100 * #step)

    hideT(step)
    showT(step, 1, percent)
end

local counter = 0
local roundResetSerial = 0

function getRoundProgressBar()
    return counter
end

function setRoundProgressBar(value)
    value = tonumber(value) or 0
    counter = value
    if value <= 0 then
        roundResetSerial = roundResetSerial + 1
    end
end

-- Fast opening, deliberately slow middle, then a visible sprint through the
-- final 15 percent. Total round duration remains maxRoundDurationMs.
local function nonLinearRoundProgress(timeFraction)
    local t = math.max(0, math.min(1, timeFraction))

    if t <= 0.25 then
        local u = t / 0.25
        return 0.35 * (1 - (1 - u) * (1 - u))
    elseif t <= 0.90 then
        local u = (t - 0.25) / 0.65
        local smooth = u * u * (3 - 2 * u)
        return 0.35 + 0.50 * smooth
    else
        local u = (t - 0.90) / 0.10
        return 0.85 + 0.15 * u * u
    end
end

-- Keep arena decoration and crowd clearance separate from the round timer.
local arenaProtectedTypes = {}
-- The raid icon's unitDefID cannot identify the defending safehouse's faction.
for _, types in ipairs({getAllSafeHouseUpgradeTypeTable(UnitDefs),
    getSafeHouseTypeTable(UnitDefs), getRaidIconTypeTable(UnitDefs),
    getOperativeTypeTable(UnitDefs), getHouseTypeTable(UnitDefs, GameConfig.game.culture),
    ecmIconTypes}) do
    for defID in pairs(types) do arenaProtectedTypes[defID] = true end
end
function shoveAllNonCombatantsOut()
    Sleep(1000)
    radius = 140

    while true do
        sx, sy, sz = Spring.GetUnitPosition(unitID)
        foreach(getAllNearUnit(unitID, radius), function(id)
            defID = Spring.GetUnitDefID(id)
            if arenaProtectedTypes[defID] or (GG.DisguiseCivilianFor or {})[id] then
            else
                return id
            end
        end, function(id)
            tx, ty, tz = Spring.GetUnitPosition(id)
            factor = distanceUnitToUnit(id, unitID) / radius -- 0
            factor = math.max(0.1, math.min(2, (factor)))

            px, py, pz = (tx - sx), 0, (tz - sz)
            norm = math.max(0.1, math.max(math.abs(px), math.abs(pz)))

            px, pz = px / norm, pz / norm
            px, pz = px * factor, pz * factor

            Spring.AddUnitImpulse(id, px, py, pz, 0.95)
            Command(id, "go", {
                x = tx+math.random(50,70)*randSign(),
                y = ty,
                z = tz +math.random(50,70)*randSign()}, {}
                )
        end)
        Sleep(10)
    end
end

function waveSpins()
    index = 0
    foreach(ring, function(id)
        index = index + 1
        Spin(id, y_axis, math.rad(index * 4.2) * randSign(), 2.5)
        if index > 3 and index < 8 then
            StartThread(waveSpin, id, math.random(1, 4), math.random(4, 40),
                        500, false)
        end
    end)
    Spin(Progresscenter, y_axis, math.rad(42), 0.5)
    Spin(ring[8], y_axis, math.rad(42), 0.5)
    foreach(whirl, function(id)
        Spin(id, y_axis, math.rad(42) * randSign(), 2.5)
        StartThread(waveSpin, id, math.random(1, 6), math.random(4, 800), 100,
                    true)
    end)

end

function raidAnimationLoop()
    Sleep(1)
    resetAll(unitID)
    assert(type(ring) == "table", "Not a table")

    StartThread(waveSpins)
    hideT(step)

    local tickMs = 50
    local roundDurationMs = math.max(
        tickMs,
        GameConfig.espionage.raids.maxRoundDurationMs
    )
    local observedReset = -1

    while true do
        if observedReset ~= roundResetSerial then
            observedReset = roundResetSerial
            local elapsedMs = 0

            counter = 0
            Hide(EvaluationPhase)
            Show(PlacementPhase)
            placeWallAndDoors()
            showPercent(0)

            while observedReset == roundResetSerial and
                elapsedMs < roundDurationMs do
                counter = nonLinearRoundProgress(
                    elapsedMs / roundDurationMs
                ) * 100
                showPercent(counter)
                Sleep(tickMs)
                elapsedMs = elapsedMs + tickMs
            end

            if observedReset == roundResetSerial then
                counter = 100
                showPercent(100)
            end
        end
        Sleep(25)
    end
end

nrDoors = 0
nrWalls = 0
local raidRooms
local roomBuildSerial = 0

local function raiseRoomLayout(serial, height)
    -- Move the assembled room as one object; child posts do not get lifted twice.
    for i = 0, 10 do
        if serial ~= roomBuildSerial then return end
        raidRooms.Raise(height * math.sin(math.pi * i / 10) * 0.35)
        Sleep(25)
    end
    if serial == roomBuildSerial then raidRooms.Raise(0) end
end

function placeWallAndDoors()
    if not raidRooms then
        -- Native include prepends the unit-script header's local Hide/Show bindings.
        local rooms = include("lib_raid_rooms.lua")
        raidRooms = rooms.New(unitID, TablesOfPiecesGroups)
    end
    local plan = raidRooms.Place(math.random(1, 4))
    nrWalls, nrDoors = #plan.walls, #plan.doors
    roomBuildSerial = roomBuildSerial + 1
    raidRooms.Raise(0)
    StartThread(raiseRoomLayout, roomBuildSerial, plan.wallHeight)
end

function testTwoUnits(id, ad)
    local ix, _, iz = Spring.GetUnitPosition(id)
    local ax, _, az = Spring.GetUnitPosition(ad)
    if not ix or not ax then return false end
    return isLineOfFireFree(ix, iz, ax, az)
end

function isLineOfFireFree(x, z, tx, tz)
    return not raidRooms or raidRooms.ClearShot(x, z, tx, tz)
end

function ringringUpOffset()
    boolOldRoundEnd = not boolRoundEnd
    index = 0
    foreach(ring, function(id)
        index = index + 1
        Spin(id, y_axis, math.rad(index * 4.2) * randSign(), 15)
    end)
    moveT(ring, z_axis, 6000, 18000, false, 3, 7)

    while true do
        if boolRoundEnd == false then
            ringUpOffset = -2000
        else
            Show(EvaluationPhase)
            Hide(PlacementPhase)
            ringUpOffset = 6000
        end
        if boolOldRoundEnd ~= boolRoundEnd then
            StartThread(showIntervallRing, ring, 3000)
            boolOldRoundEnd = boolRoundEnd
        end
        moveT(ring, z_axis, ringUpOffset, math.random(1500, 3600), false, 3, 7)
        Sleep(3000)
    end
end

function showIntervallRing(t, times)
    showT(t, 3, 7)
    Sleep(times)
    hideT(t, 3, 7)
end

SIG_WAVE = 2
function waveSpin(id, val, speedtime, randoffset, boolRandoHide)
    SetSignalMask(SIG_WAVE)
    randoffset = math.abs(randoffset) or 1
    if val < 1 then val = 1 end
    Move(id, z_axis, ringUpOffset, math.abs(ringUpOffset))
    while true do
        distDance = val + ringUpOffset + math.random(-randoffset, randoffset)
        if boolRandoHide == true and maRa() == true then
            Hide(id)
        else
            Show(id)
        end
        WMove(id, z_axis, distDance, math.abs(distDance / speedtime))
        if boolRandoHide == true and maRa() == true then
            Hide(id)
        else
            Show(id)
        end
        distDance = val * -1 + ringUpOffset +
                        math.random(-randoffset, randoffset)
        WMove(id, z_axis, distDance, math.abs(distDance / speedtime))
    end
end

function getPlayingFieldMaxMinUnit()
    xMax, xMin, zMax, zMin, height = -math.huge, math.huge, -math.huge, math.huge, 0

    foreach(TablesOfPiecesGroups["Corner"], function(id)
        dx, dy, dz = Spring.GetUnitPiecePosition(unitID, id)
        xMax = math.max(xMax,dx) 
        xMin = math.min(xMin,dx) 
        zMax = math.max(zMax,dz) 
        zMin = math.min(zMin,dz) 
        height = dy
    end)

    return xMax, xMin, zMax, zMin, height
end

function getPlayingFieldMaxMinWorld()
    xMax, xMin, zMax, zMin, height = -math.huge, math.huge, -math.huge, math.huge, 0

    foreach(TablesOfPiecesGroups["Corner"], function(id)
        dx, dy, dz = Spring.GetUnitPiecePosDir(unitID, id)
        xMax = math.max(xMax,dx) 
        xMin = math.min(xMin,dx) 
        zMax = math.max(zMax,dz) 
        zMin = math.min(zMin,dz) 
        height = dy
    end)

    return xMax, xMin, zMax, zMin, height
end

function registerPlaceUnit(idToRegister, boolIsObjctive)
    Spring.MoveCtrl.Enable(idToRegister, true)
    mx, my, mz = Spring.GetUnitPosition(unitID)
    rx, ry, rz = Spring.GetUnitPosition(idToRegister)
    xMax, xMin, zMax, zMin, height = getPlayingFieldMaxMinWorld()
    -- Spring.Echo("xMax,xMin,zMax,zMin, height", xMax, xMin, zMax, zMin, height)
    rx = math.min(xMax, math.max(xMin, rx))
    rz = math.min(zMax, math.max(zMin, rz))
    -- Client aim/placement coordinates never choose the arena's elevation.
    ry = height
    Spring.MoveCtrl.SetPosition(idToRegister, rx, ry, rz)
end

function playEndAnimation()
    Signal(SIG_WAVE)
    Hide(EvaluationPhase)
    Hide(PlacementPhase)

    foreach(whirl, function(id)
        runHide = function(id)
            dest, speed = math.random(600, 900), math.random(600, 900)
            WMove(id, z_axis, dest, speed)
            Hide(id)
        end

        StartThread(runHide, id)
    end)

    foreach(ring, function(id)
        runHide = function(id)
            dest, speed = math.random(600, 1200), math.random(900, 2400)
            WMove(id, z_axis, dest, speed)
            Hide(id)
        end

        StartThread(runHide, id)
    end)

    Sleep(1)
    WaitForMoves(whirl)
    WaitForMoves(ring)
end

function script.Killed(recentDamage, _)
    StartThread(playEndAnimation)
    setAffiliatedHouseVisible()

    return 1
end

function script.Activate() return 1 end

function script.Deactivate() return 0 end
