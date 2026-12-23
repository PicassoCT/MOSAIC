include "createCorpse.lua"
include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"
include "lib_mosaic.lua"
include "lib_radiance_emitters.lua"
local scramjetFlames = include('lib_airport_scramjet_flames.lua')(unitID)
local planeContrails = include('lib_airport_contrails.lua')(unitID)
local flyFerry = include('lib_airport_ferry_flight.lua')(unitID)
local departureDamage = include('lib_airport_departure_damage.lua')(unitID)
local transit = include('lib_civilian_crisis.lua')(unitID)
local ferryLanded = {}
local activePlane
local flaplessPlaneVariants = {[piece('MainBirdBody004')] = true}

local TablesOfPiecesGroups = {}
Airport = piece "Airport"
statusTable = {}

JourneyPoint = piece "JourneyPoint"
PlanePositionTurnAxis = 3
PlanePositionMoveAxis = 2
directionToGo = math.random(0, 360)
SIG_PLANE = 1
boolCircling = false
boolCirclingDone = false
distanceUp = 45000
ferryFreeTable = {}
ferryTurnAxis = 3
gaiaTeamID = Spring.GetGaiaTeamID()
local isScramJetT = {}
function script.HitByWeapon(x, z, weaponDefID, damage)
    transit.Hit(weaponDefID, damage)
    return departureDamage.Hit(weaponDefID, damage)
end

function resetFerrysScramJet()
    for i=1, #TablesOfPiecesGroups["Shuttle"] do
        isScramJetT[i] = randChance(25)
        scramJetsPresent[i] = false
        if isScramJetT[i] then
            scramJetsPresent[i] = maRa() 
            if scramJetsPresent[i] then
                ShowScramJet(i)
            else
                HideScramJet(i)
            end
        end
    end        
end

function script.Create()
    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
    resetFerrysScramJet()
    setup()
    StartThread(comingAndGoing)
    StartThread(scramJetComingAndGoing)
    StartThread(advertisingBlimp)
end

function playDepartureGong(offset)
    hours, minutes, seconds, percent = getDayTime()     
    if percent % 0.25 < 0.1 and not isNight() then
        maphash = getMapHash(6) + 1
        name = "sounds/objective/airport_departure"..maphash..".ogg"
        StartThread(PlaySoundByUnitDefID, unitDefID, name , 0.1, maphash*1000, 1)
    end
end

function playAircraftSounds()
    if not isNight() then
        StartThread(PlaySoundByUnitDefID, unitDefID, "sounds/objective/airport_arrivaldeparture.ogg", 0.1, 120000, 1)
    end
end

function advertisingBlimp()
    ax,az = math.ceil(Game.mapSizeX/2) , math.ceil(Game.mapSizeZ/2)
    ay = Spring.GetGroundHeight(ax,az)
    Sleep(100)
    while not transit.Safe() do Sleep(1000) end
    blimpID = createUnitAtUnit(gaiaTeamID, "advertising_blimp", unitID, 0, 50, 0, 0)
    Spring.AddUnitImpulse(blimpID, math.random(5,15)*-3.0, 10, math.random(5,15)*-3.0)
    Sleep(100)

    while true do
        if transit.Safe() and doesUnitExistAlive(blimpID) == false then
            blimpID = createUnitAtUnit(gaiaTeamID, "advertising_blimp", unitID, 0, 50, 0, 0)
            Spring.AddUnitImpulse(blimpID, math.random(5,15)*-3, 10, math.random(5,15)*-3)
            Spring.GiveOrderToUnit(blimpID, CMD.PATROL, { ax , ay, az }, {})                 
        end
        Sleep(1000)
    end
end

-- Move offsets and speeds are in the parent's axes. The main carrier and
-- all ten parking rotators share one scale. Thrusters inherit the jet scale.
-- Only sample these rigid transforms at setup, before any flight starts.
local aircraftScale, thrusterScale
local function motionScale(parent, authoredScale)
    local x, y, z = Spring.GetUnitPieceMatrix(unitID, parent)
    local ratio = authoredScale / math.sqrt(x*x + y*y + z*z)
    if math.abs(ratio - 1) < 0.00001 then return 1 end
    return ratio
