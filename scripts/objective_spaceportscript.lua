include "createCorpse.lua"
include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"
include "lib_radiance_emitters.lua"
local cloudPieces = include('lib_cloud_pieces.lua')('spaceport')
local launchFlame = include('lib_objective_ribbon_flames.lua')(unitID, 'launch')
local landingFlames = include('lib_spaceport_landing_flames.lua')(unitID)
local coldVapor = include('lib_spaceport_cold_vapor.lua')(unitID)
local transit = include('lib_civilian_crisis.lua')(unitID)
include "lib_debug.lua"
--include "lib_Build.lua"

local TableOfPiecesGroups = {}
local vtolPieces = {}
local vtolTrafficStarted = false

local ReturningBooster1ThrusterPlumN = "ReturningBooster1ThrusterPlum"
local ReturningBooster2ThrusterPlumN = "ReturningBooster2ThrusterPlum"
local ReturningBooster3ThrusterPlumN = "ReturningBooster3ThrusterPlum"
local CapsuleRocket = piece "CapsuleRocket"

local BoosterN = "Booster"
local RocketThrustPillarN = "RocketThrustPillar"
local LandedBoosterN = "LandedBooster"
local RocketPlumeN = "RocketPlume"
local RocketPlumeAN = "RocketPlumeA"
local GroundRearDoorN = "GroundRearDoor"
local GroundFrontDoorN = "GroundFrontDoor"
local CraneHeadClawN = "CraneHeadClaw"
local BoosterN = "Booster"
local ReturningBoosterN = "ReturningBooster"
local BoosterCrawlerN = "CrawlerBooster"
local CrawlerBoosterN = "CrawlerBooster"
local CrawlerBoosterGasRingN = "CrawlerBoosterGasRing"
local CrawlerBoosterRingN = "CrawlerBoosterRing"
local CrawlerSmokeRingN = "CrawlerSmokeRing"
local BoosterRotatorN = "BoosterRotator"
local MainStageRocket = piece("MainStageRocket")
local RocketCrawler = piece("RocketCrawler")
local Rocket = piece("Rocket")
local RocketFusionPlume = piece("RocketFusionPlume")
local GroundHeatedGasRing1 = piece("GroundHeatedGasRing1")
local GroundHeatedGasRing2 = piece("GroundHeatedGasRing2")
local turbine = piece("turbine")
local turbineCold = piece("turbineCold")
local turbineHot = piece("turbineHot")
local fireCloud = piece("GroundGases")
local LaunchCone = piece("LaunchCone")

local SpaceHarbour = piece("SpaceHarbour")
local CapsuleCrane = piece("CapsuleCrane")
local CrawlerMain = piece("CrawlerMain")
local LaunchCone = piece("LaunchCone")
local Rocket = piece("Rocket")
local MainStage = piece("MainStage")
local CraneHead = piece("CraneHead")
local RocketCraneBase = piece("RocketCrane")
local CraneRocket = piece("CraneRocket")
local CraneCapsule = piece("CraneCapsule")
local FireTruckRotator = piece("FireTruckRotator")
local FireTruck = piece("FireTruck")
-- The original parking spot clips crawler #1 as it pivots into the hangar.
local truckParkZ = 300


function script.HitByWeapon(x, z, weaponDefID, damage)
    return transit.Hit(weaponDefID, damage)
end

-- Each fuel head counter-rotates to stay level as its arm swings in.
local function turnFuelTowers(angle, speed)
    local arms, heads = TableOfPiecesGroups.FuelCrane, TableOfPiecesGroups.FuelCraneHead
    Turn(arms[1], z_axis, -angle, speed)
    Turn(heads[1], z_axis, angle, speed)
    Turn(arms[2], x_axis, angle, speed)
    Turn(heads[2], x_axis, -angle, speed)
end

local foldedAngle = math.rad(80)
function initialSetup()
    if not vtolTrafficStarted then
        resetAll(unitID)
    else
        -- Rocket turnaround must not teleport arriving or departing aircraft.
        for _, id in pairs(Spring.GetUnitPieceMap(unitID)) do
            if not vtolPieces[id] then
                reset(id)
                WaitForTurns(id)
                WaitForMoves(id)
            end
        end
    end
    showT(TableOfPiecesGroups[GroundRearDoorN])
    showT(TableOfPiecesGroups[GroundFrontDoorN])
    showT(TableOfPiecesGroups[CraneHeadClawN])
    Show(turbineCold)
    Show(CraneHead)
    showT(TableOfPiecesGroups[BoosterCrawlerN])
    Show(CrawlerMain)
    showT(TableOfPiecesGroups.FuelCrane)
    showT(TableOfPiecesGroups.FuelCraneHead)
    turnFuelTowers(foldedAngle, 0)
    Show(CapsuleCrane)
    Show(RocketCraneBase)
    Show(SpaceHarbour)
    -- Keep SpaceHarbour's material emission registered by the Show hook.
    -- Rocket is only a separate record slot; lamp positions use LaunchCone.
    SetRadiancePiece(Rocket, true, 'lamp', 'spaceport_launchpad')
    Move(CapsuleCrane, x_axis, -5000, 0)
    HideRocket()
