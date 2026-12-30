local bagAlignment = include "lib_bag_alignment.lua"
local queueEventThread = include "lib_event_threads.lua"
local newParadeParticipation = include "lib_civilian_parade.lua"
local paradeParticipation
local newGatheringParticipation = include "lib_civilian_gathering.lua"
local gatheringParticipation
local civilianIntercepts = include "lib_civilian_intercepts.lua"
local SIG_GATHERING = 8192
local boolDying = false
local surrendering = false
local humanShieldCarrier
local humanShieldGeneration = 0
local humanShieldEscapeSprint = false
local passengerTransport
local deathAnimation
local lastDamageDirX, lastDamageDirZ = 0, 0

include "createCorpse.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"
include "lib_physics.lua"
include "lib_mosaic.lua"


local boolDebugActive = GG.BoolDebug and false
-- Resolved keyframes are immutable during playback. Reuse the existing
-- shared-result cache per definition, so crowd size does not multiply banks.
local animationCacheKey = "civilian-body-keyframes-v7:" .. unitDefID
local Animations = GetSharedOneTimeResult(animationCacheKey)
local PrayerAnimations = include('animations_civilian_prayers.lua')
local AerosolAnimations = include("animations_civilian_aerosols.lua")
local ConversationAnimations = include("animations_civilian_conversation.lua")
local GatheringAnimations = include("animations_civilian_gatherings.lua")
local IdlePoses = include("lib_civilian_idle_pose.lua")
local idleCalibration = IdlePoses.calibrate(Spring, unitID, UnitDefs[unitDefID].modelname)
if not Animations then
    Animations = include('animations_civilian_female.lua')
    PrayerAnimations.register(Animations)
    AerosolAnimations.register(Animations)
    ConversationAnimations.register(Animations, IdlePoses.conversationRest(idleCalibration))
    GatheringAnimations.register(Animations, IdlePoses.conversationRest(idleCalibration))
    IdlePoses.correctAnimationAxes(Animations, idleCalibration)
    local arms=include('lib_animation_arm_retarget.lua')
    include('animations_civilian_phone.lua').register(Animations,arms.new(unitID,{torso='UpBody',hands=true}))
    include('animations_civilian_surrender.lua')(Animations,arms.endpoint(unitID,{torso='UpBody'}))
end
local previousConversationClip = {}
local signMessages = include('protestSignMessages.lua')
local peacfulProtestSignMessages = include('PeacefullProtestSignMessages.lua')

local TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
local map = Spring.GetUnitPieceMap(unitID);
local parentPieceMap = getParentPieceMap(unitID)
local GameConfig = getGameConfig()

local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitIsTransporting = Spring.GetUnitIsTransporting
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitPosition = Spring.GetUnitPosition
local spGetGameFrame = Spring.GetGameFrame

shoppingBagConfig = nil
handBagConfig = nil
local SIG_ANIM = 1
local SIG_UP = 2
local SIG_LOW = 4
local SIG_COVER_WALK = 8
local SIG_BEHAVIOUR_STATE_MACHINE = 16
local SIG_PISTOL = 32
local SIG_MOLOTOW = 64
local SIG_INTERNAL = 128
local SIG_STOP = 512
local SIG_PARADE = 1024
local SIG_HUMAN_SHIELD = 2048
local SIG_TRANSPORT = 4096
local SIG_RPG = 256

