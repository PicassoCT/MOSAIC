include "createCorpse.lua"
include "lib_OS.lua"
include "lib_Animation.lua"
include "lib_UnitScript.lua"
include "lib_mosaic.lua"
include "lib_radiance_emitters.lua"

Printer = piece("Printer")
Installer = piece("Installer")

center = piece("center")
Boat = piece("Boat")
local Dock = piece("Dock")
SensorRotator = piece("SensorRotator")
BoatRotator = piece("BoatRotator")
local function setBoatOnMap(visible)
    Spring.SetUnitRulesParam(unitID, "dock_boat_piece", visible and Boat or -1, {inlos=true})
end

totalNrOfSlices = nil
TablesOfPiecesGroups = nil
PopUp = piece("PropUp")
function script.HitByWeapon(x, z, weaponDefID, damage) end
-- All four tools follow one motor. The exported dock is Z-up in piece space,
-- so use the axes from MOSAIC's unit script header for every move and turn.
local printSpeed = 0.125
local installerSpeed = printSpeed
-- Curtain's resting X is 19.35 model units behind the print cut, divided
-- by Dock's 1.442 scale. A section is finished when this curtain passes it.
local installerCurtainOffset = 13.42
local installationReadyThrough, installedThrough = 0, 0
local abs, floor, max = math.abs, math.floor, math.max
local getTranslation
local paths, heads, beams
local function preparePrinter()
    getTranslation = Spring.UnitScript.GetPieceTranslation
    paths = include("animation_printer_dock.lua")
    assert(#paths == #slice and #paths == totalNrOfSlices, "Printer dock export needs new paths")
    local groups = TablesOfPiecesGroups
    beams = groups.WeldCraneBeam
    heads = {}
    for i = 1, 4 do
        heads[i] = {
            slide = groups.Extruder[i], shoulder = groups.Arm[i], elbow = groups.UpArm[i],
            wrist = groups.Weld[i], spots = {groups.WeldSpot[i], groups.WeldSpot[i+4]},
            drops = groups["Arm"..i.."Drop"], nextDrop = 1,
        }
    end
end

-- The offline solver places WeldSpot at the cutting edge. Opposite wrist
-- rotation keeps the nozzle parallel to the travel axis between keys as well.
local function setPose(from, to, frames)
    local rate = frames > 0 and Game.gameSpeed / frames or 0
    for i = 1, 2 do
        Move(beams[i], y_axis, to[i+2], abs(to[i+2]-from[i+2])*rate)
    end
    for i, head in ipairs(heads) do
        local k = 5 + (i-1)*3
        local shoulder, elbow = to[k+1], to[k+2]
        Move(head.slide, z_axis, to[k], abs(to[k]-from[k])*rate)
        Turn(head.shoulder, z_axis, shoulder, abs(shoulder-from[k+1])*rate)
        Turn(head.elbow, z_axis, elbow, abs(elbow-from[k+2])*rate)
        Turn(head.wrist, z_axis, -shoulder-elbow, abs(shoulder+elbow-from[k+1]-from[k+2])*rate)
    end
end

local function setContact(mask)
    for i, head in ipairs(heads) do
        local active = mask == 3 or mask == (i <= 2 and 1 or 2)
        if head.active and not active then
            HideRadiancePieces(head.spots)
            HideRadiancePieces(head.drops)
            head.lit = nil
        end
        head.active = active
    end
end

local function weldingEffects()
    while true do
        for _, head in ipairs(heads) do
            if head.active then
                local spot = head.spots[math.random(1,2)]
                if head.lit ~= spot then
                    if head.lit then HideRadiancePiece(head.lit) end
                    spinRand(spot, -8000, 8000)
                    ShowRadiancePiece(spot)
                    head.lit = spot
                end
                local drop = head.drops[head.nextDrop]
                head.nextDrop = head.nextDrop % #head.drops + 1
                HideRadiancePiece(drop)
                if maRa() then
                    reset(drop, 0)
                    Move(drop, x_axis, math.random(-150,150), 2500)
                    Move(drop, z_axis, math.random(-150,150), 2500)
                    Move(drop, y_axis, -math.random(650,1500), 2400)
                    ShowRadiancePiece(drop)
                end
            end
        end
        Sleep(165)
    end
end

local function revealBridge(path, key)
    if not path.reveal then return end
    for i, startKey in ipairs(path.reveal) do
        if key == startKey then
            local part = TablesOfPiecesGroups.Slice1Sub[i]
            Move(part, y_axis, -5, 0)
            ShowRadiancePiece(part)
            Move(part, y_axis, 0, 5)
        end
    end
end

-- Only the arm schedule uses sleeps. The motor is never stopped or reissued
-- at a section boundary. Read its real offset so frame rounding cannot build up.
local function traceSection(index, previous)
    local path, hot = paths[index], slice[index]
    local distance = getTranslation(Printer) - path.finish
    local frames = max(1, floor(distance * Game.gameSpeed / printSpeed + .5))
    Move(hot, x_axis, distance, 0)
    ShowRadiancePiece(hot)
    Move(hot, x_axis, 0, printSpeed)
    showT(TablesOfPiecesGroups.PowderLine, 1, mapIndexToIndex(index, #paths, #TablesOfPiecesGroups.PowderLine))

    local first = path[1]
    local elapsed = 0
    if previous then
        -- Cross to a different cut with the arc extinguished. Flat hull
        -- sections already coincide, so they can be traced continuously.
        local change = 0
        for k = 3, #first do change = max(change, abs(first[k]-previous[k])) end
        elapsed = math.min(floor(frames/6), math.ceil(change * 3))
        if elapsed > 1 then setContact(0) end
        setPose(previous, first, elapsed)
        if elapsed > 0 then Sleep(elapsed * 33) end
    end
    local start = elapsed
    local last = #path
    local weight = path[last][1]
    local current = first
    -- Two continuous round trips per section. Both sliders on a beam
    -- arrive together, including where the bow narrows to a few units.
    for pass = 1, 4 do
        local up = pass % 2 == 1
        for k = 2, last do
            local key = up and k or last-k+1
            local target = path[key]
            local fraction = up and target[1]/weight or 1-target[1]/weight
            local deadline = start + floor((frames-start)*(pass-1+fraction)/4 + .5)
            if pass == 1 then revealBridge(path, key-1) end
            setContact(up and target[2] or current[2])
            setPose(current, target, deadline-elapsed)
            if deadline > elapsed then Sleep((deadline-elapsed)*33) end
            current, elapsed = target, deadline
        end
    end
    return current
end

function script.Create()
    resetAll(unitID)
    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
    StartThread(turnSolarTowardsSun)
    totalNrOfSlices = #TablesOfPiecesGroups["Ship"]
    ship  = TablesOfPiecesGroups["Ship"]
    cool  = TablesOfPiecesGroups["Cool"]
    slice = TablesOfPiecesGroups["Slice"]
    preparePrinter()
    setup()
    StartThread(buildAnimation)
end

function setup()
    Show(PopUp)
    Move(PopUp,y_axis, -3, 0)
    hideDebugPieces()
    -- Align the lower run with the straight end of the rolling bend.
    for _, link in ipairs(TablesOfPiecesGroups.Down) do Move(link, x_axis, 20, 0) end
    hideT(TablesOfPiecesGroups.Down)
    HideRadiancePieces(TablesOfPiecesGroups["WeldSpot"])
    hideT(TablesOfPiecesGroups["DeptSensor"])
    HideRadiancePieces(TablesOfPiecesGroups["Arm1Drop"])
    HideRadiancePieces(TablesOfPiecesGroups["Arm2Drop"])
    HideRadiancePieces(TablesOfPiecesGroups["Arm3Drop"])
    HideRadiancePieces(TablesOfPiecesGroups["Arm4Drop"])
    Hide(center)
    Hide(Boat)
    setBoatOnMap(false)
    Hide( SensorRotator)
    Hide( BoatRotator)
    hideConstruction()
end

function hideDebugPieces()
    for arm = 1, 4 do
        for row = 1, 4 do
            for column = 1, 4 do
                local marker = piece("debug"..arm.."_"..row.."_"..column)
                if marker then Hide(marker) end
            end
        end
    end
end

function hideConstruction()
    HideRadiancePieces(TablesOfPiecesGroups.CoolDown)
    HideRadiancePieces(ship)
    HideRadiancePieces(cool)
    HideRadiancePieces(slice)
    HideRadiancePieces(TablesOfPiecesGroups["Slice1Sub"])
end

curtain = piece("Curtain")

function turnSolarTowardsSun()
  turnTowardsSun(unitID, TablesOfPiecesGroups["SolarPanel"])
end

-- Bow is parented to Installer. The rolling bend travels half as far in
-- dock space, so its local displacement cancels half of the parent's.
local function moveInstaller(position, speed)
    local up, down = TablesOfPiecesGroups.Up, TablesOfPiecesGroups.Down
    local previousUp, previousDown
    Move(Bow, x_axis, -position * 0.5, speed * 0.5)
    Move(Installer, x_axis, position, speed)
    while true do
        local current = getTranslation(Installer)
        local rolled = -current * 0.5
        -- One link is 28.4 model units, or 19.7 in the rail's local space.
        local raised = math.min(#up, max(0, math.ceil((126.2-rolled)/19.7)))
        local lowered = math.min(#down, max(0, math.ceil(rolled/19.7)))
        if raised ~= previousUp or lowered ~= previousDown then
            hideT(up)
            hideT(down)
            showT(up, #up-raised+1, #up)
            showT(down, 1, lowered)
            previousUp, previousDown = raised, lowered
        end
        if abs(current-position)<.001 then return end
        Sleep(198)
    end
end

Bow = piece("Bow")

function InstallerAnimation(step, durationMs)
  StartThread(animateInstallerRobotsForTime, step, durationMs)
end

BaseDepth = {}
BeamTravellSpeed = 15
function moveVerticalInstallerRobot( robotNr)
    local Base = TablesOfPiecesGroups["HorizontalBeam"][robotNr]
    local InstallBase = TablesOfPiecesGroups["InstallBase"][robotNr] 
    local InstallLow = TablesOfPiecesGroups["InstallLow"][robotNr] 
    local InstallUp = TablesOfPiecesGroups["InstallUp"][robotNr]  

    armGoal = math.random( InstallerBeamDepth, InstallerBeamRange)
    BaseDepth[robotNr] = armGoal
    WMove(Base, y_axis, -armGoal, BeamTravellSpeed)
    rotVal = math.random( -90, 90)
    Turn(InstallBase, z_axis, math.rad(rotVal), 0.5)
    adaptVal = math.random(-45,45)
    Turn(InstallLow, z_axis, math.rad(adaptVal), 0.5)
    Turn(InstallUp, z_axis, math.rad(-adaptVal), 0.5)
    WaitForTurns(InstallBase, InstallLow, InstallUp)
    Sleep(1500)
        Turn(InstallLow, z_axis, math.rad(0), 0.5)
        Turn(InstallUp, z_axis, math.rad(0), 0.5)
    Sleep(3000)
    adaptVal = math.random(60,70)*randSign()
    Turn(InstallLow, z_axis, math.rad(adaptVal), 0.5)
    Turn(InstallUp, z_axis, math.rad(-2*adaptVal), 0.5)
    WaitForTurns(InstallBase, InstallLow, InstallUp)
end

function moveHorizontalInstallerRobot(robotNr)
    local InstallBase = TablesOfPiecesGroups["InstallBase"][robotNr] 
    local InstallLow = TablesOfPiecesGroups["InstallLow"][robotNr] 
    local InstallUp = TablesOfPiecesGroups["InstallUp"][robotNr]  

    local goal = -math.random(0, 10)
    local adaptVal = math.random(-45,45)
    Turn(InstallLow, x_axis, math.rad(adaptVal), 0.5)
    Turn(InstallUp, x_axis, math.rad(-adaptVal), 0.5)
    Move(InstallBase, z_axis, goal, 5 )
    WaitForTurns(InstallBase, InstallLow, InstallUp)

    Sleep(1500)
    Turn(InstallLow, x_axis, math.rad(0), 0.5)
    Turn(InstallUp, x_axis, math.rad(0), 0.5)
    
    Sleep(3000)
    adaptVal = math.random(60,70)*randSign()
    Turn(InstallLow, x_axis, math.rad(adaptVal), 0.5)
    Turn(InstallUp, x_axis, math.rad(-2*adaptVal), 0.5)
    WaitForTurns(InstallBase, InstallLow, InstallUp)
end

InstallerBeamDepth = 0
InstallerBeamRange = 150
InstallBeam = piece("InstallBeam1")
function animateInstallerRobotsForTime(step, timeBudget)
    -- The trailing rail spans earlier sections as the bridge passes under it.
    local clearance = paths[step].height
    for i = max(1, step-3), step-1 do clearance = max(clearance, paths[i].height) end
    local beamDepth = math.min(0, clearance - 53)
    while timeBudget > 0 do 
        StartThread(moveVerticalInstallerRobot, 1)
        StartThread(moveVerticalInstallerRobot, 2)
        
        Move(InstallBeam, y_axis, beamDepth, BeamTravellSpeed)
        StartThread(moveHorizontalInstallerRobot, 3)
        StartThread(moveHorizontalInstallerRobot, 4)
        Sleep(5000)
        timeBudget = timeBudget-5000
    end
end

function updateInstallerCrane(step)
    local position = paths[step].finish - installerCurtainOffset
    local durationMs = abs(getTranslation(Installer) - position) / installerSpeed * 1000
    Turn(curtain, z_axis, math.rad(-2), 0.1)
    StartThread(InstallerAnimation, step, durationMs)
    moveInstaller(position, installerSpeed)
    Spin(curtain, y_axis, math.rad(0.1), 0.1)
    WTurn(curtain, z_axis, math.rad(0), 0.25)
    stopSpins(curtain)
    reset(curtain, 0.5)
end

local slicesHot = 3
local coolDownSlices = 10

local function installBoatSections()
    for step = 1, #paths do
        while installationReadyThrough < step do Sleep(198) end
        updateInstallerCrane(step)
        HideRadiancePiece(cool[step])
        Show(ship[step])
        installedThrough = step
    end
end

function printABoat()
    Move(PopUp, y_axis, 0, 0.1)
    hideConstruction()
    hideT(TablesOfPiecesGroups.PowderLine)
    boolPrinting = true
    installationReadyThrough, installedThrough = 0, 0
    StartThread(installBoatSections)
    local previous
    setPose(paths[1][1], paths[1][1], 0)
    Move(Printer, x_axis, paths.start, 0)
    Move(Printer, x_axis, paths[#paths].finish, printSpeed)
    for step = 1, #paths do
        previous = traceSection(step, previous)
        coolYourShips(step)
    end
    setContact(0)
    WaitForMove(Printer, x_axis)
    -- Let the final hot and rough sections pass through the same cooling
    -- stages, then wait for the installer to finish the entire hull.
    for step = #paths + 1, #paths + slicesHot + coolDownSlices do
        local index = step - #paths
        local start = index == 1 and paths.start or paths[index-1].finish
        Sleep((start - paths[index].finish) / printSpeed * 1000)
        coolYourShips(step)
    end
    while installedThrough < #paths do Sleep(198) end
    boolPrinting = false
    -- Return both carriages while the completed ship leaves the dock.
    Move(Printer, x_axis, paths.start, 2.4)
    StartThread(moveInstaller, 0, 2.4)
    setPose(previous, paths[1][1], 120)
    hideConstruction()
    Show(Boat)
    Move(PopUp, y_axis, -3, 0.1)
end

function coolYourShips(step)
    -- 2. Move older hot slices into cooled state
    local coolIndex = step - slicesHot
    if coolIndex == 1 then
        HideRadiancePieces(TablesOfPiecesGroups["Slice1Sub"])
    end


    if coolIndex >= 1 and slice[coolIndex] then
        assert(TablesOfPiecesGroups["CoolDown"][coolIndex], "CoolDown"..coolIndex)
        assert(slice[coolIndex])
        HideRadiancePiece(slice[coolIndex])
        if cool[coolIndex] then
            assert(TablesOfPiecesGroups["CoolDown"][coolIndex], "CoolDown"..coolIndex)
            ShowRadiancePiece(TablesOfPiecesGroups["CoolDown"][coolIndex])
        end
    end
    if cool[coolIndex - 1] then
        HideRadiancePiece(TablesOfPiecesGroups.CoolDown[coolIndex - 1])
        ShowRadiancePiece(cool[coolIndex - 1])
    end

    -- Cooling only releases work. The installer owns the rough-to-final swap.
    installationReadyThrough = max(0, math.min(#paths, step - slicesHot - coolDownSlices))
end

function OpenDoors()
    Move(Dock, y_axis, -100, 10)
    WMove(Boat, y_axis, -50, 10)
    Turn(TablesOfPiecesGroups["DockDoor"][1],y_axis, math.rad(90), 1)
    Turn(TablesOfPiecesGroups["DockDoor"][2],y_axis, math.rad(-90), 1)
    WaitForTurns(TablesOfPiecesGroups["DockDoor"])
end

function CloseDoors()
  resetT(TablesOfPiecesGroups["DockDoor"], 0.1)
  WaitForTurns(TablesOfPiecesGroups["DockDoor"])
  Move(Dock, y_axis, 0, 10)
end

BOAT_OUTSIDE_DISTANCE= -12000
function LeaveAnimation()
  OpenDoors()
  setBoatOnMap(true)
  WMove(Boat, x_axis, BOAT_OUTSIDE_DISTANCE, 120)
  CloseDoors()
  WTurn(Boat, 2, math.rad(90), 1)
  --detectorLoop
end

function openWatersAtNextRotation()
    for _, sensor in pairs(TablesOfPiecesGroups["DeptSensor"]) do
        local _,_,_,_,groundHeight = isPieceAboveGround(unitID, sensor)
        if groundHeight > 0 then return false end
    end
    return true
end

function resetBoat()
    Hide(Boat)
    setBoatOnMap(false)
    reset(Boat)
    reset(BoatRotator)
    reset(SensorRotator)
end

function turnToSeaAndFade(degree)
    Turn(Boat, y_axis, math.rad(90), 2)
    WTurn(BoatRotator, y_axis, math.rad(math.max(0, degree-15)), 1)
    Turn(Boat, y_axis, math.rad(0), 3)
    WTurn(BoatRotator, y_axis, math.rad(degree), 1)
    WMove(Boat, x_axis, 1000, 30)
    WMove(Boat, x_axis, 2000, 60)
    WMove(Boat, x_axis, 3000, 120)
    resetBoat()
end

function boatTakingToSea()
  --Turn right side
  -- Drive in circle.. check with probes for high seas
  for i=1, 360, 10 do
    WTurn(SensorRotator, y_axis, math.rad(i), 0.1)
    boolIsOpenWaters = openWatersAtNextRotation()
        if boolIsOpenWaters then     
          turnToSeaAndFade(i)
          return
        end
    end
    -- No open heading. Clear the model and its marker before the next print.
    resetBoat()
end

function buildAnimation()
    StartThread(weldingEffects)
    StartThread(crane1Animation)
    StartThread(crane2Animation)
   while true do
    printABoat()
    LeaveAnimation()
    StartThread(boatTakingToSea)
    WaitForMove(Printer, x_axis)
    WaitForMove(Installer, x_axis)
  end
end

function script.Killed(recentDamage, _)
    return 1
end

function script.StartMoving() end

function script.StopMoving() end

function script.Activate() return 1 end

function script.Deactivate() return 0 end

boolPrinting = true
function crane1Animation()
    local Crane1      = piece("Crane1")
    local StackAPick  = piece("StackAPick")
    local Container   = TablesOfPiecesGroups["StackA"]
    local elevator    = piece("ElevatorA")
    local DustHeap    = piece("DustHeap")

    assert(Crane1)
    assert(StackAPick)
    assert(Container)
    assert(elevator)
    assert(DustHeap)

    Hide(DustHeap)
    Hide(StackAPick)
    while true do
        hideT(Container)
        resetT(Container)
        WMove(elevator, y_axis, -15, 0.5)
        Sleep(5000)
        showT(Container)
        Sleep(5000)
        WMove(elevator, y_axis, 0, 0.5)

        Sleep(5000)
        local crane1Counter = 4
        while boolPrinting and crane1Counter > 0 do
            reset(StackAPick,0)
            WTurn(Crane1, y_axis, math.rad(0), 1)
            Show(StackAPick)
            assert(Container[crane1Counter])
            Hide(Container[crane1Counter])
            WMove(StackAPick, y_axis, 5, 1)
            WTurn(Crane1, y_axis, math.rad(175), 1)
            Move(DustHeap, y_axis, -3, 0)
            WMove(StackAPick, y_axis, -3, 2)
            Move(DustHeap, y_axis, 0, 0.5)
            Show(DustHeap)
            Sleep(7000)
            Move(DustHeap, y_axis,-3, 0.25)
            WMove(StackAPick, y_axis, 5, 30)
            WTurn(Crane1, y_axis, math.rad(90), 1)

            Sleep(100)
            crane1Counter= crane1Counter - 1
            for k=0, -2000, -100 do
                WMove(StackAPick, y_axis, k, math.abs(k))             
            end
            Hide(StackAPick)
        end
    end
end

-- StackBPick2 and StackCPick2 inherit the first pickup's transform. The
-- two rail containers, however, are independent children of Dock. Offsets
-- below are in the export's local units, measured at the visible centres.
local cargoTypes = {
    StackB = {pickup=2, rail=1, lift=-2.70, lateral=-3.99,
        -- Crane yaw, trolley X, lift Y, trolley Z, cargo yaw
        slots={{28.44,-13.36,-16.78,7.49,0}, {30.09,-8.39,-16.78,4.22,0},
               {28.44,-13.36,-21.83,7.49,0}, {29.07,-8.54,-21.83,4.31,0}}},
    StackC = {pickup=1, rail=2, lift=-2.24, lateral=-4.32,
        slots={{33.38,-1.49,-16.11,.98,0}, {33.38,3.89,-16.11,-2.57,0},
               {39.66,2.03,-21.61,-1.34,90}, {27.09,2.04,-21.61,-1.34,90}}},
}

local function loadRail(crane, stack, cargo, slot)
    local rig = TablesOfPiecesGroups.StackBPick
    local hook, load = rig[1], rig[cargo.pickup]
    local rail = TablesOfPiecesGroups.RailContainerPlace[cargo.rail]
    local pose = cargo.slots[slot]
    WTurn(crane, y_axis, math.rad(pose[1]), 0.6)
    Move(hook, x_axis, pose[2], 0)
    Move(hook, z_axis, pose[4], 0)
    Move(hook, y_axis, pose[3], 0)
    Turn(hook, y_axis, math.rad(pose[5]-pose[1]), 0)
    Hide(stack[slot])
    Show(load)
    WMove(hook, y_axis, 3, 5)
    -- Bring the trolley to the rail as the crane slews back.
    Move(hook, x_axis, 0, abs(pose[2])/3)
    Move(hook, z_axis, 0, abs(pose[4])/3)
    Turn(hook, y_axis, 0, math.rad(abs(pose[5]-pose[1]))/3)
    WTurn(crane, y_axis, 0, math.rad(pose[1])/3)
    WMove(hook, y_axis, 0, 3)
    Hide(load)
    Move(rail, x_axis, 0, 0)
    Show(rail)
    return rail
end

local function deliverRail(crane, rail, cargo)
    local rig = TablesOfPiecesGroups.StackCPick
    local hook, load = rig[1], rig[cargo.pickup]
    WTurn(crane, y_axis, 0, 1)
    Turn(hook, x_axis, math.rad(-90), 0)
    Move(hook, y_axis, cargo.lift, 0)
    Move(hook, z_axis, cargo.lateral, 0)
    -- Installer is moving independently. Follow the actual hook, including
    -- when the delivery reverses direction on the far half of the dock.
    local goal
    repeat
        goal = getTranslation(Installer) + 81.872
        WMove(rail, x_axis, goal, 12)
    until not boolPrinting or abs(getTranslation(Installer)+81.872-goal)<0.05
    Hide(rail)
    Move(rail, x_axis, 0, 0)
    if not boolPrinting then return end
    Show(load)
    WMove(hook, y_axis, 16, 5)
    Move(hook, z_axis, 0, 3)
    WTurn(hook, x_axis, 0, 0.7)
    WTurn(crane, y_axis, math.rad(181), 1)
    WMove(hook, y_axis, 0, 4)
    Sleep(3000)
    Hide(load)
    Turn(crane, y_axis, 0, 1)
end

function crane2Animation()
    local loader, receiver = piece("Crane2"), piece("Crane3")
    local elevator = piece("ElevatorB")
    local groups = TablesOfPiecesGroups
    hideT(groups.StackBPick)
    hideT(groups.StackCPick)
    hideT(groups.RailContainerPlace)
    while true do
        WMove(elevator, y_axis, -15, 5)
        showT(groups.StackB)
        showT(groups.StackC)
        Sleep(5000)
        WMove(elevator, y_axis, 0, 5)
        local nextSlot = {StackB=1, StackC=1}
        for transfer = 1, 4 do
            if not boolPrinting then break end
            local kind = maRa() and "StackC" or "StackB"
            local cargo = cargoTypes[kind]
            local rail = loadRail(loader, groups[kind], cargo, nextSlot[kind])
            nextSlot[kind] = nextSlot[kind] + 1
            deliverRail(receiver, rail, cargo)
            Sleep(7000)
        end
        while not boolPrinting do Sleep(1000) end
    end
end