end
doorSpeed = 70
local rearOpen = false
function openDoor(name)
    for _, id in ipairs(TableOfPiecesGroups[name]) do
        WMove(id, x_axis, -600, doorSpeed)
    end
    if name == GroundRearDoorN then rearOpen = true end
end

function closeDoor(name)
    if name == GroundRearDoorN then rearOpen = false end
    for _, id in ipairs(TableOfPiecesGroups[name]) do
        WMove(id, x_axis, 0, doorSpeed)
    end
end

local boosterReturned = {}
local function recoveryClear()
    return rearOpen and boosterReturned[1] and boosterReturned[2] and boosterReturned[3]
end

function BoostersReturning()
    hideT(TableOfPiecesGroups[BoosterN])
    hideT(TableOfPiecesGroups[RocketThrustPillarN])
    StartThread(openDoor, GroundRearDoorN)
    for i = 1, 3 do
        boosterReturned[i] = false
        StartThread(landBooster, i)
    end
end

crawlerSpeed = 750
function boosterArrivedTravelIntoHangar(boosterNr)
    Sleep(7000 * boosterNr^2)
    while not rearOpen do Sleep(250) end
    if boosterNr == 1 or boosterNr == 3 then
        local turnSign = -1
        if boosterNr == 3 then turnSign = 1 end
        WTurn(TableOfPiecesGroups[CrawlerBoosterN][boosterNr], y_axis, math.rad(90 * turnSign), 0.1)
    else
        WMove(TableOfPiecesGroups[CrawlerBoosterN][boosterNr], x_axis, -19000, crawlerSpeed)
    end
    Sleep(2000)
    StartThread(UnloadBooster)
    Hide(TableOfPiecesGroups[LandedBoosterN][boosterNr])
    Sleep(3000)

    WMove(TableOfPiecesGroups[CrawlerBoosterN][boosterNr], x_axis, 0, crawlerSpeed)
    WTurn(TableOfPiecesGroups[CrawlerBoosterN][boosterNr], y_axis, math.rad(0), 0.1)

    boosterReturned[boosterNr] = true
end

function getPlum(boosterNr)
    if boosterNr == 1 then
        return TableOfPiecesGroups[ReturningBooster1ThrusterPlumN]
    end  
    if boosterNr == 2 then
        return TableOfPiecesGroups[ReturningBooster2ThrusterPlumN]
    end
    if boosterNr == 3 then
        return TableOfPiecesGroups[ReturningBooster3ThrusterPlumN]
    end
    assert(nil, boosterNr .." not real")
end

-- DAE deck coordinates, before the unit's world rotation. These three bodies
-- have different pivots. Their loaded centre lines at rest are approximately
-- X = -240, -481 and -19. Only the first faces the launch apron (+Z).
-- The rear crawlers swing as far as Z = -6805. Park #1 and #2 in
-- tandem west of the main crawler (X < -797), #3 beside its tail.
-- The two stops per aisle are the near transfer bay and outer stock bay.
local aisles = {
    {direction= 1, parkX=-720, parkZ=3000, dockX=-750, cargoZ= 3.4, bays={4800, 5960}},
    {direction=-1, parkX=-550, parkZ=2040, dockX=-740, cargoZ= 8.0, bays={2940, 5940}},
    {direction=-1, parkX= 745, parkZ=1250, dockX= 525, cargoZ=-3.0, bays={2760, 5980}},
}
local rearWorking, rearSecured = false, true
local frontBusy, frontSecured = false, true
local liftHeight = 42
local groundHeight = -14
local random, abs, atan = math.random, math.abs, math.atan

-- CargoDown is a sibling, CargoUp rides the forks. Their authored
-- origins differ slightly along the aisle. Swap only after touchdown.
local function setDown(i, x, z, speed)
    local load = TableOfPiecesGroups.ForkLiftCargoUp[i]
    local pallet = TableOfPiecesGroups.ForkLiftCargoDown[i]
    Move(load, z_axis, groundHeight, speed)
    if speed > 0 then WaitForMove(load, z_axis) end
    Move(pallet, x_axis, x, 0)
    Move(pallet, y_axis, z + aisles[i].cargoZ, 0)
    Move(pallet, z_axis, groundHeight, 0)
    Hide(load)
    Show(pallet)
