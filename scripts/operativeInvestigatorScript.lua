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
include "lib_mosaic.lua"
local swimming = (include "lib_operative_swimming.lua").New(unitID, Turn, Move)

local TablesOfPiecesGroups = {}
local cigaretteSmoke = include('lib_smoke_ribbon_cigarette.lua')(unitID, true)
local tailWindStarted, ponyTailChosen = false, false

SIG_PISTOL = 1
SIG_RAID = 2
SIG_FIRE_VISIBLITY = 4
SIG_DELAYEDRECLOAK = 8
SIG_STAB = 16
SIG_AIM = 32
SIG_STOP = 64
SIG_UP = 128
SIG_LOW = 256
SIG_ANIM = 512
deg_1 = 3.141592653589793 / 180.0
local isInvestigator = unitDefID == UnitDefNames["operativeinvestigator"].id
local Animations = {}
local axisSign ={
	[x_axis]=1,
	[y_axis]=1,
	[z_axis]=1,
}


Animations = include('animation_operativeinvestigator_female.lua')
local MeleeExchanges = include("animations_melee_exchanges.lua")
MeleeExchanges.register(Animations, unitID, {fightingStyle='military',hands=true})

local center = piece('center');
local Torso = piece('Torso');
local Pistol = piece('Pistol');
local Gun = Pistol;
local Head = piece('Head');
local cigarette = piece('HeadDeco7')
local UpLeg2 = piece('UpLeg2');
local LowLeg2 = piece('LowLeg2');
local UpLeg1 = piece('UpLeg1');
local LowLeg1 = piece('LowLeg1');
local UpArm2 = piece('UpArm2');
local LowArm2 = piece('LowArm2');
local Hand2 = piece('Hand2');
local UpArm1 = piece('UpArm1');
local LowArm1 = piece('LowArm1');
local Hand1 = piece('Hand1');
local Eye1 = piece('Eye1');
local Eye2 = piece('Eye2');
local backpack = piece('backpack');
local Drone = piece("Drone")
local Micro = piece("Micro")

local Icon = piece("Icon")
local Shell1 = piece("Shell1")
local FoldtopUnfolded = piece'FoldtopUnfolded'
local FoldtopFolded= piece'FoldtopFolded'
local MuzzleFlashPistol = piece ("MuzzleFlashPistol")

local spGetUnitWeaponTarget = Spring.GetUnitWeaponTarget
local GameConfig = getGameConfig()
local civilianWalkingTypeTable = getCultureUnitModelTypes(GameConfig.game.culture, "civilian", UnitDefs)
civilianSortedBySexTable = getCivlianDisguiseBySexTypeTable(UnitDefs, getOperatorSex(UnitDefs, unitDefID))
local disguiseDefID = randT(civilianSortedBySexTable)
local mySpeedReductionCloaked = GameConfig.espionage.operatives.investigatorCloakedSpeedReduction
local spGetUnitTeam = Spring.GetUnitTeam
local myTeamID= spGetUnitTeam(unitID)
local spGetUnitIsCloaked = Spring.GetUnitIsCloaked
local spGetUnitDefID = Spring.GetUnitDefID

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
	z_axis = z_axis,
}
eAnimState = getCivilianAnimationStates()
upperBodyPieces =
{
	[Head	]  = Head,
	[Pistol]= Pistol,
	[UpArm1 ] = UpArm1,
	[Hand1]  = Hand1,
	[Hand2]  = Hand2,
	[UpArm2]  = UpArm2,
	[LowArm1 ] = LowArm1,
	[LowArm2]  = LowArm2,
	[Torso  ]	= Torso,
	[Eye1 ]= Eye1,
	[Eye2 ]= Eye2,
	[backpack]= backpack,
	[center	]= center
	}
	
lowerBodyPieces =
{
	[UpLeg1	]= UpLeg1,
	[UpLeg2 ]= UpLeg2,
	[LowLeg1]= LowLeg1,
	[LowLeg2]= LowLeg2
}

local houseTypeTable = getCultureUnitModelTypes(GameConfig.game.culture,
                                             "house", UnitDefs)

local FAR_SIGHTED = 1.0
local CLOSE_COMBAT_SIGHTED = 0.1



boolInClosedCombat = false
closeCombat= {}
function isNowInCloseCombat( arenaID)
    boolInClosedCombat = true
    setViewRadius(unitID, CLOSE_COMBAT_SIGHTED)
    closeCombat= {arenaID = arenaID}
end

function showFireArm()
	if not boolInClosedCombat then
		Show(Gun)
	end
end

TorosTable = {[Torso] = Torso}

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
function externalAimFunction(targetPosWorldT, remainderRotation, boolIsMoving)
    if swimming and swimming.Active() then return false end
    manualAimFrame = spGetGameFrame()
    showFireArm()
    Turn(center, y_axis, 0, 55)
    boolAiming = true
    Turn(Torso, y_axis, remainderRotation, 55)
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

local meleeFootworkClip = "WALKCYCLE_RUNNING"
local boolWalking = false

function closeCombatOS()
    Sleep(5)
    oldState = 1
    while true do
        if boolInClosedCombat == true then
            setOverrideAnimationState(eAnimState.fighting, eAnimState.walking, true, function() return boolInClosedCombat end,    false)
             Hide(backpack)
             Hide(Pistol)
             Hide(Gun)
             Hide(FoldtopFolded)
             Hide(FoldtopUnfolded)
            while(boolInClosedCombat and doesUnitExistAlive(closeCombat.arenaID))do
                -- Keep all three existing footwork choices, played by one owner.
                local newState = math.random(1,3)
                if oldState ~= newState then
                    meleeFootworkClip = "WALKCYCLE_RUNNING"
                elseif maRa() then
                    meleeFootworkClip = "WALKCYCLE_WALK"
                else
                    meleeFootworkClip = "UPBODY_STANDING_PISTOL"
                end
                oldState = newState
                Sleep(500)
            end
            setViewRadius(unitID, FAR_SIGHTED)
            boolInClosedCombat = false
            showFireArm()
            -- Combat chose its own lower state; native StopMoving need not fire
            -- when a stationary passenger detaches from the arena.
            setOverrideAnimationState(nil, boolWalking and eAnimState.walking or eAnimState.standing, true, nil, false)
        end
    Sleep(100)
    end
end

local boolDecoupled = false
local boolFlying = false
local boolAiming = false
local boolIsBuilding = false
if not GG.OperativesDiscovered then GG.OperativesDiscovered = {} end

-- One sequence per team across all safehouses. The starting Investigator
-- takes the original look. Reveals and transfers never advance the sequence.
local function selectInvestigatorAppearance(groups, teamID)
    if not groups.CoatBody then return end -- standalone rig
    GG.InvestigatorCoatNext = GG.InvestigatorCoatNext or {}
    local coat = GG.InvestigatorCoatNext[teamID]
    GG.InvestigatorCoatNext[teamID] = not coat
    if coat then
        for index, mesh in pairs(groups.CoatHeadDeco) do
            groups.HeadDeco[index] = mesh
        end
    else
        groups.CoatBody, groups.CoatTail = nil, nil
        groups.LockLeft, groups.LockRight = nil, nil
    end
