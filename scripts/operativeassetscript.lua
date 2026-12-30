local bodyDying = false
local lastDamageDirX, lastDamageDirZ = 0, 0
-- Independent filters for the two animation channels; callback remains argument 4.
local upperOverrideMask, lowerOverrideMask
local upperMaskState, lowerMaskState

local function mergeAnimationMasks(existing, additional)
    if not additional then return existing end
    local merged = {}
    for id, value in pairs(existing or {}) do merged[id] = value end
    for id, value in pairs(additional) do
        if value then merged[id] = value end
    end
    return merged
end

local function playMaskedAnimation(mask, name, existing, speed)
    return PlayAnimation(name, mergeAnimationMasks(existing, mask), speed)
end

include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"
--include "lib_Build.lua"
include "lib_mosaic.lua"

local TablesOfPiecesGroups = {}
local humanShieldAnimation
local humanShieldActive, humanShieldDying = false, false
local hasHumanShield, releaseHumanShield
local SIG_HUMAN_SHIELD_AMBIENT = 131072

SIG_PISTOL = 1
SIG_GUN = 2
SIG_SNIPER = 4
SIG_STOP = 8
SIG_UP = 16
SIG_LOW = 32
SIG_FIRE_VISIBLITY = 64
SIG_DELAYEDRECLOAK = 128
SIG_STAB = 256
SIG_ROOF_TOP = 512
SIG_SNIPER_LASER=1024
SIG_ANIM = 4096 -- independent of the 2048 rooftop animation channel
local Animations = include('animation_assasin_male.lua')
local MeleeExchanges = include("animations_melee_exchanges.lua")
MeleeExchanges.register(Animations, unitID, {fightingStyle='asset'})
local center = piece('center');
-- The torso pivot and rope segments both moved in the original document units.
local translationScale = normalizedMoveScale(center, 0.0254)
local swimming = (include "lib_operative_swimming.lua").New(unitID, Turn, Move, translationScale)
local hostagePoint = (Spring.GetUnitPieceMap(unitID) or {}).hostagePoint
local Torso = piece('Torso');
local Pistol = piece('Pistol');
local Gun = piece('Gun');
local SniperRifle = piece("SniperRifle")
local HolsteredGun = piece('HolsteredGun');
local Head = piece('Head');
local UpLeg2 = piece('UpLeg2');
local LowLeg2 = piece('LowLeg2');
local UpLeg1 = piece('UpLeg1');
local LowLeg1 = piece('LowLeg1');
local UpArm2 = piece('UpArm2');
local LowArm2 = piece('LowArm2');
local UpArm1 = piece('UpArm1');
local LowArm1 = piece('LowArm1');
local Eye1 = piece('Eye1');
local Eye2 = piece('Eye2');
local backpack = piece('backpack');
local GameConfig = getGameConfig()

local GrapplingHook = piece("GrapplinHook")
local RopeTable = {}
local grappleDeployed = false
local civilianWalkingTypeTable = getCultureUnitModelTypes(
                                     GameConfig.game.culture, "civilian",
                                     UnitDefs)
local disguiseDefID = randT(civilianWalkingTypeTable)
speedCloaked            = GameConfig.espionage.assets.cloakedSpeedReduction
speedRunning            = GameConfig.espionage.assets.runningSpeedFactor
speedWalking            = GameConfig.espionage.assets.walkingSpeedFactor
local runningTimeInMS = 0
local gaiaTeamID = Spring.GetGaiaTeamID()
local houseTypeTable = getHouseTypeTable(UnitDefs)
local climbAbleHouseTypeTable = getClimbableHouseTypeTable(UnitDefs)
westernHouseDefID= UnitDefNames["house_western0"].id


local scriptEnv = {
    center = center,
    Torso = Torso,
    Pistol = Pistol,
    Gun = Gun,
    Head = Head,
    UpLeg2 = UpLeg2,
    LowLeg2 = LowLeg2,
    UpLeg1 = UpLeg1,
    LowLeg1 = LowLeg1,
    UpArm2 = UpArm2,
    LowArm2 = LowArm2,
    UpArm1 = UpArm1,
    LowArm1 = LowArm1,
    Eye1 = Eye1,
    Eye2 = Eye2,
    backpack = backpack,

    x_axis = x_axis,
    y_axis = y_axis,
    z_axis = z_axis
}
local eAnimState = getCivilianAnimationStates()
upperBodyPieces = {
    [Head] = Head,
    [Pistol] = Pistol,
    [UpArm1] = UpArm1,
    [UpArm2] = UpArm2,
    [LowArm1] = LowArm1,
    [LowArm2] = LowArm2,
    [Torso] = Torso,
    [Eye1] = Eye1,
    [Eye2] = Eye2,
    [backpack] = backpack,
    [center] = center
}

lowerBodyPieces = {
    [UpLeg1] = UpLeg1,
    [UpLeg2] = UpLeg2,
    [LowLeg1] = LowLeg1,
    [LowLeg2] = LowLeg2

}

shownPieces={}
local boolWalking = false
local boolDecoupled = false
local boolFlying = false
local parachuteCarrier
local boolAiming = false
local boolOnRoof = false

local FAR_SIGHTED= 1.0
local NEAR_SIGHTED = 0.4
local CLOSE_COMBAT_SIGHTED = 0.1

-- The gadget owns movement and cancellation; these callbacks only own visuals.
local rooftopMotion
hasHumanShield = function()
    return humanShieldActive or (GG.HumanShield and GG.HumanShield.HasShield(unitID))
end
releaseHumanShield = function(reason)
    if GG.HumanShield then GG.HumanShield.Release(unitID, reason) end
end

function canUseHumanShield()
    if humanShieldDying or boolIsBuilding or boolInClosedCombat or boolOnRoof or rooftopMotion then return false end
    if Spring.GetUnitTransporter(unitID) then
        return GG.HumanShield and GG.HumanShield.IsTransportAllowed
            and GG.HumanShield.IsTransportAllowed(unitID) == true
    end
    return not boolFlying and not isUnitFlying(unitID)
end

humanShieldAnimation = include('lib_human_shield_carrier_animation.lua')(unitID, {
    center = center, Torso = Torso, Head = Head,
    UpArm1 = UpArm1, UpArm2 = UpArm2, LowArm1 = LowArm1, LowArm2 = LowArm2,
    UpLeg1 = UpLeg1, UpLeg2 = UpLeg2, LowLeg1 = LowLeg1, LowLeg2 = LowLeg2,
}, {
    yawAxis = y_axis,
    retarget = include('lib_animation_arm_retarget.lua').new(unitID),
    onAimChanged = function(aiming)
        Hide(Gun)
        Hide(SniperRifle)
        Show(HolsteredGun)
        if humanShieldActive then Show(Pistol) else Hide(Pistol) end
    end,
})
function onRooftop()
    releaseHumanShield()
    setViewRadius(unitID, FAR_SIGHTED)
    boolOnRoof = true
end

function retractGrapplingHook()
    grappleDeployed = false
    hideT(RopeTable)
    Hide(GrapplingHook)
    for i = 1, #RopeTable do Move(RopeTable[i], y_axis, 0, 0) end
end

function rooftopGrappleAnimation()
    grappleDeployed = true
    Show(GrapplingHook)
    for i=1, #RopeTable do
        WMove(RopeTable[i], y_axis, (i - 1) * -1000 * translationScale, 0)
        Show(RopeTable[i])
    end
    for i = 1, #RopeTable do
        Move(RopeTable[i], y_axis, 0, 1000 * translationScale)
    end
    for i = 1, #RopeTable do WaitForMove(RopeTable[i], y_axis) end
    retractGrapplingHook()
    -- TODO: user-authored grappling-hook animation.