end

local function moveAircraft(command, aircraft, axis, distance, speed)
    return command(aircraft, axis, distance * aircraftScale, speed * aircraftScale)
end

function setup()
    hideAll(unitID)
    Show(Airport)
    showT(TablesOfPiecesGroups["Gateway"])
    PlanePosition = TablesOfPiecesGroups["SwingCenter"][2]
    aircraftScale = motionScale(JourneyPoint, 0.0254)
    thrusterScale = motionScale(TablesOfPiecesGroups.ScramJet[1], 0.491558072)
    StartThread(blink)
    for i = 1, #TablesOfPiecesGroups["Shuttle"] do
        if isScramJetT[i] == false then
            if TablesOfPiecesGroups["Shuttle"][i]  then
                if maRa() == true then
                    statusTable[TablesOfPiecesGroups["Shuttle"][i]] = "landed"
                    ferryLanded[i] = true
                    Show(TablesOfPiecesGroups["Shuttle"][i])
                    Show(TablesOfPiecesGroups["Engine"][i])
                else
                    statusTable[TablesOfPiecesGroups["Shuttle"][i]] = "docked"
                end
            end
        end
    end

    for i = 1, #TablesOfPiecesGroups["AirCar"] do
        StartThread(
            vtolLoop,
            unitID,
            TablesOfPiecesGroups["AirCar"][i],
            math.random(5, 10) * 15 * 1000,
            math.random(10, 30) * 15 * 10000
            )
    end
end

function cturnT(t, axis, degs, speed, boolInstantUpdate, boolWait)
    if boolInstantUpdate then
        for i = 1, #t, 1 do
            if t[i] then
                Turn(t[i], axis, math.rad(degs), 0, true)
            end
        end
        return
    end

    if not speed or speed == 0 then
        for i = 1, #t, 1 do
            if t[i] then
                Turn(t[i], axis, math.rad(degs), 0)
            end
        end
    else
        for i = 1, #t, 1 do
            Turn(t[i], axis, math.rad(degs), speed)
        end
        if boolWait then
            for i = 1, #t, 1 do
                if t[i] then
                    WaitForTurn(t[i], axis)
                end
            end
        end
    end
    return
end

function blink()
    ShowRadiancePieces(TablesOfPiecesGroups["SwitchLight"])
    upaxis = 1
    while true do
        upaxis = (upaxis % 3 + 1)
        cturnT(TablesOfPiecesGroups["SwitchLight"], upaxis, 180, 0)
        Sleep(2500)
        cturnT(TablesOfPiecesGroups["SwitchLight"], upaxis, 0, 0)
        Sleep(2500)
    end
end