end

local function collect(i)
    local load = TableOfPiecesGroups.ForkLiftCargoUp[i]
    Hide(TableOfPiecesGroups.ForkLiftCargoDown[i])
    Show(load)
    WMove(load, z_axis, liftHeight, 55)
end

local function parkVehicles()
    Move(FireTruckRotator, y_axis, truckParkZ, 0)
    Show(FireTruck)
    if not TableOfPiecesGroups.Forklift then return end
    for i, aisle in ipairs(aisles) do
        local lift = TableOfPiecesGroups.Forklift[i]
        Move(lift, x_axis, aisle.parkX, 0)
        Move(lift, y_axis, aisle.parkZ, 0)
        setDown(i, aisle.parkX, aisle.parkZ, 0)
        Show(lift)
    end
end

function script.Create()
    -- generatepiecesTableAndArrayCode(unitID)
    TableOfPiecesGroups = getPieceTableByNameGroups(false, true)
    for _, id in pairs(TableOfPiecesGroups.VTOL or {}) do vtolPieces[id] = true end
    hideAll(unitID)
    initialSetup()
    parkVehicles()
    StartThread(launchAnimation)
    StartThread(traffic)
end

local function canService(i)
    return (i == 1 or rearWorking) and transit.Safe()
end

local function freightRun(i, bay)
    local aisle = aisles[i]
    local lift = TableOfPiecesGroups.Forklift[i]
    local direction = aisle.direction
    local x = aisle.dockX
    local dock = direction * aisle.bays[bay]
    local approach = dock - direction * 440
    local run = math.min(1650, abs(approach - aisle.parkZ) - 320)
    local bend = aisle.parkZ + direction * run
    local dx = x - aisle.parkX
    local yaw = direction * atan(dx / run)
    local cruise = random(580, 750)

    -- Both axes finish together. Back out along the same track with the
    -- forks facing the pallet, slowing for the last vehicle length.
    local function steer(toX, toZ)
        Turn(lift, y_axis, yaw, 0.8)
        Move(lift, x_axis, toX, abs(dx) * cruise / run)
        WMove(lift, y_axis, toZ, cruise)
        WaitForMove(lift, x_axis)
        Turn(lift, y_axis, 0, 0.8)
    end
    collect(i)
    steer(x, bend)
    if canService(i) then
        WMove(lift, y_axis, approach, cruise)
        if canService(i) then
            WMove(lift, y_axis, dock, 220)
            setDown(i, x, dock, 55)
            WMove(lift, y_axis, approach, 240)
            -- Clear the pallet for servicing. A recall cuts the dwell short.
            local dwell = random(4, 10)
            while dwell > 0 and canService(i) do
                Sleep(1000)
                dwell = dwell - 1
            end
            WMove(lift, y_axis, dock, 180)
            collect(i)
            WMove(lift, y_axis, approach, 240)
        end
    end
    WMove(lift, y_axis, bend, cruise)
    steer(aisle.parkX, aisle.parkZ)
    WaitForTurn(lift, y_axis)
    setDown(i, aisle.parkX, aisle.parkZ, 55)
end

local function frontFreight()
    freightRun(1, random(1, 2))
    frontBusy = false
end

local function rearFreight()
    openDoor(GroundRearDoorN)
    local working = {}
    local function shuttle(i)
        local bay = random(1, 2)
        Sleep(random(300, 2400))
        while canService(i) do
            freightRun(i, bay)
            bay = 3 - bay
            if rearWorking then Sleep(random(800, 2300)) end
        end
        working[i] = false
    end
    for i = 2, 3 do
        working[i] = true
        StartThread(shuttle, i)
    end
    while working[2] or working[3] do Sleep(250) end
    closeDoor(GroundRearDoorN)
    rearSecured = true
end

-- The recovery controller owns the rear gate for this entire circuit.
-- Preserve the two inspection stops. Keep the final arc far enough out
-- that the truck's swept width clears the stacked leaves on the left.
local function fireTruckRound()
    WMove(FireTruckRotator, y_axis, -3000, 500)
    WTurn(FireTruckRotator, y_axis, math.rad(-33), 0.25)
    Sleep(random(1,15) * 1000)
    WTurn(FireTruckRotator, y_axis, math.rad(-133), 0.25)
    Sleep(random(1,15) * 1000)
    WTurn(FireTruckRotator, y_axis, math.rad(-180), 0.25)
    WMove(FireTruckRotator, y_axis, -600, 500)
    WTurn(FireTruckRotator, y_axis, math.rad(-181), 0.25)
    WTurn(FireTruckRotator, y_axis, math.rad(-360), 0.25)
    Turn(FireTruckRotator, y_axis, 0, 0)
    WMove(FireTruckRotator, y_axis, truckParkZ, 500)