end

function showBody()
    -- The coat meshes inherit the same bones. Keep animation masks and
    -- weapon, backpack and laptop attachments on the original rig.
    if TablesOfPiecesGroups.CoatBody then
        showT(TablesOfPiecesGroups.CoatBody)
        Show(Pistol)
        Show(backpack)
    else
        showT(upperBodyPieces)
        showT(lowerBodyPieces)
    end
	Show(FoldtopFolded)
	showT(shownPieces)
    -- This model's cigarette is HeadDeco7 (HeadDeco5 on the propagator).
    Show(cigarette)
    cigaretteSmoke.Show(cigarette)
    -- V2's loose locks are part of the silhouette even without a ponytail slot.
    if TablesOfPiecesGroups.LockLeft then showT(TablesOfPiecesGroups.LockLeft) end
    if TablesOfPiecesGroups.LockRight then showT(TablesOfPiecesGroups.LockRight) end
    local tail = TablesOfPiecesGroups.Tail or {}
    if not ponyTailChosen then
        ponyTailChosen = true
        boolHasPonyTail = tail[1] ~= nil and getGlobalLimitedRessource("investigatorponytail", 5)
    end
    if boolHasPonyTail then showT(TablesOfPiecesGroups.CoatTail or tail) end
    if not tailWindStarted and boolHasPonyTail
        and tail[1] ~= nil and (Spring.GetUnitPieceMap(unitID) or {}).TailRotator then
        tailWindStarted = true
        StartThread(tailWind, tail)
    end
end
boolHasPonyTail = false



shownPieces={}


function script.Create()
	--Spring.Echo("Operative Propagator spawned")
	makeWeaponsTable()
	GG.OperativesDiscovered[unitID] = nil

    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
    selectInvestigatorAppearance(TablesOfPiecesGroups, myTeamID)
	hideAll(unitID)
	shownPieces = randShowHide(unpack(TablesOfPiecesGroups["HeadDeco"]))
	showBody()
	setupAnimation()
    Hide(FoldtopFolded)
    Show(FoldtopUnfolded)
    Hide(MuzzleFlashPistol)
	StartThread(flyingMonitored)
	StartThread(turnDetector)

	
	setOverrideAnimationState( eAnimState.slaved, eAnimState.standing,  true, nil, false)

    StartThread(threadStarter)
	StartThread(cloakLoop)
    StartThread(closeCombatOS)

    StartThread(breathing)
    StartThread(transportControl)
    StartThread(cloakIfAIPlayer)
   -- StartThread(testAnimation)
end

function testAnimation()
	resetAll(unitID)
    Sleep(500)
  	setOverrideAnimationState(nil, eAnimState.idle,  true, nil, false)
    while true do
        PlayAnimation("UPBODY_IDLE_PIVOTSCAN", {}, 1.0)

    	Sleep(5000)
    	--resetAll(unitID)
    	Sleep(1000)
    end
end

function cloakIfAIPlayer()
   nteamID, leader, isDead, isAiTeam, side, allyTeam, incomeMultiplier, customTeamKeys = Spring.GetTeamInfo(myTeamID)

   if isAiTeam and isAiTeam == true then
        while true do
            Sleep(1000)
            if boolIsBuilding == false and boolInClosedCombat == false then
                if spGetUnitIsCloaked(unitID) == false then
                    setWantCloak(true)
                end
            end
        end
    end
end

function flyingPose(id)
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
function transportControl()
    Sleep(10)

    waitTillComplete(unitID)
    while true do
        if not boolInClosedCombat and isTransported(unitID) == true then
            local transporterID = Spring.GetUnitTransporter(unitID)
            transporterdefID = spGetUnitDefID(transporterID)

            if  motorBikeTypeTable[transporterdefID] then boolTransportedNoFiring = true end

            setOverrideAnimationState(eAnimState.slaved, eAnimState.riding, true, function() return not boolInClosedCombat and isTransported(unitID) end,    false)

            while not boolInClosedCombat and isTransported(unitID) and Spring.GetUnitTransporter(unitID) == transporterID do
                Sleep(100)
                if not boolInClosedCombat and Spring.GetUnitTransporter(unitID) == transporterID and transporterdefID == parachuteDefId then
                    PlayAnimation("PARACHUTE_POSE")
                end
            end

            boolTransportedNoFiring = false

        end
        Sleep(1000)
    end
end


function checkFirstUnit()
	if not GG.FirstUnitperTeamTable then GG.FirstUnitperTeamTable ={} end
	if not GG.FirstUnitperTeamTable[myTeamID]  then GG.FirstUnitperTeamTable[myTeamID] = unitID else return end

	x,y,z= Spring.GetUnitPosition(unitID)
	Sleep(1)
	giveParachutToUnit(unitID,x,y+GameConfig.espionage.operatives.dropHeightOffset, z)
	setWantCloak(false)

    times = 0
    PIE = 3.14159 / 60
    med = 0
    while true do
        times = (times + PIE) % 6.28318530
        val = math.ceil(((math.sin(times) * GameConfig.economy.firstOperative.resourceOscillationAmplitude) + med) / 2)
        med = val
        if val > 0 then
            Spring.AddUnitResource(unitID, "m", val)
            Spring.AddUnitResource(unitID, "e", val * (GG.MaterialEconomy and
                GG.MaterialEconomy.Factor(Spring.GetUnitTeam(unitID)) or 1))
        else
            val = math.abs(val)
            Spring.UseUnitResource(unitID, "m", val)
            Spring.UseUnitResource(unitID, "e", val)
        end
        Sleep(1001)
    end
end

--gives the first unit of this type a parachut and drops it
function flyingMonitored()
	StartThread(checkFirstUnit)

	while true do
		boolFlying, posH, groundH = isUnitFlying(unitID)
		if boolFlying == true then
			while(boolFlying == true) do
				Sleep(100)
				boolFlying, posH, groundH = isUnitFlying(unitID)
				if (posH  < groundH + 150 ) then
					PlayAnimation("PARACHUTE_POSE", {}, 5.0)
				else
					flyingPose(unitID)
				end
			end
			WaitForTurns(TablesOfPiecesGroups)
			reset(center)
            PlayAnimation("UPBODY_STANDING_PISTOL", {}, 2.0)
            setOverrideAnimationState(eAnimState.standing, eAnimState.standing,  true, nil, true)
		end
		Sleep(100)
	end
end

function breathing()
	local breathSpeed= 0.1/3
	while true do
		if not (swimming and swimming.Active()) and boolAiming == false and boolWalking == false and boolFlying == false then
			Turn(Head,x_axis,math.rad(-1),breathSpeed)
			WTurn(Torso,x_axis, math.rad(1), breathSpeed)
			Turn(Head,x_axis,math.rad(0),breathSpeed)
			WTurn(Torso,x_axis, math.rad(0), breathSpeed)
			rx,ry,rz = math.random(-40,40)/10, math.random(-40,40)/10, math.random(-40,40)/10
			tP(Eye1,rx,ry,rz, 16)
			tP(Eye2,rx,ry,rz, 16)
            tP(Head,0,math.random(-20,20),0, 2)
		end
		Sleep(250)
	end