local function randomMultipleByNameOrDefault(name, index)

    if randChance(75) and TablesOfPiecesGroups[name] then
        if index and TablesOfPiecesGroups[name][index] then
             return TablesOfPiecesGroups[name][index]
        end
        
        return TablesOfPiecesGroups[name][math.random(1,#TablesOfPiecesGroups[name])]
    end  
    
    if map[name] then
        return piece(name)
    end

    if TablesOfPiecesGroups[name] then
        if index and TablesOfPiecesGroups[name][index] then
             return TablesOfPiecesGroups[name][index]
        end
        
        return TablesOfPiecesGroups[name][math.random(1,#TablesOfPiecesGroups[name])]
    end

    assert( nil, "piece not in piecegroup or single "..name.. " in unit "..getUnitName(unitID))
end

local center = piece('center');
local Feet1 = piece('Feet1');
local Feet2 = piece('Feet2');
local Head1 = piece('Head1');
-- Choose once per pedestrian, separately from the synced gameplay RNG and
-- the modulo selection of the existing Head and Deco groups.
local streetStyle = (unitID * 37 + 11) % 101
local crossflow = streetStyle < 55 and map.Crossflow
local officeHair = streetStyle < 55 and map.CorporateMohawk or map.OfficePonytail
local adSpace = streetStyle < 75 and map.AdSpace
local courierPack = map.CourierPack
local walkingStick = streetStyle < 55 and map.WalkingStick
local MilitiaMask = nil
local civilianMaskVisible = false
local gatheringMaskVisible = false

-- Preserve the authored outfit/protest/armed mask independently of weather.
function updateWeatherMask()
    if not MilitiaMask or boolDying then return end
    local masked = civilianMaskVisible or gatheringMaskVisible or GG.CivilianWeatherMasks
    if masked then Show(MilitiaMask) else Hide(MilitiaMask) end
    -- Crossflow's first mask is a full hood. The other only covers the face.
    if crossflow and MilitiaMask == map.MilitiaMask1 then
        if masked then Hide(crossflow) else Show(crossflow) end
    end
end

function setCivilianMask(visible)
    civilianMaskVisible = visible
    updateWeatherMask()
end
local LowArm1 = piece('LowArm1');
local LowArm2 = piece('LowArm2');
local LowLeg1 = piece('LowLeg1');
local LowLeg2 = piece('LowLeg2');
local trolley = piece('trolley');
local root = piece('root');
local UpArm1 = piece('UpArm1');
local UpArm2 = piece('UpArm2');
local UpBody = piece('UpBody');
local UpLeg1 = piece('UpLeg1');
local UpLeg2 = piece('UpLeg2');
local idlePieces = {
    Head1=Head1, UpBody=UpBody, UpArm1=UpArm1, UpArm2=UpArm2,
    LowArm1=LowArm1, LowArm2=LowArm2,
    x_axis=x_axis, y_axis=y_axis, z_axis=z_axis,
}
local cigarett = piece('cigarett');
local Handbag = randomMultipleByNameOrDefault("Handbag")
local SittingBaby = piece('SittingBaby');
local ak47 = piece('ak47')
local cofee = nil
local ProtestSign = piece "ProtestSign"
local cellphone1 = piece "cellphone1"
local cellphone2 = piece "cellphone2"
local molotow = piece "molotow"
local ShoppingBag = piece "ShoppingBag"
local RPG7
local RPG7Rocket
gunsTable =  {}
gunsTable[#gunsTable+1] = ak47
local walkMotionExcludeTable = {}
local myTeamID = spGetUnitTeam(unitID)
local gaiaTeamID = Spring.GetGaiaTeamID()

local loc_doesUnitExistAlive = doesUnitExistAlive

local civilianWalkingTypeTable = getCultureUnitModelTypes(
                                     GameConfig.game.culture, "civilian",
                                     UnitDefs)


local eAnimState = getCivilianAnimationStates()
local upperBodyPieces = {
    [Head1] = Head1,
    [LowArm1] = LowArm1,
    [LowArm2] = LowArm2,
    [UpBody] = UpBody,
    [UpArm1] = UpArm1,
    [UpArm2] = UpArm2
}

local lowerBodyPieces = {
    [center] = center,
    [UpLeg1] = UpLeg1,
    [UpLeg2] = UpLeg2,
    [LowLeg1] = LowLeg1,
    [LowLeg2] = LowLeg2,
    [Feet1] = Feet1,
    [Feet2] = Feet2
}

local lowerBodyPiecesNoCenter = {
    [UpLeg1] = UpLeg1,
    [UpLeg2] = UpLeg2,
    [LowLeg1] = LowLeg1,
    [LowLeg2] = LowLeg2,
    [Feet1] = Feet1,
    [Feet2] = Feet2
}
catatonicBodyPieces = lowerBodyPieces
catatonicBodyPieces[UpBody] = UpBody
-- equipmentname: cellphone, shoppingbags, crates, baby, cigarett, food, stick, demonstrator sign, molotow cocktail

local boolStunImpact = false
local stunPistolDefID = WeaponDefNames.stunpistol.id
local boolWalking = false
local boolDecoupled = false
local swatUntil
local boolAiming = false

home = {}

local damagedCoolDown = 0
local bodyConfig = {}

-- Only the relaxed hand and ordinary walk own a cane. Reuse the finite
-- gravity worker for the Hand2 pivot and release it before any special pose.
local stickVisible = false
local function setWalkingStick(active)
    local visible = active and not (bodyConfig.boolLoaded or bodyConfig.boolHandbag
        or bodyConfig.boolWounded or bodyConfig.boolArmed or bodyConfig.boolProtest
        or bodyConfig.boolInfluenced or boolStunImpact or boolAiming or surrendering)
    if visible == stickVisible then return end
    stickVisible = visible
    if visible then
        Show(walkingStick)
        bagAlignment.add(unitID, walkingStick, parentPieceMap, 0, 0, {0, 0, -1})
    else
        Hide(walkingStick)
        bagAlignment.remove(walkingStick)
    end
end

local humanShieldPose = include("lib_human_shield_pose.lua")(unitID, {
    root=root, center=center, UpBody=UpBody, Head1=Head1,
    UpArm1=UpArm1, UpArm2=UpArm2, LowArm1=LowArm1, LowArm2=LowArm2,
    UpLeg1=UpLeg1, UpLeg2=UpLeg2, LowLeg1=LowLeg1, LowLeg2=LowLeg2,
    Feet1=Feet1, Feet2=Feet2,
})
local TruckTypeTable = getCultureUnitModelTypes(GameConfig.game.culture, "truck", UnitDefs)
local NORMAL_WALK_SPEED =  GameConfig.civilians.movement.walkingSpeedFactor
local SPRINT_SPEED = GameConfig.civilians.movement.runningSpeedFactor

passengerTransport = include("lib_civilian_transport.lua")(unitID, {
    root=root, center=center, UpBody=UpBody, Head1=Head1,
    UpArm1=UpArm1, UpArm2=UpArm2, LowArm1=LowArm1, LowArm2=LowArm2,
    UpLeg1=UpLeg1, UpLeg2=UpLeg2, LowLeg1=LowLeg1, LowLeg2=LowLeg2,
    Feet1=Feet1, Feet2=Feet2,
}, {
    blocked = function()
        return boolDying or humanShieldCarrier ~= nil or boolStunImpact or
            bodyConfig.boolInfluenced or boolStartAerosolBehaviour
    end,
    upperBodyFree = function() return bodyConfig.boolArmed == true end,
    begin = function()
        externalInterruptCivilian()
        Signal(SIG_ANIM + SIG_UP + SIG_LOW + SIG_STOP + SIG_COVER_WALK +
            SIG_BEHAVIOUR_STATE_MACHINE)
        boolWalking = false
        if passengerTransport:OwnsUpperBody() then
            boolAiming = false
            Signal(SIG_PISTOL + SIG_MOLOTOW + SIG_RPG)
        else
            -- An armed passenger keeps the existing firing/aiming behaviour;
            -- only the legs belong to the seat animation in this case.
            setOverrideAnimationState(eAnimState.aiming, nil, true, nil, true)
        end
        if TablesOfPiecesGroups.Umbrella then hideT(TablesOfPiecesGroups.Umbrella) end
    end,
    reclaimUpper = function()
        Signal(SIG_ANIM + SIG_UP + SIG_PISTOL + SIG_MOLOTOW + SIG_RPG)
        boolAiming = false
    end,
    finish = function(resume)
        if resume and not boolDying and not humanShieldCarrier then
            local animation = boolWalking and getWalkingState() or eAnimState.standing
            setOverrideAnimationState(animation, animation, true, nil, true)
        end
    end,
})

function onCivilianBoarded()
    if not boolDying then StartThread(civilianTransportLoop) end
end

function civilianTransportLoop()
    Signal(SIG_TRANSPORT)
    SetSignalMask(SIG_TRANSPORT)
    while not boolDying do
        -- One final update restores the pose after detachment. Keep polling
        -- while carried even if another pose temporarily takes ownership.
        if not passengerTransport:Update(spGetGameFrame()) and
            not Spring.GetUnitTransporter(unitID) then return end
        Sleep(100)
    end
end

function naked()
    isBeachBabe = UnitDefNames["civilian_western4"].id == unitDefID
    return isBeachBabe and (unitID % 2 == 0)
end

iShoppingConfig = math.random(0, 5)
function variousBodyConfigs()
    if iShoppingConfig == 1 then iShoppingConfig = 5 end
    bodyConfig.boolShoppingLoaded = false
    bodyConfig.boolCarrysBaby = (iShoppingConfig == 2)
    bodyConfig.boolTrolley = (iShoppingConfig == 3) or naked()
    bodyConfig.boolHandbag = false
    bodyConfig.boolLoaded = bodyConfig.boolCarrysBaby or bodyConfig.boolTrolley
    bodyConfig.boolProtest = GG.GlobalGameState == GameConfig.game.states.anarchy and maRa()
    bodyConfig.boolHasDeco = randChance(70)
    setDefaultBodyConfig()
end

function externalPickUpHandbag()
    if humanShieldCarrier then return false end
    if stickVisible then setWalkingStick(false) end
    bodyConfig.boolHandbag = true
    bodyConfig.boolLoaded = true
    showHideProps(unitID % #uppperBodyAnimations[eAnimState.idle] + 1, false)
    noTPoses(15, 0)
    if Handbag then
        Hide(Handbag)
        bagAlignment.remove(Handbag)
    end
    Handbag = randomMultipleByNameOrDefault("Handbag")
    handBagConfig = nil
    if Handbag then
        Show(Handbag)
        handBagConfig = bagAlignment.add(unitID, Handbag, parentPieceMap, math.pi/2, 3)
    end
end

-- Shared visible civilian actions, also available on operative disguise bodies.
function externalSetCivilianBags(kind)
    if humanShieldCarrier or bodyConfig.boolArmed or bodyConfig.boolInfluenced then return false end
    if kind ~= "none" and (bodyConfig.boolCarrysBaby or bodyConfig.boolTrolley) then return false end
    if ShoppingBag then Hide(ShoppingBag); bagAlignment.remove(ShoppingBag) end
    if Handbag then Hide(Handbag); bagAlignment.remove(Handbag) end
    shoppingBagConfig, handBagConfig = nil, nil
    if stickVisible then setWalkingStick(false) end
    bodyConfig.boolShoppingLoaded = kind == "shopping"
    bodyConfig.boolHandbag = kind == "luggage"
    if iShoppingConfig == 1 then iShoppingConfig = 5 end
    bodyConfig.boolLoaded = bodyConfig.boolCarrysBaby or bodyConfig.boolTrolley or kind ~= "none"
    -- Pickup can interrupt a phone call, drink or swat between keyframes.
    -- Release the prop and lower the hand before making its new payload visible.
    if kind ~= "none" then
        showHideProps(unitID % #uppperBodyAnimations[eAnimState.idle] + 1, false)
        noTPoses(15, 0)
    end
    if kind == "shopping" and ShoppingBag then
        iShoppingConfig = 1
        Show(ShoppingBag)
        shoppingBagConfig = bagAlignment.add(unitID, ShoppingBag, parentPieceMap, math.pi/2, 3)
    elseif kind == "luggage" and Handbag then
        Show(Handbag)
        handBagConfig = bagAlignment.add(unitID, Handbag, parentPieceMap, math.pi/2, 3)
    end
    bagAlignment.wake(1000)
    return true
end

function externalInterruptCivilian()
    if stickVisible then setWalkingStick(false) end
    if bodyConfig.boolInfluenced then return false end
    if gatheringParticipation then gatheringParticipation:Stop(nil, false) end
    paradeParticipation:Stop(false)
    Signal(SIG_INTERNAL)
    boolStartChatting, boolStartPraying, boolStartFilming, boolStartWailing = false, false, false, false
    boolStartFleeing, boolStartPeaceFullProtest = false, false
    if filmLocation then filmLocation.hostage, filmLocation.active = nil, false end
    humanShieldEscapeSprint = false
    chattingTime = 0
    Hide(cellphone1)
    if GG.CivilianUnitInternalLogicActive then GG.CivilianUnitInternalLogicActive[unitID] = nil end
    setSpeedEnv(unitID, NORMAL_WALK_SPEED)
    local animation = boolWalking and getWalkingState() or eAnimState.standing
    setOverrideAnimationState(animation, animation, true, nil, true)
    return true
end

function canBeHumanShield()
    return not humanShieldCarrier and not boolDying and not boolStunImpact and
        not bodyConfig.boolInfluenced and not bodyConfig.boolArmed and
        not boolStartAerosolBehaviour and
        not (GG.InterrogationTable or {})[unitID] and
        not (GG.AerosolAffectedCivilians or {})[unitID] and
        not Spring.GetUnitTransporter(unitID)
end

local function runFromHumanShieldCarrier(carrierID)
    local x, y, z = Spring.GetUnitPosition(unitID)
    local cx, _, cz = Spring.GetUnitPosition(carrierID)
    if not x or not cx then return end
    local dx, dz = x - cx, z - cz
    local distance = math.sqrt(dx * dx + dz * dz)
    if distance < 0.01 then
        -- An authored attachment may put both origins at exactly the same
        -- point. Pick a stable direction instead of dividing by zero.
        local direction = (unitID % 8) * math.pi / 4
        dx, dz, distance = math.cos(direction), math.sin(direction), 1
    end
    local flightDistance = GameConfig.civilians.panic.fleeDistance
    local targetX = math.max(0, math.min(Game.mapSizeX, x + dx / distance * flightDistance))
    local targetZ = math.max(0, math.min(Game.mapSizeZ, z + dz / distance * flightDistance))
    Spring.SetUnitMoveGoal(unitID, targetX, y, targetZ)
end

local function animateHumanShield(carrierID, generation)
    SetSignalMask(SIG_HUMAN_SHIELD)
    while humanShieldCarrier == carrierID and generation == humanShieldGeneration and not boolDying do
        humanShieldPose:Animate(carrierID, Spring.GetGameFrame())
        Sleep(100)
    end
end

-- Called by the synced hostage gadget through CallAsUnit. No yielding occurs
-- here: pending activity/animation requests recheck the same ownership flag.
function setHumanShieldCarrier(carrierID, reason)
    if carrierID == humanShieldCarrier then return true end
    if carrierID then
        if not canBeHumanShield() then return false end
        -- An unload and capture can share a frame before the passenger loop
        -- notices the detach. Restore the seat before taking the captive pose.
        if passengerTransport then passengerTransport:Stop(false) end
        externalInterruptCivilian()
        humanShieldCarrier = carrierID
        humanShieldGeneration = humanShieldGeneration + 1
        boolStartAnarchyBehaviour = false
        boolWalking, boolAiming = false, false
        Signal(SIG_ANIM + SIG_UP + SIG_LOW +
            SIG_BEHAVIOUR_STATE_MACHINE + SIG_PISTOL + SIG_MOLOTOW +
            SIG_RPG + SIG_STOP + SIG_HUMAN_SHIELD)
        if TablesOfPiecesGroups.Umbrella then hideT(TablesOfPiecesGroups.Umbrella) end
        humanShieldPose:Capture(carrierID)
        StartThread(animateHumanShield, carrierID, humanShieldGeneration)
        return true
    end

    local previousCarrier = humanShieldCarrier
    humanShieldCarrier = nil
    humanShieldGeneration = humanShieldGeneration + 1
    Signal(SIG_HUMAN_SHIELD)
    humanShieldPose:Release()
    if not boolDying then
        local animation = boolWalking and getWalkingState() or eAnimState.standing
        setOverrideAnimationState(animation, animation, true, nil, true)
        if reason == "melee" and previousCarrier then
            startFleeing(previousCarrier)
            humanShieldEscapeSprint = true
            setSpeedEnv(unitID, SPRINT_SPEED)
            runFromHumanShieldCarrier(previousCarrier)
        elseif boolStartAerosolBehaviour then
            queueEventThread("behaviour", threadStateStarter, 1)
        end
    end
    return true
end

function civilianPhoneCall(duration)
    local current = GG.CivilianUnitInternalLogicActive and GG.CivilianUnitInternalLogicActive[unitID]
    if not current or current.behaviour ~= "phone" then return end
    Signal(SIG_INTERNAL)
    SetSignalMask(SIG_INTERNAL)
    setOverrideAnimationState(eAnimState.slaved, eAnimState.standing, true, nil, true)
    Show(cellphone1)
    local endFrame = Spring.GetGameFrame() + math.ceil(duration * 30 / 1000)
    repeat
        PlayAnimation("UPBODY_PHONE", lowerBodyPieces, 1.0)
        Sleep(100)
    until Spring.GetGameFrame() >= endFrame
    Hide(cellphone1)
    local state = boolWalking and getWalkingState() or eAnimState.standing
    setOverrideAnimationState(state, state, true, nil, true)
    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.ended, "phone")
end

function startPhoneCall(duration)
    if humanShieldCarrier or bodyConfig.boolInfluenced or bodyConfig.boolArmed then return false end
    if passengerTransport and passengerTransport:IsActive() then return false end
    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.started, "phone")
    queueEventThread("behaviour", civilianPhoneCall, 1, duration)
    return true
end

orgHousePosTable = {}
rpgCarryingTypeTable = getRPGCarryingCivilianTypes(UnitDefs)
local myGun = ak47
function setDefaultBodyConfig()
   bodyConfig.boolArmed = false 
    bodyConfig.boolRPGArmed = false
    bodyConfig.boolWounded = false
    bodyConfig.boolInfluenced = false
    bodyConfig.boolCoverWalk = false
    rpgCarryingTypeTable = getRPGCarryingCivilianTypes(UnitDefs)
    bodyConfig.boolRPGCarrying = rpgCarryingTypeTable[unitDefID] ~= nil 
end

function bagDanglignDiagnostics()  
    -- echo("civilian Bag Physics Diangostic Loop in civilian is active at " .. locationstring(unitID))
    Show(ShoppingBag)
    if Handbag then Show(Handbag) end

    while true do
        for _,axis in ipairs({x_axis, y_axis, z_axis}) do
            resetAll(unitID)
            for i=1,360, 5 do
                WTurn(LowArm1, axis, math.rad(i),0)
                WTurn(LowArm2, axis, math.rad(i),0)
                WTurn(ShoppingBag, 1, math.rad(math.random(-360,360)), 0)
                addBagsSwingImpulse()
                Sleep(5000)
                WaitForTurns(ShoppingBag)
                WaitForTurns(Handbag)                
            end
        end
    end
end

function script.Create()
    Move(root, y_axis, -3 * idleCalibration.rootScale, 0)

    if UnitDefs[unitDefID].name == "civilian_western0" then
        gunsTable[#gunsTable + 1 ] = piece('Pistol')
        walkMotionExcludeTable[ShoppingBag]=ShoppingBag
        if Handbag then
            walkMotionExcludeTable[Handbag]=Handbag
        end
    end

    MilitiaMask = randomMultipleByNameOrDefault("MilitiaMask")
    if maRa() and MilitiaMask then setCivilianMask(true) end

    --Handbag does not rotate with the pieces, its 
    cofee = randomMultipleByNameOrDefault("cofee")
    assert(cofee)
    myGun = getSafeRandom(gunsTable, gunsTable[1])
    makeWeaponsTable(myGun)

    variousBodyConfigs()
 
    home.x, home.y, home.z = spGetUnitPosition(unitID)
    bodyBuild()

    setupAnimation()
    noTPoses(15, 0) -- Establish a resting pose before the deferred state machines.
    --if myTeamID ~= gaiaTeamID then  
    --    --StartThread(spitRostTest)
    --    todo("Civilian shopping bag diagnostics loop Activate")
    --    StartThread(bagDanglignDiagnostics)
    --    return
    --end
   

    setOverrideAnimationState(eAnimState.standing, eAnimState.standing, true, nil, false)
    --StartThread(animationTestLoop)
    StartThread(headAnimationLoop)
    StartThread(speedControl)
    StartThread(noCapesControl, LowArm1, LowArm2)
    if Spring.GetUnitTransporter(unitID) then onCivilianBoarded() end
  
    orgHousePosTable = sharedComputationResult("orgHousePosTable",
                                               computeOrgHouseTable, UnitDefs,
                                               math.huge, GameConfig)
    StartThread(rainyDayCare)
end

function animationTestLoop()
    while true do
        noTPoses()
        Sleep(1000)
        resetAll(unitID)
        WaitForTurns(upperBodyPieces) 
        WaitForTurns(lowerBodyPieces)
        Sleep(1000) 
    end

end

function umbrellaCondition(boolSunUmbrella)
    return not humanShieldCarrier and not passengerTransport:IsActive() and
        isANormalDay() and (isRaining() or boolSunUmbrella and not isNight())
end

function rainyDayCare()
    if not TablesOfPiecesGroups["Umbrella"] then return end
    umbrellaIndex = (unitID % #TablesOfPiecesGroups["Umbrella"] )+1
    local Umbrella = TablesOfPiecesGroups["Umbrella"][umbrellaIndex]
    local boolSunUmbrella = randChance(10)

    while Umbrella do
        if umbrellaCondition(boolSunUmbrella) then
            while umbrellaCondition(boolSunUmbrella) do
                Show(Umbrella)
                Sleep(15000)
            end
            Hide(Umbrella)
        end
        Sleep(10000)
    end
end

function noCapesControl(leftPiece, rightPiece)
    local coats = TablesOfPiecesGroups.Coat
    if not coats then return end
    local getPosition = Spring.GetUnitPiecePosition
    local deg, atan2, abs = math.deg, math.atan2, math.abs
    local floor, min = math.floor, math.min

    -- Three poses per arm, followed by three combined poses.
    local function armPose(arm, restAngle)
        local x, _, z = getPosition(unitID, arm)
        local angle = deg(atan2(x, z))
        if abs(angle - restAngle) < 10 then return end
        for i = 0, 2 do
            if inLimit(i * 35, angle, (i + 1) * 35) then return i end
        end
    end

    hideT(coats)
    local visible
    while true do
        local left = armPose(leftPiece, 100)
        local right = armPose(rightPiece, -100)
        local index = 1
        if left and right then
            index = min(8 + floor((left + right) / 2), 10)
        elseif left then
            index = 2 + left
        elseif right then
            index = 5 + right
        end
        local nextPiece = coats[index]
        if nextPiece ~= visible then
            if visible then Hide(visible) end
            Show(nextPiece)
            visible = nextPiece
        end
        Sleep(250)
    end
end

-- A disguise can walk briskly without interrupting an injury sprint or panic.
local disguiseWalkSpeed

function setDisguiseCatchUp(active)
    disguiseWalkSpeed = active and 0.8 or nil
    if damagedCoolDown <= 0 and GG.GlobalGameState == GameConfig.game.states.normal then
        setSpeedIntern(unitID, disguiseWalkSpeed or NORMAL_WALK_SPEED)
    end
end

function speedControl()
    Sleep(100)
    setSpeedIntern(unitID, disguiseWalkSpeed or NORMAL_WALK_SPEED)
    while true do

    if damagedCoolDown > 0 then
        setSpeedIntern(unitID, SPRINT_SPEED) 
        while damagedCoolDown > 0 do
            Sleep(100)
            damagedCoolDown = damagedCoolDown -10

        end
        setSpeedIntern(unitID, disguiseWalkSpeed or NORMAL_WALK_SPEED)
    end

    if GG.GlobalGameState ~= GameConfig.game.states.normal  then
        setSpeedIntern(unitID, 0.85)
        while GG.GlobalGameState ~= GameConfig.game.states.normal do
            Sleep(1000)
            if  GG.CityAreaState and GG.CityAreaState.getDangerAtLocation then
                x,y, z = spGetUnitPosition(unitID)
                normalizedDanger =GG.CityAreaState:getDangerAtLocation(x,z)
                if normalizedDanger > 0.5 then
                    setSpeedIntern(unitID, normalizedDanger)
                end
            end
        end
        setSpeedIntern(unitID, disguiseWalkSpeed or NORMAL_WALK_SPEED)
    end

    Sleep(500)
    end
end

function headAnimationLoop()
    while not boolDying do
        if boolAiming == false and not boolStunImpact and not humanShieldCarrier and
           not passengerTransport:OwnsUpperBody() then
            WaitForTurns(Head1)
            while not boolDying and (surrendering or humanShieldCarrier or passengerTransport:OwnsUpperBody()) do Sleep(100) end
            if boolDying then return end
            headTurnValue = math.random(-10,10)
            if TablesOfPiecesGroups["Eye"] then
                rx,ry,rz = math.random(-40,40)/10, math.random(-40,40)/10, math.random(-40,40)/10
                tP(TablesOfPiecesGroups["Eye"][1],rx,ry,rz, 16)
                tP(TablesOfPiecesGroups["Eye"][2],rx,ry,rz, 16)
            end
            Turn(Head1,y_axis, math.rad(headTurnValue), 1)
            WaitForTurns(Head1)
        end
    interval = math.random(500, 5000)
    Sleep(interval)
    end
end

function attachLoot()
    if humanShieldCarrier then return end
    transportID =  Spring.GetUnitIsTransporting(unitID) 
    if not transportID then 
       val = math.random(1,25)
       Sleep(val)
       if humanShieldCarrier then return end
       lootID = createUnitAtUnit(myTeamID, "civilianloot", unitID)
       if lootID then
       Spring.UnitAttach( unitID, lootID, UpBody)
       end
    end
end

function throwPayloads()
    if lootID and doesUnitExistAlive(lootID) then Spring.UnitDetach(lootID) end
    Hide(ShoppingBag)
    Hide(SittingBaby)
    Hide(trolley)
    Hide(Handbag)
end


function bodyBuild()
    if walkingStick then setWalkingStick(false) end
    hideAll(unitID)
    setCivilianMask(false)
    Show(UpBody)
    Show(center)
    showT(TablesOfPiecesGroups["UpLeg"])
    showT(TablesOfPiecesGroups["LowLeg"])
    showT(TablesOfPiecesGroups["LowArm"])
    showT(TablesOfPiecesGroups["UpArm"])
    local head = showOnePiece(TablesOfPiecesGroups["Head"], unitID)
    if officeHair then Show(officeHair) end
    if crossflow and MilitiaMask ~= map.MilitiaMask1 then Show(crossflow) end
    if adSpace and head == Head1 then Show(adSpace) end
    showT(TablesOfPiecesGroups["Feet"])
    if TablesOfPiecesGroups["Hand"] then showT(TablesOfPiecesGroups["Hand"]) end
    if TablesOfPiecesGroups["Suit"] and randChance(75) then showT(TablesOfPiecesGroups["Suit"]) end
    if TablesOfPiecesGroups["Eye"] then showT(TablesOfPiecesGroups["Eye"]) end
    if TablesOfPiecesGroups["Deco"] and bodyConfig.boolHasDeco then 
        decoPiece, index= showOnePiece(TablesOfPiecesGroups["Deco"], unitID)       
        showAllSubsSpinsOfPiece(TablesOfPiecesGroups, "Deco", index)
    elseif courierPack and adSpace and head == Head1 then
        -- The original Deco draw already includes a pack, vests and a second
        -- torso. Use its empty slot so none of those variants overlap or vanish.
        Show(courierPack)
    end

    if math.random(0, 4) > 3 or GG.GlobalGameState ~=  GameConfig.game.states.normal then setCivilianMask(true) end

    if bodyConfig.boolArmed == true then
        setCivilianMask(true)
        if bodyConfig.boolRPGCarrying == true then
            bodyConfig.boolRPGArmed = true
            RPG7 = piece("RPG7")
            RPG7Rocket = piece("RPG7Rocket")

            Show(RPG7)
            Show(RPG7Rocket)
        else
            Show(myGun)
            Show(molotow)
        end
        return
    end

    if GG.GlobalGameState == GameConfig.game.states.normal  then
       dropLoot()
    end
 

    if bodyConfig.boolLoaded == true and bodyConfig.boolWounded == false then
       if  bodyConfig.boolHandbag and Handbag then         
            if maRa() then
                Show(Handbag);               
            end
            handBagConfig  = bagAlignment.add(unitID, Handbag, parentPieceMap, math.pi/2, 3)
            assert(handBagConfig)
            bagAlignment.wake(1000)        
        end

        if carriesShoppingBag() then
            Show(ShoppingBag);
            shoppingBagConfig  = bagAlignment.add(unitID, ShoppingBag, parentPieceMap, math.pi/2, 3)
            assert(shoppingBagConfig)
            bagAlignment.wake(1000) 
            return
        end

        if iShoppingConfig == 2 then
            Show(SittingBaby);
            return
        end

        if iShoppingConfig == 3 then
            Show(trolley);
            return
        end       
    end
end

function carriesShoppingBag()
    return iShoppingConfig == 1
end

function hideAllProps()
    if stickVisible then setWalkingStick(false) end
    setCivilianMask(false)
    Hide(ak47)    
    hideT(TablesOfPiecesGroups["Weapons"])
    Hide(molotow)
    bodyConfig.boolLoaded = false
    bodyConfig.boolWounded = false
    hideT(TablesOfPiecesGroups["cellphone"])
    Hide(cofee)
    Hide(cigarett)
    Hide(ShoppingBag)
    Hide(SittingBaby)
    Hide(trolley)
    Hide(Handbag)
end
---------------------------------------------------------------------ANIMATIONLIB-------------------------------------
---------------------------------------------------------------------ANIMATIONLIB-------------------------------------
---------------------------------------------------------------------ANIMATIONS-------------------------------------
-- +STOPED+---------------------------------------------------+    +----------------------------+
-- |                                                          |    |Aiming/Assaultanimation:    |
-- |  +--------------+         +----------------------------+ |    |Stick                       |
-- |  |Transfer Pose |         |Idle Animations:            | |    |Molotowcocktail             |
-- |  +--------+----++         |talk Cycle, debate-intensity| |    |Fist                        |
-- |           ^    ^          |stand alone idle:           | |    |                            |
-- |           |    |          |cellphone,                  | |    |                            |
-- |           |    |          |smoking, squatting          | |    |                            |
-- |           |    +--------->+prayer                      | |    |                            |
-- |           |    |          |sleep on street             | |    |                            |
-- |           |    |          +----------------------------+ |    +----------------------------+
-- |           |    |          +----------------------------+ |
-- |           |    |          |   ReactionAnimation:       | |    +----------------------------+
-- |           |    |          |           Catastrophe:     | |    | Hit-Animation              |
-- |           |    |          |             filming        | |    |touch Wound/ hold wound     |
-- |           |    +--------->+             whailing       | |    |                            |
-- |           |    |          |             Protesting     | |    |                            |
-- |           |    |          +----------------------------+ |    |                            |
-- |           |    |          +-------------------------+    |    |                            |
-- |           |    +----------> Hit Animation           |    |    |                            |
-- |           |               | touch Wound/ hold wound |    |    +----------------------------+
-- +----------------------------------------------------------+
-- +-Walking+-------------------------------------------------+  +-------------------------------------+
-- |           v                                              |  |Death Animation                      |
-- | +---------+-------------------------+                    |  |Blasteded                            |
-- | |Transfer Pose|TransferPose Wounded +<--+                |  |Swirlingng                           |
-- | +-----------------------------------+   |                |  |Suprised                             |
-- +-----------------------------------------v----------------+  Collapsing, Shivering, Coiling Up     |
-- |    Walk Animation:                                       |  |                                     |
-- |walk Cycles: Normal/ Wounded/ Carrying/ Cowering/Run      |  +-------------------------------------+
-- |-----------------------------------------------------------

-- Animation StateMachine
-- Every Animation optimized for fast blending
-- Health movement loops
-- Allows for External Override
-- AnimationStates have abort Condition
-- Animations can be diffrent depending on buildScript (State_Idle/Walk Animation loaded)
-- Usually the Lower animation state is the master- but the upper can detach, so seperate upper Body Animations are possible

uppperBodyAnimations = {
    [eAnimState.aiming] = {[1] = "UPBODY_AIMING"},
    [eAnimState.slaved] = {[1] = "SLAVED"},
    [eAnimState.idle] = {
        [1] = "SLAVED",
        [2] = "UPBODY_PHONE",
        [3] = "UPBODY_CONSUMPTION"
    },
    [eAnimState.filming] = {[1] = "UPBODY_FILMING", [2] = "UPBODY_PHONE"},
    [eAnimState.wailing] = {[1] = "UPBODY_WAILING1", [2] = "UPBODY_WAILING2"},
    [eAnimState.talking] = {
        [1] = "UPBODY_AGGRO_TALK",
        [2] = "UPBODY_NORMAL_TALK"
    },
    [eAnimState.walking] = {[1] = "UPBODY_LOADED"},
    [eAnimState.protest] = {[1] = "UPBODY_PROTEST"},
    [eAnimState.handsup] = {[1] = "UPBODY_HANDSUP"}
}

lowerBodyAnimations = {
    [eAnimState.walking] = {[1] = "WALKCYCLE_UNLOADED"},
    [eAnimState.wounded] = {[1] = "WALKCYCLE_WOUNDED"},
    [eAnimState.coverwalk] = {[1] = "WALKCYCLE_COVERWALK"},
    [eAnimState.trolley] = {[1] = "WALKCYCLE_ROLLY"}

}

accumulatedTimeInSeconds = 5
-- Called once at the start of a stun interrogation by the impact gadget.
-- A finite thread owns the pose briefly; ordinary animation resumes afterwards.
local function stunImpactAnimation()
    for pulse = 1, 3 do
        if boolDying then return end
        local lean = (pulse % 2 == 0) and -8 or 12
        Turn(UpBody, x_axis, math.rad(lean), 12)
        Turn(UpArm1, x_axis, math.rad(-40), 14)
        Turn(UpArm2, x_axis, math.rad(-40), 14)
        Turn(LowArm1, x_axis, math.rad(-65), 14)
        Turn(LowArm2, x_axis, math.rad(-65), 14)
        Turn(UpLeg1, x_axis, math.rad(-18), 10)
        Turn(UpLeg2, x_axis, math.rad(-18), 10)
        Turn(LowLeg1, x_axis, math.rad(30), 10)
        Turn(LowLeg2, x_axis, math.rad(30), 10)
        spawnCegAtPiece(unitID, UpBody, "interrogation_stun")
        Sleep(120)
    end
    if boolDying then return end
    Turn(UpBody, x_axis, math.rad(28), 4)
    Turn(Head1, x_axis, math.rad(20), 4)
    Sleep(840)
    if boolDying then return end
    resetT(lowerBodyPiecesNoCenter, 4)
    resetUpperBodyNoTPose()
    boolStunImpact = false
    local state = boolWalking and getWalkingState() or eAnimState.standing
    setOverrideAnimationState(state, state, true, nil, true)
end

function startInterrogationStun()
    if boolStunImpact or humanShieldCarrier then return end
    if passengerTransport then passengerTransport:Stop(false) end
    if gatheringParticipation then gatheringParticipation:Stop(nil, false) end
    paradeParticipation:Stop(false)
    if stickVisible then setWalkingStick(false) end
    boolStunImpact = true
    StartThread(stunImpactAnimation)
end

function script.HitByWeapon(x, z, weaponDefID, damage)
    if boolDying then return damage end
    lastDamageDirX, lastDamageDirZ = x or 0, z or 0
    if humanShieldCarrier then return damage end
    if bodyConfig.boolInfluenced then return damage end
    if gatheringParticipation then gatheringParticipation:Stop(nil, false) end
    paradeParticipation:Stop(false)
    if weaponDefID == stunPistolDefID then return damage end
    transportID = spGetUnitIsTransporting(unitID)
    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.ended, "wounded")
    if  transportID then --if holds loot        
        Spring.UnitDetach(transportID)
    end
    clampedDamage = math.max(math.min(damage, 10), 35)
    StartThread(delayedWoundedWalkAfterCover, clampedDamage)
    accumulatedTimeInSeconds = accumulatedTimeInSeconds + clampedDamage
    bodyConfig.boolCoverWalk = true
    bodyConfig.boolLoaded = false
    bodyConfig.boolWounded = true
    if damage > 10 and randChance(10) then
        -- conditionalEcho(boolDebugActive, "Damage to civilian drawing blood at "..locationstring(unitID))
        bloodyHell= {"bloodspray", "bloodslay"}
        StartThread(spawnCegAtPiece, unitID, Head1, bloodyHell[math.random(1,2)])
    end
    bodyBuild()
    --Set coverwalk or wounded walk
    StartThread(setAnimationState, getWalkingState(), getWalkingState())
    damagedCoolDown = damagedCoolDown + (damage )
end

function setCivilianUnitInternalStateMode(unitID, State, name)
    if humanShieldCarrier then return false end
    if bodyConfig.boolInfluenced and name ~= 'aerosol' then return end
    assert(State)
    if not GG.CivilianUnitInternalLogicActive then
        GG.CivilianUnitInternalLogicActive = {}
    end

    local behaviour = name or "unknown"
    if behaviour ~= "parade" or State ~= GameConfig.civilians.activityStates.started then
        if gatheringParticipation then gatheringParticipation:Stop(nil, false) end
        paradeParticipation:Stop(false)
    end
    local currentState = GG.CivilianUnitInternalLogicActive[unitID]
    if humanShieldEscapeSprint and
       (State ~= GameConfig.civilians.activityStates.started or behaviour ~= "fleeing") then
        humanShieldEscapeSprint = false
        setSpeedEnv(unitID, NORMAL_WALK_SPEED)
    end
    if type(currentState) == "table" and currentState.behaviour == "pray" and
       (State ~= GameConfig.civilians.activityStates.started or behaviour ~= "pray") then
        -- A signal can terminate pray() before its normal speed cleanup.
        setSpeedEnv(unitID, NORMAL_WALK_SPEED)
    end

    -- conditionalEcho(boolDebugActive, unitID .. " civilian internal logic " ..
    --                 State .. " " .. behaviour)
    GG.CivilianUnitInternalLogicActive[unitID] = {
        state = State,
        behaviour = behaviour,
    }
end

filmLocation = {}
boolStartFilming = false
function startFilmLocation(ux, uy, uz, time)
    if humanShieldCarrier then return false end
    if passengerTransport and passengerTransport:IsActive() then return false end
    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.started, "filming")
    filmLocation.x=ux
    filmLocation.y=uy
    filmLocation.z=uz
    filmLocation.time = time
    filmLocation.hostage, filmLocation.active = nil, false
    boolStartFilming = true
    queueEventThread("behaviour", threadStateStarter, 250)
    return true
end

function startFilmingHostage(carrierID, durationMs)
    if not GG.HumanShield or not GG.HumanShield.CanWitness(unitID, carrierID) then return false end
    local x, y, z = Spring.GetUnitPosition(carrierID)
    if not x or not externalInterruptCivilian() then return false end
    Spring.GiveOrderToUnit(unitID, CMD.STOP, {}, {})
    Spring.ClearUnitGoal(unitID)
    if not startFilmLocation(x, y, z, durationMs) then return false end
    filmLocation.hostage = carrierID
    return true
end

function isFilmingHostage(carrierID, includePending)
    local activity = (GG.CivilianUnitInternalLogicActive or {})[unitID]
    return filmLocation.hostage == carrierID and filmLocation.time > 0
        and (filmLocation.active or (includePending and boolStartFilming))
        and type(activity) == "table" and activity.state == GameConfig.civilians.activityStates.started
        and activity.behaviour == "filming"
end

function stopFilmingHostage()
    if filmLocation.hostage then externalInterruptCivilian() end
end

wailingTime = 0
boolStartWailing = false
function startWailing(time)
    if humanShieldCarrier then return false end
    if passengerTransport and passengerTransport:IsActive() then return false end
    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.started, "wailing")
    wailingTime = time
    boolStartWailing = true
    queueEventThread("behaviour", threadStateStarter, 250)
    return true
end

chattingTime = 0
chatPartner = nil
boolStartChatting = false
function startChatting(time, chatPartners)
    if humanShieldCarrier then return false end
    if passengerTransport and passengerTransport:IsActive() then return false end
    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.started, "talk")
    chattingTime = time
    chatPartner = chatPartners
    boolStartChatting = true
    queueEventThread("behaviour", threadStateStarter, 250)
    return true
end

attackerID = 0
boolStartFleeing = false 
function startFleeing(enemyID)
    if GG.RefugeeExitGuards and GG.RefugeeExitGuards.ControlsMovement(unitID) then return false end
    if humanShieldCarrier then return false end
    if passengerTransport and passengerTransport:IsActive() then return false end
    attackerID = enemyID
    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.started, "fleeing")
    boolStartFleeing = true
    queueEventThread("behaviour", threadStateStarter, 250)
    return true
end

boolStartPeaceFullProtest = false
socialEngineerID = nil
function startPeacefullProtest( id)
    if boolDying or boolStunImpact or bodyConfig.boolInfluenced or boolStartAerosolBehaviour or
        bodyConfig.boolWounded or bodyConfig.boolCoverWalk or Spring.GetUnitTransporter(unitID) or
        civilianIntercepts.IsDetained(GG,unitID) or civilianIntercepts.IsStunned(Spring,unitID) or
        (GG.AerosolAffectedCivilians or {})[unitID] then return false end
    if humanShieldCarrier then return false end
    if passengerTransport and passengerTransport:IsActive() then return false end
    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.started, "protest")
	socialEngineerID= id
    boolStartPeaceFullProtest = true
    queueEventThread("behaviour", threadStateStarter, 250)
    return true
end

function noTPoses(range, speed)
    if boolDying then return end
    if humanShieldCarrier or (passengerTransport and passengerTransport:IsActive()) then return end
    if walkingStick then setWalkingStick(true) end
    local bags = bagAlignment.beginPose()
    IdlePoses.apply(idlePieces, unitID, speed, bags and bagAlignment.turn or Turn,
        idleCalibration, stickVisible or bodyConfig.boolLoaded or bodyConfig.boolHandbag or carriesShoppingBag())
    if bags then bagAlignment.finishPose() end
end

function peacefullProtest()
    Signal(SIG_INTERNAL)
    SetSignalMask(SIG_INTERNAL)
    if maRa()== true then
	   makeProtestSign(8, 3, 34, 62, peacfulProtestSignMessages[socialEngineerID % #peacfulProtestSignMessages+ 1], playerName)
    end

    myOffsetX = (math.random(0,15)+ (unitID % 15))*randSign()
    myOffsetZ = (math.random(0,15)+ (unitID % 5))*randSign()

    while doesUnitExistAlive(socialEngineerID) == true do
        PlayAnimation("UPBODY_PROTEST", lowerBodyPieces, 1.0)        
		WaitForTurns(upperBodyPieces)
		pos = {}
		pos.x,_,pos.z = spGetUnitPosition(socialEngineerID)
        if pos.x then
            pos.x = myOffsetX + pos.x 
            pos.z = myOffsetZ + pos.z
        end
	Command(unitID, "go", {x = pos.x, y = 0, z = pos.z})
        addBagsSwingImpulse()
        Sleep(3000)
    end
	GG.SocialEngineeredPeople[unitID] = nil
   resetUpperBodyNoTPose(true)
	hideProtestSign()
    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.ended, "protest")
end

function resetUpperBodyNoTPose(boolWait)
    local randSpeed = math.random(20, 30)/10
    noTPoses(15.0, randSpeed)
    if boolWait then
      WaitForTurns(upperBodyPieces)
    end
end

local gatheringStonePieces = {Spring.GetUnitPieceMap(unitID).stone1, Spring.GetUnitPieceMap(unitID).stone2}
local gatheringSign, gatheringPhone = false, false
local function hideGatheringStones()
    for i=1,2 do if gatheringStonePieces[i] then Hide(gatheringStonePieces[i]) end end
end
local function gatheringFreeHands()
    return not bodyConfig.boolLoaded and not bodyConfig.boolHandbag and
        not bodyConfig.boolCarrysBaby and not bodyConfig.boolTrolley and not carriesShoppingBag()
end
-- Surrender only borrows the arms. Walking, stopping, and death continue
-- through their regular states, including after a cancelled incident.
function borderSurrender(mode)
    if mode=="release" then
        surrendering=false
        if not boolDying and not humanShieldCarrier and not boolStunImpact then
            local state=boolWalking and getWalkingState() or eAnimState.standing
            setOverrideAnimationState(state,state,true,nil,true)
        end
        return true
    end
    if boolDying or humanShieldCarrier or boolStunImpact or boolAiming or boolBomberCharging
        or bodyConfig.boolArmed or bodyConfig.boolProtest or bodyConfig.boolInfluenced or bodyConfig.boolWounded
        or not gatheringFreeHands() or (GG.AerosolAffectedCivilians or {})[unitID]
        or civilianIntercepts.IsDetained(GG,unitID) or passengerTransport:IsActive() then return false end
    if mode=="surrender" then
        surrendering=true
        setOverrideAnimationState(eAnimState.handsup,eAnimState.standing,true,nil,true)
    end
    return true
end

gatheringParticipation = newGatheringParticipation({
    signal=SIG_GATHERING, started=GameConfig.civilians.activityStates.started,
    ended=GameConfig.civilians.activityStates.ended, queue=queueEventThread,
    releaseKey=GatheringAnimations.releaseKey,
    eligible=function()
        return not boolDying and not humanShieldCarrier and not boolBomberCharging and
            GG.GlobalGameState==GameConfig.game.states.normal and spGetUnitTeam(unitID)==gaiaTeamID and
            not bodyConfig.boolInfluenced and not bodyConfig.boolArmed and not bodyConfig.boolWounded and
            not bodyConfig.boolCoverWalk and not boolStunImpact and not boolAiming and damagedCoolDown<=0 and
            not civilianIntercepts.IsDetained(GG,unitID) and not civilianIntercepts.IsStunned(Spring,unitID) and
            not Spring.GetUnitTransporter(unitID) and not (GG.DisguiseCivilianFor or {})[unitID] and
            not (GG.AerosolAffectedCivilians or {})[unitID]
    end,
    freeHands=gatheringFreeHands,
    stoneAvailable=function() return gatheringStonePieces[1] or gatheringStonePieces[2] end,
    mask=function(visible) gatheringMaskVisible=visible; updateWeatherMask() end,
    props=function(visible,role)
        if not visible then
            hideGatheringStones()
            if gatheringSign then hideProtestSign(); gatheringSign=false end
            if gatheringPhone then Hide(cellphone1); gatheringPhone=false end
        elseif role=="sign" and not gatheringSign then
            makeProtestSign(8,3,34,62,signMessages[unitID%#signMessages+1],playerName)
            gatheringSign=true
        elseif role=="filming" then Show(cellphone1); gatheringPhone=true end
    end,
    hideStones=hideGatheringStones,
    holdStone=function()
        hideGatheringStones()
        local variant=unitID%2+1
        if not gatheringStonePieces[variant] then variant=3-variant end
        if gatheringStonePieces[variant] then Show(gatheringStonePieces[variant]) end
        return variant
    end,
    release=function(target,variant,token)
        if GG.CivilianGatherings then GG.CivilianGatherings:ReleaseStone(unitID,token,target,variant) end
    end,
    play=function(clip,onFrame) PlayAnimation(clip,lowerBodyPieces,1,onFrame) end,
    restore=function()
        resetUpperBodyNoTPose()
        local animation=boolWalking and getWalkingState() or eAnimState.standing
        setOverrideAnimationState(animation,animation,true,nil,true)
    end,
})
function startGathering(token,kind,role) return gatheringParticipation:Start(token,kind,role) end
function arriveGathering(token) return gatheringParticipation:Arrive(token) end
function stopGathering(token,restore) return gatheringParticipation:Stop(token,restore) end
function isGatheringActive(token) return gatheringParticipation:IsActive(token) end
function throwGatheringStone(token,target) return gatheringParticipation:Throw(token,target) end

local prayerAnimationName = PrayerAnimations.name(1)

-- The same religious gestures work for stationary spectators and followers:
-- the registered prayers touch the upper body only, leaving walking legs free.
paradeParticipation = newParadeParticipation({
    signal = SIG_PARADE,
    activityStates = GameConfig.civilians.activityStates,
    queue = queueEventThread,
    eligible = function()
        return not humanShieldCarrier and not boolDying and
            GG.GlobalGameState == GameConfig.game.states.normal and
            spGetUnitTeam(unitID) == gaiaTeamID and
            not bodyConfig.boolInfluenced and not bodyConfig.boolArmed and
            not bodyConfig.boolWounded and not bodyConfig.boolCoverWalk and
            not bodyConfig.boolLoaded and not boolAiming and damagedCoolDown <= 0 and
            not Spring.GetUnitTransporter(unitID) and
            not (GG.DisguiseCivilianFor or {})[unitID] and
            not (GG.AerosolAffectedCivilians or {})[unitID]
    end,
    selectAnimation = function(callIndex)
        prayerAnimationName = PrayerAnimations.name(callIndex)
    end,
    prepareAnimation = function()
        StartThread(animationStateMachineUpper, UpperAnimationStateFunctions)
    end,
    playAnimation = function()
        PlayAnimation(prayerAnimationName, nil, 1.0)
        WaitForTurns(upperBodyPieces)
    end,
    restoreAnimation = function()
        resetUpperBodyNoTPose()
        local animation = boolWalking and getWalkingState() or eAnimState.standing
        setOverrideAnimationState(animation, animation, true, nil, true)
    end,
})

function startParadeParticipation(callIndex)
    return paradeParticipation:Start(callIndex)
end

function stopParadeParticipation()
    return paradeParticipation:Stop()
end

local function isPraying()
    local state = GG.CivilianUnitInternalLogicActive and GG.CivilianUnitInternalLogicActive[unitID]
    return type(state) == "table" and state.behaviour == "pray" and
           state.state == GameConfig.civilians.activityStates.started
end

local function isPrayerGestureActive()
    return isPraying() or paradeParticipation:IsActive()
end

boolStartPraying = false
function startPraying(callIndex)
    if humanShieldCarrier then return false end
    if passengerTransport and passengerTransport:IsActive() then return false end
    prayerAnimationName = PrayerAnimations.name(callIndex)
    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.started, "pray")
    boolStartPraying = true
    queueEventThread("behaviour", threadStateStarter, 250)
    return true
end

function pray()
    Signal(SIG_INTERNAL)
    SetSignalMask(SIG_INTERNAL)

    local prayerEndFrame = Spring.GetGameFrame() + getPrayDurationInFrames()
    setSpeedEnv(unitID, 0.0)
    -- Cancel any upper-body idle already in progress. The replacement waits
    -- on the shared state, so interruption/watchdog cleanup also releases it.
    StartThread(animationStateMachineUpper, UpperAnimationStateFunctions)

    repeat
        PlayAnimation(prayerAnimationName, nil, 1.0)
        WaitForTurns(upperBodyPieces)
        Sleep(500)
    until Spring.GetGameFrame() >= prayerEndFrame or not isPraying()

    setSpeedEnv(unitID, NORMAL_WALK_SPEED)
    resetUpperBodyNoTPose()
    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.ended, "pray")
end

boolStartAnarchyBehaviour = false
function startAnarchyBehaviour()
    if humanShieldCarrier then return false end
    if passengerTransport and passengerTransport:IsActive() then return false end
    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.started, "anarchy")
    boolStartAnarchyBehaviour = true
    queueEventThread("behaviour", threadStateStarter, 250)
    return true
end

function anarchyBehaviour()   
    -- Give an already-running ambient anarchy job a cancellation owner when
    -- capture interrupts it; its spawned jobs inherit the same signal mask.
    SetSignalMask(SIG_BEHAVIOUR_STATE_MACHINE)
    oldBehaviourState = GameConfig.game.states.normal

    if not GG.AnarchySexCoupleSpawnFrame  then GG.AnarchySexCoupleSpawnFrame = Spring.GetGameFrame() - 1 end

    if GG.AnarchySexCoupleSpawnFrame  + GameConfig.civilians.anarchy.coupleSpawnIntervalSeconds * 30 < Spring.GetGameFrame() and math.random(1,100) == 69 and maRa() ==true then
        StartThread(haveSexTimeDelayed)
        return
    end

    while GG.GlobalGameState ~= GameConfig.game.states.normal do
        -- A phase can change during a yielding animation or movement job.
        -- Remember the phase actually handled so the next one gets its entry action.
        local currentState = GG.GlobalGameState
        local behaviour = normalBehavourStateMachine[currentState]
        if behaviour then
            behaviour(oldBehaviourState, currentState, unitID)
            oldBehaviourState = currentState
        end
        Sleep(250)
    end
    oldBehaviourState = GameConfig.game.states.normal

    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.ended, "anarchy")