end

LoadCrane = piece("LoadCrane")
LoadCraneNight = piece("LoadCraneNight")
LoadCraneDay = piece("LoadCraneDay")
PickUpBoosterDay = piece("PickUpBoosterDay")
PickUpBoosterNight = piece("PickUpBoosterNight")

travelAxis = y_axis
function PrepareUnloadBooster()
    Move(LoadCrane, travelAxis, 1000, 0)
    Hide(PickUpBoosterDay)
    HideRadiancePiece(PickUpBoosterNight)
    Hide(LoadCraneDay)
    ShowRadiancePiece(LoadCraneNight)
    WMove(LoadCrane,travelAxis, 500, 100)
    HideRadiancePiece(LoadCraneNight)
    Show(LoadCraneDay)
    WMove(LoadCrane,travelAxis, 0, 100)
end

function UnloadBooster()
    Show(PickUpBoosterDay)
    WMove(LoadCrane, travelAxis, 500, 100)
    ShowRadiancePiece(LoadCraneNight)
    Hide(LoadCraneDay)
    Hide(PickUpBoosterDay)
    ShowRadiancePiece(PickUpBoosterNight)
    WMove(LoadCrane,travelAxis, 1000, 100)
    Hide(PickUpBoosterDay)
    PrepareUnloadBooster()
end

function lightUpPad(cone, lengthOfTimeMs)
    -- Landing cone now supplies the luminous volume; no repeated light CEG.
    Sleep(lengthOfTimeMs)
end

function showBoosterSmokeRing(nr, LandCone)    
    downAxis = 2
    reset(TableOfPiecesGroups[CrawlerSmokeRingN][nr])
    boosterSmokeRingHeight = 1500
    Move(TableOfPiecesGroups[CrawlerSmokeRingN][nr], downAxis, -boosterSmokeRingHeight, 0)
    Sleep(500)
    ShowRadiancePiece(LandCone)
    Sleep(350)
    ShowRadiancePiece(TableOfPiecesGroups[CrawlerBoosterGasRingN][nr])
    Show(TableOfPiecesGroups[CrawlerBoosterRingN][nr]) 
    Sleep(500)
    val = math.random(42, 80) * randSign()
    Show(TableOfPiecesGroups[CrawlerSmokeRingN][nr])
    Spin(TableOfPiecesGroups[CrawlerSmokeRingN][nr],y_axis, math.rad(val), 0)
    Spin(TableOfPiecesGroups[CrawlerSmokeRingN][nr],x_axis, math.rad(0.5)*randSign(), 0)
    Spin(TableOfPiecesGroups[CrawlerSmokeRingN][nr],z_axis, math.rad(0.5)*randSign(), 0)
    Move(TableOfPiecesGroups[CrawlerSmokeRingN][nr], downAxis,  0, boosterSmokeRingHeight/3.5)
    Sleep(5000)   
    StopSpin(TableOfPiecesGroups[CrawlerSmokeRingN][nr],x_axis, 0)
    Turn(TableOfPiecesGroups[CrawlerSmokeRingN][nr],x_axis , math.rad(0), 0.5)
    Spin(TableOfPiecesGroups[CrawlerSmokeRingN][nr],z_axis, math.rad(0.5)*randSign(), 0)
    Turn(TableOfPiecesGroups[CrawlerSmokeRingN][nr],z_axis , math.rad(0), 0.5)
    Move(TableOfPiecesGroups[CrawlerSmokeRingN][nr], downAxis, -boosterSmokeRingHeight, boosterSmokeRingHeight/5)
    WaitForMoves(TableOfPiecesGroups[CrawlerSmokeRingN][nr])
    Hide(TableOfPiecesGroups[CrawlerSmokeRingN][nr])
    HideRadiancePiece(TableOfPiecesGroups[CrawlerBoosterGasRingN][nr])
    HideRadiancePiece(LandCone)
end