end

function script.HitByWeapon(x, z, weaponDefID, damage)
    lastDamageDirX, lastDamageDirZ = x or 0, z or 0
    if swimming and damage and damage>0 then swimming.Hit() end
    return damage
end

local proceduralDeath = include('lib_civilian_death.lua')(unitID, {
    root=center, UpBody=Torso, Head1=Head,
    UpArm1=UpArm1, UpArm2=UpArm2, LowArm1=LowArm1, LowArm2=LowArm2,
    UpLeg1=UpLeg1, UpLeg2=UpLeg2, LowLeg1=LowLeg1, LowLeg2=LowLeg2,
})

local civilianID
function script.Killed(recentDamage, maxHealth)
    cigaretteSmoke.Shutdown()
	if ownsCivilianDisguise(unitID, civilianID) then
		Spring.DestroyUnit(civilianID,true,true) 
	end
	-- Stop body animation owners while leaving independent accessory systems intact.
    bodyDying = true
    boolInClosedCombat = false
    SetSignalMask(0)
    Signal(SIG_ANIM + SIG_UP + SIG_LOW + SIG_STOP)
    -- Preserve the authored death as a variation alongside the procedural falls.
    if math.random(1,8) == 1 then
        PlayAnimation("DEATH")
    else
        proceduralDeath(recentDamage, maxHealth, lastDamageDirX, lastDamageDirZ)
    end
	if boolHasPonyTail then
		releaseGlobalLimitedRessource("investigatorponytail")
	end
   return 1
end

local	locAnimationstateUpperOverride 
local	locAnimationstateLowerOverride
local	locBoolInstantOverride 
local	locConditionFunction
local	boolStartThread = false
boolPistol = true

uppperBodyAnimations = { 
    [eAnimState.fighting] = {
        [1] = "FIGHTING",
    },
	[eAnimState.idle] = { 	
		[1] = "UPBODY_STANDING_GUN",
		[2] = "UPBODY_STANDING_PISTOL",
		[3] = "UPBODY_STANDING_IDLE_ARMS_FOLDED",
		[4] = "UPBODY_IDLE_LOWREADY",
		[5]= "UPBODY_IDLE_EARPIECE",
		[6]= "UPBODY_IDLE_BALLERINA",
		[7]= "UPBODY_IDLE_POSE",
		[8]= "UPBODY_IDLE_PIVOTSCAN",
		[9]= "UPBODY_IDLE_WALLLEAN",
		[10]="UPBODY_IDLE_EAT_SNACK"
	},
	[eAnimState.aiming] = { 	
		[1] = "UPBODY_AIMING"
	},
	[eAnimState.walking] =  { 
		[1]="SLAVED"
	},
		
	[eAnimState.standing] =  { 	
		[1] = "UPBODY_STANDING_GUN",
		[2] = "UPBODY_STANDING_PISTOL"
	},
}


lowerBodyAnimations = {
	[eAnimState.riding] = {[1]= "FULLBODY_RIDING"},
	[eAnimState.walking] = {
		[1]="WALKCYCLE_RUNNING"
	},
	[eAnimState.standing] =  { 	
		[1] = "UPBODY_STANDING_GUN"
	},
	[eAnimState.aiming] =  { 	
		[1] = "UPBODY_STANDING_GUN"
	
	},
	[eAnimState.idle] =  { 	
	},
}


local animCmd = { ['turn'] = Turn, ['move'] = Move };
animationCacheKey = "opverativeinvestigator_animation"
function setupAnimation()
    local map = Spring.GetUnitPieceMap(unitID);
	local switchAxis = function(axis) 
		if axis == z_axis then return y_axis end
		if axis == y_axis then return z_axis end
		return axis
	end


    local offsets = constructSkeleton(unitID, center, {0,0,0});
    if HasSharedOneTimeResult(animationCacheKey) then
    		Animations = GetSharedOneTimeResult(animationCacheKey)
    		return
    end

    
    for a,anim in pairs(Animations) do
    	
        for i,keyframe in pairs(anim) do      

        	if type(keyframe) == "number" then echo("animation ".. a.."has no keyframes") end
            local commands = keyframe.commands;
            for k,command in pairs(commands) do
				if command.p and type(command.p)== "string" then
					command.p = map[command.p]
				end
				
                -- commands are described in (c)ommand,(p)iece,(a)xis,(t)arget,(s)peed format
                -- the t attribute needs to be adjusted for move commands from blender's absolute values
                if (command.c == "move") then
                    local adjusted =  command.t - (offsets[command.p][command.a]);
                    Animations[a][i]['commands'][k].t = command.t - (offsets[command.p][command.a]);
                end
			   
               --if isInvestigator then
			     Animations[a][i]['commands'][k].a = switchAxis(command.a)	
               --end
            end
        end
    end
    SetSharedOneTimeResult(animationCacheKey,  Animations)
end

local animCmd = {['turn']=Turn,['move']=Move};

local function localclamp(v, minv, maxv)
    if v < minv then return minv end
    if v > maxv then return maxv end
    return v
end

-- Relative bends in degrees, from the tie to the tip. At rest the first
-- three links clear the top of the pack and the last one hangs vertically.
local tailRest = {62, -8, -14, -16, -15, -8, -1}
local tailRun  = {78,  2,  -2,  -4,  -5, -5, -4}