end

function haveSexTimeDelayed()
    if not spawnCivilianPairAtBuilding(unitID, gaiaTeamID) and doesUnitExistAlive(unitID) then
        setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.ended, "anarchy")
    end
end

boolStartAerosolBehaviour = false
aeroSolType = "undefinedAerosolState"
function startAerosolBehaviour(extAerosolStateToSet)
    -- A hostage remains subject to externally applied aerosol effects.
    if humanShieldCarrier and GG.HumanShield and GG.HumanShield.Release then
        GG.HumanShield.Release(humanShieldCarrier)
    end
    if passengerTransport then passengerTransport:Stop(false) end
    boolStartAerosolBehaviour= true
    queueEventThread("behaviour", threadStateStarter, 250)
    aeroSolType = extAerosolStateToSet
    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.started, "aerosol")
end

function aeroSolStateBehaviour()
    Signal(SIG_INTERNAL)
    Signal(SIG_COVER_WALK)
    Signal(SIG_PISTOL)
    Signal(SIG_MOLOTOW)
    Signal(SIG_RPG)
    bodyConfig.boolInfluenced = true
    bodyConfig.boolCoverWalk = false
    bodyConfig.boolWounded = false
    bodyConfig.aerosolType = aeroSolType
    local influencedStateMachine = getAerosolInfluencedStateMachine(unitID, UnitDefs,
        aeroSolType, center, UpArm1, UpArm2, Head1, bodyConfig)
    hideAllProps(bodyConfig)
    setOverrideAnimationState(eAnimState.standing, eAnimState.standing, true, nil, true)
    local newState, oldState = aeroSolType, aeroSolType
    while newState ~= "Exit" do
        newState = influencedStateMachine(oldState, newState, unitID)
        if newState ~= "Exit" then Sleep(250) end
        oldState = newState
    end
    if Spring.ValidUnitID(unitID) and not Spring.GetUnitIsDead(unitID) then
        Spring.DestroyUnit(unitID, not bodyConfig.aerosolDrowning, bodyConfig.aerosolDrowning ~= nil)
    end