function landBooster(boostNr)
    axis = 2
    local boosterNr = boostNr
    local booster = TableOfPiecesGroups[ReturningBoosterN][boosterNr]
    local boosterRotator = TableOfPiecesGroups[BoosterRotatorN][boosterNr]
    StartThread(PrepareUnloadBooster)
    WMove(booster, axis, upDistance , 0)
    WTurn(boosterRotator,1, math.rad(-15),0)
    Turn(boosterRotator, 1, math.rad(0),0.0125)
    Show(booster)
    for i=0, math.pi*0.5, 0.1 do
        val = math.sin(i)
        target  = upDistance + val * (64000-upDistance)
        WMove(booster, axis, target ,  math.max(1000,(1- val)*6000))
    end
 
    local LandCone = TableOfPiecesGroups["LandCone"][boosterNr]
    local plums = getPlum(boosterNr)
    -- Burn throughout descent. The local renderer bends the jets at the pad.
    landingFlames.Start(boosterNr, plums, LandCone)
   
    for i = upDistance, 2000, -2000 do
        Move(booster, axis, i, 6000)
        Sleep(1)
        WaitForMoves(booster)
        if i <= 4000 then
            showT(plums)
        end
    end
    StartThread(lightUpPad, LandCone, 6000)
   
    val =math.random(300,500)
    Spin(TableOfPiecesGroups[CrawlerBoosterRingN][boosterNr], y_axis, math.rad(val)*randSign(), 0)
    Spin(TableOfPiecesGroups[CrawlerBoosterGasRingN][boosterNr], y_axis, math.rad(690), 0)

    Turn(booster, x_axis, math.rad(0), 0.5)
    Turn(booster, y_axis, math.rad(0), 3)
    Turn(boosterRotator, x_axis, math.rad(0),5)

    StartThread(showBoosterSmokeRing, boostNr, LandCone)

    for i= 2000, 0, -10 do
        WMove(booster, axis, i, math.max(i*3, 1200))
        spinVal = math.random(40, 120)*randSign()
        Spin(LandCone, y_axis, math.rad(spinVal))
        for k=1, #plums do
            Move(plums[k], y_axis, math.random(-20,20), 0)
        end
        spinVal = math.random(40, 120)*randSign()
      
 
        if maRa() then
           rot = math.random(0,1)*180
           Turn(TableOfPiecesGroups[CrawlerBoosterRingN][boosterNr], x_axis, math.rad(rot),0)
        end
       turnT(plums, y_axis, math.rad(spinVal))
       spinT(plums, y_axis, math.rad(spinVal))
       spinVal = math.random(40, 120)*randSign()
       Spin(LandCone, y_axis, math.rad(spinVal))
    end  
   

    landingFlames.Stop(boosterNr)
    HideRadiancePiece(TableOfPiecesGroups[CrawlerBoosterGasRingN][boosterNr])
    
    assert(plums)
    hideT(plums)
    HideRadiancePiece(LandCone)
    Hide(booster)
    Show(TableOfPiecesGroups[LandedBoosterN][boosterNr])

    Hide(TableOfPiecesGroups[CrawlerBoosterRingN][boosterNr])
    resttime = (boosterNr-1)*15000
    Sleep(resttime)
    assert(TableOfPiecesGroups[LandedBoosterN])
    boosterArrivedTravelIntoHangar(boosterNr)
end

function script.Killed(recentDamage, _)
    transit.Shutdown()
    SetRadiancePiece(Rocket, false)
    coldVapor.Shutdown()
    cloudPieces.Shutdown()
    launchFlame.Shutdown()
    landingFlames.Shutdown()
    return 1
end

ArenaSmoke = piece("ArenaSmoke")
function plattFormFireBloom()
    ShowRadiancePiece(LaunchCone)
    Move(fireCloud, y_axis, -250, 0)
    ShowRadiancePiece(fireCloud)
    Move(fireCloud, y_axis, 3000, 1200)

    while launchState == "launching"  do
        
        rVal = math.random(300,950) *randSign()
        Spin(fireCloud, y_axis, math.rad(rVal), 0)
        rVal = math.random(50,150) *randSign()
        Spin(LaunchCone, y_axis, math.rad(rVal), 0)
        shift =  360 / 5
        for i = 1, 5 do
            rotator = TableOfPiecesGroups["FireFlowerRotator"][i]
            cycle = TableOfPiecesGroups["FireFlower"][i]
            randoVal= math.random(-15,15)
            turnVal = shift*i + randoVal
            Turn(rotator, z_axis, math.rad(turnVal), 9000)
            Spin(cycle,z_axis, math.rad(1800), 1200)
            ShowRadiancePiece(cycle)
        end       
        Sleep(800)
        stopSpinT(TableOfPiecesGroups["FireFlower"], z_axis)
        resetT(TableOfPiecesGroups["FireFlower"])
    end
    HideRadiancePieces(TableOfPiecesGroups["FireFlower"])
end

function plattformFireBloomCleanup()
    foreach(
        TableOfPiecesGroups["FireFlower"],
        function(id)
            HideRadiancePiece(id)
            StopSpin(id, x_axis, 0)
        end
    )
    HideRadiancePiece(LaunchCone)
    HideRadiancePiece(fireCloud)
    HideRadiancePiece(GroundHeatedGasRing1)
    HideRadiancePiece(GroundHeatedGasRing2)
    HideRadiancePieces(TableOfPiecesGroups["FireFlower"])
    hideT(TableOfPiecesGroups["FireFlowerRotator"])