end

local SIG_ROOFTOP_ANIMATION = 2048
local function rooftopAnimation(mode)
    SetSignalMask(SIG_ROOFTOP_ANIMATION)
    Signal(SIG_STOP)
    if mode == "grapple" then
        Signal(SIG_UP)
        Signal(SIG_LOW)
        boolWalking = false
        -- Placeholder: add the grappling-hook animation here.
        -- Position is animated by game_sniperPosition.lua.
        -- This thread may Sleep; setRooftopMotion cancels it on completion/interruption.
        rooftopGrappleAnimation()
    else
        boolWalking = mode == "walk"
        Turn(Torso, x_axis, 0, 5)
        setOverrideAnimationState(boolWalking and eAnimState.slaved or eAnimState.standing,
            boolWalking and eAnimState.walking or eAnimState.standing,
            true, nil, false)
    end
end

function setRooftopMotion(mode)
    if mode then releaseHumanShield() end
    Signal(SIG_ROOFTOP_ANIMATION)
    -- Signal can interrupt WaitForMove before the animation's own cleanup.
    retractGrapplingHook()
    rooftopMotion = mode
    boolOnRoof = mode ~= nil
    setViewRadius(unitID, boolOnRoof and FAR_SIGHTED or NEAR_SIGHTED)
    StartThread(rooftopAnimation, mode)
end

if not GG.OperativesDiscovered then GG.OperativesDiscovered = {} end
local civilianWalkingTypeTable = getCultureUnitModelTypes(  GameConfig.game.culture,
                                                             "civilian", UnitDefs)
boolInClosedCombat = false
closeCombat= {}
function isNowInCloseCombat( arenaID)
    releaseHumanShield("melee")
	boolInClosedCombat = true
    setViewRadius(unitID, CLOSE_COMBAT_SIGHTED)
	closeCombat= { arenaID = arenaID}
end

function closeCombatOS()
    Sleep(5)
    oldState = 1
    while true do
        if boolInClosedCombat then
            local encounter=closeCombat
            Hide(Gun)
            StartThread(delayedPieceDrop, Pistol, math.random(3,12)*1000,encounter)
            setOverrideAnimationState(eAnimState.fighting, eAnimState.walking, true, function() return boolInClosedCombat end,    false)
            --Spring.Echo("Operativeasset: Is now in close combat")
            while(boolInClosedCombat and doesUnitExistAlive(closeCombat.arenaID))do
                newState = math.random(1,3) 
                if newState ~= oldState then
                    if newState == 1   then 
                        setOverrideAnimationState(eAnimState.fighting, eAnimState.standing, true, function() return boolInClosedCombat end,    false)
                    else
                        setOverrideAnimationState(eAnimState.fighting, eAnimState.walking, true, function() return boolInClosedCombat end,    false)
                    end
                end
                oldState = newState
                Sleep(500)
            end
            --Spring.Echo("Operativeasset: Is leaving close combat")
            boolInClosedCombat = false
            showFireArm()
            -- Combat chose its own lower state; native StopMoving need not fire
            -- when a stationary passenger detaches from the arena.
            setOverrideAnimationState(nil, boolWalking and eAnimState.walking or eAnimState.standing, true, nil, false)
            setViewRadius(unitID, NEAR_SIGHTED)
        end
    Sleep(100)
    end
end

function delayedPieceDrop (pieces, times, encounter)
    Sleep(times)
    -- A sniper/arena removal can end this fight before the delayed drop.
    -- Never let that old timer disarm the survivor or a later encounter.
    if not boolInClosedCombat or closeCombat~=encounter or not doesUnitExistAlive(encounter.arenaID) then return end
    Explode(pieces, SFX.FALL)
    Hide(pieces)
end

function showSniperRifle()
    Show(SniperRifle)
end

function hideSniperRifle()
    Hide(SniperRifle)
end

function showGun()
    Show(Gun)
    Hide(HolsteredGun)
 end

function hideGun()
    Hide(Gun)
    Show(HolsteredGun)
 end
 
 function hideFireArm()
	Hide(lastShownWeapon)
	if lastShownWeapon == Gun then
		hideGun()
	end
    if lastShownWeapon == SniperRifle then
        hideSniperRifle()
    end
end

 function showFireArm()
    if hasHumanShield() then
        Hide(Gun)
        Hide(SniperRifle)
        Show(HolsteredGun)
        Show(Pistol)
        return
    end
	Hide(Gun)
	Hide(Pistol)
    Hide(SniperRifle)
    Hide(MuzzleFlashSniperRifle)
    Hide(MuzzleFlashGun)
    Hide(MuzzleFlashPistol)
    if not boolInClosedCombat then
    	Show(lastShownWeapon)
        if lastShownWeapon == SniperRifle then
            showSniperRifle()
            return
        end

    	if lastShownWeapon == Gun then
    		showGun()
            return
    	end
    end
end

local spGetGameFrame = Spring.GetGameFrame
manualAimFrame = -math.huge
local manualAimPieces = {[Torso]=true, [center]=true}
local manualAimLocomotionStates = {
    [eAnimState.aiming]=true, [eAnimState.walking]=true,
    [eAnimState.standing]=true, [eAnimState.slaved]=true,
}
function isManualAimActive()
    if bodyDying or boolInClosedCombat or (swimming and swimming.Active()) then return false end
    return spGetGameFrame() - manualAimFrame < 90
end

boolOldIsMoving = nil
function externalAimFunction(targetPosT, remainderRotationRad, boolIsMoving)
    if swimming and swimming.Active() then return false end
    if hasHumanShield() then
        local x, y, z = Spring.GetUnitPosition(unitID)
        local dx, dz = targetPosT.x - x, targetPosT.z - z
        local pitch = math.atan2((targetPosT.y or y) - y, math.sqrt(dx * dx + dz * dz))
        humanShieldAnimation:Aim(remainderRotationRad, pitch)
        return
    end
    manualAimFrame = spGetGameFrame()
    showFireArm()
    Turn(center, y_axis, 0, 55)
    
    Turn(Torso, y_axis, remainderRotationRad, 55)
    local lowerState = boolIsMoving and eAnimState.walking or eAnimState.standing
    if boolOldIsMoving ~= boolIsMoving or upperMaskState ~= eAnimState.aiming
        or lowerMaskState ~= lowerState or not upperOverrideMask then
        boolOldIsMoving = boolIsMoving
        local upperMask = mergeAnimationMasks(lowerBodyPieces, manualAimPieces)
        local lowerMask = mergeAnimationMasks(upperBodyPieces, manualAimPieces)
        setOverrideAnimationState(eAnimState.aiming, lowerState, true, nil, false,
            upperMask, lowerMask)
    end
    
end