end

function wailing()
    Signal(SIG_INTERNAL)
    SetSignalMask(SIG_INTERNAL)
    throwPayloads()

    while wailingTime > 0 do
        throwArmsUp()
        duration = PlayAnimation("UPBODY_WAILING"..math.random(1,2), lowerBodyPieces, 1.0)
       wailingTime = wailingTime - frameToMs(duration)
        Sleep(100)
    end
    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.ended ,"wailing")
end

function blendShortestPath(goalRotation, orgRotation, factor)
    local diff = goalRotation - orgRotation

    -- Wrap difference to [-pi, pi]
    diff = (diff + math.pi) % (2 * math.pi) - math.pi

    -- Interpolate along shortest path
    return orgRotation + diff * factor
end


-- Turns a unit smoothly towards another unit
function turnUnitTowardsUnit( blendFactor, startRotation)
    -- Clamp blendFactor to [0, 1]
    local factor = math.max(0.0, math.min(1.0, blendFactor))

    local bx, by, bz = spGetUnitPosition(chatPartner)
    local ux, uy, uz = spGetUnitPosition(unitID)
    if not bx then return startRotation end  -- safety check

    -- Calculate direction vector from unit to target
    local dx, dz = bx - ux, bz - uz

    -- Normalize the direction (avoid division by 0)
    local len = math.sqrt(dx * dx + dz * dz)
    if len == 0 then return startRotation end

    dx, dz = dx / len, dz / len

    -- Calculate facing angle (Spring uses radians, Y-up)
    -- atan2 arguments: (x, z) swapped depending on coordinate system
    local targetRotation = math.atan2(dx, dz)

    -- Interpolate rotation
    local resultRotation = blendShortestPath(targetRotation, startRotation, factor)

    -- Use a direction vector: Euler yaw uses the opposite handedness here.
    local dirX, dirZ = math.sin(resultRotation), math.cos(resultRotation)
    -- Coil's heading approximation can reverse east/west for tiny positive Z
    -- (cos(pi/2) is not exactly zero). Snap cardinal residues before conversion.
    if math.abs(dirX)<1e-5 then dirX=0 end
    if math.abs(dirZ)<1e-5 then dirZ=0 end
    Spring.SetUnitDirection(unitID, dirX, 0, dirZ)