function tailWind(tailBones)
    local swivel = (Spring.GetUnitPieceMap(unitID) or {}).TailRotator
    if not swivel or not tailBones or not tailBones[1] then return end

    local getWind, getDirection = Spring.GetWind, Spring.GetUnitDirection
    local getRotation, getFrame = Spring.UnitScript.GetPieceRotation, Spring.GetGameFrame
    local sin, cos, rad, deg, abs = math.sin, math.cos, math.rad, math.deg, math.abs
    local min, max = math.min, math.max
    local count = min(#tailBones, #tailRest)
    local side = unitID % 2 == 0 and 1 or -1
    local period = 30 * (34 + unitID % 17)
    local phase = unitID % 31
    local angles = {}
    local prevX, prevZ

    -- Recoil interpolates each target over the three ticks until the next sample.
    -- Pose the rig immediately on creation and let unchanged joints sleep.
    local function bend(index, bone, axis, target, response)
        local old = angles[index]
        local step = old and (target - old) * response or 0
        if old and abs(step) < 0.02 then return end
        local angle = old and old + step or target
        angles[index] = angle
        Turn(bone, axis, rad(angle), rad(abs(step)) * 10)
    end

    -- V2 uses the Propagator coat's travelling flutter and increasing
    -- flexibility. The roots stay outside the cheeks as the ends trail.
    local left = TablesOfPiecesGroups and TablesOfPiecesGroups.LockLeft
    local right = TablesOfPiecesGroups and TablesOfPiecesGroups.LockRight
    local function swayLocks(chain, sign, offset, drift, back, motion)
        for i = 1, min(3, #chain) do
            local flex = i / 3
            local flutter = motion * sin(phase + sign * 0.65 - (i - 1) * 0.9)
            local outward = sign * drift * flex + motion * (i == 1 and 6 or 2)
            outward = localclamp(outward + flutter * 2 * flex, i == 1 and 0 or -3, 12)
            -- The lock joints inherit Head's basis. Their local Y (z_axis)
            -- points backwards, unlike the ponytail swivel's upright axis.
            local pitch = flex * (back + 4 * flutter)
            local response = 0.55 - 0.09 * i
            bend(offset + i, chain[i], x_axis, pitch, response)
            bend(offset + i + 3, chain[i], z_axis, -sign * outward, response)
        end
    end

    while not bodyDying do
        local _, _, _, strength, wx, _, wz = getWind()
        local wind = localclamp((strength - 1) / 19, 0, 1)
        -- Aiming can turn the root or torso independently of the unit.
        -- Project world wind into the pack's frame, including on the move.
        local fx, fz = 0, 1
        if getDirection then
            local ux, _, uz = getDirection(unitID)
            local _, _, rootYaw = getRotation(center)
            local _, _, torsoYaw = getRotation(Torso)
            local s, c = sin(rootYaw + torsoYaw), cos(rootYaw + torsoYaw)
            fx, fz = ux * c + uz * s, uz * c - ux * s
        end
        local cross, along = wx * fz - wz * fx, wx * fx + wz * fz
        -- Signed turn without a discontinuity when the heading wraps.
        local turn = prevX and (prevZ * fx - prevX * fz) or 0
        prevX, prevZ = fx, fz

        -- A six-second swell slows only the travelling wave. Keep its phase
        -- continuous, staggered between operatives and independent of synced RNG.
        local running = boolWalking and not (swimming and swimming.Active())
        local age = (getFrame() + unitID * 137) % period
        local swell = 0
        if not running and wind > 0 and age < 180 then
            swell = (0.5 - 0.5 * cos(age * math.pi / 90)) * min(1, wind * 3)
        end
        phase = phase + (running and 0.72 or 0.42) * (1 - 0.84 * swell)
        local flow = running and 1 or wind * (0.68 - 0.22 * along + 0.34 * swell)
        local lift = min(1, max(flow, 0.24 * abs(turn)))
        local pitch, _, yaw = getRotation(Head)
        pitch = (deg(pitch) + 180) % 360 - 180
        yaw = (deg(yaw) + 180) % 360 - 180

        if left and right then
            -- Include the head's own yaw after the root and torso projection.
            local s, c = sin(rad(yaw)), cos(rad(yaw))
            local drift = wind * (cross * c - along * s) * 9 - turn * 14
            local back = running and 11 or -wind * (along * c + cross * s) * 5
            local motion = running and 1 or max(wind, abs(turn))
            swayLocks(left, -1, count + 1, drift, back, motion)
            swayLocks(right, 1, count + 7, drift, back, motion)
        end

        -- The swivel's local up is z_axis on this rig. Positive yaw sends
        -- the ponytail towards -X. Route a following wind around one shoulder.
        local following = max(0, along) * (1 - abs(cross)) ^ 2
        local sweep = running and -cross * wind * 9
            or side * 6 * (1 - wind) + wind * (side * following * 38 - cross * 49)
        sweep = sweep - yaw - 36 * turn + lift * (3 + 6 * swell) * sin(phase * 0.5)
        bend(0, swivel, z_axis, localclamp(sweep, -55, 55), 0.36)
        for i = 1, count do
            local angle = tailRest[i] + (tailRun[i] - tailRest[i]) * lift
            if lift > 0 then
                angle = angle + lift * (1.5 + 0.6 * i) * sin(phase - (i - 1) * 0.9)
            end
            if i == 1 then
                -- Leave room for the pack while the swivel catches up to a glance.
                local clearance = 0.08 * abs(yaw) + 0.18 * max(0, abs(yaw + angles[0]) - 6)
                angle = localclamp(angle - 0.8 * pitch + (1 - lift) * clearance, 40, 98)
            end
            bend(i, tailBones[i], x_axis, angle, 0.52 - i * 0.04)
        end
        -- A softer second hinge lets the ends follow a change of heading last.
        if count >= 4 then bend(count + 1, tailBones[4], z_axis, -20 * turn, 0.22) end
        Sleep(100)
    end
end

function PlayAnimation(animname, piecesToFilterOutTable, speed)
    if bodyDying and animname ~= "DEATH" then return 0 end
    if swimming and swimming.Active() and animname ~= "DEATH" then Sleep(100); return 0 end
	local speedFactor = speed or 1.0
	if not piecesToFilterOutTable then piecesToFilterOutTable ={} end
	assert(animname, "animation name is nil")
    assert(type(animname)=="string", "Animname is not string "..toString(animname))
	assert(Animations[animname], "No animation with name "..animname)
    local meleeArena = closeCombat and closeCombat.arenaID
    local meleeEpoch
    animname, meleeEpoch = MeleeExchanges.select(animname, meleeArena, unitID)
    if meleeEpoch then speedFactor=MeleeExchanges.speed(meleeArena,speedFactor) end
    local anim = Animations[animname];
	local randoffset 
    for i = 1, #anim do
        if MeleeExchanges.stale(meleeArena, meleeEpoch) then return 0 end
        if swimming and swimming.Active() and animname ~= "DEATH" then return 0 end
        local commands = anim[i].commands;
        for j = 1,#commands do
            local cmd = commands[j];
			randoffset = 0.0
			if cmd.r then
				randVal = cmd.r* 100
				randoffset = math.random(-randVal, randVal)/100
			end
			
			if cmd.ru or cmd.rl then
				randUpVal=	( cmd.ru or 0.01)*100
				randLowVal=	( cmd.rl or 0	)*100
				randoffset = math.random(randLowVal, randUpVal)/100
			end
			assert(cmd.p, animname..j)
			if not piecesToFilterOutTable[cmd.p]
                and not (manualAimFrame and manualAimPieces[cmd.p] and isManualAimActive()) then
				animCmd[cmd.c](cmd.p, cmd.a, axisSign[cmd.a] * ((cmd.t or 0) + randoffset) ,cmd.s*speedFactor)	
			end
        end
        if(i < #anim) then
            local t = anim[i+1]['time'] - anim[i]['time'];
            if not MeleeExchanges.waitKey(meleeArena, meleeEpoch, anim[i+1].time, t, speedFactor) then return 0 end
        end
    end
end

function constructSkeleton(unit, piece, offset)
    if (offset == nil) then
        offset = { 0, 0, 0 };
    end

    local bones = {};
    local info = Spring.GetUnitPieceInfo(unit, piece);

    for i = 1, 3 do
        info.offset[i] = offset[i] + info.offset[i];
    end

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

function threadStarter()
	Sleep(100)
	while true do
		if boolStartThread == true then
			boolStartThread = false
			StartThread(deferedOverrideAnimationState, locAnimationstateUpperOverride, locAnimationstateLowerOverride, locBoolInstantOverride, locConditionFunction)
			while boolStartThread == false do
				Sleep(33)
			end
		end
		Sleep(33)
	end
end


function deferedOverrideAnimationState( AnimationstateUpperOverride, AnimationstateLowerOverride, boolInstantOverride, conditionFunction)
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
		StartThread(setAnimationState, AnimationstateUpperOverride, AnimationstateLowerOverride)
	end
	
	if conditionFunction then StartThread(conditionFunction) end
end

function setAnimationState(AnimationstateUpperOverride, AnimationstateLowerOverride)
	-- if we are already animating correctly early out
	if AnimationstateUpperOverride == UpperAnimationState and AnimationstateLowerOverride == LowerAnimationState then return end

	Signal(SIG_ANIM)
	SetSignalMask(SIG_ANIM)

		if AnimationstateUpperOverride then	boolUpperStateWaitForEnd = true end
		if AnimationstateLowerOverride then boolLowerStateWaitForEnd = true end
		
		
		 while AnimationstateLowerOverride and boolLowerAnimationEnded == false or AnimationstateUpperOverride and boolUpperAnimationEnded == false do
		 Sleep(30)
			if AnimationstateUpperOverride == true then
				boolUpperStateWaitForEnd = true
			end
			 
			if AnimationstateLowerOverride == true then		
				boolLowerStateWaitForEnd = true
			end

			Sleep(30)
		 end
			 
		if AnimationstateUpperOverride then	UpperAnimationState = AnimationstateUpperOverride end
		if AnimationstateLowerOverride then LowerAnimationState = AnimationstateLowerOverride end
		if boolUpperStateWaitForEnd == true then	boolUpperStateWaitForEnd = false end
		if boolLowerStateWaitForEnd == true then boolLowerStateWaitForEnd = false end
end

--<Exposed Function>

function setOverrideAnimationState( AnimationstateUpperOverride, AnimationstateLowerOverride,  boolInstantOverride, conditionFunction, boolDecoupledStates, upperPieceMask, lowerPieceMask)
    if bodyDying then return end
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
	locAnimationstateUpperOverride =AnimationstateUpperOverride
	locAnimationstateLowerOverride = AnimationstateLowerOverride
	locBoolInstantOverride = boolInstantOverride or false
	locConditionFunction = conditionFunction or (function() return true end)
	boolStartThread = true
end

--</Exposed Function>
function conditionalFilterOutUpperBodyTable()
	if boolDecoupled == false  then 
		return {}
	 else
		return upperBodyPieces
	end
end


leftArmPosesPropagatorT ={
{
	UpArm2 ={math.rad(math.random(-15,5)),math.rad(math.random(0,5)*randSign()),math.rad(math.random(0,5)*randSign())},
	LowArm2 ={math.rad(math.random(-15,5)),math.rad(math.random(0,5)*randSign()),math.rad(math.random(0,5)*randSign())},
	Hand2 ={0,0, 0},
},
{
	UpArm2 ={math.rad(math.random(-15,5)),math.rad(math.random(0,5)*randSign()),math.rad(math.random(0,5)*randSign())},
	LowArm2 ={math.rad(math.random(-15,5)),math.rad(math.random(0,5)*randSign()),math.rad(math.random(0,5)*randSign())},
	Hand2 ={0,0, 0},
},
{
	UpArm2 ={math.rad(math.random(-15,5)),math.rad(math.random(0,5)*randSign()),math.rad(math.random(0,5)*randSign())},
	LowArm2 ={math.rad(math.random(-15,5)),math.rad(math.random(0,5)*randSign()),math.rad(math.random(0,5)*randSign())},
	Hand2 ={0,0, 0},
},
}

leftArmPosesInvestigatorT ={
{
	UpArm2 ={0,0, 35},
	LowArm2 ={0,0, 0},
	Hand2 ={0,0, 0},
},
{
	UpArm2 ={0,0, 35},
	LowArm2 ={math.random(10,35), 0, 0},
	Hand2 ={0,0, 0},
},
{
	UpArm2 ={25,0, 40},
	LowArm2 ={160, 0, 0},
	Hand2 ={0,0, 0},
},
{
	UpArm2 ={-130	,220, 140},
	LowArm2 ={90, 0	, 180},
	Hand2 ={0,0, 0},
},
{
	UpArm2 ={-45,0, 40},
	LowArm2 ={0, 180	, 0},
	Hand2 ={0,0, 0},
}



}


function leftArmPoses()
	pose = nil
	if isInvestigator then
		pose= leftArmPosesInvestigatorT[math.random(1,#leftArmPosesInvestigatorT)]
	else
		pose= leftArmPosesPropagatorT[math.random(1,#leftArmPosesPropagatorT)]
	end

	Turn(UpArm2, x_axis, math.rad(pose.UpArm2[1] + math.random(-5,5)),10)
	Turn(UpArm2, y_axis, math.rad(pose.UpArm2[2] + math.random(-5,5)),10)
	Turn(UpArm2, z_axis, math.rad(pose.UpArm2[3] + math.random(-5,5)),10) 
  
 	Turn(LowArm2, x_axis, math.rad(pose.LowArm2[1] + math.random(-5,5)),10)
	Turn(LowArm2, y_axis, math.rad(pose.LowArm2[2] + math.random(-5,5)),10)
	Turn(LowArm2, z_axis, math.rad(pose.LowArm2[3] + math.random(-5,5)),10)

	Turn(Hand2, x_axis, math.rad(pose.Hand2[1] + math.random(-5,5)),10)
	Turn(Hand2, y_axis, math.rad(pose.Hand2[2] + math.random(-5,5)),10)
	Turn(Hand2, z_axis, math.rad(pose.Hand2[3] + math.random(-5,5)),10)

	WaitForTurns(UpArm2,LowArm2, Hand2)
end

behindTheScene = piece("WarnCone2")
AnimationConditions= {
["UPBODY_IDLE_WALLLEAN"] =   function() 
            
            x,y,z = Spring.GetUnitPiecePosDir(unitID, behindTheScene)
            T= getAllInCircle(x,z, 10, unitID, myTeamID)
            boolAnyBuildings = false
            foreach(T,
                function(id)
                    if houseTypeTable[Spring.GetUnitDefID(id)] then
                        boolAnyBuildings = true
                    end
                end)
            return boolAnyBuildings
    end,
["UPBODY_STANDING_IDLE_ARMS_FOLDED"] =   function() 
	showFoldLaptop(false)
	setOverrideAnimationState(nil, eAnimState.idle,  true, nil, false)
	return true
end,
["UPBODY_IDLE_LOWREADY"] =   function() 
	Show(Gun)
	showFoldLaptop(false)
	return true
end,
["UPBODY_STANDING_GUN"] =   function() 
	Show(Gun)
	return true
end,
["UPBODY_IDLE_EARPIECE"] =   function() 
	Hide(FoldtopFolded)
	Hide(FoldtopUnfolded)
	Show(Gun)
	return true
end,
["UPBODY_IDLE_POSE"] =   function() 
	Show(Gun)
	return true
end,
["UPBODY_IDLE_BALLERINA"] =   function() 
	showFoldLaptop(false)
	setOverrideAnimationState(nil, eAnimState.idle,  true, nil, false)
	return true
end
}

function getAimConditionalTable()
	if Spring.GetGameFrame() - manualAimFrame < 90 then
		return {[Torso]= Torso}
	end
return {}
end

function playUpperBodyIdleAnimation()
		selectedIdleFunction = math.random(1,#uppperBodyAnimations[eAnimState.idle])
		nameOfFunc = uppperBodyAnimations[eAnimState.idle][selectedIdleFunction]
		if AnimationConditions[nameOfFunc] and AnimationConditions[nameOfFunc]() == false then
			return 
		end
		-- echo("Playing upper idle animation "..uppperBodyAnimations[eAnimState.idle][selectedIdleFunction])
		PlayAnimation(uppperBodyAnimations[eAnimState.idle][selectedIdleFunction], {}, math.random(1,5)/2.5)	
end


UpperAnimationStateFunctions ={
  [eAnimState.fighting] = function(pieceMask)
                    playMaskedAnimation(pieceMask, "FIGHTING", lowerBodyPieces, 1.0)

                    if boolInClosedCombat then
                        return eAnimState.fighting
                    else
                        return eAnimState.standing
                    end
                end,
[eAnimState.standing] = 	function(pieceMask) 
								--echo("Idling")
								if boolFlying == true then 	 return eAnimState.standing end

			
								boolDecoupled = true
								while not boolAiming and not boolWalking and not boolFlying do			
									playUpperBodyIdleAnimation()		
									if maRa() then leftArmPoses() end
									Sleep(30)
								end
						
								Sleep(30)	
								return eAnimState.standing
							end,
[eAnimState.walking] = 	function(pieceMask) 
								if boolFlying == true then return eAnimState.walking end
								boolDecoupled = true
								
								boolDecoupled = false
				
						return eAnimState.walking
					end,
[eAnimState.slaved] = 	function(pieceMask) 
						Sleep(100)
						return eAnimState.slaved
					end,
[eAnimState.aiming] = 	function(pieceMask) 
						Hide(FoldtopUnfolded)
						Show(FoldtopFolded)
						if boolPistol == true and isInvestigator then
							showFoldLaptop(false)
							playMaskedAnimation(pieceMask, "UPBODY_AIM_PISTOL", getAimConditionalTable())
						else	
							showFoldLaptop(false)
							playMaskedAnimation(pieceMask, "UPBODY_AIMING",  getAimConditionalTable(), 3.0)
						end
						Sleep(100)
						return eAnimState.aiming 
					end
} 

LowerAnimationStateFunctions ={
 [eAnimState.riding] = 			function(pieceMask)
						playMaskedAnimation(pieceMask, randT(lowerBodyAnimations[eAnimState.riding]), {})
					 
						return eAnimState.riding
					end,
[eAnimState.walking] = function(pieceMask)
						if boolFlying == true then return eAnimState.walking end
						if not boolAiming and UpperAnimationState ~= eAnimState.aiming and not boolInClosedCombat then reset(center, 1.3, false) end
						if boolInClosedCombat then
                            playMaskedAnimation(pieceMask, MeleeExchanges.footwork(closeCombat.arenaID, unitID, meleeFootworkClip), upperBodyPieces, 1.0)
                        elseif boolAiming or UpperAnimationState == eAnimState.aiming then
                            playMaskedAnimation(pieceMask, randT(lowerBodyAnimations[eAnimState.walking]), upperBodyPieces)
                        else
                            playMaskedAnimation(pieceMask, randT(lowerBodyAnimations[eAnimState.walking]))
                        end
						return eAnimState.walking
						end,
[eAnimState.standing] = 	function(pieceMask) 
						if boolFlying == true then return eAnimState.standing end

						if boolInClosedCombat then
                            playMaskedAnimation(pieceMask, MeleeExchanges.footwork(closeCombat.arenaID, unitID, nil, true), upperBodyPieces, 1.0)
                            return eAnimState.standing
                        end
                        resetT(lowerBodyPieces, 12)
						Sleep(100)
						return eAnimState.standing
					end,

[eAnimState.idle] = 	function(pieceMask) 			

						Sleep(100)
						return eAnimState.idle
					end,
[eAnimState.aiming] = 	function(pieceMask) 
						AimDelay=AimDelay+100
						if boolWalking == true then
							AimDelay=0	
							playMaskedAnimation(pieceMask, randT(lowerBodyAnimations[eAnimState.walking]),upperBodyPieces)	
						else

							playMaskedAnimation(pieceMask, randT(lowerBodyAnimations[eAnimState.standing]),upperBodyPieces)	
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
		assert(animationTable[LowerAnimationState], "Animationstate not existing "..LowerAnimationState)
		LowerAnimationState = animationTable[LowerAnimationState](LowerAnimationState == lowerMaskState and lowerOverrideMask or nil)
		
		--Sync Animations
		--echoNFrames("Unit "..unitID.." :LStatMach :"..LowerAnimationState, 500)
		if boolLowerStateWaitForEnd == true then
			boolLowerAnimationEnded = true
			while boolLowerStateWaitForEnd == true do
				Sleep(33)
				--echoNFrames("Unit "..unitID.." :LWaitForEnd :"..LowerAnimationState, 500)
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
		assert(UpperAnimationState)
		assert(animationTable[UpperAnimationState], "Upper Animationstate not existing "..UpperAnimationState)

		UpperAnimationState = animationTable[UpperAnimationState](UpperAnimationState == upperMaskState and upperOverrideMask or nil)
		--echoNFrames("Unit "..unitID.." :UStatMach :"..UpperAnimationState, 500)
		--Sync Animations
		if boolUpperStateWaitForEnd == true then
			boolUpperAnimationEnded = true
			while boolUpperStateWaitForEnd == true do
				Sleep(10)
			end
			boolUpperAnimationEnded = false
		end
	Sleep(33)
	end

end

function delayedStop()
    if isManualAimActive() then
        Signal(SIG_STOP)
        SetSignalMask(SIG_STOP)
        Sleep(250)
        boolWalking = false
        setOverrideAnimationState(nil, eAnimState.standing, true, nil, false, nil, lowerOverrideMask)
        return
    end
    Turn(center,x_axis, math.rad(-5), 1)
	Signal(SIG_STOP)
	SetSignalMask(SIG_STOP) 
	Sleep(50)
	if not GG.OperativeTurnTable then GG.OperativeTurnTable = {} end
	if not isManualAimActive() then GG.OperativeTurnTable[unitID] = nil end
    for _,part in pairs (lowerBodyPieces) do
        reset(part, 10)
    end
    Sleep(200)


	boolWalking = false
	-- Spring.Echo("Stopping")
    Turn(center,x_axis, math.rad(0), 1)
    if not boolAiming and UpperAnimationState ~= eAnimState.aiming then showFoldLaptop(true) end
	setOverrideAnimationState((boolAiming or UpperAnimationState == eAnimState.aiming) and eAnimState.aiming or eAnimState.standing, eAnimState.standing,  true, nil, true)
end

function showFoldLaptop(boolUnfold)
	if boolUnfold == true then
		Sleep(2500)
        Hide(FoldtopFolded)
		Show(FoldtopUnfolded)
	else
        Hide(FoldtopUnfolded)
		Show(FoldtopFolded)
	end
end

function script.StartMoving()
    if swimming and swimming.Active() then boolWalking=true; Signal(SIG_STOP); return end
	Signal(SIG_STOP)
    local aiming = boolAiming or UpperAnimationState == eAnimState.aiming
    if not aiming then Hide(Gun) end
	boolWalking = true
    if isManualAimActive() then
        setOverrideAnimationState(nil, eAnimState.walking, true, nil, false, nil, lowerOverrideMask)
        return
    end
	showFoldLaptop(false)
	if not aiming then Turn(center,y_axis, math.rad(0), 12) end
    Turn(center, x_axis, math.rad(2.5), 12)
	setOverrideAnimationState(aiming and eAnimState.aiming or eAnimState.slaved, eAnimState.walking,  true, nil, false)
end

function script.StopMoving()
    if swimming and swimming.Active() then boolWalking=false; return end
	StartThread(delayedStop)
end


function spawnDecoyCivilian()
--spawnDecoyCivilian
		Sleep(10)	
    if (GG.DefusersActive and GG.DefusersActive[unitID])
        or (GG.RaidersActive and GG.RaidersActive[unitID]) then return end
    if swimming and swimming.CloakBlocked() then return end
		if ownsCivilianDisguise(unitID, civilianID) then return end

		x,y,z= Spring.GetUnitPosition(unitID)
    civilianID = Spring.CreateUnit(disguiseDefID, x + randSign()*5 , y, z+ randSign()*5 , 1, Spring.GetGaiaTeamID())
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
function transitionToUncloaked()
    if GG.HumanShield and GG.HumanShield.IsHostage(unitID) then return "cloaked" end
	setSpeedEnv(unitID, 1.0)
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
    if Spring.GetUnitRulesParam(unitID, "betrayal_defector") == 1 or Spring.GetUnitRulesParam(unitID, "betrayal_pending") == 1 then boolWantCloak = false end
	if boolWantCloak == true then
		Spring.UnitScript.SetUnitValue(COB.WANT_CLOAK, 1)
	else
		Spring.UnitScript.SetUnitValue(COB.WANT_CLOAK, 0)
	end
end

function transitionToCloaked()
    if swimming and swimming.CloakBlocked() then return transitionToUncloaked() end
    if (GG.RaidersActive and GG.RaidersActive[unitID])
        or (GG.DefusersActive and GG.DefusersActive[unitID]) then return transitionToUncloaked() end
    if GG.HumanShield and GG.HumanShield.IsHostage(unitID) then return "cloaked" end
    if Spring.GetUnitRulesParam(unitID, "betrayal_defector") == 1 or Spring.GetUnitRulesParam(unitID, "betrayal_pending") == 1 then return transitionToUncloaked() end
	setWantCloak(true)
	setSpeedEnv(unitID, mySpeedReductionCloaked)
	myCollideData = setNoneCollide(unitID)
	StartThread(spawnDecoyCivilian)
	return "cloaked"
end

function OperativesDiscovered()
    if (GG.RaidersActive and GG.RaidersActive[unitID])
        or (GG.DefusersActive and GG.DefusersActive[unitID]) then return true end
    if Spring.GetUnitRulesParam(unitID, "betrayal_defector") == 1 or Spring.GetUnitRulesParam(unitID, "betrayal_pending") == 1 then return true end
	if  GG.OperativesDiscovered == nil then
	 return false 
	end

	if  GG.OperativesDiscovered[unitID] == nil then 
		return false 
	elseif  type(GG.OperativesDiscovered[unitID]) == "boolean" then
		return GG.OperativesDiscovered[unitID]
	end

return false
end

local currentCloakState = "decloaked"
previousState = currentCloakState
boolRecloakOnceDone = false
function cloakLoop()
	local cloakStateMachine = {
	["cloaked"] = function (boolCloakRequest,  boolPreviouslyCloaked, visibleForced)
					boolCloakRequest = getWantCloak()
					boolVisiblyForced =  (boolIsBuilding == true) or (boolFireForcedVisible == true) or (not OperativesDiscovered()  == false) 
					boolPreviouslyCloaked = (previousState == "cloaked")


					if not boolVisiblyForced == false then
						boolRecloakOnceDone= true
						return transitionToUncloaked()
					end	

					if (not boolCloakRequest == true  ) then
						return transitionToUncloaked()
					end		

                    if boolInClosedCombat == true then 
                        return transitionToUncloaked()
                    end

		return  "cloaked"
		end,
	["decloaked"] = function () 
					boolCloakRequest = getWantCloak()
					boolVisiblyForced =  (boolIsBuilding == true) or (boolFireForcedVisible == true) or (not OperativesDiscovered()  == false) 
					boolPreviouslyCloaked = (previousState == "cloaked")
			
					if not boolVisiblyForced == true and boolRecloakOnceDone == true then
						boolRecloakOnceDone = false
						return 	transitionToCloaked()
					end

					if not boolCloakRequest == false  then 
						return transitionToCloaked()
					end

                    if not boolVisiblyForced == false then
                        return "decloaked"
                    end

					if boolPreviouslyCloaked  == true and boolCloakRequest == false then
						return "decloaked"
					end

					if boolCloakRequest == true and boolVisiblyForced == true then
						return "decloaked"
					end

				return "decloaked"
				end
	}
	
	Sleep(100)
	setSpeedEnv(unitID, 1.0)
	waitTillComplete(unitID)	
	--initialisation
	showHideIcon(false)

	while true do  
		if swimming.CloakBlocked() then
            if currentCloakState == "cloaked" then currentCloakState = transitionToUncloaked() end
            setWantCloak(false)
        else
            currentCloakState = cloakStateMachine[currentCloakState]()
        end
        swimming.Update(bodyDying or boolInClosedCombat or humanShieldActive
            or (GG.RaidersActive and GG.RaidersActive[unitID]))
		--if currentCloakState ~= previousState then echoState() end
		previousState = currentCloakState
		Sleep(100)
	end
end

function echoState()
	-- echo("============================================")
	-- echo("State: "..currentCloakState)
	-- echo("boolCloakRequest: ".. toString(getWantCloak()))
	-- echo("boolIsBuilding: "..toString(boolIsBuilding))
	-- echo("boolFireForcedVisible: "..toString(boolFireForcedVisible))
	-- echo("boolPreviouslyCloaked: "..toString( (previousState == "cloaked")))
	-- echo("============================================")
end

function script.Activate()
	-- echo("Activate")
	-- SetUnitValue(COB.WANT_CLOAK, 1)
	return 1
end

function script.Deactivate()
-- echo("Dectivate")
	-- SetUnitValue(COB.WANT_CLOAK, 0)
    return 0
end

function script.QueryBuildInfo()
    return center
end

function delayedStopBuilding()
	Signal(SIG_DELAYEDRECLOAK)
	SetSignalMask(SIG_DELAYEDRECLOAK)
	Sleep(1500)
	boolIsBuilding = false
	--echo("Stop Building")
	SetUnitValue(COB.INBUILDSTANCE, 0)
end

function script.StopBuilding()
	StartThread(delayedStopBuilding)

end

function script.StartBuilding(heading, pitch)
	boolIsBuilding = true
	SetUnitValue(COB.INBUILDSTANCE, 1)
    Signal(SIG_DELAYEDRECLOAK)
--	echo("Starting Building")
end

Spring.SetUnitNanoPieces(unitID, { Pistol })

function aimAutoReset()
	boolAiming = true
	Show(Gun)
	SetSignalMask(SIG_AIM)
	Signal(SIG_AIM)
	Sleep(100)
	boolAiming = false

end

function raidAimFunction(weaponID, heading, pitch, targetType, isUserTarget, targetID)
	if targetType == "u" and targetID then
		defID = spGetUnitDefID(targetID)
		if 	houseTypeTable[defID] and 
			GG.houseHasSafeHouseTable[targetID] and 
			spGetUnitTeam(GG.houseHasSafeHouseTable[targetID]) == myTeamID then
			-- if the civilianhouse contains a safehouse of our own team then
			return false
		end
	end
	return  currentCloakState == "decloaked"
end

function pistolAimFunction(weaponID, heading, pitch, targetType, isUserTarget, targetID)
    if isManualAimActive() then showFireArm(); return true end
	StartThread(aimAutoReset)
    if boolWalking == true then
	   setOverrideAnimationState(eAnimState.aiming, eAnimState.walking,  true, nil, false)
    else
        setOverrideAnimationState(eAnimState.aiming, eAnimState.standing,  true, nil, false)
    end

	WTurn(center, y_axis,heading, 22)
	
	WaitForTurns(UpArm1, UpArm2, LowArm1,LowArm2)
	-- echo("Aiming Pistol finnished")
	return  true
end

boolFireForcedVisible= false
function visibleAfterWeaponsFireTimer()
	boolFireForcedVisible = true
	Signal(SIG_FIRE_VISIBLITY)
	SetSignalMask(SIG_FIRE_VISIBLITY)	
	value= GameConfig.espionage.operatives.recloakDelayMs
	Sleep(value)
	boolFireForcedVisible = false
	Spring.PlaySoundFile("sounds/weapons/pistol/pistolreload.ogg", 1.0)
end

function delayedFlashBang( )
	Sleep(5000)
	Spring.PlaySoundFile("sounds/weapons/raid/flashbang.ogg", 1.0)
end

function raidFireFunction(weaponID, heading, pitch)
	StartThread(visibleAfterWeaponsFireTimer)
	StartThread(delayedFlashBang)
	StartThread(showDroneHovering)
	return true
end

PistolMuzzleFlash = 1024

function pistolFireFunction(weaponID, heading, pitch)
    if GG.WarheadDefusal then GG.WarheadDefusal.Interrupt(unitID) end
    local raid = GG.RaidersActive and GG.RaidersActive[unitID]
    if raid then raid.interrupt("fired_back") end
    StartThread(visibleAfterWeaponsFireTimer)
    boolAiming = false
    -- The stun dart's weapon definition owns its positional electrical audio.
    -- No gunshot, shell casing or powder muzzle flash for interrogation.
    return true
end

function stabFireFunction(weaponID)
    boolAiming = false
    return true
end

function stabAimFunction(weaponID, heading, pitch)
    StartThread(aimAutoReset)
    return true
end

local WeaponsTable = {}
function makeWeaponsTable()
    WeaponsTable[1] = { aimpiece = Drone, emitpiece = Drone, aimfunc = raidAimFunction, firefunc = raidFireFunction, signal = SIG_RAID }
	WeaponsTable[2] = { aimpiece = Pistol, emitpiece = Pistol, aimfunc = pistolAimFunction, firefunc = pistolFireFunction, signal = SIG_PISTOL }
	WeaponsTable[3] = { aimpiece = Pistol, emitpiece = Pistol, aimfunc = stabAimFunction, firefunc = stabFireFunction, signal = SIG_STAB }
end

function script.AimFromWeapon(weaponID)
    if WeaponsTable[weaponID] then
        return WeaponsTable[weaponID].aimpiece
    else
        return center
    end
end

function script.QueryWeapon(weaponID)
    if WeaponsTable[weaponID] then
        return WeaponsTable[weaponID].emitpiece
    else
        return center
    end
end

local validTargetType={
	[1]=true,
	[2]=true,
}

function script.FireWeapon(weaponID)
	return WeaponsTable[weaponID].firefunc(weaponID, heading, pitch)
end

boolInterrogated = false
function setBoolInterrogatedExternally(boolInterrogatedExternally)
	boolInterrogated = boolInterrogatedExternally
end

local drone = piece("Drone")
local policeLineDoNotCross = piece("DroneSpin")
boolAlreadyHasRaidDrones = false
function showDroneHovering()
	if boolAlreadyHasRaidDrones then return end
	boolAlreadyHasRaidDrones= true
	Move(drone, y_axis, 0,0)
	Show(drone)
	WMove(drone, y_axis, 250, 250)
	Spin(policeLineDoNotCross, y_axis, math.random(3) * randSign(), 0)
	Show(policeLineDoNotCross)
	showT(TablesOfPiecesGroups["WarnCone"])
	while (not boolWalking and not boolCloaked) do
		for axis=1,3 do
			Move(drone,axis, math.random(1,3) * randSign())
		end
		Sleep(1000)
	end
	Hide(policeLineDoNotCross)
	hideT(TablesOfPiecesGroups["WarnCone"])
	Move(drone, y_axis, 250, 900)
	Sleep(3000)
	Hide(drone)
	boolAlreadyHasRaidDrones = false
end

function script.AimWeapon(weaponID, heading, pitch)
    if swimming and swimming.Active() then return false end
	if boolInClosedCombat == true then return false end

    if weaponID == 3 and not boolInterrogated then --closecombat
        --Spring.Echo("weaponAim:"..weaponID.." targetType"..targetType)
        return true
    end    

	targetType,  isUserTarget, targetID = spGetUnitWeaponTarget(unitID, weaponID)

	if not targetType or  (not validTargetType[targetType])  then
			-- echo("Not a valid target "..weaponID)
			return false 
	end
	
	--Do not aim at your own disguise civilian
	if targetType == 1 and spGetUnitTeam(targetID) == gaiaTeamID then		
		if GG.DisguiseCivilianFor[targetID] and GG.DisguiseCivilianFor[targetID] == unitID then	
            -- echo("Aiming at disguised civilian ")
			return false
		end
	end		

    if WeaponsTable[weaponID] then
        if WeaponsTable[weaponID].aimfunc then
            return WeaponsTable[weaponID].aimfunc(weaponID, heading, pitch, targetType, isUserTarget, targetID) and not boolInterrogated
        else
            WTurn(WeaponsTable[weaponID].aimpiece, y_axis, heading, turretSpeed)
            WTurn(WeaponsTable[weaponID].aimpiece, x_axis, -pitch, turretSpeed)
            return not boolInterrogated 
        end
    end

    return false
end

function showHideIcon(boolShowIcon)
    cigaretteSmoke.SetIconMode(boolShowIcon)
    if  boolShowIcon == true then
        hideAll(unitID)
        Show(Icon)
    else
    	showBody()
		Hide(Drone)
		hideT(TablesOfPiecesGroups["Shell"])			
		Show(FoldtopUnfolded)
		Hide(FoldtopFolded)
		if TablesOfPiecesGroups["Jacket"] then
			if unitId % 3== 0 then 
				showT(TablesOfPiecesGroups["Jacket"])
			end
		end
        Hide(Icon)
    end
end