end


function liftRocketShowStage(distanceUp, timeUp, cloud, spinValue, startValue)
    ShowRadiancePiece(cloud)
    Spin(cloud, y_axis, math.rad(spinValue), startValue)
    mSyncIn(Rocket, 0, distanceUp, 0, timeUp)
    WaitForMoves(Rocket)
end


function spinUpTurbine()
    Move(ArenaSmoke, y_axis, -900, 0)
    Show(ArenaSmoke)
    Move(ArenaSmoke, y_axis, 0, 25)
    Spin(turbine, y_axis, math.rad(42), 0.1)
    Show(turbineCold)
    Sleep(4000)
    ShowRadiancePiece(turbineHot)
    Hide(turbineCold)
    

end

function driveOutMainStage()
    rearWorking, rearSecured = true, false
    StartThread(rearFreight)
    Show(CrawlerMain)
    Show(RocketCrawler)
    frontSecured = false
    openDoor(GroundFrontDoorN)
    WMove(CrawlerMain, x_axis, -6825, 6825 / 30.0)
    if canService(1) then
        frontBusy = true
        StartThread(frontFreight)
    end
end

function driveBackCrawler()
    while frontBusy do Sleep(250) end
    WMove(CrawlerMain, x_axis, 0, 6825 / 30.0)
    closeDoor(GroundFrontDoorN)
    frontSecured = true
end

function ShowRocket()
    Show(MainStage)
    Show(MainStageRocket)
    showT(TableOfPiecesGroups[BoosterN])
    coldVapor.Start(MainStageRocket)
end
crawlerRocketPosY = -63.17
RocketOnPlatformPos = 0
CraneOutOfTheWayPos = 25
function openClaw()
    Turn(TableOfPiecesGroups[CraneHeadClawN][1], y_axis, math.rad(65), 5)
    Turn(TableOfPiecesGroups[CraneHeadClawN][2], y_axis, math.rad(-65), 5)
    Turn(TableOfPiecesGroups[CraneHeadClawN][3], y_axis, math.rad(65), 5)
    Turn(TableOfPiecesGroups[CraneHeadClawN][4], y_axis, math.rad(-65), 5)
    WaitForTurnT(TableOfPiecesGroups[CraneHeadClawN])
end

function closeClaw()
    Turn(TableOfPiecesGroups[CraneHeadClawN][1], y_axis, math.rad(0), 1)
    Turn(TableOfPiecesGroups[CraneHeadClawN][2], y_axis, math.rad(0), 1)
    Turn(TableOfPiecesGroups[CraneHeadClawN][3], y_axis, math.rad(0), 1)
    Turn(TableOfPiecesGroups[CraneHeadClawN][4], y_axis, math.rad(0), 1)
    WaitForTurnT(TableOfPiecesGroups[CraneHeadClawN])
end
rocketCraneBaseSpeed= 200
function craneLoadToPlatform()
    openClaw()
    WTurn(CraneHead, y_axis, math.rad(crawlerRocketPosY), 0.1)
    closeClaw()
    Hide(RocketCrawler)
    Show(CraneRocket)

    StartThread(driveBackCrawler)
    WTurn(CraneHead, y_axis, math.rad(RocketOnPlatformPos), 0.1)
    Hide(CraneRocket)
    ShowRocket()
    openClaw()

    -- Once the stage is seated and released, both cranes and the fuel arms
    -- can work independently. Keep the empty claw straight until it clears.
    rearWorking = false
    turnFuelTowers(0, 5)
    local towerClear = false
    StartThread(function()
        WMove(RocketCraneBase, z_axis, -4500, rocketCraneBaseSpeed)
        WTurn(CraneHead, y_axis, math.rad(crawlerRocketPosY), 0.1)
        towerClear = true
    end)
    deployCapsule()

    -- Stay connected until the capsule crane, tower and ground crews are clear.
    while not towerClear or not frontSecured or not rearSecured do Sleep(250) end
    turnFuelTowers(foldedAngle, 5)
    WaitForTurnT(TableOfPiecesGroups.FuelCrane)
    WaitForTurnT(TableOfPiecesGroups.FuelCraneHead)
end

function deployCapsule()
    Show(CraneCapsule)
    WMove(CapsuleCrane, x_axis, 0, 5000 / 30)
    Hide(CraneCapsule)
    Show(CapsuleRocket)
    WMove(CapsuleCrane, x_axis, -5000, 5000 / 10)
end

function RandomRocketPlumage()
    if maRa() then
        return RocketPlumeN
    else
        return RocketPlumeAN
    end
end