end

function chatting()
    Signal(SIG_INTERNAL)
    SetSignalMask(SIG_INTERNAL)
    Signal(SIG_UP) -- Stop an old idle from overwriting the first talking frames.
    noTPoses(15, 3)
    setOverrideAnimationState(eAnimState.slaved, eAnimState.standing, true, nil, true)
    -- conditionalEcho(boolDebugActive, "Debugging chat civilianscript: active at ".. locationstring(unitID))
    local fx, _, fz = Spring.GetUnitDirection(unitID)
    local startRotation = math.atan2(fx, fz)
    local turnStartFrame = spGetGameFrame()
    local function updateFacing()
        local factor = math.min(1, frameToMs(spGetGameFrame() - turnStartFrame) / 3500)
        turnUnitTowardsUnit(factor, startRotation)
    end
    while 
        chattingTime > 0 and 
        doesUnitExistAlive(chatPartner) and 
        distanceUnitToUnit(unitID, chatPartner) < GameConfig.civilians.conversation.range do
        local iterationStartFrame = spGetGameFrame()
        updateFacing()
        if maRa() then
            if randChance(75) then
                durationFrames = PlayAnimation("UPBODY_NORMAL_TALK", lowerBodyPieces, math.random(10,20)/10, updateFacing)
            else
                durationFrames = PlayAnimation("UPBODY_AGGRO_TALK", lowerBodyPieces, math.random(10,30)/10, updateFacing)
            end     
        else
            playUpperBodyIdleAnimation(updateFacing)
        end
        updateFacing()

       Sleep(100)
       chattingTime = chattingTime - frameToMs(spGetGameFrame() - iterationStartFrame)
    end
    -- conditionalEcho(boolDebugActive, "civilian "..unitID.. " chat has ended")

    resetUpperBodyNoTPose(true)
    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.ended, "talk")
    local state = boolWalking and getWalkingState() or eAnimState.standing
    setOverrideAnimationState(state, state, true, nil, true)
end

function filmingLocation()
    Signal(SIG_INTERNAL)
    SetSignalMask(SIG_INTERNAL)
    Signal(SIG_UP) -- Filming owns the arms until it finishes or is interrupted.
    setOverrideAnimationState(eAnimState.slaved, eAnimState.standing, true, nil, true)
    Show(cellphone1)
    filmLocation.active = true
    while filmLocation.time > 0 do
        if filmLocation.hostage then
            if not GG.HumanShield or not GG.HumanShield.CanWitness(unitID, filmLocation.hostage) then break end
            filmLocation.x, filmLocation.y, filmLocation.z = Spring.GetUnitPosition(filmLocation.hostage)
        end
        durationMs = frameToMs(PlayAnimation("UPBODY_FILMING", lowerBodyPieces, 1.0))
        filmLocation.time = filmLocation.time - durationMs
        setUnitRotationToPoint(unitID, filmLocation.x, filmLocation.y, filmLocation.z)
        Sleep(100)
    end
    Hide(cellphone1)
    filmLocation.hostage, filmLocation.active = nil, false
    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.ended, "filming")
    resetUpperBodyNoTPose(true)
    local state = boolWalking and getWalkingState() or eAnimState.standing
    setOverrideAnimationState(state,state,true,nil,true)
end

function throwArmsUp()
    valr = math.random(80,115)
    vall = math.random(80,115)*-1
    Turn(UpArm1, z_axis, math.rad(valr), 50)
    Turn(UpArm2, z_axis, math.rad(vall), 50)
end

function fleeEnemy(enemyID)
    Signal(SIG_INTERNAL)
    SetSignalMask(SIG_INTERNAL)
    --echo("Actually fleeing a enemy")
    if not enemyID then 
        setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.ended, "fleeing")
        return 
    end  
    throwPayloads()
      
    flightTime =  GameConfig.civilians.panic.maxFlightTimeMs
    while doesUnitExistAlive(enemyID) == true and flightTime > 0 and distanceUnitToUnit(unitID, enemyID) < GameConfig.civilians.panic.radius do
        if GG.RefugeeExitGuards and GG.RefugeeExitGuards.ControlsMovement(unitID) then break end
        throwArmsUp()
        if humanShieldEscapeSprint then
            setSpeedEnv(unitID, SPRINT_SPEED)
            runFromHumanShieldCarrier(enemyID)
        else
            runAwayFrom(unitID, enemyID, GG.GameConfig.civilians.panic.fleeDistance)
        end
        distribution = math.random(1,10)
        Sleep(125 + distribution)
        flightTime = flightTime - 125
    end

    setCivilianUnitInternalStateMode(unitID, GameConfig.civilians.activityStates.ended, "fleeing")
end

function delayedWoundedWalkAfterCover(timeInSeconds)
    setSpeedEnv(unitID, SPRINT_SPEED)
    Signal(SIG_COVER_WALK)
    SetSignalMask(SIG_COVER_WALK)
    Sleep(accumulatedTimeInSeconds * 1000)
    bodyConfig.boolWounded = true
    bodyConfig.boolCoverWalk = false
    setSpeedEnv(unitID, NORMAL_WALK_SPEED)
end

-- Civilian
-- Props:
-- -Abstract Female and Male Skeletton
-- - Bags, Luggage, Crates, Trolleys, Rucksack
-- - Cellphones, Handbags
-- Animation:
-- Walk Animation:
-- - walk Cycle
-- - cowering run Cycle
-- - run Cycle
-- - Carrying Animation

-- Idle-Animation:
-- - talk Cycle, debate-intensity
-- - stand alone idle: cellphone, smoking, squatting
-- - prayer
-- sleep on street
-- ReactionAnimation:
-- Catastrophe:
-- - filming
-- - whailing
-- - Protesting
-- Hit Animation:
-- - touch Wound/ hold wound

-- AttackAnimation:
-- - punching
-- - hitting with stick
-- - throwing molotow cocktail

-- Death Animation:
-- - Blasted
-- - Swirling
-- - Suprised 
-- -Collapsing, Shivering, Coiling Up