function comingAndGoing()
    while true do
        if transit.Safe() and not GG.AirPortSemaphore then
            GG.AirPortSemaphore = unitID
            Sleep(3000)
            if arrival() then
                for i = 1, 2 do
                    if transit.Safe() then
                        local touchDownTime = math.random(8, 18)
                        StartThread(ferryGoDown, math.random(1, #TablesOfPiecesGroups["Shuttle"]), touchDownTime * 1000)
                    end
                end
                ferryingGoods()
                departure()
            end
            if GG.AirPortSemaphore == unitID then GG.AirPortSemaphore = nil end
        elseif not transit.Safe() then
            for i=1,#TablesOfPiecesGroups.Shuttle do
                if ferryLanded[i] then StartThread(ferryGoUp,i,8000) end
            end
        end
        Sleep(5000)
    end
end

function scramJetComingAndGoing()
    while true do
        if GG.AirPortSemaphore ~= unitID or not transit.Safe() then
            arrivingDepartingScramJets()
        end
        Sleep(5000)
    end
end

function showOne(T, bNotDelayd)
    if not T then
        return
    end
    dice = math.random(1, count(T))
    c = 0
    for k, v in pairs(T) do
        if k and v then
            c = c + 1
        end
        if c == dice then
            Show(v)
            return v
        end
    end
end


function arrival()
    if not transit.Safe() then return false end
    resetT(TablesOfPiecesGroups["SwingCenter"], 0)
    directionToGo = math.random(0, 360)
    Turn(JourneyPoint, PlanePositionTurnAxis, math.rad(directionToGo), 0)
    moveAircraft(Move, PlanePosition, PlanePositionMoveAxis, -150000, 0)
    showPlane()
    if not moveAircraft(transit.MoveWhileSafe, PlanePosition, PlanePositionMoveAxis, 0, 15000) then
        moveAircraft(WMove, PlanePosition, PlanePositionMoveAxis, 150000, 15000)
        hidePlane()
        return false
    end
    return true
end

function arrivingDepartingScramJets()
    while GG.AirPortSemaphore ~= unitID or not transit.Safe() do
      for i = 1,  #TablesOfPiecesGroups["Shuttle"] do
            if isScramJetT[i] then
                if scramJetsPresent[i] == false and transit.Safe() then
                    ScramJetArrival(i)
                elseif scramJetsPresent[i] then
                    ScramJetDeparture(i)
                end
                Sleep(2000)
            end
        end
        transit.Delay(60000)
        if not transit.Safe() then Sleep(1000) end
    end
end

    dockedShuttleCount = 6
function turnPlaneAround()
    Signal(SIG_PLANE)
    SetSignalMask(SIG_PLANE)
    boolCircling = true
    StartThread(PlaneLights)
    boolCirclingDone = false
    dockedShuttleCount = 6
    while boolCircling == true do
         ferryGoRound = math.random(3, 5)
         ferryGoDownCount = math.random(3, 5)
         dockedShuttleCount = dockedShuttleCount + ferryGoRound - ferryGoDownCount
        if maRa() == true then
            Turn(TailStrike, 3, math.rad(15), 1)
            Turn(RightWing, 3, math.rad(15), 1)
            Turn(LeftWing, 3, math.rad(15), 1)
            WTurn(TablesOfPiecesGroups["SwingCenter"][1], PlanePositionTurnAxis, math.rad(-179), 0.11)
            WTurn(TablesOfPiecesGroups["SwingCenter"][1], PlanePositionTurnAxis, math.rad(-181), 0.11)
            playDepartureGong()
            WTurn(TablesOfPiecesGroups["SwingCenter"][1], PlanePositionTurnAxis, math.rad(-300), 0.11)
            playDepartureGong(1)
            playAircraftSounds()
           
            degShare = 50 / ferryGoRound
            for i = 1, ferryGoRound do
                local timeToArrivalMS = math.rad((ferryGoRound - i + 1) * degShare) / 0.1 * 1000
                StartThread(ferryGoUp, math.random(1, #TablesOfPiecesGroups["Shuttle"]), timeToArrivalMS)
                WTurn(TablesOfPiecesGroups["SwingCenter"][1], PlanePositionTurnAxis, math.rad(-300 - i * degShare), 0.1)
            end
            WTurn(TablesOfPiecesGroups["SwingCenter"][1], PlanePositionTurnAxis, math.rad(-360), 0.11)
           
            for i = 1, ferryGoDownCount do
                touchDownTime = math.random(8, 18)
                StartThread(ferryGoDown, math.random(1, #TablesOfPiecesGroups["Shuttle"]), touchDownTime * 1000)
            end
            Turn(TablesOfPiecesGroups["SwingCenter"][1], PlanePositionTurnAxis, math.rad(0), 0)
        else
            Turn(TailStrike, 3, math.rad(-15), 1)
            Turn(RightWing, 3, math.rad(-15), 1)
            Turn(LeftWing, 3, math.rad(-15), 1)
            WTurn(TablesOfPiecesGroups["SwingCenter"][2], PlanePositionTurnAxis, math.rad(179), 0.1)
            WTurn(TablesOfPiecesGroups["SwingCenter"][2], PlanePositionTurnAxis, math.rad(181), 0.1)
            playDepartureGong()
            WTurn(TablesOfPiecesGroups["SwingCenter"][2], PlanePositionTurnAxis, math.rad(300), 0.1)
            playDepartureGong(1)
            playAircraftSounds()
            degShare = 50 / ferryGoRound
            for i = 1, ferryGoRound do
                local timeToArrivalMS = math.rad((ferryGoRound - i + 1) * degShare) / 0.1 * 1000
                StartThread(ferryGoUp, math.random(1, #TablesOfPiecesGroups["Shuttle"]), timeToArrivalMS)
                WTurn(TablesOfPiecesGroups["SwingCenter"][2], PlanePositionTurnAxis, math.rad(310 + i * degShare), 0.1)
            end

            WTurn(TablesOfPiecesGroups["SwingCenter"][2], PlanePositionTurnAxis, math.rad(360), 0.1)
            for i = 1, ferryGoDownCount do
                touchDownTime = math.random(8, 18)
                StartThread(ferryGoDown, math.random(1, #TablesOfPiecesGroups["Shuttle"]), touchDownTime * 1000)
            end
            Turn(TablesOfPiecesGroups["SwingCenter"][2], PlanePositionTurnAxis, math.rad(0), 0)
        end
        Sleep(1)
    end
    carrierDepart()
end

function carrierDepart()
    local wreckage = {activePlane}
    if activePlane and not flaplessPlaneVariants[activePlane] then
        wreckage[#wreckage+1],wreckage[#wreckage+2],wreckage[#wreckage+3] = RightWing,LeftWing,TailStrike
    end
    local flight = departureDamage.Begin(wreckage, hidePlane)
    moveAircraft(WMove, PlanePosition, PlanePositionMoveAxis, 150000, 15000)
    if not departureDamage.Lost(flight) then
        moveAircraft(WMove, PlanePosition, PlanePositionMoveAxis, 450000, 25000)
    end
    departureDamage.Finish(flight)
    hidePlane()
    boolCirclingDone = true
end
RightWing = piece ("RightWing")
LeftWing = piece("LeftWing")
TailStrike = piece("TailStrike")

function hidePlane()
    activePlane = nil
    planeContrails.Stop()
    hideT(TablesOfPiecesGroups["MainBirdBody"])
    Hide(RightWing)
    Hide(LeftWing)
    Hide(TailStrike)
    hideT(TablesOfPiecesGroups.SignalLightOn)
    hideT(TablesOfPiecesGroups.SignalLightOff)
    SetObjectiveGlowSlot("airport_navigation")
end

function showPlane()
    hidePlane()
    activePlane = showOne(TablesOfPiecesGroups["MainBirdBody"])
    if activePlane and not flaplessPlaneVariants[activePlane] then
        Show(RightWing)
        Show(LeftWing)
        Show(TailStrike)
        planeContrails.Start(LeftWing, RightWing, TablesOfPiecesGroups["MainBirdBody"][1])
    end
end

function ferryGoUp(selectedFerryNr, times)
    local ferry = TablesOfPiecesGroups["Shuttle"][selectedFerryNr]
    local engine = TablesOfPiecesGroups["Engine"][selectedFerryNr]
    if isScramJetT[selectedFerryNr] then
        Hide(ferry)
        Hide(engine)
        return
    end   

    if not activePlane and transit.Safe() then return end
    local hull = activePlane
    if not ferryFreeTable[selectedFerryNr] then
        ferryFreeTable[selectedFerryNr] = false
    end
    if ferryFreeTable[selectedFerryNr] == true then
        return
    end
    ferryFreeTable[selectedFerryNr] = true
    ferryLanded[selectedFerryNr] = false
    local awayValue = math.random(15,45)*randSign()

    local ferry = TablesOfPiecesGroups["Shuttle"][selectedFerryNr]
    local engine = TablesOfPiecesGroups["Engine"][selectedFerryNr]
    reset(ferry)
    Show(ferry)
    Show(engine)
    WTurn(TablesOfPiecesGroups["Gateway"][selectedFerryNr],y_axis, math.rad(awayValue), 5)
    local val = math.random(-5, 5)
    Turn(engine, x_axis, math.rad(val), 0.125)
    local flight = departureDamage.Begin({ferry,engine}, function()
        Hide(ferry)
        Hide(engine)
    end)
    flyFerry(ferry, engine, hull, TablesOfPiecesGroups["MainBirdBody"][1], times, true, selectedFerryNr,
        nil, function() return departureDamage.Lost(flight) end)
    departureDamage.Finish(flight)
    val = math.random(-5, 5)
    Turn(engine, x_axis, math.rad(val), 0.125)

    Hide(ferry)
    Hide(engine)
    ferryFreeTable[selectedFerryNr] = false
end


ferryUpAxis = 2


function ferryGoDown(selectedFerryNr, times)
    if not transit.Safe() then return end
    local ferry = TablesOfPiecesGroups["Shuttle"][selectedFerryNr]
    local engine = TablesOfPiecesGroups["Engine"][selectedFerryNr]
    if isScramJetT[selectedFerryNr] then
        Hide(ferry)
        Hide(engine)
        return
    end   

    if not activePlane then return end
    local hull = activePlane
    if not ferryFreeTable[selectedFerryNr] then
        ferryFreeTable[selectedFerryNr] = false
    end
    if ferryFreeTable[selectedFerryNr] == true then
        return
    end
    ferryFreeTable[selectedFerryNr] = true
    Sleep(selectedFerryNr * 50)
    if not transit.Safe() then ferryFreeTable[selectedFerryNr]=false;return end

    Hide(ferry)
    Hide(engine)
    reset(ferry)
    local variation = {yaw=math.random(-45, 45)}
    local val = math.random(-5, 5)
    Turn(engine, x_axis, math.rad(val), 0)
    variation.side = math.random(250, 750)*randSign()/750
    variation.trail = math.random(250, 750)*randSign()/750
    val = math.random(-5, 5)
    Turn(engine, x_axis, math.rad(val), 0.125)
    local landed = flyFerry(ferry, engine, hull, TablesOfPiecesGroups["MainBirdBody"][1], times, false, selectedFerryNr, variation,
        function() return not transit.Safe() end)
    if landed == false then ferryFreeTable[selectedFerryNr]=false;return end
    ferryLanded[selectedFerryNr] = true
    val = math.random(-5, 5)
    Turn(engine, x_axis, math.rad(val), 0.125)
    WaitForMoves(ferry)
    Turn(engine, x_axis, math.rad(0), 0.125)
    WTurn(TablesOfPiecesGroups["Gateway"][selectedFerryNr], y_axis, math.rad(0), 5)

    ferryFreeTable[selectedFerryNr] = false
end

function ferryingGoods()
    StartThread(turnPlaneAround)
    ferryGoRound = math.random(3, 10)
    transit.Delay(60 * 3 * 1000)
end


local travelForwardAxis = 2
local travelUpwardAxis = 3
local rotatorAxis= 3

local travelSpeed = 60.0
local vtolSpeed  = 3.0
local vtolFactor = 2.0
local distFactor = 1.0
local slowTurnVTol = 0.125

function HideScramJet(nr)
    scramjetFlames.Stop(nr)
    local Jet = TablesOfPiecesGroups["ScramJet"][nr]
    local Gear = TablesOfPiecesGroups["ScramJetGear"][nr]
     Hide(Jet)
    Hide(Gear)
end

function ShowScramJet(nr)
    local Jet = TablesOfPiecesGroups["ScramJet"][nr]
    local Gear = TablesOfPiecesGroups["ScramJetGear"][nr]
    Show(Jet)
    Show(Gear)
end

thrusterPieceTable = {}
local function scramjetThruster(nr)
    if not thrusterPieceTable[nr] then thrusterPieceTable[nr]=piece('ScramJet'..nr..'Thrust') end
    return thrusterPieceTable[nr]
end

travelAltitude = math.random(3, 5) * 3000
arrivalSoundPath = "sounds/objective/airport_scramjetArriving.ogg"
function ScramJetArrival(nr)
    if not transit.Safe() then return false end
    local Jet = TablesOfPiecesGroups["ScramJet"][nr]
    local Gear = TablesOfPiecesGroups["ScramJetGear"][nr]
    local Rotator = TablesOfPiecesGroups["ScramJetRotator"][nr]
    reset(Rotator)
    reset(Jet)
    assert(Jet)
    HideScramJet(nr)
    dist = math.random(8, 12) * 10000 * -1 * distFactor
    moveAircraft(Move, Jet, travelForwardAxis, dist, 0)
    moveAircraft(Move, Jet, travelUpwardAxis, travelAltitude * vtolFactor, 0)
    arrivalVector = math.random(-180, 180)
    Turn(Rotator, rotatorAxis, math.rad(arrivalVector), 0)
    Show(Jet)
    local function approach(axis, target, speed)
        if moveAircraft(transit.MoveWhileSafe, Jet, axis, target, speed) then return true end
        -- An arriving aircraft goes around and leaves instead of touching down.
        Hide(Gear)
        scramjetFlames.Start(nr,scramjetThruster(nr),Jet,true)
        moveAircraft(Move, Jet, travelUpwardAxis, travelAltitude * vtolFactor, vtolSpeed * 700)
        moveAircraft(WMove, Jet, travelForwardAxis, 150000, 1000 * travelSpeed)
        HideScramJet(nr)
        scramJetsPresent[nr]=false
        return false
    end
    StartThread(showThruster, nr, 7000  , false)
    Turn(Rotator, rotatorAxis, math.rad(0), slowTurnVTol)
    if not approach(travelForwardAxis, -7000 * distFactor, 1000 * travelSpeed) then return false end
    if not approach(travelForwardAxis, -6000 * distFactor, 750 * travelSpeed) then return false end
    if not approach(travelForwardAxis, -5000 * distFactor, 500 * travelSpeed) then return false end
    PlaySoundAtUnitPieceLocatioin(unitID, Jet, arrivalSoundPath, 0.25)
    if not approach(travelForwardAxis, -3000 * distFactor, 250 * travelSpeed) then return false end
    Show(Gear)
    if not approach(travelForwardAxis, 0, 125 * travelSpeed) then return false end
    Turn(Rotator, rotatorAxis, math.rad(0), slowTurnVTol)

    scramjetFlames.StartLanding(nr, scramjetThruster(nr), Jet, Rotator, aircraftScale)
    if not approach(travelUpwardAxis, 3000, vtolSpeed * 900) then return false end
    WTurn(Rotator, rotatorAxis, math.rad(0), slowTurnVTol) 
    if not approach(travelUpwardAxis, 0, vtolSpeed * 350) then return false end
    scramjetFlames.Stop(nr)
    scramJetsPresent[nr] = true
end
function showThruster(nr, timeMs, boolRampUpSpeed, flight)
    local thrusterNr = scramjetThruster(nr)

    local speedFactor = 1
    if not boolRampUpSpeed then
        speedFactor = 8
    end
    
    Spin(thrusterNr, z_axis, math.rad(960))
    local nrOfTimes = math.ceil(timeMs/500)
    for k=1, nrOfTimes do
        if flight and departureDamage.Lost(flight) then break end
        if boolRampUpSpeed then
            speedFactor = math.min(speedFactor + 0.2)
        else
            speedFactor = math.min(speedFactor - 0.2)
        end
        -- Airborne exhaust is visual only; projecting it onto the receiver band
        -- made high-flying aircraft illuminate the streets below.
        Show(thrusterNr)
        local startValue = math.random(0, 5)
        Move(thrusterNr, z_axis, startValue * thrusterScale, 0)
        local value = -math.random(2,8) * thrusterScale
        WMove(thrusterNr, z_axis, value, value * speedFactor)
        Hide(thrusterNr)
        Sleep(25)
    end
     Hide(thrusterNr)
     StopSpin(thrusterNr, z_axis, 0)
end

departureSoundPath ="sounds/objective/airport_scramjetDeparting.ogg"
scramJetsPresent = {}
function ScramJetDeparture(nr)
    local Jet = TablesOfPiecesGroups["ScramJet"][nr]
    assert(Jet)
    local Gear = TablesOfPiecesGroups["ScramJetGear"][nr]
    local Rotator = TablesOfPiecesGroups["ScramJetRotator"][nr]
    reset(Rotator)
    reset(Jet)
    ShowScramJet(nr)
    departureVector = math.random(-180, 180)
   
    Turn(Rotator, rotatorAxis, math.rad(departureVector), slowTurnVTol)
    PlaySoundAtUnitPieceLocatioin(unitID, Jet, departureSoundPath, 0.25)
    local nozzle = scramjetThruster(nr)
    local flight = departureDamage.Begin({Jet}, function()
        HideScramJet(nr)
        Hide(nozzle)
        scramJetsPresent[nr] = false
    end)
    local function lost()
        if not departureDamage.Lost(flight) then return false end
        departureDamage.Finish(flight)
        return true
    end
    scramjetFlames.Start(nr, nozzle, Jet, false)
    moveAircraft(WMove, Jet, travelUpwardAxis, travelAltitude * 0.5 * vtolFactor, vtolSpeed * 350)
    if lost() then return end
    moveAircraft(WMove, Jet, travelUpwardAxis, nr * 100 + travelAltitude * vtolFactor, vtolSpeed * 700)
    if lost() then return end

    WTurn(Rotator, rotatorAxis, math.rad(departureVector), slowTurnVTol)
    if lost() then return end
    Hide(Gear)
    scramjetFlames.Start(nr, nozzle, Jet, true)
    StartThread(showThruster, nr, 5000, true, flight)
    dist = math.random(8, 15) * 10000 
    moveAircraft(WMove, Jet, travelForwardAxis, 1000 * distFactor, 150 * travelSpeed)
    if lost() then return end
    moveAircraft(WMove, Jet, travelForwardAxis, 2000 * distFactor, 250 * travelSpeed)
    if lost() then return end
    moveAircraft(WMove, Jet, travelForwardAxis, 4000 * distFactor, 500 * travelSpeed)
    if lost() then return end
    moveAircraft(WMove, Jet, travelForwardAxis, dist * distFactor, 1000 * travelSpeed)
    if lost() then return end
    departureDamage.Finish(flight)
    HideScramJet(nr)
    Sleep(5000)
    reset(Jet)  
    reset(Rotator)  
    scramJetsPresent[nr] = false
end

function PlaneLights()
    -- Keep navigation-light animation on the giant circling plane without
    -- registering it as a ground radiance source. SwitchLight remains lit.
    boolLightFlipFlop = false
    while boolCircling == true do
        boolLightFlipFlop = not boolLightFlipFlop
        local on, off = TablesOfPiecesGroups.SignalLightOn, TablesOfPiecesGroups.SignalLightOff
        if boolLightFlipFlop then
            Show(on[1])
            Show(off[2])
            SetObjectiveGlowSlot("airport_navigation", on[1])
        else
            Show(off[1])
            Show(on[2])
            SetObjectiveGlowSlot("airport_navigation", on[2])
        end
        Sleep(1000)
        hideT(on)
        hideT(off)
    end
    SetObjectiveGlowSlot("airport_navigation")
end

function departure()
    -- Release the last ferries while the carrier is still visible. Their
    -- detached trajectories continue independently as the carrier leaves.
    for i = 1, dockedShuttleCount do
        if not transit.Safe() then break end
        local touchDownTime = math.random(8, 18)
        StartThread(ferryGoDown, math.random(1, #TablesOfPiecesGroups["Shuttle"]), touchDownTime * 1000)
    end
    boolCircling = false
    local emergencyDeparture = false
    while boolCirclingDone == false do
        if not transit.Safe() and not emergencyDeparture then
            emergencyDeparture = true
            Signal(SIG_PLANE)
            for i=1,#TablesOfPiecesGroups.Shuttle do
                if ferryLanded[i] then StartThread(ferryGoUp,i,8000) end
            end
            StartThread(carrierDepart)
        end
        Sleep(10)
    end

    minutes = math.random(3, 6) * 60 * 1000
    Sleep(minutes)
end

function script.Killed(recentDamage, _)
    transit.Shutdown()
    departureDamage.Shutdown()
    planeContrails.Shutdown()
    scramjetFlames.Shutdown()
    if  GG.AirPortSemaphore == unitID then  GG.AirPortSemaphore = nil end
    return 1
end