function getRandomizedPlumageTable()
    Plumage = {}
    for i=1, 5 do
        Plumage[i] = TableOfPiecesGroups[RandomRocketPlumage()][i]
    end
    return Plumage
end

--thrusterCloud
launchState = "prepareForLaunch"
rocketPlumage = RocketPlumeN
local GameConfig = getGameConfig()
upDistance = 58000
function launchAnimation()
    StartThread(vtolLoop)
    while true do
        while transit.Safe() do
            local plumageTable = getRandomizedPlumageTable()
            --echo("driveOutMainStage")
            driveOutMainStage()
            craneLoadToPlatform()
            -- Preparation may outlast the peace. Hold the cold rocket here;
            -- once ignition starts, completing the ascent is safer than aborting.
            while not transit.Safe() do Sleep(1000) end
            --echoEnter("showHotColdTurbine")
            launchState = "launching"
            coldVapor.Stop()
            launchFlame.Start(RocketFusionPlume, LaunchCone)
            ShowRadiancePiece(RocketFusionPlume)
            StartThread(spinUpTurbine)
            --Inginition
            -- plattform firebloom
            Spring.PlaySoundFile("sounds/launcher/start"..math.random(1,2)..".ogg", 1.0)
            StartThread(plattFormFireBloom)
            --Trusters
            --assert(TableOfPiecesGroups[RocketThrustPillarN])
            showT(TableOfPiecesGroups[RocketThrustPillarN])
            foreach(
                TableOfPiecesGroups[RocketThrustPillarN],
                function(id)
                    val = math.random(-50, 50)
                    Spin(id, y_axis, math.rad(val), 50)
                end
            )
            
            destroyUnitsNearby()        

            ShowRadiancePiece(GroundHeatedGasRing1)
            Spin(GroundHeatedGasRing1,y_axis,math.rad(66),0)
            ShowRadiancePiece(GroundHeatedGasRing2)
            Spin(GroundHeatedGasRing2,y_axis,math.rad(66)*randSign(),0)
            destroyUnitsNearby()

            --Lift rocket (rocket is slow and becomes faster)
            liftRocketShowStage(3000, 1500, plumageTable[1], math.random(35, 45)*randSign(), 13)
            --Lift rocket
            liftRocketShowStage(12000, 2000, plumageTable[2], math.random(20, 30)*randSign(), 11)
            -- Stage2 smoke Spin
            --Lift Rocket
            -- Stage2 smoke Spin
            --Lift Rocket
            liftRocketShowStage(18000, 2000, plumageTable[3], math.random(10, 20)*randSign(), 5)
            -- Stage3 smoke Spin
            --Lift Rocket
            plattformFireBloomCleanup()
            liftRocketShowStage(32000, 2000, plumageTable[4], math.random(5, 15)*randSign(), 3)
            liftRocketShowStage(upDistance, 2000, plumageTable[5], math.random(3, 8)*randSign(), 1)
            -- Stage4 smoke Spin
            -- Decoupling thrusters
            destroyUnitsNearby()

            StartThread(BoostersReturning)
            -- Keep the parent Rocket fixed until its flying main stage is gone.
            -- cloudFallingDown lowers that parent and used to drag the ship too.
            WMove(MainStage, y_axis, 92000, 16000)
            HideRocket()
            launchState = "recovery"

            -- Launch plume cools only after the rocket reaches its final altitude.
            StartThread(cloudFallingDown, 
                TableOfPiecesGroups["RocketScience"], 
                plumageTable, 
                TableOfPiecesGroups["RocketPlumeB"] )
            -- Preserve the recovery pause with the rocket already hidden.
            Sleep(9000)
--            echo("launch complete waiting for return")
            --Moving CrawlerMain back to reassembly
      
            WMove(RocketCraneBase, z_axis, 0, rocketCraneBaseSpeed)
            WTurn(CraneHead, y_axis, math.rad(crawlerRocketPosY), 0.1)
            -- Keep the original minimum recovery time, but wait for the last
            -- crawler, not just the first touchdown. No closure during a lap.
            Sleep(90000)
            while not recoveryClear() do Sleep(250) end
            fireTruckRound()
            closeDoor(GroundRearDoorN)
            launchState = "prepareForLaunch"

            initialSetup()
            parkVehicles()
        end
        Sleep(1000)
    end
end