function setupAnimation()
    local cached = GetSharedOneTimeResult(animationCacheKey)
    if cached then Animations = cached; return end
    local function switchAxis(axis)
        if axis == z_axis then return y_axis end
        if axis == y_axis then return z_axis end
        return axis
    end
    local offsets = constructSkeleton(unitID, map.center, {0, 0, 0})
    for _,anim in pairs(Animations) do
        for _,keyframe in ipairs(anim) do
            local resolved = {}
            for _,command in ipairs(keyframe.commands) do
                local id = type(command.p) == "string" and map[command.p] or command.p
                -- A missing optional prop must not leave a hole that truncates
                -- the following body commands in this model's keyframe.
                if type(id) == "number" then
                    command.p = id
                    if command.c == "move" then
                        command.t = command.t - offsets[id][command.a]
                    end
                    command.a = switchAxis(command.a)
                    resolved[#resolved + 1] = command
                end
            end
            keyframe.commands = resolved
        end
    end
    SetSharedOneTimeResult(animationCacheKey, Animations)
end

local animCmd = {['turn'] = Turn, ['move'] = Move};

local playback = include("lib_civilian_playback.lua")

function PlayAnimation(animname, piecesToFilterOutTable, speed, onFrame)
    if boolDying or humanShieldCarrier then return 0 end
    if stickVisible and animname ~= "WALKCYCLE_UNLOADED" and piecesToFilterOutTable ~= upperBodyPieces then
        setWalkingStick(false)
    end
    local speedFactor = speed or 1.0

    local startTimeFrame = spGetGameFrame()

    local requestedName = animname
    animname = ConversationAnimations.select(animname, previousConversationClip[animname])
    previousConversationClip[requestedName] = animname
    local anim = Animations[animname];
    if not anim then
        echo("animation named:"..animname .." does not exist")
        if requestedName:sub(1,7) == "UPBODY_" and not isPrayerGestureActive()
            and not (piecesToFilterOutTable and (piecesToFilterOutTable[UpArm1] or piecesToFilterOutTable[UpArm2])) then
            noTPoses(15, 3)
        end
        return 0
    end
    local frames, filter = playback.selectFrames(anim, piecesToFilterOutTable, upperBodyPieces, lowerBodyPieces)
    local sleep, scale = Sleep, math.abs(1 / speedFactor)
    local dispatch = playback.dispatch
    local needsFreeHands = playback.freeHandClips[requestedName]
    for i = 1, #frames do
        while boolStunImpact do sleep(33) end
        if boolDying or humanShieldCarrier then return 0 end
        if onFrame then onFrame(i) end
        local frame = frames[i]
        if #frame.commands > 0 then
            local passenger = passengerTransport and passengerTransport:IsActive() and passengerTransport
            local protectUpper = (needsFreeHands and bodyConfig.boolLoaded
                and (bodyConfig.boolShoppingLoaded or bodyConfig.boolHandbag))
                or (gatheringParticipation and gatheringParticipation:OwnsUpperBody()
                and requestedName ~= gatheringParticipation.animation)
                or (isPrayerGestureActive() and animname ~= prayerAnimationName)
                or (swatUntil and animname ~= "UPBODY_SWAT_AD" and spGetGameFrame() < swatUntil
                    and UpperAnimationState == eAnimState.walking)
            dispatch(frame.commands, speedFactor, animCmd, bagAlignment, filter,
                protectUpper and upperBodyPieces, passenger, boolStunImpact)
        end
        -- Empty frames still carry callbacks and interruption points.
        if i < #frames then sleep((frames[i+1].time - frame.time) * 33 * scale) end
    end
    addBagsSwingImpulse()

    return spGetGameFrame() - startTimeFrame
end

function addBagsSwingImpulse()
    bagAlignment.wake(1000)
    --has handbag
    if carriesShoppingBag() and shoppingBagConfig  then  shoppingBagConfig.iterations = shoppingBagConfig.iterations + 2 end
    if bodyConfig.boolHandbag and handBagConfig then handBagConfig.iterations = handBagConfig.iterations + 2 end
end

function constructSkeleton(unit, piece, offset)
    if (offset == nil) then offset = {0, 0, 0}; end

    local bones = {};

    local info = Spring.GetUnitPieceInfo(unit, piece);

    for i = 1, 3 do info.offset[i] = offset[i] + info.offset[i]; end

    bones[piece] = info.offset;
    local children = info.children;

    if (children) then
        for i, childName in pairs(children) do
            local childId = map[childName];
            local childBones = constructSkeleton(unit, childId, info.offset);
            for cid, cinfo in pairs(childBones) do
                bones[cid] = cinfo;
            end
        end
    end
    return bones;
end

local locAnimationstateUpperOverride
local locAnimationstateLowerOverride
local locBoolInstantOverride
local locConditionFunction


function attachToTruckNearby()
    T = foreach(getAllNearUnit(unitID, 100),
                        function(id)
                            if TruckTypeTable[spGetUnitDefID(id)] then
                                return id
                            end
                        end
                        )
                if T and #T > 0 then
                    assert(T[1])
                    assert(type(T[1])=="number")
                    Spring.UnitAttach (T[1], unitID, getPieceNrByName(T[1], "attachPoint") )
                end
    end


function tacticalAnarchy()

    local clusters = sharedComputationResult("civilianAnarchyPositionClusters",
        computateClusterNodes, orgHousePosTable, 15, GameConfig)
    local x, y, z = spGetUnitPosition(unitID)
    if not x then return end
    local here = {x=x, y=y, z=z}
    local nearest, bestDistance = nil, math.huge
    for _, cluster in pairs(clusters) do
        local d = distance(here, cluster)
        if d < bestDistance then nearest, bestDistance = cluster, d end
    end

    -- The cached destinations are shared by all pedestrians. Only offset
    -- this person's goal. On steep maps the cluster filter can leave no sites.
    local target = nearest or here
    local radius = GameConfig.civilians.demonstrations.marchRadius
    local goalX = math.max(0, math.min(Game.mapSizeX, target.x + math.random(-radius, radius)))
    local goalZ = math.max(0, math.min(Game.mapSizeZ, target.z + math.random(-radius, radius)))
    Command(unitID, "go", {x=goalX, y=target.y or y, z=goalZ}, {})

    Sleep(1000)

    if bodyConfig.boolArmed == true then

        T = foreach(getAllNearUnit(unitID, 512), function(id)
            if isUnitEnemy(myTeamID, id) == true and Spring.GetUnitIsCloaked(id) ==  false then 
                return id 
            end
        end)

        if T and #T > 0 then
            ed = randT(T) or Spring.GetUnitNearestEnemy(unitID)
            if ed then Command(unitID, "attack", ed, {}) end
        end
    end
end

normalBehavourStateMachine = {
    [GameConfig.game.states.launchLeak] = function(lastState, currentState)
        -- init clause
        if lastState ~= currentState then
            if bodyConfig.boolLoaded == false then
                PlayAnimation("UPBODY_PHONE", lowerBodyPieces)
            end
        end

        -- Going home   
        Command(unitID, "go", {x = home.x, y = home.y, z = home.z}, {})
        Command(unitID, "go", {x = home.x, y = home.y, z = home.z}, {"shift"})

    end,
    [GameConfig.game.states.anarchy] = function(lastState, currentState)
        -- init clause
        if lastState ~= currentState then
            -- Spring.Echo("Civilian entering gamestate anarchy")
            Spring.SetUnitNeutral(unitID, false)
            Spring.SetUnitNoSelect(unitID, true)
            if not Spring.GetUnitIsTransporting(unitID)  and  GG.GlobalGameState ~= GameConfig.game.states.normal and math.random(1,5) == 5 then
                StartThread(attachLoot)
            end

            bodyConfig.boolArmed = randChance( GameConfig.civilians.anarchy.armingPercent)
                Hide(ShoppingBag)
                Hide(Handbag)
                Hide(cofee)
            if bodyConfig.boolArmed == true then
                Show(myGun)
                setCivilianMask(true)
                if maRa()  then
                    attachToTruckNearby()
                end
            else
                bodyConfig.boolProtest = (math.random(1, 10) > 5)
                if bodyConfig.boolProtest == true then
                    playerName = getRandomPlayerName()
                    makeProtestSign(8, 3, 34, 62, signMessages[math.random(1,#signMessages)],playerName)
                    setCivilianMask(true)
                    Show(molotow)
                    setOverrideAnimationState(eAnimState.protest, eAnimState.walking, false)
                end
            end

            -- pick a side - depending on the money
            if fairRandom("JoinASide", 5) == true then
                local enemy = Spring.GetUnitNearestEnemy(unitID)
                local team = enemy and spGetUnitTeam(enemy)
                if team and GG.CivilianTraffic then GG.CivilianTraffic.JoinSide(unitID, team) end
            end
        end
        -- Peaceful bystanders can evacuate; keep armed/protesting anarchy jobs.
        local evacuation = GG.RefugeeEvacuation
        if not bodyConfig.boolArmed and not bodyConfig.boolProtest and evacuation
            and evacuation.Route(unitID,Spring.GetGameFrame()) then
            Sleep(500)
            return
        end
        tacticalAnarchy()
        Sleep(500)

    end,
    [GameConfig.game.states.postLaunch] = function(lastState, currentState)
        -- Register each fleeing pedestrian once, independent of ordinary truck traffic.
        if (GG.DisguiseCivilianFor or {})[unitID] then return end
        if lastState == currentState then return end
        if spGetUnitTeam(unitID) ~= gaiaTeamID then Spring.TransferUnit(unitID, gaiaTeamID) end
        if GG.RefugeeExitGuards then
            GG.RefugeeExitGuards.RegisterWalker(unitID)
            if GG.RefugeeExitGuards.ControlsMovement(unitID) or GG.RefugeeExitGuards.TurningBack(unitID) then return end
        end
        Spring.SetUnitNeutral(unitID, true)
        setOverrideAnimationState(eAnimState.wailing, eAnimState.walking, true, nil, true)
        if maRa() then
            local x, y, z = spGetUnitPosition(unitID)
            if x then
                Command(unitID, "go", {
                    x = math.max(32, math.min(Game.mapSizeX - 32, x + math.random(-100, 100))),
                    y = y,
                    z = math.max(32, math.min(Game.mapSizeZ - 32, z + math.random(-100, 100)))
                })
            end
        else
            runAwayFromPlace(unitID, Game.mapSizeX/2, 0, Game.mapSizeZ/2, 4096)
        end
    end,
    [GameConfig.game.states.gameOver] = function(lastState, currentState)
        setOverrideAnimationState(eAnimState.catatonic, eAnimState.slaved, true,
                                  nil, false)
        setSpeedEnv(unitID, 0)
    end,
    [GameConfig.game.states.pacification] = function(lastState, currentState)
        if lastState ~= currentState then
            dropLoot()
            -- Even Gaia-to-Gaia transfers revoke the pedestrian's route.
            if spGetUnitTeam(unitID) ~= gaiaTeamID then Spring.TransferUnit(unitID, gaiaTeamID) end
            Spring.SetUnitNeutral(unitID, true)
            if bodyConfig.boolArmed == true then
                Hide(myGun)
                Explode(myGun, SFX.FALL + SFX.NO_HEATCLOUD)
                bodyConfig.boolArmed = false
            end

            if bodyConfig.boolProtest == true then
                Explode(ProtestSign, SFX.FALL + SFX.SHATTER + SFX.NO_HEATCLOUD)
            end
            reset(UpBody, 60)
            reset(center, 45)
            Move(center, y_axis, 0, 60 * idleCalibration.centerScale)

            PlayAnimation("UPBODY_HANDSUP")
            setSpeedEnv(unitID, NORMAL_WALK_SPEED)
           
            bodyConfig.boolArmed = false
            bodyConfig.boolProtest = false
            bodyBuild(bodyConfig)
            Command(unitID, "stop")
        end

    end
}


local behaviourDispatcherClosed = false
function threadStateStarter()
    if behaviourDispatcherClosed or humanShieldCarrier then return end
    if passengerTransport and passengerTransport:IsActive() and not boolStartAerosolBehaviour then return end
    if boolStartFilming == true then
        boolStartFilming = false
        -- conditionalEcho(boolDebugActive,"Starting filming at location "..locationstring(unitID))
        StartThread(filmingLocation)
    end
    if boolStartWailing == true then
        boolStartWailing = false
        StartThread(wailing)
    end

    if boolStartChatting == true then
        boolStartChatting = false
        StartThread(chatting)
    end

    if boolStartFleeing == true then
        boolStartFleeing = false
        StartThread(fleeEnemy, attackerID)
    end

    if boolStartPraying == true then
        boolStartPraying = false
        StartThread(pray)
    end

    if boolStartPeaceFullProtest == true then
        boolStartPeaceFullProtest = false
        StartThread(peacefullProtest)
    end

    if boolStartAnarchyBehaviour == true then
        boolStartAnarchyBehaviour = false
        StartThread(anarchyBehaviour)
    end

    if boolStartAerosolBehaviour == true then
        behaviourDispatcherClosed = true
        boolStartAerosolBehaviour = false
        StartThread(aeroSolStateBehaviour)
    end
end


function deferedOverrideAnimationState(AnimationstateUpperOverride,
                                       AnimationstateLowerOverride,
                                       boolInstantOverride, conditionFunction)
    if humanShieldCarrier then return end
    if passengerTransport and passengerTransport:IsActive() then
        AnimationstateLowerOverride = nil
        if passengerTransport:OwnsUpperBody() then AnimationstateUpperOverride = nil end
        if not AnimationstateUpperOverride then return end
    end

    if boolInstantOverride == true then
        if AnimationstateUpperOverride then
            -- echo(unitID.." Starting new Animation State Machien Upper")
            UpperAnimationState = AnimationstateUpperOverride
            StartThread(animationStateMachineUpper, UpperAnimationStateFunctions)
        end
        if AnimationstateLowerOverride and (AnimationstateUpperOverride ~= eAnimState.aiming
            or AnimationstateLowerOverride ~= LowerAnimationState) then
            -- echo(unitID.." Starting new Animation State Machien Lower")
            LowerAnimationState = AnimationstateLowerOverride
            StartThread(animationStateMachineLower, LowerAnimationStateFunctions)
        end

    else
        StartThread(setAnimationState, AnimationstateUpperOverride,
                    AnimationstateLowerOverride)
    end

    if conditionFunction then StartThread(conditionFunction) end
end

function setAnimationState(AnimationstateUpperOverride,
                           AnimationstateLowerOverride)
    if humanShieldCarrier then return end
    if passengerTransport and passengerTransport:IsActive() then
        AnimationstateLowerOverride = nil
        if passengerTransport:OwnsUpperBody() then AnimationstateUpperOverride = nil end
        if not AnimationstateUpperOverride then return end
    end
    -- if we are already animating correctly early out
    if AnimationstateUpperOverride == UpperAnimationState and
        AnimationstateLowerOverride == LowerAnimationState then return end

    Signal(SIG_ANIM)
    SetSignalMask(SIG_ANIM)

    if AnimationstateUpperOverride then boolUpperStateWaitForEnd = true end
    if AnimationstateLowerOverride then boolLowerStateWaitForEnd = true end

    while AnimationstateLowerOverride and boolLowerAnimationEnded == false or
        AnimationstateUpperOverride and boolUpperAnimationEnded == false do
        -- Poll at the original two-tick interval. Only a literal boolean
        -- override needs the intermediate tick to reassert its wait flag.
        if AnimationstateUpperOverride == true or AnimationstateLowerOverride == true then
            Sleep(30)
            if AnimationstateUpperOverride == true then boolUpperStateWaitForEnd = true end
            if AnimationstateLowerOverride == true then boolLowerStateWaitForEnd = true end
            Sleep(30)
        else
            Sleep(66)
        end
    end

    if AnimationstateUpperOverride then
        UpperAnimationState = AnimationstateUpperOverride
    end
    if AnimationstateLowerOverride then
        LowerAnimationState = AnimationstateLowerOverride
    end
    if boolUpperStateWaitForEnd == true then boolUpperStateWaitForEnd = false end
    if boolLowerStateWaitForEnd == true then boolLowerStateWaitForEnd = false end
end

-- <Exposed Function>
function setOverrideAnimationState(AnimationstateUpperOverride,
                                   AnimationstateLowerOverride,
                                   boolInstantOverride, conditionFunction,
                                   boolDecoupledStates)
    if boolStunImpact or humanShieldCarrier then return end
    if passengerTransport and passengerTransport:IsActive() then
        AnimationstateLowerOverride = nil
        if passengerTransport:OwnsUpperBody() then AnimationstateUpperOverride = nil end
        if not AnimationstateUpperOverride then return end
    end
    if surrendering and not boolDying then
        AnimationstateUpperOverride=eAnimState.handsup
        boolDecoupledStates=true
    end
    boolDecoupled = boolDecoupledStates
    locAnimationstateUpperOverride = AnimationstateUpperOverride
    locAnimationstateLowerOverride = AnimationstateLowerOverride
    locBoolInstantOverride = boolInstantOverride or false
    locConditionFunction = conditionFunction or (function() return true end)
    queueEventThread("animation", deferedOverrideAnimationState, 33,
                     locAnimationstateUpperOverride, locAnimationstateLowerOverride,
                     locBoolInstantOverride, locConditionFunction)
end

-- </Exposed Function>
function conditionalFilterOutUpperBodyTable()
    if boolDecoupled == true or boolAiming == true then
        return upperBodyPieces
    else
        return walkMotionExcludeTable
    end
end

function showHideProps(selectedIdleFunction, bShow)
    -- 1 slaved
    if selectedIdleFunction == 2 then
        assert(#TablesOfPiecesGroups["cellphone"])
        index = unitID % (#TablesOfPiecesGroups["cellphone"])
        index = math.min(#TablesOfPiecesGroups["cellphone"], math.max(1, index))
        assert(TablesOfPiecesGroups["cellphone"][index], getUnitName(unitID).." >> "..index)
        showHide(TablesOfPiecesGroups["cellphone"][index], bShow)
    elseif selectedIdleFunction == 3 then -- consumption
        if unitID % 2 == 1 then
            assert(cigarett)
            showHide(cigarett, bShow)
        else
            assert(cofee, UnitDefs[Spring.GetUnitDefID(unitID)].name)
            showHide(cofee, bShow)
        end
    end
end

function playUpperBodyIdleAnimation(onFrame)
    if bodyConfig.boolLoaded == false then
        local selectedIdleFunction = (unitID % #uppperBodyAnimations[eAnimState.idle]) + 1
        if uppperBodyAnimations[eAnimState.idle][selectedIdleFunction] == "SLAVED" then
            noTPoses(15, 2.5)
        end
        showHideProps(selectedIdleFunction, true)
        PlayAnimation(
            uppperBodyAnimations[eAnimState.idle][selectedIdleFunction], nil, nil, onFrame)
        showHideProps(selectedIdleFunction, false)
    elseif bodyConfig.boolCarrysBaby or bodyConfig.boolTrolley then
        PlayAnimation("UPBODY_LOADED", lowerBodyPieces, 1, onFrame)
    else
        -- Bags hang from the hands: keep shoulders down while waiting.
        noTPoses(15, 2.5)
        Sleep(100)
        if onFrame then onFrame() end
    end
end

local function playAerosolAnimation(upper, moving)
    local clip, speed = AerosolAnimations.clip(bodyConfig, upper, moving, Spring.GetGameFrame())
    if not clip then return false end
    PlayAnimation(clip, upper and lowerBodyPieces or upperBodyPieces, speed)
    return true
end

UpperAnimationStateFunctions = {
    [eAnimState.catatonic] = function()
        PlayAnimation(randT(uppperBodyAnimations[eAnimState.wailing]),
                      catatonicBodyPieces)
        return eAnimState.talking
    end,
    [eAnimState.talking] = function()
        if bodyConfig.boolLoaded == false then
            PlayAnimation(randT(uppperBodyAnimations[eAnimState.talking]), lowerBodyPieces)
        else
            playUpperBodyIdleAnimation()
        end
        return eAnimState.talking
    end,
    [eAnimState.standing] = function()
        Sleep(30)
        if bodyConfig.boolInfluenced then
            if playAerosolAnimation(true, false) then return eAnimState.standing end
            PlayAnimation("UPBODY_STANDING_ZOMBIE")
            return eAnimState.walking
        end

        if bodyConfig.boolArmed == true then
            PlayAnimation(randT(uppperBodyAnimations[eAnimState.aiming]),
                          lowerBodyPieces)
            return eAnimState.standing
        end

        if bodyConfig.boolProtest == true then
            PlayAnimation(randT(uppperBodyAnimations[eAnimState.protest]),
                          lowerBodyPieces)
            return eAnimState.standing
        end

        if bodyConfig.boolLoaded == true then
            playUpperBodyIdleAnimation()
            return eAnimState.standing
        end

        noTPoses(15, 2.5)
        WaitForTurns(upperBodyPieces)

        if boolDecoupled == true then
            if math.random(1, 10) > 5 then
                playUpperBodyIdleAnimation()
                resetUpperBodyNoTPose(true)
            end
        end

        return eAnimState.standing
    end,
    [eAnimState.walking] = function()
        if bodyConfig.boolInfluenced then
            if playAerosolAnimation(true, true) then return eAnimState.walking end
            PlayAnimation("UPBODY_WALK_ZOMBIE", walkMotionExcludeTable)
            return eAnimState.walking
        end

        if bodyConfig.boolArmed == true then
            PlayAnimation("UPBODY_LOADED", walkMotionExcludeTable)
            return eAnimState.walking
        end

        if bodyConfig.boolProtest == true then return eAnimState.protest end

        if bodyConfig.boolLoaded == true then
            if bodyConfig.boolShoppingLoaded or bodyConfig.boolHandbag then
                playUpperBodyIdleAnimation()
            else
                PlayAnimation("UPBODY_LOADED", walkMotionExcludeTable)
            end
            return eAnimState.walking
        end

        if bodyConfig.boolLoaded == false then

            if math.random(1, 100) > 75 then
                playUpperBodyIdleAnimation()
                WaitForTurns(upperBodyPieces)
                -- resetT(upperBodyPieces, math.pi,false, true)
                return eAnimState.walking
            else
                if walkingStick then setWalkingStick(true) end
                IdlePoses.walk(idlePieces,unitID,spGetGameFrame(),Turn,idleCalibration)
                if stickVisible then bagAlignment.wake(500) end
                WaitForTurns(upperBodyPieces)
                return eAnimState.walking
            end
        end

        return eAnimState.walking
    end,
    [eAnimState.filming] = function()
        cellID = (unitID % 2) + 1
        Show(TablesOfPiecesGroups["cellphone"][cellID])
        PlayAnimation(randT(uppperBodyAnimations[eAnimState.filming]))
        Hide(TablesOfPiecesGroups["cellphone"][cellID])
        return eAnimState.filming
    end,
    [eAnimState.wailing] = function()
        PlayAnimation(randT(uppperBodyAnimations[eAnimState.filming]))

        return eAnimState.wailing
    end,
    [eAnimState.handsup] = function()
        if surrendering then PlayAnimation("UPBODY_SURRENDER")
        else PlayAnimation(randT(uppperBodyAnimations[eAnimState.handsup])) end
        return eAnimState.handsup
    end,

    [eAnimState.protest] = function()

        PlayAnimation(randT(uppperBodyAnimations[eAnimState.protest]))
        return eAnimState.protest
    end,

    [eAnimState.slaved] = function()
        Sleep(100)
        return eAnimState.slaved
    end,
    [eAnimState.coverwalk] = function()
        Hide(ShoppingBag);
        Hide(SittingBaby);
        Hide(trolley);
        Hide(Handbag);

        Sleep(100)
        Turn(UpArm1, z_axis, math.rad(0), 7)
        Turn(UpArm1, y_axis, math.rad(0), 7)
        Turn(UpArm1, x_axis, math.rad(-120), 7)

        Turn(LowArm1, y_axis, math.rad(0), 7)
        Turn(LowArm1, x_axis, math.rad(-60), 7)
        Turn(LowArm1, z_axis, math.rad(-45), 7)

        Turn(UpArm2, x_axis, math.rad(-120), 7)
        Turn(UpArm2, y_axis, math.rad(0), 7)
        Turn(UpArm2, z_axis, math.rad(0), 7)

        Turn(LowArm2, x_axis, math.rad(-60), 7)
        Turn(LowArm2, y_axis, math.rad(0), 7)
        Turn(LowArm2, z_axis, math.rad(45), 7)
        return eAnimState.coverwalk
    end,
    [eAnimState.wounded] = function()
        Sleep(100)
        return eAnimState.wounded
    end,

    [eAnimState.aiming] = function()
        Sleep(100)
        PlayAnimation(randT(uppperBodyAnimations[eAnimState.aiming]),
                      lowerBodyPieces)
        return eAnimState.aiming
    end

}

LowerAnimationStateFunctions = {
    [eAnimState.standing] = function()
        if bodyConfig.boolInfluenced then
            if playAerosolAnimation(false, false) then return eAnimState.standing end
            PlayAnimation("LOWBODY_STANDING_ZOMBIE")
            return eAnimState.walking
        end

        -- Spring.Echo("Lower Body standing")
        WaitForTurns(lowerBodyPieces)
        resetT(lowerBodyPiecesNoCenter, math.pi, false, true)
        WaitForTurns(lowerBodyPiecesNoCenter)
        Sleep(10)
        return eAnimState.standing
    end,
    [eAnimState.aiming] = function()

        WaitForTurns(lowerBodyPieces)
        resetT(lowerBodyPieces, math.pi, false, true)
        WaitForTurns(lowerBodyPieces)
        Sleep(10)
        return eAnimState.aiming
    end,
    [eAnimState.walking] = function()
        if bodyConfig.boolInfluenced then
            if playAerosolAnimation(false, true) then return eAnimState.walking end
            if maRa() == true then
                PlayAnimation("LOWBODY_WALKING_ZOMBIE")
                return eAnimState.walking
            else
                PlayAnimation(randT(lowerBodyAnimations[eAnimState.wounded]),
                                    conditionalFilterOutUpperBodyTable())
                return eAnimState.walking
            end
        end

        if bodyConfig.boolArmed == true then
            PlayAnimation(randT(lowerBodyAnimations[eAnimState.walking]),
                          conditionalFilterOutUpperBodyTable())
            return eAnimState.walking
        end

        Turn(center, y_axis, math.rad(0), 12)

        if bodyConfig.boolWounded == true then
            PlayAnimation(randT(lowerBodyAnimations[eAnimState.wounded]),
                                conditionalFilterOutUpperBodyTable())
            return eAnimState.walking
        end

        if bodyConfig.boolProtest == true then
            PlayAnimation(randT(lowerBodyAnimations[eAnimState.walking]),
                          upperBodyPieces)
            return eAnimState.walking
        end

        if bodyConfig.boolTrolley == true then
            PlayAnimation(randT(lowerBodyAnimations[eAnimState.walking]),
                          conditionalFilterOutUpperBodyTable())
        else
            PlayAnimation(randT(lowerBodyAnimations[eAnimState.walking]),
                          conditionalFilterOutUpperBodyTable())
        end

        return eAnimState.walking
    end,
    [eAnimState.transported] = function()
        -- The dedicated passenger owner writes the seated/suspended pose.
        Sleep(100)
        return eAnimState.transported
    end,
    [eAnimState.slaved] = function()
        Sleep(100)
        return eAnimState.slaved
    end,
    [eAnimState.coverwalk] = function()
        PlayAnimation(randT(lowerBodyAnimations[eAnimState.wounded]),
                      upperBodyPieces)

        return eAnimState.coverwalk
    end,

    [eAnimState.wounded] = function()
        PlayAnimation(randT(lowerBodyAnimations[eAnimState.wounded]),
                          conditionalFilterOutUpperBodyTable())
        return eAnimState.wounded
    end,
    [eAnimState.trolley] = function()

        PlayAnimation(randT(lowerBodyAnimations[eAnimState.trolley]))

        return eAnimState.trolley
    end,
    [eAnimState.aiming] = function()
        AimDelay = AimDelay + 100
        if boolWalking == true then
            AimDelay = 0
            PlayAnimation(randT(lowerBodyAnimations[eAnimState.walking]),
                          upperBodyPieces)
        else

            PlayAnimation(randT(lowerBodyAnimations[eAnimState.standing]),
                          upperBodyPieces)
        end
        Sleep(100)
        return eAnimState.aiming
    end

}

AimDelay = 0
LowerAnimationState = eAnimState.standing
boolLowerStateWaitForEnd = false
boolLowerAnimationEnded = false

function animationStateMachineLower(AnimationTable)
    Signal(SIG_LOW)
    SetSignalMask(SIG_LOW)

    boolLowerStateWaitForEnd = false

    local animationTable = AnimationTable
    -- Spring.Echo("lower Animation StateMachine Cycle")
    while true do
        assert(LowerAnimationState)
        assert(animationTable[LowerAnimationState],
               "Animationstate not existing " .. LowerAnimationState)
        LowerAnimationState = animationTable[LowerAnimationState]()

        -- Sync Animations
        -- echoNFrames("Unit "..unitID.." :LStatMach :"..LowerAnimationState, 500)
        if boolLowerStateWaitForEnd == true then
            boolLowerAnimationEnded = true
            while boolLowerStateWaitForEnd == true do
                Sleep(33)
                -- echoNFrames("Unit "..unitID.." :LWaitForEnd :"..LowerAnimationState, 500)
                -- Spring.Echo("lower Animation Waiting For End")
            end
            boolLowerAnimationEnded = false
        end
        Sleep(33)
    end
end

UpperAnimationState = eAnimState.standing
boolUpperStateWaitForEnd = false
boolUpperAnimationEnded = false

-- Only interrupt an ordinary upper-body idle. The existing upper animation
-- signal also lets urgent behaviours cancel the gesture at any point.
function hotelCardReaction(swat)
    if (UpperAnimationState ~= eAnimState.standing and UpperAnimationState ~= eAnimState.walking)
        or boolUpperStateWaitForEnd or boolDying or surrendering or humanShieldCarrier or boolBomberCharging
        or boolAiming or boolStunImpact or boolStartFleeing or damagedCoolDown > 0
        or bodyConfig.boolArmed or bodyConfig.boolWounded or bodyConfig.boolCoverWalk
        or bodyConfig.boolProtest or bodyConfig.boolInfluenced or not gatheringFreeHands()
        or isPrayerGestureActive() or gatheringParticipation:OwnsUpperBody()
        or passengerTransport:IsActive() or civilianIntercepts.IsDetained(GG,unitID)
        or civilianIntercepts.IsStunned(Spring,unitID) then return false end
    local internal = GG.CivilianUnitInternalLogicActive and GG.CivilianUnitInternalLogicActive[unitID]
    if type(internal) == "table" and internal.state == GameConfig.civilians.activityStates.started then return false end
    if swat then
        showHideProps(unitID % #uppperBodyAnimations[eAnimState.idle] + 1, false)
        StartThread(animationStateMachineUpper, UpperAnimationStateFunctions, true)
    end
    return true
end

function animationStateMachineUpper(AnimationTable, swat)
    Signal(SIG_UP)
    SetSignalMask(SIG_UP)

    boolUpperStateWaitForEnd = false
    local animationTable = AnimationTable
    swatUntil = nil
    if swat then
        swatUntil = spGetGameFrame() + 30
        PlayAnimation("UPBODY_SWAT_AD", lowerBodyPieces, 1.5)
        swatUntil = nil
    end

    while true do
        while isPrayerGestureActive() or (gatheringParticipation and gatheringParticipation:OwnsUpperBody()) do Sleep(33) end
        assert(UpperAnimationState)
        assert(animationTable[UpperAnimationState],
               "Upper Animationstate not existing " .. UpperAnimationState)

        UpperAnimationState = animationTable[UpperAnimationState]()
        -- echoNFrames("Unit "..unitID.." :UStatMach :"..UpperAnimationState, 500)
        -- Sync Animations
        if boolUpperStateWaitForEnd == true then
            boolUpperAnimationEnded = true
            while boolUpperStateWaitForEnd == true do
                Sleep(10)
                -- echoNFrames("Unit "..unitID.." :UWaitForEnd :"..UpperAnimationState, 500)
            end
            boolUpperAnimationEnded = false
        end
        Sleep(33)
    end
end

local internalUpperBodyBehaviours = {phone=true, talk=true, filming=true}
local function internalBehaviourOwnsUpperBody()
    local internal = GG.CivilianUnitInternalLogicActive and GG.CivilianUnitInternalLogicActive[unitID]
    return type(internal) == "table" and internal.state == GameConfig.civilians.activityStates.started
        and internalUpperBodyBehaviours[internal.behaviour] == true
end

function delayedStop()
    Signal(SIG_STOP)
    SetSignalMask(SIG_STOP)
    Sleep(250)
    boolWalking = false
    -- Spring.Echo("Stopping")
    local upper = (boolAiming or UpperAnimationState == eAnimState.aiming) and eAnimState.aiming
        or (internalBehaviourOwnsUpperBody() and eAnimState.slaved or eAnimState.standing)
    setOverrideAnimationState(upper, eAnimState.standing, true, nil, true)

    Sleep(2500)
    _,h, _ = spGetUnitPosition(unitID)
    if h < -5 and not  GG.DisguiseCivilianFor[unitID] then
        Spring.DestroyUnit(unitID, false, true)
    end

end

function getWalkingState()
    if bodyConfig.boolCoverWalk == true then return eAnimState.coverwalk end
    if bodyConfig.boolWounded == true then return eAnimState.wounded end

    return eAnimState.walking
end

function script.StartMoving()
    if boolDying or humanShieldCarrier then return end
    -- Cancel a pending delayedStop when a new follow order arrives. Without
    -- this, the old stop thread can switch the decoy back to standing while
    -- it is already moving again.
    Signal(SIG_STOP)
    boolWalking = true
    if passengerTransport and passengerTransport:IsActive() then return end
    local walkingState = getWalkingState()
    local upper = (boolAiming or UpperAnimationState == eAnimState.aiming) and eAnimState.aiming
        or (internalBehaviourOwnsUpperBody() and eAnimState.slaved or walkingState)
    setOverrideAnimationState(upper, walkingState, true, nil, true)
end

function script.StopMoving()
    if passengerTransport and passengerTransport:IsActive() then
        boolWalking = false
        return
    end
    if not boolDying and not humanShieldCarrier then StartThread(delayedStop) end
end
---------------------------------------------------------------------ANIMATIONS-------------------------------------
function script.Activate() return 1 end

function script.Deactivate() return 0 end

function script.QueryBuildInfo() return center end

function hideProtestSign()
    clearProtestSign(TablesOfPiecesGroups, ProtestSign)
end

function makeProtestSign(xIndexMax, zIndexMax, sizeLetterX, sizeLetterZ,
                         sentence, personification)
    sizeLetterX = sizeLetterX * idleCalibration.letterScale
    sizeLetterZ = sizeLetterZ * idleCalibration.letterScale
    hideProtestSign()
    index = 0
    Show(ProtestSign)
    alreadyUsedLetter = {}
    sentence = string.gsub(sentence, "Ü", personification or "")

    for i = 1, #sentence do
        letter = string.upper(string.sub(sentence, i, i))
        if letter == "!" then letter = "Exclam" end
        if letter == "?" then letter = "Quest" end

        if letter == "&" then
            index = (index + xIndexMax) - ((index + xIndexMax) % xIndexMax);
        else
            local pieceToMove
            if TablesOfPiecesGroups[letter] then
                if not alreadyUsedLetter[letter] then
                    alreadyUsedLetter[letter] = 1;
                    pieceToMove =
                        TablesOfPiecesGroups[letter][alreadyUsedLetter[letter]]
                else
                    alreadyUsedLetter[letter] = alreadyUsedLetter[letter] + 1;
                    if TablesOfPiecesGroups[letter][alreadyUsedLetter[letter]] then
                        pieceToMove =
                            TablesOfPiecesGroups[letter][alreadyUsedLetter[letter]]
                    end
                end
            end

            if letter == " " then
                index = index + 1
            elseif pieceToMove ~= nil then
                -- place and show letter
                assert(pieceToMove)
                Show(pieceToMove)

                xIndex = index % xIndexMax
                zIndex = math.floor((index / xIndexMax))
                Turn(pieceToMove, z_axis, math.rad(math.random(-2, 2)), 0)
                Move(pieceToMove, z_axis, zIndex * sizeLetterZ, 0)
                Move(pieceToMove, x_axis, xIndex * sizeLetterX, 0)
                index = index + 1
                if zIndex > zIndexMax then return end
            end
        end
    end
end

function akAimFunction(weaponID, heading, pitch)
    if bodyConfig.boolArmed == false or bodyConfig.boolRPGArmed == true  then return false end
    if (myTeamID == gaiaTeamID and oldBehaviourState ~= GameConfig.game.states.anarchy) then
         return false 
     end

    boolAiming = true
    setOverrideAnimationState(eAnimState.aiming,
        boolWalking and getWalkingState() or eAnimState.standing, true, nil, true)
    WTurn(center, y_axis, heading, 22)
    WaitForTurns(UpArm1, UpArm2, LowArm1, LowArm2)
    boolAiming = false
    return allowTarget(weaponID)
end

function molotowAimFunction(weaponID, heading, pitch)
   if (myTeamID == gaiaTeamID and oldBehaviourState ~= GameConfig.game.states.anarchy) then
        return false 
    end
        
    return allowTarget(weaponID) and bodyConfig.boolArmed == true and bodyConfig.boolRPGArmed == false
end

function rgpAimFunction(weaponID, heading, pitch)
    
    if bodyConfig.boolArmed == false or bodyConfig.boolRPGArmed == false or GG.GlobalGameState ~=
        GameConfig.game.states.anarchy then
         return false 
    end

    Show(RPG7Rocket)
    boolAiming = true
    setOverrideAnimationState(eAnimState.aiming,
        boolWalking and getWalkingState() or eAnimState.standing, true, nil, true)
    WTurn(center, y_axis, heading, 22)
    WaitForTurns(UpArm1, UpArm2, LowArm1, LowArm2)
    boolAiming = false
    return allowTarget(weaponID)
end

GunMuzzleFlash = 1024
function akFireFunction(weaponID, heading, pitch)
    EmitSfx(myGun, GunMuzzleFlash)
    boolAiming = false
    return true
end

function molotowFireFunction(weaponID, heading, pitch) return true end

function rgpFireFunction(weaponID, heading, pitch) 
    Hide(RPG7Rocket)
    return true 
end

WeaponsTable = {}
function makeWeaponsTable(myGun)
    WeaponsTable[1] = {
        aimpiece = center,
        emitpiece = myGun,
        aimfunc = akAimFunction,
        firefunc = akFireFunction,
        signal = SIG_PISTOL
    }
    
    WeaponsTable[2] = {
        aimpiece = Head1,
        emitpiece = cellphone1,
        aimfunc = molotowAimFunction,
        firefunc = molotowFireFunction,
        signal = SIG_MOLOTOW
    }

     WeaponsTable[3] = {
        aimpiece = Head1,
        emitpiece = cellphone1,
        aimfunc = rgpAimFunction,
        firefunc = rgpFireFunction,
        signal = SIG_RPG
    }
end

function script.AimFromWeapon(weaponID)
    if WeaponsTable[weaponID] then
        return WeaponsTable[weaponID].aimpiece
    else
        return myGun 
    end
end

function script.QueryWeapon(weaponID)
    if WeaponsTable[weaponID] then
        return WeaponsTable[weaponID].emitpiece
    else
        return myGun 
    end
end

function script.AimWeapon(weaponID, heading, pitch)
    if boolDying or humanShieldCarrier then return false end
    if bodyConfig.boolInfluenced then return false end
    if boolCloaked then return false end 

    if WeaponsTable[weaponID] then
        if WeaponsTable[weaponID].aimfunc then
            return WeaponsTable[weaponID].aimfunc(weaponID, heading, pitch)
        else
            WTurn(WeaponsTable[weaponID].aimpiece, y_axis, heading, turretSpeed)
            WTurn(WeaponsTable[weaponID].aimpiece, x_axis, -pitch, turretSpeed)
            return allowTarget(weaponID)
        end
    end
    return false
end

function script.BlockShot()
    return humanShieldCarrier ~= nil
end

function allowTarget(weaponID) 
    return not humanShieldCarrier
end

function dropLoot()
    if spGetUnitIsTransporting(unitID) then
        transportID = spGetUnitIsTransporting(unitID)
        Spring.UnitDetach(transportID)
    end
end

deathAnimation = include('lib_civilian_death.lua')(unitID, {
    root=root, center=center, UpBody=UpBody, Head1=Head1,
    UpArm1=UpArm1, UpArm2=UpArm2, LowArm1=LowArm1, LowArm2=LowArm2,
    UpLeg1=UpLeg1, UpLeg2=UpLeg2, LowLeg1=LowLeg1, LowLeg2=LowLeg2,
    Feet1=Feet1, Feet2=Feet2,
})

function script.Killed(recentDamage, maxHealth)
    if stickVisible then setWalkingStick(false) end
    boolDying = true
    -- Death must stop momentum too; setSpeedEnv deliberately clamps above zero.
    SetUnitValue(COB.MAX_SPEED, 0)
    Spring.SetUnitVelocity(unitID, 0, 0, 0)
    if passengerTransport then passengerTransport:Stop(false) end
    if humanShieldCarrier and GG.HumanShield and GG.HumanShield.Release then
        GG.HumanShield.Release(humanShieldCarrier)
    end
    -- The gadget deliberately avoids normal script callbacks on dead units.
    -- Restore the local body before the existing death animation takes over.
    setHumanShieldCarrier(nil)
    if gatheringParticipation then gatheringParticipation:Stop(nil, false) end
    paradeParticipation:Stop(false)
    if Handbag then bagAlignment.remove(Handbag) end
    if ShoppingBag then bagAlignment.remove(ShoppingBag) end
    SetSignalMask(0)
    Signal(SIG_ANIM+SIG_UP+SIG_LOW+SIG_COVER_WALK+SIG_BEHAVIOUR_STATE_MACHINE+
        SIG_PISTOL+SIG_MOLOTOW+SIG_INTERNAL+SIG_STOP+SIG_PARADE+SIG_RPG+SIG_HUMAN_SHIELD+SIG_TRANSPORT)
    dropLoot()
    boolStunImpact = false
    deathAnimation(recentDamage, maxHealth, lastDamageDirX, lastDamageDirZ)
    return 1
end