function script.Create()
    if hostagePoint then Hide(hostagePoint) end
    makeWeaponsTable()
    GG.OperativesDiscovered[unitID] = nil
    hideGun()
    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
    RopeTable = TablesOfPiecesGroups["Rope"]
    hideT(RopeTable)
    hideT(TablesOfPiecesGroups["Shell"])
    Hide(GrapplingHook)
    shownPieces = randShowHide(unpack(TablesOfPiecesGroups["HeadDeco"]))
    Hide(backpack)
    Hide(piece("MuzzleFlashSniperRifle"))
    Hide(piece("MuzzleFlashGun"))
    Hide(piece("MuzzleFlashPistol"))
    hideT(TablesOfPiecesGroups["backpackX"])
    shownPieces[#shownPieces+1] =TablesOfPiecesGroups["backpackX"][math.random(1,#TablesOfPiecesGroups["backpackX"])]
    setViewRadius(unitID, NEAR_SIGHTED)
    setupAnimation()
    --StartThread(turnDetector)
    StartThread(flyingMonitored)
    setOverrideAnimationState(eAnimState.slaved, eAnimState.standing, true, nil, false)

    StartThread(threadStarter)
    StartThread(cloakLoop)
    StartThread(breathing)
    StartThread(transportControl)
    StartThread(runningReactor)
    StartThread(speedMonitoring)
    StartThread(closeCombatOS)
    StartThread(gunVisibleOS)
    StartThread(instantParanoiaOS)
end

function instantParanoiaOS()
    walkingTypeTable = getCultureUnitModelTypes( GameConfig.game.culture,  "civilian", UnitDefs)

    while true do
        minutes = math.random(3,12)*60*1000
        Sleep(minutes)
        delayInMs = math.random(2,5)*1000
        timeToFollowInMs = math.random(8,21)*1000
        if maRa() then              
            StartThread(instantParanoia, unitID, 250, delayInMs, timeToFollowInMs, walkingTypeTable)
        end
    end
end

function gunVisibleOS()
    while true do
	Sleep(1000)
		if not boolVisiblyForced and not boolAiming and boolWalking then
			Sleep(5000)
            if not boolVisiblyForced and not boolAiming and boolWalking then
			     hideFireArm()
            end
		else
		-- TODDO Cause Fleeing People event
		end
	end
end

function script.HitByWeapon(x, z, weaponDefID, damage) 
    lastDamageDirX, lastDamageDirZ = x or 0, z or 0
    if swimming and damage and damage>0 then swimming.Hit() end
    return damage 
end


function flyingPose(id)
    releaseHumanShield()
	Turn(center, x_axis, math.rad(45),0)
	Turn(UpArm1, z_axis, math.rad(-40),0)
	Turn(UpArm2, z_axis, math.rad(40),0)
	Turn(center, x_axis, math.rad(65),0)
	Turn(center, x_axis, math.rad(65),0)
	reset(UpLeg1, 15)	
	reset(UpLeg2, 15)	
	reset(LowLeg2, 15)	
	reset(LowLeg1, 15)	
end

boolTransportedNoFiring = false
motorBikeTypeTable = getMotorBikeTypeTable(UnitDefs)
parachuteDefId = UnitDefNames["air_parachut"].id
local function releaseParachutePose()
    if bodyDying or boolInClosedCombat or hasHumanShield() or rooftopMotion
        or swimming.Active() then return end
    -- The slaved upper channel may be idle after landing. Unwind only the
    -- joints we posed, without disturbing the movement or aiming pivot.
    for _, joint in ipairs({Torso, Head, UpArm1, LowArm1, UpArm2, LowArm2,
                           UpLeg1, LowLeg1, UpLeg2, LowLeg2}) do
        if joint ~= Torso or not isManualAimActive() then
            for axis = 1, 3 do Turn(joint, axis, 0, 10) end
        end
    end
end

function transportControl()
    local getTransporter = Spring.GetUnitTransporter
    Sleep(10)

    waitTillComplete(unitID)
    while true do
        if not boolInClosedCombat and isTransported(unitID) == true then
            local transporterID = getTransporter(unitID)
            if not (GG.HumanShield and GG.HumanShield.IsTransportAllowed
                and GG.HumanShield.IsTransportAllowed(unitID)) then releaseHumanShield() end
            local transporterdefID = Spring.GetUnitDefID(transporterID)

            if  motorBikeTypeTable[transporterdefID] then
                boolTransportedNoFiring = true
                setOverrideAnimationState(eAnimState.slaved, eAnimState.riding, true, function() return not boolInClosedCombat and isTransported(unitID) end,    false)
            end

            if transporterdefID == parachuteDefId then
                parachuteCarrier = transporterID
                if boolFlying then
                    boolFlying = false
                    Turn(center, x_axis, 0, 6)
                end
                local firstKey = 1
                while not bodyDying and not boolInClosedCombat and getTransporter(unitID) == transporterID do
                    PlayAnimation("PARACHUTE_POSE", nil, nil, firstKey)
                    firstKey = 4 -- repeat only the two slow banks
                    if bodyDying or boolInClosedCombat or getTransporter(unitID) ~= transporterID then break end
                    Sleep(100)
                end
                parachuteCarrier = nil
                if not boolInClosedCombat and not getTransporter(unitID) then
                    releaseParachutePose()
                end
            else
                while not boolInClosedCombat and getTransporter(unitID) == transporterID do
                    Sleep(100)
                end
            end

            boolTransportedNoFiring = false

        end
        Sleep(1000)
    end
end

boolRunningTimeOut = false

function canRunFor(TimeInMS)
    return runningTimeInMS - TimeInMS > 0 and boolRunningTimeOut == false
end

function runFor(TimeInMS)
    runningTimeInMS = runningTimeInMS - TimeInMS
    if runningTimeInMS <= 101 then
        boolRunningTimeOut = true
         --echo("Running Timeout true")
    end
end


function runningReactor()
    runningTimeInMS = GameConfig.espionage.assets.maxRunTimeSeconds*1000
    while true do
    runningTimeInMS = math.min(runningTimeInMS + 100, GameConfig.espionage.assets.maxRunTimeSeconds*1000)
    Sleep(100)
    end
end

local cachedSpeed= math.huge
function setSpeedEnvCached(unitID, newSpeed )
    if newSpeed ~= cachedSpeed then
     --   echo("Setting Operativespeed to "..newSpeed)
        setSpeedEnv(unitID, newSpeed)
        cachedSpeed = newSpeed
    end

end

function speedMonitoring()
    while true do
    Sleep(50)
        if boolRunningPossible == true then
            if boolWalking == true then
                if canRunFor(50) == true then
                    setSpeedEnvCached(unitID, speedRunning)
                    runFor(50)
                else
                    if runningTimeInMS >= ((GameConfig.espionage.assets.maxRunTimeSeconds*1000)) then
                        boolRunningTimeOut = false
                      --  echo("Running Timeout false")
                    end
                    setSpeedEnvCached(unitID, speedWalking)
                end
            end
        end
    end
end


function breathing()
    SetSignalMask(SIG_HUMAN_SHIELD_AMBIENT)
    local breathSpeed = 0.1 / 3
    while true do
        if not parachuteCarrier and not (swimming and swimming.Active()) and not hasHumanShield() and boolAiming == false and boolWalking == false then
            Turn(Head, x_axis, math.rad(-1), breathSpeed)
            WTurn(Torso, x_axis, math.rad(1), breathSpeed)
            if not parachuteCarrier then
                Turn(Head, x_axis, math.rad(0), breathSpeed)
                WTurn(Torso, x_axis, math.rad(0), breathSpeed)
            end
            if not parachuteCarrier then
                local rx, ry, rz = math.random(-40,40)/10, math.random(-40,40)/10, math.random(-40,40)/10
                tP(Eye1,rx,ry,rz, 16)
                tP(Eye2,rx,ry,rz, 16)
                tP(Head,0,math.random(-25,25),0, 2)
            end
        end
        Sleep(250)
    end

end

function script.Falling()
    boolFlying = Spring.GetUnitTransporter(unitID) == nil
    if boolFlying then releaseHumanShield() end
end

function script.Landed()
    boolFlying = false
end

--gives the first unit of this type a parachut and drops it
function flyingMonitored()
	while true do
		if boolFlying == true then		
			while(boolFlying == true) do
				Sleep(100)
				if parachuteCarrier or (swimming and swimming.InWater()) or (hasHumanShield() and Spring.GetUnitTransporter(unitID)) then
                    boolFlying = false
                else
                    flyingPose(unitID)
                end
			end
            if not hasHumanShield() and not parachuteCarrier then
                WaitForTurns(TablesOfPiecesGroups)
                if not hasHumanShield() and not parachuteCarrier then reset(center) end
            end
		end
		Sleep(100)
	end
end

uppperBodyAnimations = {
       [eAnimState.fighting] = {
        [1] = "FIGHTING",
    },
    [eAnimState.idle] = {
        [1] = "UPBODY_STANDING_GUN",
        [2] = "UPBODY_STANDING_PISTOL"
    },
    [eAnimState.aiming] = {[1] = "UPBODY_AIMING"},
    [eAnimState.walking] = {[1] = "SLAVED"},

    [eAnimState.standing] = {
        [1] = "UPBODY_STANDING_GUN",
        [2] = "UPBODY_STANDING_PISTOL"
    }
}

lowerBodyAnimations = {           
    [eAnimState.riding] = {[1]= "FULLBODY_RIDING"},
    [eAnimState.walking] = {[1] = "WALKCYCLE_RUNNING"},
    [eAnimState.standing] = {[1] = "UPBODY_STANDING_GUN"},
    [eAnimState.aiming] = {[1] = "UPBODY_STANDING_GUN"}
}

local animCmd = {['turn'] = Turn, ['move'] = Move};

function setupAnimation()
    local map = Spring.GetUnitPieceMap(unitID);
    local switchAxis = function(axis)
        if axis == z_axis then return y_axis end
        if axis == y_axis then return z_axis end
        return axis
    end

    local offsets = constructSkeleton(unitID, center, {0, 0, 0});

    for a, anim in pairs(Animations) do
        for i, keyframe in pairs(anim) do
            local commands = keyframe.commands;
            for k, command in pairs(commands) do
                if command.p and type(command.p) == "string" then
                    command.p = map[command.p]
                end
                -- -Spring.Echo("Piece "..command.p.." maps to "..getUnitPieceName(unitID, command.p))
                -- commands are described in (c)ommand,(p)iece,(a)xis,(t)arget,(s)peed format
                -- the t attribute needs to be adjusted for move commands from blender's absolute values
                if (command.c == "move") then
                    command.t = command.t * translationScale - offsets[command.p][command.a]
                    command.s = command.s * translationScale
                end

                Animations[a][i]['commands'][k].a = switchAxis(command.a)
            end
        end
    end
end

local animCmd = {['turn'] = Turn, ['move'] = Move};

local axisSign = {[x_axis] = 1, [y_axis] = 1, [z_axis] = 1}

function PlayAnimation(animname, piecesToFilterOutTable, speed, firstKey)
    if bodyDying and animname ~= "DEATH" then return 0 end
    if swimming and swimming.Active() and animname ~= "DEATH" then Sleep(100); return 0 end
    if hasHumanShield() then return 0 end
    local speedFactor = speed or 1.0
    if not piecesToFilterOutTable then piecesToFilterOutTable = {} end
    assert(animname, "animation name is nil")
    assert(type(animname) == "string",
           "Animname is not string " .. toString(animname))
    assert(Animations[animname], "No animation with name "..animname)
    local meleeArena = closeCombat and closeCombat.arenaID
    local meleeEpoch
    animname, meleeEpoch = MeleeExchanges.select(animname, meleeArena, unitID)
    if meleeEpoch then speedFactor=MeleeExchanges.speed(meleeArena,speedFactor) end
    local anim = Animations[animname];
    local randoffset
    for i = firstKey or 1, #anim do
        if parachuteCarrier and animname ~= "PARACHUTE_POSE" and animname ~= "DEATH"
            and not boolInClosedCombat then return 0 end
        if MeleeExchanges.stale(meleeArena, meleeEpoch) then return 0 end
        if hasHumanShield() then return 0 end
        if swimming and swimming.Active() and animname ~= "DEATH" then return 0 end
        local commands = anim[i].commands;
        for j = 1, #commands do
            local cmd = commands[j];
            randoffset = 0.0
            if cmd.r then
                randVal = cmd.r * 100
                randoffset = math.random(-randVal, randVal) / 100
            end

            if cmd.ru or cmd.rl then
                randUpVal = (cmd.ru or 0.01) * 100
                randLowVal = (cmd.rl or 0) * 100
                randoffset = math.random(randLowVal, randUpVal) / 100
            end

            if not cmd.t then cmd.t = 0 end

            if not piecesToFilterOutTable[cmd.p]
                and not (manualAimFrame and manualAimPieces[cmd.p] and isManualAimActive()) then
                animCmd[cmd.c](cmd.p, cmd.a,
                               axisSign[cmd.a] * (cmd.t + randoffset),
                               cmd.s * speedFactor)

            end
        end
        if (i < #anim) then
            local t = anim[i + 1]['time'] - anim[i]['time'];
            if animname == "PARACHUTE_POSE" then
                -- Poll at the old transport cadence even during long banks.
                local getTransporter = Spring.GetUnitTransporter
                while t > 0 do
                    Sleep(33 * math.min(3, t))
                    if bodyDying or boolInClosedCombat or getTransporter(unitID) ~= parachuteCarrier then return 0 end
                    t = t - 3
                end
            elseif not MeleeExchanges.waitKey(meleeArena, meleeEpoch, anim[i+1].time, t, speedFactor) then
                return 0
            end
        end
    end
end

function constructSkeleton(unit, piece, offset)
    if (offset == nil) then offset = {0, 0, 0}; end

    local bones = {};
    local info = Spring.GetUnitPieceInfo(unit, piece);

    for i = 1, 3 do info.offset[i] = offset[i] + info.offset[i]; end

    bones[piece] = info.offset;
    local map = Spring.GetUnitPieceMap(unit);
    local children = info.children;

    if (children) then
        for i, childName in pairs(children) do
			if not map[childName] then assert(false, childName) end
            local childId = map[childName];
            local childBones = constructSkeleton(unit, childId, info.offset);
            for cid, cinfo in pairs(childBones) do
                bones[cid] = cinfo;
            end
        end
    end
    return bones;
end



local proceduralDeath = include('lib_civilian_death.lua')(unitID, {
    root=center, UpBody=Torso, Head1=Head,
    UpArm1=UpArm1, UpArm2=UpArm2, LowArm1=LowArm1, LowArm2=LowArm2,
    UpLeg1=UpLeg1, UpLeg2=UpLeg2, LowLeg1=LowLeg1, LowLeg2=LowLeg2,
})

local civilianID
function script.Killed(recentDamage, maxHealth)
    humanShieldDying = true
    releaseHumanShield()
    setHumanShieldActive(false)
    if ownsCivilianDisguise(unitID, civilianID) then
        Spring.DestroyUnit(civilianID, true, true)
    end
    -- Stop body animation owners while leaving independent accessory systems intact.
    bodyDying = true
    boolInClosedCombat = false
    SetSignalMask(0)
    Signal(SIG_ROOFTOP_ANIMATION)
    retractGrapplingHook()
    Signal(SIG_ANIM + SIG_UP + SIG_LOW + SIG_STOP)
    -- Preserve the authored death as a variation alongside the procedural falls.
    if math.random(1,8) == 1 then
        PlayAnimation("DEATH")
    else
        proceduralDeath(recentDamage, maxHealth, lastDamageDirX, lastDamageDirZ)
    end
    return 1
end

local locAnimationstateUpperOverride
local locAnimationstateLowerOverride
local locBoolInstantOverride
local locConditionFunction
local boolStartThread = false

boolPistol = true

function threadStarter()
    Sleep(100)
    while true do
        if boolStartThread == true and rooftopMotion ~= "grapple" then
            boolStartThread = false
            StartThread(deferedOverrideAnimationState,
                        locAnimationstateUpperOverride,
                        locAnimationstateLowerOverride, locBoolInstantOverride,
                        locConditionFunction)
            while boolStartThread == false do Sleep(33) end
        end
        Sleep(100)
    end
end

function deferedOverrideAnimationState(AnimationstateUpperOverride,
                                       AnimationstateLowerOverride,
                                       boolInstantOverride, conditionFunction)
    if hasHumanShield() then return end
    if boolInstantOverride == true then
        if AnimationstateUpperOverride then
            UpperAnimationState = AnimationstateUpperOverride
            StartThread(animationStateMachineUpper, UpperAnimationStateFunctions)
        end
        if AnimationstateLowerOverride and (AnimationstateUpperOverride ~= eAnimState.aiming
            or AnimationstateLowerOverride ~= LowerAnimationState) then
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
    if hasHumanShield() then return end
    -- if we are already animating correctly early out
    if AnimationstateUpperOverride == UpperAnimationState and
        AnimationstateLowerOverride == LowerAnimationState then return end

    Signal(SIG_ANIM)
    SetSignalMask(SIG_ANIM)

    if AnimationstateUpperOverride then boolUpperStateWaitForEnd = true end
    if AnimationstateLowerOverride then boolLowerStateWaitForEnd = true end

    while AnimationstateLowerOverride and boolLowerAnimationEnded == false or
        AnimationstateUpperOverride and boolUpperAnimationEnded == false do
        if hasHumanShield() then return end
        Sleep(30)
        if AnimationstateUpperOverride == true then
            boolUpperStateWaitForEnd = true
        end

        if AnimationstateLowerOverride == true then
            boolLowerStateWaitForEnd = true
        end

        Sleep(30)
    end

    if hasHumanShield() then return end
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
                                   boolDecoupledStates, upperPieceMask, lowerPieceMask)
    if bodyDying then return end
    if hasHumanShield() then return end
    assert(conditionFunction == nil or type(conditionFunction) == "function",
        "setOverrideAnimationState: argument 4 must be a callback or nil")
    assert(upperPieceMask == nil or type(upperPieceMask) == "table")
    assert(lowerPieceMask == nil or type(lowerPieceMask) == "table")
    if manualAimFrame and isManualAimActive() and manualAimLocomotionStates[AnimationstateUpperOverride] then
        AnimationstateUpperOverride = eAnimState.aiming
        upperPieceMask = mergeAnimationMasks(upperPieceMask, upperOverrideMask)
        lowerPieceMask = mergeAnimationMasks(lowerPieceMask, lowerOverrideMask)
    end
    if AnimationstateUpperOverride then
        upperOverrideMask, upperMaskState = upperPieceMask, AnimationstateUpperOverride
    end
    if AnimationstateLowerOverride then
        lowerOverrideMask, lowerMaskState = lowerPieceMask, AnimationstateLowerOverride
    end
    boolDecoupled = boolDecoupledStates
    locAnimationstateUpperOverride = AnimationstateUpperOverride
    locAnimationstateLowerOverride = AnimationstateLowerOverride
    locBoolInstantOverride = boolInstantOverride or false
    locConditionFunction = conditionFunction or (function() return true end)
    boolStartThread = true
end

-- </Exposed Function>
function conditionalFilterOutUpperBodyTable()
    if boolDecoupled == false then
        return {}
    else
        return upperBodyPieces
    end
end

function playUpperBodyIdleAnimation()

    selectedIdleFunction =
        math.random(1, #uppperBodyAnimations[eAnimState.idle])
    if selectedIdleFunction and uppperBodyAnimations[eAnimState.idle] and
        uppperBodyAnimations[eAnimState.idle][selectedIdleFunction] then
        PlayAnimation(
            uppperBodyAnimations[eAnimState.idle][selectedIdleFunction])
    end

end

UpperAnimationStateFunctions = {
      [eAnimState.fighting] = function(pieceMask)
                    playMaskedAnimation(pieceMask, "FIGHTING", lowerBodyPieces, 1.0)

                    if boolInClosedCombat then
                        return eAnimState.fighting
                    else
                        return eAnimState.standing
                    end
                end,
    [eAnimState.standing] = function(pieceMask)  
	if boolFlying == true then  return eAnimState.standing end
        resetT(lowerBodyPieces, 10)
        if boolPistol == true then
            playMaskedAnimation(pieceMask, "UPBODY_STANDING_PISTOL", lowerBodyPieces)
        else
            playMaskedAnimation(pieceMask, "UPBODY_STANDING_GUN", lowerBodyPieces, 3.0)
        end
        -- echo("UpperBody Standing")
        if boolDecoupled == true then
            if math.random(1, 10) > 5 then
                playUpperBodyIdleAnimation()
            end
        end
        Sleep(30)
        return eAnimState.standing
    end,
    [eAnimState.walking] = function(pieceMask)
	if boolFlying == true then return eAnimState.walking end
        boolDecoupled = true
        playUpperBodyIdleAnimation()
        boolDecoupled = false

        return eAnimState.walking
    end,
    [eAnimState.slaved] = function(pieceMask)
        Sleep(100)
        return eAnimState.slaved
    end,
    [eAnimState.aiming] = function(pieceMask)
        if boolPistol == true then
            playMaskedAnimation(pieceMask, "UPBODY_AIM_PISTOL")
        else
            playMaskedAnimation(pieceMask, "UPBODY_AIMING", nil, 3.0)
        end
        Sleep(100)
        return eAnimState.aiming
    end
}

LowerAnimationStateFunctions = {
     [eAnimState.riding] = function(pieceMask)
        playMaskedAnimation(pieceMask, randT(lowerBodyAnimations[eAnimState.riding]), {})
 
        return eAnimState.riding
    end,



    [eAnimState.walking] = function(pieceMask)
	if boolFlying == true then return eAnimState.walking end

        if boolInClosedCombat then
            playMaskedAnimation(pieceMask, MeleeExchanges.footwork(closeCombat.arenaID, unitID, randT(lowerBodyAnimations[eAnimState.walking])), upperBodyPieces, 1.0)
        elseif boolAiming or UpperAnimationState == eAnimState.aiming then
            playMaskedAnimation(pieceMask, randT(lowerBodyAnimations[eAnimState.walking]),
                          upperBodyPieces)
        else
            playMaskedAnimation(pieceMask, randT(lowerBodyAnimations[eAnimState.walking]))
        end
        return eAnimState.walking
    end,
    [eAnimState.standing] = function(pieceMask)
	if boolFlying == true then return eAnimState.standing end
        if boolInClosedCombat then
            playMaskedAnimation(pieceMask, MeleeExchanges.footwork(closeCombat.arenaID, unitID, nil, true), upperBodyPieces, 1.0)
            return eAnimState.standing
        end
        resetT(lowerBodyPieces, 12)
        Sleep(100)
        return eAnimState.standing
    end,
    [eAnimState.aiming] = function(pieceMask)
        AimDelay = AimDelay + 100
        if boolWalking == true then
            AimDelay = 0
            playMaskedAnimation(pieceMask, randT(lowerBodyAnimations[eAnimState.walking]),
                          upperBodyPieces)
        else

            playMaskedAnimation(pieceMask, randT(lowerBodyAnimations[eAnimState.standing]),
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
        while hasHumanShield() or (parachuteCarrier and not boolInClosedCombat) do Sleep(100) end
        assert(LowerAnimationState)
        assert(animationTable[LowerAnimationState],
               "Animationstate not existing " .. LowerAnimationState)
        LowerAnimationState = animationTable[LowerAnimationState](LowerAnimationState == lowerMaskState and lowerOverrideMask or nil)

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


function animationStateMachineUpper(AnimationTable)
    Signal(SIG_UP)
    SetSignalMask(SIG_UP)

    boolUpperStateWaitForEnd = false
    local animationTable = AnimationTable

    while true do
        while hasHumanShield() or (parachuteCarrier and not boolInClosedCombat) do Sleep(100) end
        assert(UpperAnimationState)
        assert(animationTable[UpperAnimationState],
               "Upper Animationstate not existing " .. UpperAnimationState)

        UpperAnimationState = animationTable[UpperAnimationState](UpperAnimationState == upperMaskState and upperOverrideMask or nil)
        -- echoNFrames("Unit "..unitID.." :UStatMach :"..UpperAnimationState, 500)
        -- Sync Animations
        if boolUpperStateWaitForEnd == true then
            boolUpperAnimationEnded = true
            while boolUpperStateWaitForEnd == true do Sleep(10) end
            boolUpperAnimationEnded = false
        end
        Sleep(33)
    end

end

function delayedStop()
    if hasHumanShield() then boolWalking = false; return end
    if isManualAimActive() then
        Signal(SIG_STOP)
        SetSignalMask(SIG_STOP)
        Sleep(250)
        boolWalking = false
        setOverrideAnimationState(nil, eAnimState.standing, true, nil, false, nil, lowerOverrideMask)
        return
    end
    Turn(center,x_axis, math.rad(-10), 1)
    Signal(SIG_STOP)
    SetSignalMask(SIG_STOP)
    Sleep(250)
    if hasHumanShield() then return end
    if not GG.OperativeTurnTable then GG.OperativeTurnTable = {} end
    if not isManualAimActive() then GG.OperativeTurnTable[unitID] = nil end
    boolWalking = false
    -- Spring.Echo("Stopping")
    setOverrideAnimationState((boolAiming or UpperAnimationState == eAnimState.aiming) and eAnimState.aiming or eAnimState.standing, eAnimState.standing, true, nil, true)
    Turn(center,x_axis, math.rad(0), 12)
end

    



function script.StartMoving()
    if swimming and swimming.Active() then boolWalking=true; Signal(SIG_STOP); return end
    if hasHumanShield() then boolWalking = true; return end
    if rooftopMotion then return end
    Signal(SIG_STOP)
    boolWalking = true
    if isManualAimActive() then
        setOverrideAnimationState(nil, eAnimState.walking, true, nil, false, nil, lowerOverrideMask)
        return
    end
    local aiming = boolAiming or UpperAnimationState == eAnimState.aiming
    if not aiming then Turn(center, y_axis, math.rad(5), 12) end

    setOverrideAnimationState(aiming and eAnimState.aiming or eAnimState.slaved, eAnimState.walking, true, nil,
                              false)
end

function script.StopMoving() 
    if swimming and swimming.Active() then boolWalking=false; return end
    if hasHumanShield() then boolWalking = false; return end
    if rooftopMotion then return end
    StartThread(delayedStop) 
end


function spawnDecoyCivilian()
    -- spawnDecoyCivilian
    Sleep(10)
    if (GG.DefusersActive and GG.DefusersActive[unitID])
        or (GG.RaidersActive and GG.RaidersActive[unitID]) then return end
    if swimming and swimming.CloakBlocked() then return end
    if hasHumanShield() then return end
    if ownsCivilianDisguise(unitID, civilianID) then
        return
    end

    x, y, z = Spring.GetUnitPosition(unitID)
    civilianID = Spring.CreateUnit(disguiseDefID, x + randSign() * 5, y,
                                   z + randSign() * 5, 1, Spring.GetGaiaTeamID())
    if not civilianID then return end
    initializeCivilianDisguise(unitID, civilianID)
    return 0
end

function getWantCloak()
    wantCloak = Spring.UnitScript.GetUnitValue(COB.WANT_CLOAK)
    if wantCloak == 1 then
        return true
    else
        return false
    end
    return false
end

myCollideData = getCollideData(unitID)
boolIsBuilding = false
boolRunningPossible = false
function transitionToUncloaked()
    if GG.HumanShield and GG.HumanShield.IsHostage(unitID) then return "cloaked" end
    boolRunningPossible = true
    setSpeedEnvCached(unitID, speedRunning)
    setWantCloak(false)
    restoreCollide(unitID, myCollideData)
    if ownsCivilianDisguise(unitID, civilianID) then
        GG.DiedPeacefully[civilianID] = true
        Spring.DestroyUnit(civilianID, true, true)
    end
    return "decloaked"
end



function setWantCloak(boolWantCloak)
    if swimming and swimming.CloakBlocked() then boolWantCloak = false end
    if (GG.RaidersActive and GG.RaidersActive[unitID])
        or (GG.DefusersActive and GG.DefusersActive[unitID]) then boolWantCloak = false end
    if hasHumanShield() then boolWantCloak = false end
    if Spring.GetUnitRulesParam(unitID, "betrayal_defector") == 1 or Spring.GetUnitRulesParam(unitID, "betrayal_pending") == 1 then boolWantCloak = false end
    if boolWantCloak == true then
        SetUnitValue(COB.WANT_CLOAK, 1)
    else
        SetUnitValue(COB.WANT_CLOAK, 0)
    end
end

function transitionToCloaked()
    if swimming and swimming.CloakBlocked() then return transitionToUncloaked() end
    if (GG.RaidersActive and GG.RaidersActive[unitID])
        or (GG.DefusersActive and GG.DefusersActive[unitID]) then return transitionToUncloaked() end
    if GG.HumanShield and GG.HumanShield.IsHostage(unitID) then return "cloaked" end
    if hasHumanShield() then return transitionToUncloaked() end
    if Spring.GetUnitRulesParam(unitID, "betrayal_defector") == 1 or Spring.GetUnitRulesParam(unitID, "betrayal_pending") == 1 then return transitionToUncloaked() end
    setWantCloak(true)
    boolRunningPossible = false
    setSpeedEnvCached(unitID, speedCloaked)
    myCollideData = setNoneCollide(unitID)
    StartThread(spawnDecoyCivilian)
    return "cloaked"
end

function OperativesDiscovered()
    if (GG.RaidersActive and GG.RaidersActive[unitID])
        or (GG.DefusersActive and GG.DefusersActive[unitID]) then return true end
    if hasHumanShield() then return true end
    if Spring.GetUnitRulesParam(unitID, "betrayal_defector") == 1 or Spring.GetUnitRulesParam(unitID, "betrayal_pending") == 1 then return true end
    if GG.PoliceExposureUntil and (GG.PoliceExposureUntil[unitID] or 0) > Spring.GetGameFrame() then
        return true
    end
    if GG.OperativesDiscovered == nil then return false end

    if GG.OperativesDiscovered[unitID] == nil then
        return false
    elseif type(GG.OperativesDiscovered[unitID]) == "boolean" then
        return GG.OperativesDiscovered[unitID]
    end

    return false
end

currentCloakState = "cloaked"
previousState = currentCloakState
boolRecloakOnceDone = false
function setHumanShieldActive(active)
    if humanShieldActive == (active == true) then return end
    humanShieldActive = active == true
    if humanShieldActive then
        boolRecloakOnceDone = boolRecloakOnceDone or currentCloakState == "cloaked" or getWantCloak()
        currentCloakState = transitionToUncloaked()
        previousState = currentCloakState
        -- Retire both ordinary animation channels and any sleeping weapon/idle
        -- coroutines before the dedicated restraint animation owns the limbs.
        Signal(SIG_HUMAN_SHIELD_AMBIENT)
        if SIG_UP then Signal(SIG_UP) end
        if SIG_LOW then Signal(SIG_LOW) end
        if SIG_ANIM then Signal(SIG_ANIM) end
        if SIG_STOP then Signal(SIG_STOP) end
        Signal(SIG_PISTOL)
        Signal(SIG_GUN)
        Signal(SIG_SNIPER)
        Signal(SIG_SNIPER_LASER)
        Signal(SIG_STAB)
        boolStartThread = false
        boolAiming = false
        humanShieldAnimation:Capture()
        Show(Pistol)
        Hide(Gun)
        Hide(SniperRifle)
        Show(HolsteredGun)
    else
        humanShieldAnimation:Release()
        if not humanShieldDying then
            boolOldIsMoving = nil
            StartThread(breathing)
            setOverrideAnimationState(boolWalking and eAnimState.slaved or eAnimState.standing,
                boolWalking and eAnimState.walking or eAnimState.standing, true, nil, false)
            showFireArm()
        end
    end
    -- The existing cloak loop resumes any saved disguise request after release.
end

function cloakLoop()
    local cloakStateMachine = {
        ["cloaked"] = function(boolCloakRequest, boolPreviouslyCloaked,
                               visibleForced)
            boolCloakRequest = getWantCloak()
            boolVisiblyForced = boolOnRoof or (boolIsBuilding == true) or
                                    (boolFireForcedVisible == true) or
                                    (not OperativesDiscovered() == false)
            boolPreviouslyCloaked = (previousState == "cloaked")


            if boolInClosedCombat == true then 
                return transitionToUncloaked()
            end

            if not boolVisiblyForced == false then
                boolRecloakOnceDone = true
                return transitionToUncloaked()
            end

            if (not boolCloakRequest == true) then
                return transitionToUncloaked()
            end

            
            return "cloaked"
        end,
        ["decloaked"] = function()
            boolCloakRequest = getWantCloak()
            boolVisiblyForced = boolOnRoof or (boolIsBuilding == true) or
                                    (boolFireForcedVisible == true) or
                                    (not OperativesDiscovered() == false)
            boolPreviouslyCloaked = (previousState == "cloaked")

            if boolVisiblyForced == true then
                setWantCloak(false)
                return "decloaked"
            end

            if boolInClosedCombat == true then 
                return "decloaked"
            end

            if not boolVisiblyForced == true and boolRecloakOnceDone == true then
                boolRecloakOnceDone = false
                return transitionToCloaked()
            end

            if not boolCloakRequest == false then
                return transitionToCloaked()
            end

            if boolPreviouslyCloaked == true and boolCloakRequest == false then
                return "decloaked"
            end

            if boolCloakRequest == true and boolVisiblyForced == true then
                return "decloaked"
            end

            return "decloaked"
        end
    }

    Sleep(100)
    waitTillComplete(unitID)

    -- initialisation
    if not hasHumanShield() then
        setSpeedEnv(unitID, speedCloaked)
        StartThread(spawnDecoyCivilian)
        showHideIcon(true)
    end

    while true do
        if swimming.CloakBlocked() then
            if currentCloakState == "cloaked" then currentCloakState = transitionToUncloaked() end
            setWantCloak(false)
        else
            currentCloakState = cloakStateMachine[currentCloakState]()
        end
        swimming.Update(bodyDying or boolInClosedCombat or humanShieldActive
            or (GG.RaidersActive and GG.RaidersActive[unitID]))
        --	if currentCloakState ~= previousState then echoState() end
        previousState = currentCloakState
        Sleep(100)
    end
end

function echoState()
    -- echo("============================================")
    -- echo("State: " .. currentCloakState)
    -- echo("boolCloakRequest: " .. toString(getWantCloak()))
    -- echo("boolIsBuilding: " .. toString(boolIsBuilding))
    -- echo("boolFireForcedVisible: " .. toString(boolFireForcedVisible))
    -- echo("boolPreviouslyCloaked: " .. toString((previousState == "cloaked")))
    -- echo("============================================")
end

function script.QueryBuildInfo() return center end

function delayedStopBuilding()
    Signal(SIG_DELAYEDRECLOAK)
    SetSignalMask(SIG_DELAYEDRECLOAK)
    Sleep(500)
    boolIsBuilding = false
end

function script.StopBuilding()
    StartThread(delayedStopBuilding)
    SetUnitValue(COB.INBUILDSTANCE, 0)
end

function script.StartBuilding(heading, pitch)
    releaseHumanShield()
    Signal(SIG_DELAYEDRECLOAK)
    boolIsBuilding = true
    SetUnitValue(COB.INBUILDSTANCE, 1)
end

local spGetUnitTeam = Spring.GetUnitTeam
local myTeamID = spGetUnitTeam(unitID)
local gaiaTeamID = Spring.GetGaiaTeamID()
local spGetUnitWeaponTarget = Spring.GetUnitWeaponTarget
local loc_doesUnitExistAlive = doesUnitExistAlive

function pistolAimFunction(weaponID, heading, pitch)
    if isManualAimActive() then showFireArm(); return true end
    boolAiming = true
	showFireArm()
    if boolWalking == true then
        setOverrideAnimationState(eAnimState.aiming, eAnimState.walking, true,
                                  nil, false)
    else
        setOverrideAnimationState(eAnimState.aiming, eAnimState.standing, true,
                                  nil, false)
    end
    WTurn(center, y_axis, heading, 22)
    WaitForTurns(UpArm1, UpArm2, LowArm1, LowArm2)
    if hasHumanShield() then return false end
    return true
end

function gunAimFunction(weaponID, heading, pitch)
    if isManualAimActive() then showFireArm(); return true end
    boolAiming = true
	showFireArm()
    if boolWalking == true then
        setOverrideAnimationState(eAnimState.aiming, eAnimState.walking, true,
                                  nil, false)
    else
        setOverrideAnimationState(eAnimState.aiming, eAnimState.standing, true,
                                  nil, false)
    end
    WTurn(center, y_axis, heading, 22)
    WaitForTurns(UpArm1, UpArm2, LowArm1, LowArm2)
    if hasHumanShield() then return false end
    return true
end


function sniperAimFunction(weaponID, heading, pitch)
    if isManualAimActive() then showFireArm(); return true end

    boolAiming = true
	showFireArm()
    if boolWalking == true then
        setOverrideAnimationState(eAnimState.aiming, eAnimState.walking, true,
                                  nil, false)
    else
        setOverrideAnimationState(eAnimState.aiming, eAnimState.standing, true,
                                  nil, false)
    end
    WTurn(center, y_axis, heading, 22)
    WaitForTurns(UpArm1, UpArm2, LowArm1, LowArm2)
    if hasHumanShield() then return false end
    return true
end

function sniperLaserAimFunction(weaponID, heading, pitch)
    return boolTargetLaserActive and not boolCloaked and not boolInClosedCombat
end

function stabAimFunction(weaponID, heading, pitch)
    boolAiming = true
    return true
end

boolFireForcedVisible = false
function visibleAfterWeaponsFireTimer()
    boolFireForcedVisible = true
    Signal(SIG_FIRE_VISIBLITY)
    SetSignalMask(SIG_FIRE_VISIBLITY)
    value = GameConfig.espionage.assets.recloakDelayMs
    Sleep(value)
    boolFireForcedVisible = false
end

local spGetUnitWeaponVectors = Spring.GetUnitWeaponVectors
local spSpawnCEG = Spring.SpawnCEG

local function firearmDischarge(weaponID, effect)
    if GG.WarheadDefusal then GG.WarheadDefusal.Interrupt(unitID) end
    -- The exported flash pieces have their own rotated local axes. Use the
    -- cannon's actual emission position and aim direction for the directional CEG.
    local x, y, z, dx, dy, dz = spGetUnitWeaponVectors(unitID, weaponID)
    if x and dx then spSpawnCEG(effect, x, y, z, dx, dy, dz) end
end

function pistolFireFunction(weaponID)
    firearmDischarge(weaponID, "pistolmuzzle")
    StartThread(visibleAfterWeaponsFireTimer)
    boolAiming = false
    if boolCloaked == true then
        Spring.PlaySoundFile("sounds/weapons/pistol/stealthpistol.ogg", 1.0)
    else
        Spring.PlaySoundFile("sounds/weapons/pistol/operativepistol"..math.random(1,2)..".ogg", 1.0)
    end
    spawnCegAtPiece(unitID, Pistol, "pistol_casing")
    return true
end

function gunFireFunction(weaponID)
    firearmDischarge(weaponID, "gunmuzzle")
    StartThread(visibleAfterWeaponsFireTimer)
    boolAiming = false
    return true
end

MuzzleFlashSniperRifle = piece ("MuzzleFlashSniperRifle")
MuzzleFlashGun = piece ("MuzzleFlashGun")
MuzzleFlashPistol = piece ("MuzzleFlashPistol")
boolTargetLaserActive= true
function reactivateLaserShine()
    boolTargetLaserActive = false
    Sleep(35000)
    boolTargetLaserActive = true
end


function sniperFireLaserFunction(weaponID)
   StartThread(reactivateLaserShine)
   return true
end

function sniperFireFunction(weaponID)
    firearmDischarge(weaponID, "gunmuzzle")
    StartThread(visibleAfterWeaponsFireTimer)
    boolAiming = false
    Spring.PlaySoundFile("sounds/weapons/sniper/sniperEject.wav", 0.8)
    spawnCegAtPiece(unitID, Gun, "gun_casing")
    return true
end

function stabFireFunction(weaponID)
    -- Spring.Echo("Firing Weapon stab")
    boolAiming = false
    return true
end

WeaponsTable = {}
function makeWeaponsTable()
    WeaponsTable[1] = {
        aimpiece = center,
        emitpiece = Pistol,
        aimfunc = pistolAimFunction,
        firefunc = pistolFireFunction,
        signal = SIG_PISTOL
    }
    WeaponsTable[2] = {
        aimpiece = center,
        emitpiece = Gun,
        aimfunc = gunAimFunction,
        firefunc = gunFireFunction,
        signal = SIG_GUN
    }
    WeaponsTable[3] = {
        aimpiece = center,
        emitpiece = SniperRifle,
        aimfunc = sniperAimFunction,
        firefunc = sniperFireFunction,
        signal = SIG_SNIPER
    }
    WeaponsTable[4] = {
        aimpiece = Gun,
        emitpiece = Gun,
        aimfunc = stabAimFunction,
        firefunc = stabFireFunction,
        signal = SIG_STAB
    }
    
    WeaponsTable[5] = {
        aimpiece = center,
        emitpiece = SniperRifle,
        aimfunc = sniperLaserAimFunction,
        firefunc = sniperFireLaserFunction,
        signal = SIG_SNIPER_LASER
    }
end

function script.AimFromWeapon(weaponID)
    if WeaponsTable[weaponID] then
        return WeaponsTable[weaponID].aimpiece
    else
        return center
    end
end

validTargetType = {[1] = true, [2] = true}

function script.QueryWeapon(weaponID)
    if WeaponsTable[weaponID] then
        return WeaponsTable[weaponID].emitpiece
    else
        return center
    end
end

function script.FireWeapon(weaponID)
    if hasHumanShield() then return false end
    return WeaponsTable[weaponID].firefunc(weaponID, heading, pitch)
end


lastShownWeapon = Pistol
local pistolRange = WeaponDefNames["pistol"].range
local gunMaxRange = WeaponDefNames["submachingegun"].range
function script.AimWeapon(weaponID, heading, pitch)
    if swimming and swimming.Active() then return false end
    if hasHumanShield() then return false end
     if rooftopMotion == "grapple" or rooftopMotion == "walk" then return false end
     local kind, _, target = Spring.GetUnitWeaponTarget(unitID, weaponID)
     if kind == 1 then
         local def = UnitDefs[Spring.GetUnitDefID(target)]
         if def and (def.isBuilding or houseTypeTable[def.id]) then return false end
     end
     if weaponID == 4 then 
      --  Spring.Echo("weaponAim:"..weaponID.." targetType"..targetType)
        return true
    end
    
    if boolInClosedCombat == true then return false end
    if boolTransportedNoFiring == true then return false end

    targetType, isUserTarget, targetID = spGetUnitWeaponTarget(unitID, weaponID)

    if not targetType or (not validTargetType[targetType]) then
        -- echo("TargetType:"..targetType.." TargetID:");echo(targetID)
        return false
    end
    -- echo(targetType, targetID)
    dist = 0
    if targetType == 2 then
        dist = distanceOfUnitToPoint(unitID, targetID[1], targetID[2],
                                     targetID[3])
    elseif targetType == 1 then
        dist = distanceUnitToUnit(unitID, targetID)
        -- echo("Distance to target:"..distanceUnitToUnit(unitID, targetID))
    end

    -- Do not aim at your own disguise civilian
    if targetType == 1 and spGetUnitTeam(targetID) == gaiaTeamID then
        if GG.DisguiseCivilianFor[targetID] and
            spGetUnitTeam(GG.DisguiseCivilianFor[targetID]) == myTeamID then
            return false
        end
    end

    -- Switch to the longer weapons at the actual pistol range.

    if dist < pistolRange then
        lastShownWeapon = Pistol
		showFireArm()
        boolPistol = true
        if weaponID == 1 then
            return WeaponsTable[weaponID].aimfunc(weaponID, heading, pitch)
        end

        if weaponID == 4 then
            return WeaponsTable[weaponID].aimfunc(weaponID, heading, pitch)
        end
    else
        --if sniper is reloaded then
        if boolOnRoof or dist > gunMaxRange then 
            showSniperRifle()
            lastShownWeapon = SniperRifle  
        else
            lastShownWeapon = Gun
    		showFireArm()  
        end
        boolPistol = false  
        if weaponID > 1 then
            return WeaponsTable[weaponID].aimfunc(weaponID, heading, pitch)
        end
    end

    return false
end

Spring.SetUnitNanoPieces(unitID, {center})
Icon = piece("Icon")

function showHideIcon(boolCloaked)
    if hasHumanShield() then boolCloaked = false end
    if boolCloaked == true then
        hideAll(unitID)
        Show(Icon)
    else
        showAll(unitID)
        -- Decloaking can happen after the rope retracts but before the
        -- rooftop controller leaves "grapple". Only the animation owns it.
        if not grappleDeployed then
            hideT(RopeTable)
            Hide(GrapplingHook)
        end
        hideT(TablesOfPiecesGroups.HeadDeco)
      
        showT(shownPieces)
        showFireArm()
        hideT(TablesOfPiecesGroups["Shell"])
        Hide(Icon)
    end
    if hostagePoint then Hide(hostagePoint) end
end

-- Also reject automatic building targets and targets acquired after aiming.
function script.BlockShot(weaponID, targetID)
    if hasHumanShield() then return true end
    if rooftopMotion == "grapple" or rooftopMotion == "walk" then return true end
    local defID = targetID and Spring.GetUnitDefID(targetID)
    local def = defID and UnitDefs[defID]
    return def and (def.isBuilding or houseTypeTable[defID]) or false
end