function vtolLoop()
    local fly = include('lib_spaceport_vtol_flight.lua')(unitID)
    local landed, busy, readyAt = {}, {}, {}
    local active = 0
    vtolTrafficStarted = true
    local function flight(id)
        -- Recheck inside the worker: a queued thread must not lift off after
        -- the rocket controller has switched to its launch phase.
        if launchState == "launching" then
            busy[id], active = nil, active-1
            return
        end
        local departing = landed[id] == true
        if not departing and not transit.Safe() then
            busy[id], active = nil, active-1
            return
        end
        local completed = fly(id,departing,function() return not transit.Safe() end)
        landed[id] = completed ~= false and not departing
        readyAt[id] = Spring.GetGameFrame()+30*math.random(12,25)
        busy[id], active = nil, active-1
    end
    while true do
        while launchState == "prepareForLaunch" or launchState == "recovery" do
            local _, id = randDict(TableOfPiecesGroups.VTOL)
            if id and (landed[id] or transit.Safe()) and not busy[id] and active < 2
                and Spring.GetGameFrame() >= (readyAt[id] or 0) then
                busy[id], active = true, active+1
                StartThread(flight,id)
            end
            Sleep(math.random(4000,8000))
        end
        Sleep(1000)
    end
end

function showBubbleSmoke()
    for i =  1, #TableOfPiecesGroups["SmokeBubble"] do
        smokeRotator = TableOfPiecesGroups["SmokeBubbleRotator"][i]
        smokeBubble = TableOfPiecesGroups["SmokeBubble"][i]
        spinRand(smokeBubble, -90, 90, 12)
        spinRand(smokeRotator, -90, 90, 12)
        Show (smokeBubble)
    end
end

function resetSmokeBubbles()
    hideT(TableOfPiecesGroups["SmokeBubble"])
    resetT(TableOfPiecesGroups["SmokeBubble"])
    resetT(TableOfPiecesGroups["SmokeBubbleRotator"])
end

function cloudFallingDown(cloudMovers, cloudGoingUp, cloudCoolingDown)
    --showBubbleSmoke()
    showT(cloudGoingUp)
    HideRadiancePieces(TableOfPiecesGroups["FireFlower"])
    Move(Rocket,y_axis, 0, 100)
    for i =  1, #cloudMovers do
        HideRadiancePiece(cloudGoingUp[i])
        ShowRadiancePiece(cloudCoolingDown[i])
        if cloudMovers[i+1] then
            Move(cloudMovers[i+1], y_axis, i*4500, 4500)
        end
        -- Keep the cooling cloud attached during the intended suction descent.
        WMove(cloudMovers[i], y_axis, -i*4500, 5500)
        HideRadiancePiece(cloudCoolingDown[i])
    end
    HideRadiancePieces(cloudCoolingDown)
    --resetSmokeBubbles()
    -- Arena smoke follows its piece underground before the final Hide below.
    Move(ArenaSmoke, y_axis, -2900, 290)
    Sleep(4000)
    HideRadiancePiece(turbineHot)
    Show(turbineCold)
    StopSpin(turbine, y_axis, 0.0001)
    Sleep(9000)
    Hide(ArenaSmoke)
    Turn(turbine, y_axis, 0, 3)
end


function HideRocket()
    coldVapor.Stop()
    launchFlame.Stop()
    HideRadiancePiece(RocketFusionPlume)
    Hide(MainStage)
    Hide(CapsuleRocket)
    Hide(MainStageRocket)
end


trafficCounter = 0

function trafficRun(index)
    if maRa() then return end
    trafficCounter = trafficCounter +1
    runner = nil
    turnSign= -1
    if maRa() then
        runner = TableOfPiecesGroups["ClockWise"][index]
    else
        turnSign= 1
        runner = TableOfPiecesGroups["CounterClockWise"][index]
    end
    Show(runner)
    speed= 1/index

    firstPart = math.random(140, 179) * turnSign
    WTurn(runner, y_axis, math.rad(firstPart), speed)
    if maRa() then Sleep(3000) end
    secondPart = math.random(180, 290) * turnSign
    WTurn(runner, y_axis, math.rad(secondPart), speed)
    if maRa() then Sleep(3000) end
    target = 360 * turnSign
    WTurn(runner, y_axis, math.rad(target), speed)
    Hide(runner)
    reset(runner)
    trafficCounter = trafficCounter-1
end

function traffic()
    while true do
        while launchState ~= "launching" do
            for i=1,4 do
                trafficRun(i)
                if launchState == "launching" then break end
            end
            Sleep(100)
        end

        Sleep(1000)
    end
end


local wreckageTypeTable = getScrapheapTypeTable(UnitDefs)
local spGetUnitDefID = Spring.GetUnitDefID

function destroyUnitsNearby()
    local honeypotDefID = UnitDefNames.icon_honeypot.id
    foreach(getAllNearUnit(unitID, 350),
            function(id)
                if id ~= unitID then
                    local defID = spGetUnitDefID(id)
                    if defID ~= honeypotDefID and not wreckageTypeTable[defID] then
                        destroyUnitConditional(id, false, true)
                    end
                end
            end
            )
end
