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
local humanShieldAnimation
local humanShieldActive, humanShieldDying = false, false
local hasHumanShield, releaseHumanShield
local SIG_HUMAN_SHIELD_AMBIENT = 131072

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
local cigaretteSmoke = include('lib_smoke_ribbon_cigarette.lua')(unitID, not isInvestigator)
local Animations = {}
local axisSign ={
	[x_axis]=1,
	[y_axis]=1,
	[z_axis]=1,
}


Animations = include('animation_operativepropagator_male.lua')
local MeleeExchanges = include("animations_melee_exchanges.lua")
MeleeExchanges.register(Animations, unitID, {fightingStyle='survivor',hands=true})
x_axis = 1
y_axis = 2
z_axis = 3

local center = piece('center');
local hostagePoint = (Spring.GetUnitPieceMap(unitID) or {}).hostagePoint
local Torso = piece('Torso');
local Pistol = piece('Pistol');
local Gun = Pistol;
local Head = piece('Head');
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
local spGetUnitPiecePosDir = Spring.GetUnitPiecePosDir
local scriptEnv = {
	center = center,
	Torso = Torso,
	Pistol = Pistol,
	Gun = Gun,
	Head = Head,
	Hand1  = Hand1,
	Hand2  = Hand2,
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
local FAR_SIGHTED= 1.0
local CLOSE_COMBAT_SIGHTED = 0.1

boolInClosedCombat = false
closeCombat= {}
function isNowInCloseCombat( arenaID)
    releaseHumanShield("melee")
    boolInClosedCombat = true
    setViewRadius(unitID, CLOSE_COMBAT_SIGHTED)
    closeCombat= {arenaID = arenaID}
end

 function showFireArm()
    if hasHumanShield() then
        Show(Pistol)
        return
    end
 	if not boolInClosedCombat then
		Show(Gun)
	end
end

function SwayCoatWithTorso(remainderRotationRad)
	-- safety
	-- scale the effect: coat bones shouldn’t rotate as much as torso
	accumulatedRoatationChange = accumulatedRoatationChange + remainderRotationRad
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
    Turn(center, isInvestigator and y_axis or z_axis, 0, 55)
    
    Turn(Torso, 3, remainderRotationRad, 55)
    local lowerState = boolIsMoving and eAnimState.walking or eAnimState.standing
    if boolOldIsMoving ~= boolIsMoving or upperMaskState ~= eAnimState.aiming
        or lowerMaskState ~= lowerState or not upperOverrideMask then
        boolOldIsMoving = boolIsMoving
        local upperMask = mergeAnimationMasks(lowerBodyPieces, manualAimPieces)
        local lowerMask = mergeAnimationMasks(upperBodyPieces, manualAimPieces)
        setOverrideAnimationState(eAnimState.aiming, lowerState, true, nil, false,
            upperMask, lowerMask)
    end
    SwayCoatWithTorso(remainderRotationRad)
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
hasHumanShield = function()
    return humanShieldActive or (GG.HumanShield and GG.HumanShield.HasShield(unitID))
end
releaseHumanShield = function(reason)
    if GG.HumanShield then GG.HumanShield.Release(unitID, reason) end
end

function canUseHumanShield()
    if humanShieldDying or boolIsBuilding or boolInClosedCombat or boolInterrogated then return false end
    if Spring.GetUnitTransporter(unitID) then
        return GG.HumanShield and GG.HumanShield.IsTransportAllowed
            and GG.HumanShield.IsTransportAllowed(unitID) == true
    end
    return not boolFlying and not isUnitFlying(unitID)
end

humanShieldAnimation = include('lib_human_shield_carrier_animation.lua')(unitID, {
    center = center, Torso = Torso, Head = Head,
    UpArm1 = UpArm1, UpArm2 = UpArm2, LowArm1 = LowArm1, LowArm2 = LowArm2,
    Hand1 = Hand1, Hand2 = Hand2,
    UpLeg1 = UpLeg1, UpLeg2 = UpLeg2, LowLeg1 = LowLeg1, LowLeg2 = LowLeg2,
}, {
    yawAxis = 3,
    retarget = include('lib_animation_arm_retarget.lua').new(unitID),
    onAimChanged = function(aiming)
        if humanShieldActive then Show(Pistol) else Hide(Pistol) end
    end,
})
if not GG.OperativesDiscovered then GG.OperativesDiscovered = {} end

function showBody()
	showT(upperBodyPieces)
	showT(lowerBodyPieces)
	Show(FoldtopFolded)
	showT(shownPieces)
    for _,shown in ipairs(shownPieces) do
        if shown == TablesOfPiecesGroups["HeadDeco"][5] then cigaretteSmoke.Show(shown) end
    end
	Hide(MuzzleFlashPistol)
    if hostagePoint then Hide(hostagePoint) end
end

shownPieces={}
hat = piece("HeadDeco7")
boolTrenchCoatActive = false
function script.Create()
    if hostagePoint then Hide(hostagePoint) end
	--Spring.Echo("Operative Propagator spawned")
	makeWeaponsTable()
	GG.OperativesDiscovered[unitID] = nil

    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
	hideAll(unitID)
	
	shownPieces = randShowHide(unpack(TablesOfPiecesGroups["HeadDeco"]))
	StartThread(trenchCoatAnimation)
	showBody()
	setupAnimation()
    Show(FoldtopUnfolded)
	StartThread(flyingMonitored)
	StartThread(turnDetector)
	
	setOverrideAnimationState( eAnimState.slaved, eAnimState.standing,  true, nil, false)

    StartThread(threadStarter)
	StartThread(cloakLoop)
    StartThread(closeCombatOS)

    StartThread(breathing)
    StartThread(transportControl)
    StartThread(cloakIfAIPlayer)
    --StartThread(testAnimation)
end


Coat = piece "Coat"
coatChainsGroups = {}


function UpdateCoatAnimation(remainderRotationRad, speed)
	if not coatChainsGroups then return end

	-- ==== global constants per tick ====
	local wdx, wdy, wdz, windStrength, nwx, nwy, nwz = Spring.GetWind()
	local worldWindYaw = math.atan2(nwx, nwz)

	-- torso orientation (so we can align wind to unit facing)
	local heading = Spring.GetUnitHeading(unitID)     -- 0..65535
	local unitYaw = heading * (2*math.pi/65536)

	-- wind relative to unit
	local windLocalYaw = worldWindYaw - unitYaw

	local windFluence = windStrength * 0.5
	local timeMs = (Spring.GetGameFrame()/30) * 1000
	local curveLength = (math.pi) / 5

	-- torso sway influence (scaled fraction of remainderRotationRad)
	local torsoInfluence = remainderRotationRad * 0.5

	-- ==== loop over coat chains ====
	for _, chain in pairs(coatChainsGroups) do
		local headBone = chain[1]
		local baseAngle = coatBaseRotation[headBone] or 0

		for i = 1, #chain do
			local toTurnPiece = chain[i]

			-- stiffness: bones further down move more
			local stiffness = i / #chain

			-- === WIND + FLUTTER ===
			local cosinus = math.cos(timeMs/(math.pi*1000) + (i-1)*curveLength)
			local windBendX = math.sin(windLocalYaw) * windFluence * stiffness
			local windBendZ = math.cos(windLocalYaw) * windFluence * stiffness
			local flutter   = cosinus * 5 * stiffness

			-- === TORSO SWAY ===
			-- project torso rotation into tangent direction of this coat strip
			local torsoLagX = math.sin(baseAngle) * (-torsoInfluence) * stiffness
			local torsoLagY = math.cos(baseAngle) * (-torsoInfluence) * stiffness

			-- === MERGED RESULT ===
			local rx = windBendX + torsoLagX + flutter
			local rz = 0
			local ry = windBendZ + torsoLagY

			-- smooth motion
			Turn(toTurnPiece, 1, math.rad(rx), speed or 2)
			Turn(toTurnPiece, 2, math.rad(ry), speed or 2)
			Turn(toTurnPiece, 3, math.rad(rz), speed or 2)
		end
	end
end

accumulatedRoatationChange = 0
swaySpeed = 2
function trenchCoatAnimation()
	--trenchcoat upper Part existing and active
	if not TablesOfPiecesGroups["HeadDeco"][7] then return end
	boolFoundTrenchCoat= false
	for a=1, #shownPieces do
		if shownPieces[a] == hat then
			boolFoundTrenchCoat= true
		end
	end
	if  boolFoundTrenchCoat == false then
		 return 
	else

	Show(Coat)
	showT(TablesOfPiecesGroups["CoatBone"])
	end

	coatBaseRotation = {}
	for i=1, #TablesOfPiecesGroups["CoatBone"], 5 do
		local coatGroup = {}
		for j = i, i+5, 1 do
			coatGroup[#coatGroup+1] = TablesOfPiecesGroups["CoatBone"][j]
		end

		ux,uy,uz = Spring.GetUnitPiecePosition ( unitID,  TablesOfPiecesGroups["CoatBone"][i] ) 
		coatBaseRotation[TablesOfPiecesGroups["CoatBone"][i]] = math.atan2(ux, uz)
		coatChainsGroups[#coatChainsGroups+1] = coatGroup
	end


	-- External forces (e.g., wind)
	_,ay,_  = spGetUnitPiecePosDir(unitID, TablesOfPiecesGroups["CoatBone"][1])
	_, by,_ =  spGetUnitPiecePosDir(unitID, TablesOfPiecesGroups["CoatBone"][2])
	local chainPieceLength = math.abs(ay - by)
	local curveLength = (math.pi)/5

	while true do
		accumulatedRoatationChange = math.min(-math.pi, math.max(accumulatedRoatationChange * 0.95 , math.pi))
		swaySpeed = math.max(2, swaySpeed * 0.95)
		UpdateCoatAnimation(accumulatedRoatationChange, 2)
		Sleep(100) -- Update Rate every 100 Ms (3 frames)
	end
end

function testAnimation()
	if isInvestigator then return end
    Sleep(500)
  
    while true do
       -- PlayAnimation("WALKCYCLE_RUNNING", {}, 1.0)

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
function transportControl()
    Sleep(10)

    waitTillComplete(unitID)
    while true do
        if not boolInClosedCombat and isTransported(unitID) == true then
            local transporterID = Spring.GetUnitTransporter(unitID)
            if not (GG.HumanShield and GG.HumanShield.IsTransportAllowed
                and GG.HumanShield.IsTransportAllowed(unitID)) then releaseHumanShield() end
            transporterdefID = spGetUnitDefID(transporterID)

            if  motorBikeTypeTable[transporterdefID] then
                boolTransportedNoFiring = true
                setOverrideAnimationState(eAnimState.slaved, eAnimState.riding, true, function() return not boolInClosedCombat and isTransported(unitID) end,    false)
            end

            while not boolInClosedCombat and isTransported(unitID) and Spring.GetUnitTransporter(unitID) == transporterID do
                Sleep(100)
                if not boolInClosedCombat and Spring.GetUnitTransporter(unitID) == transporterID and transporterdefID == parachuteDefId then
                    PlayAnimation("PARACHUTE_POSE")
                end
            end
            if not boolInClosedCombat and not hasHumanShield() then reset(center, 0) end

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
        if hasHumanShield() and Spring.GetUnitTransporter(unitID) then boolFlying = false end
		if boolFlying == true then
            releaseHumanShield()
			while(boolFlying == true) do
				Sleep(100)
				boolFlying, posH, groundH = isUnitFlying(unitID)
				if hasHumanShield() and Spring.GetUnitTransporter(unitID) then
                    boolFlying = false
                elseif (posH  < groundH + 150 ) then
					PlayAnimation("PARACHUTE_POSE", {}, 5.0)
				else
					flyingPose(unitID)
				end
			end
            if not hasHumanShield() then
                WaitForTurns(TablesOfPiecesGroups)
                if not hasHumanShield() then
                    reset(center)
                    PlayAnimation("UPBODY_STANDING_PISTOL", {}, 2.0)
                    setOverrideAnimationState(eAnimState.standing, eAnimState.standing, true, nil, true)
                end
            end
		end
		Sleep(100)
	end
end

cigTable = nil
cigIndex =  0
function cigDrag()
	if not cigTable then
		cigTable = mergeTables({TablesOfPiecesGroups["HeadDeco"][5]}, TablesOfPiecesGroups["Cig"])
	end
	cigIndex = (cigIndex % #cigTable )+ 1
	hideT(cigTable)
	Show(cigTable[cigIndex])
    cigaretteSmoke.Show(cigTable[cigIndex])
end


function breathing()
    SetSignalMask(SIG_HUMAN_SHIELD_AMBIENT)
	local breathSpeed= 0.1/3
	while true do
		if not (swimming and swimming.Active()) and not hasHumanShield() and boolAiming == false and boolWalking == false and boolFlying == false then
			Turn(Head,x_axis,math.rad(-1),breathSpeed)
			WTurn(Torso,x_axis, math.rad(1), breathSpeed)
			Turn(Head,x_axis,math.rad(0),breathSpeed)
			WTurn(Torso,x_axis, math.rad(0), breathSpeed)
			rx,ry,rz = math.random(-40,40)/10, math.random(-40,40)/10, math.random(-40,40)/10
			tP(Eye1,rx,ry,rz, 16)
			tP(Eye2,rx,ry,rz, 16)
            tP(Head,0,math.random(-20,20),0, 2)
   
        	if randChance(5) then        		
				StartThread(cigarettGlowAndSmoke)		
				PlayAnimation( uppperBodyAnimations[eAnimState.idle][1], lowerBodyPieces, (math.random(5,15)/5))		
			end
			if randChance(1) then
		    	StartThread(rightArmPoses, math.pi)		
            	StartThread(leftArmPoses, math.pi)		
            	Hide(TablesOfPiecesGroups["HeadDeco"][5])
                cigaretteSmoke.Hide(TablesOfPiecesGroups["HeadDeco"][5])
        	end
		end


		Sleep(250)
	end
end

function dropHatIfWorrn()
	dropHat = piece("DropHeadDeco")
	
	Move(dropHat, y_axis, 1000, 0)
	Show(dropHat)
	FLOOR_Y = 20
	TICK = 33
	GRAVITY = 9.81
	Factor = 1000/(9.81* 4)
	TOTAL_TIME = 3000
	DISTANCE = 1000
	MAXSPEED =  DISTANCE/ TOTAL_TIME
    -- Random initial spin (looks organic)
    Spin(dropHat, x_axis, math.rad(math.random(-180, 180)))
    Spin(dropHat, z_axis, math.rad(math.random(-360, 360)))

    -- Run gravity in parallel with death animation
        local vel = 0
        local y = 1000

        while y > FLOOR_Y do
            vel = math.min(MAXSPEED, vel + GRAVITY * (TICK / 1000))
            y = y - vel*Factor * (TICK / 1000)
            Move(dropHat, y_axis, y, vel)
            Sleep(TICK)
        end

        -- Clamp to floor
        WMove(dropHat, y_axis, FLOOR_Y, MAXSPEED)

        -- Stop chaotic motion
        StopSpin(dropHat, x_axis, 2)
        StopSpin(dropHat, z_axis, 2)

        -- Optional: final settle tilt
        Turn(dropHat, x_axis, math.rad(90), 1)
        Turn(dropHat, z_axis, 0, 1)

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
    humanShieldDying = true
    releaseHumanShield()
    setHumanShieldActive(false)
    cigaretteSmoke.Shutdown()
	if ownsCivilianDisguise(unitID, civilianID) then
		Spring.DestroyUnit(civilianID,true,true) 
	end
	StartThread(dropHatIfWorrn)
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
		[1] = "UPBODY_IDLE"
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
}


local animCmd = { ['turn'] = Turn, ['move'] = Move };

function setupAnimation()
    local map = Spring.GetUnitPieceMap(unitID);
	local switchAxis = function(axis) 
		if axis == z_axis then return y_axis end
		if axis == y_axis then return z_axis end
		return axis
	end

    local offsets = constructSkeleton(unitID, center, {0,0,0});
    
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
end

local animCmd = {['turn']=Turn,['move']=Move};



function PlayAnimation(animname, piecesToFilterOutTable, speed)
    if bodyDying and animname ~= "DEATH" then return 0 end
    if swimming and swimming.Active() and animname ~= "DEATH" then Sleep(100); return 0 end
    if hasHumanShield() then return 0 end
	--echo("PlayAnimation "..animname)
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
        if hasHumanShield() then return 0 end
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
   -- echo("End PlayAnimation "..animname)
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
		StartThread(setAnimationState, AnimationstateUpperOverride, AnimationstateLowerOverride)
	end
	
	if conditionFunction then StartThread(conditionFunction) end
end

function setAnimationState(AnimationstateUpperOverride, AnimationstateLowerOverride)
    if hasHumanShield() then return end
	--Spring.Echo("setAnimationState :".. AnimationstateUpperOverride.." / "..AnimationstateLowerOverride)
	-- if we are already animating correctly early out
	if AnimationstateUpperOverride == UpperAnimationState and AnimationstateLowerOverride == LowerAnimationState then return end
	
	Signal(SIG_ANIM)
	SetSignalMask(SIG_ANIM)

		if AnimationstateUpperOverride then	boolUpperStateWaitForEnd = true end
		if AnimationstateLowerOverride then boolLowerStateWaitForEnd = true end
		
		
		 while AnimationstateLowerOverride and boolLowerAnimationEnded == false or AnimationstateUpperOverride and boolUpperAnimationEnded == false do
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
		if AnimationstateUpperOverride then	UpperAnimationState = AnimationstateUpperOverride end
		if AnimationstateLowerOverride then LowerAnimationState = AnimationstateLowerOverride end
		if boolUpperStateWaitForEnd == true then	boolUpperStateWaitForEnd = false end
		if boolLowerStateWaitForEnd == true then boolLowerStateWaitForEnd = false end
end

--<Exposed Function>


function setOverrideAnimationState( AnimationstateUpperOverride, AnimationstateLowerOverride,  boolInstantOverride, conditionFunction, boolDecoupledStates, upperPieceMask, lowerPieceMask)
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

--</Exposed Function>
function conditionalFilterOutUpperBodyTable()
	if boolDecoupled == false  then 
		return {}
	 else
		return upperBodyPieces
	end
end

function rightArmPoses(speed)
    if hasHumanShield() then return end
    SetSignalMask(SIG_HUMAN_SHIELD_AMBIENT)
	pose = nil
	ArmPosesPropagatorT ={
	{
		UpArm1 ={0,-math.random(60,80), math.random(-10,35)},
		LowArm1 ={math.rad(math.random(-5,5)),math.rad(math.random(-5,5)*randSign()),math.rad(math.random(-5,5)*randSign())},
		Hand1 ={math.rad(math.random(-5,5)),math.rad(math.random(-5,5)*randSign()),math.rad(math.random(-5,5)*randSign())},
	},
	{
		UpArm1 ={math.random(-10,0),-math.random(60,80),math.random(-10,35)},
		LowArm1 ={math.rad(math.random(-5,5)),math.rad(math.random(-5,5)*randSign()),math.rad( math.random(35,55))},
		Hand1 ={math.rad(math.random(-5,5)),math.rad(math.random(-5,5)*randSign()),math.rad(math.random(-5,5)*randSign())},
	},
	{
		UpArm1 ={math.random(-10,0),-math.random(45,80),math.random(-10,35)},
		LowArm1 ={math.rad(math.random(-5,5)),math.rad(math.random(-5,5)*randSign()),math.rad(math.random(-5,5)*randSign())},
		Hand1 ={math.rad(math.random(-5,5)),math.rad(math.random(-5,5)*randSign()),math.rad(math.random(-5,5)*randSign())},
	},

	}


	pose= ArmPosesPropagatorT[math.random(1,#ArmPosesPropagatorT)]


	Turn(UpArm1, x_axis, math.rad(pose.UpArm1[1] ),speed)
	Turn(UpArm1, y_axis, math.rad(pose.UpArm1[2] ),speed)
	Turn(UpArm1, z_axis, math.rad(pose.UpArm1[3] ),speed) 
  
 	Turn(LowArm1, x_axis, math.rad(pose.LowArm1[1] ),speed)
	Turn(LowArm1, y_axis, math.rad(pose.LowArm1[2] ),speed)
	Turn(LowArm1, z_axis, math.rad(pose.LowArm1[3] ),speed)

	Turn(Hand1, x_axis, math.rad(pose.Hand1[1] + math.random(-5,5)),speed)
	Turn(Hand1, y_axis, math.rad(pose.Hand1[2] + math.random(-5,5)),speed)
	Turn(Hand1, z_axis, math.rad(pose.Hand1[3] + math.random(-5,5)),speed)

	WaitForTurns(UpArm1,LowArm1, Hand1)
end




function leftArmPoses(speed)
    if hasHumanShield() then return end
    SetSignalMask(SIG_HUMAN_SHIELD_AMBIENT)
	pose = nil
	leftArmPosesPropagatorT ={
	{
		UpArm2 ={0,math.random(60,80), math.random(-10,35)},
		LowArm2 ={math.rad(math.random(-5,5)),math.rad(math.random(-5,5)*randSign()),math.rad(math.random(-5,5)*randSign())},
		Hand2 ={math.rad(math.random(-5,5)),math.rad(math.random(-5,5)*randSign()),math.rad(math.random(-5,5)*randSign())},
	},
	{
		UpArm2 ={math.random(-10,0),math.random(60,80),math.random(-10,35)},
		LowArm2 ={math.rad(math.random(-5,5)),math.rad(math.random(-5,5)*randSign()),math.rad( math.random(35,55))},
		Hand2 ={math.rad(math.random(-5,5)),math.rad(math.random(-5,5)*randSign()),math.rad(math.random(-5,5)*randSign())},
	},
	{
		UpArm2 ={math.random(-10,0),math.random(45,80),math.random(-10,35)},
		LowArm2 ={math.rad(math.random(-5,5)),math.rad(math.random(-5,5)*randSign()),math.rad(math.random(-5,5)*randSign())},
		Hand2 ={math.rad(math.random(-5,5)),math.rad(math.random(-5,5)*randSign()),math.rad(math.random(-5,5)*randSign())},
	},

	}


	pose= leftArmPosesPropagatorT[math.random(1,#leftArmPosesPropagatorT)]


	Turn(UpArm2, x_axis, math.rad(pose.UpArm2[1] ),speed)
	Turn(UpArm2, y_axis, math.rad(pose.UpArm2[2] ),speed)
	Turn(UpArm2, z_axis, math.rad(pose.UpArm2[3] ),speed) 
  
 	Turn(LowArm2, x_axis, math.rad(pose.LowArm2[1] ),speed)
	Turn(LowArm2, y_axis, math.rad(pose.LowArm2[2] ),speed)
	Turn(LowArm2, z_axis, math.rad(pose.LowArm2[3] ),speed)

	Turn(Hand2, x_axis, math.rad(pose.Hand2[1] + math.random(-5,5)),speed)
	Turn(Hand2, y_axis, math.rad(pose.Hand2[2] + math.random(-5,5)),speed)
	Turn(Hand2, z_axis, math.rad(pose.Hand2[3] + math.random(-5,5)),speed)

	WaitForTurns(UpArm2,LowArm2, Hand2)
end

function cigarettGlowAndSmoke()
	cigDrag()
    -- Propagator now has continuous piece-attached smoke; keep the shared
    -- investigator script's existing CEG behaviour unchanged.
    if not isInvestigator and GG.SmokeRibbon then return end
	timeInTotal = (60/30)
	cigarettDragMs = math.ceil(timeInTotal/2) * 1000
    Sleep(cigarettDragMs)
    spawnCegAtPiece(unitID, Head, "cigarettglowsmoke", -10)
    Sleep(cigarettDragMs)
    spawnCegAtPiece(unitID, Head, "cigarettglowsmoke", math.random(-20, -10))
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
								if boolFlying == true then return eAnimState.standing end
								resetT(lowerBodyPieces, 10)													
								while true do 		
									Sleep(250)
								end --not boolWalking and not boolAiming and  not boolFlying do	
	
								return eAnimState.standing
							end,
[eAnimState.walking] = 	function(pieceMask) 
								if boolFlying == true then return eAnimState.walking end
								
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
							playMaskedAnimation(pieceMask, "UPBODY_AIM_PISTOL")
						else	
							playMaskedAnimation(pieceMask, "UPBODY_AIMING", nil, 3.0)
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
[eAnimState.aiming] = 	function(pieceMask) 
						AimDelay=AimDelay+100
						--Spring.Echo("AimDelay:"..AimDelay)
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
--Spring.Echo("Resetting lower AnimationState")
Signal(SIG_LOW)
SetSignalMask(SIG_LOW)

boolLowerStateWaitForEnd = false

local animationTable = AnimationTable
	-- Spring.Echo("lower Animation StateMachine Cycle")
	while true do
        while hasHumanShield() do Sleep(100) end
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
--Spring.Echo("Resetting upper Animationstate")
Signal(SIG_UP)
SetSignalMask(SIG_UP)

boolUpperStateWaitForEnd = false
local animationTable = AnimationTable

	while true do
        while hasHumanShield() do Sleep(100) end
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
    if hasHumanShield() then boolWalking = false; return end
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
	if hasHumanShield() then return end
	if not GG.OperativeTurnTable then GG.OperativeTurnTable = {} end
	if not isManualAimActive() then GG.OperativeTurnTable[unitID] = nil end
    for _,part in pairs (lowerBodyPieces) do
        reset(part, 10)
    end
    Sleep(200)
    if hasHumanShield() then return end
	boolWalking = false
	-- Spring.Echo("Stopping")
    Turn(center,x_axis, math.rad(0), 1)
    if not boolAiming and UpperAnimationState ~= eAnimState.aiming then showFoldLaptop(true) end
	setOverrideAnimationState((boolAiming or UpperAnimationState == eAnimState.aiming) and eAnimState.aiming or eAnimState.standing, eAnimState.standing,  true, nil, true)
end

function showFoldLaptop(boolUnfold)
	if hasHumanShield() then
		Hide(FoldtopUnfolded)
		Show(FoldtopFolded)
		return
	end
	if boolUnfold == true then
		Sleep(2500)
		if hasHumanShield() then return end
        Hide(FoldtopFolded)
		Show(FoldtopUnfolded)
	else
        Hide(FoldtopUnfolded)
		Show(FoldtopFolded)
	end
end

function script.StartMoving()
    if swimming and swimming.Active() then boolWalking=true; Signal(SIG_STOP); return end
    if hasHumanShield() then boolWalking = true; return end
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
    if hasHumanShield() then boolWalking = false; return end
	StartThread(delayedStop)
end


function spawnDecoyCivilian()
--spawnDecoyCivilian
		Sleep(10)	
    if (GG.DefusersActive and GG.DefusersActive[unitID])
        or (GG.RaidersActive and GG.RaidersActive[unitID]) then return end
    if swimming and swimming.CloakBlocked() then return end
		if hasHumanShield() then return end
		if ownsCivilianDisguise(unitID, civilianID) then return end

		x,y,z= Spring.GetUnitPosition(unitID)
    civilianID = Spring.CreateUnit(disguiseDefID, x + randSign() * 5 , y, z+ randSign() * 5 , 1, Spring.GetGaiaTeamID())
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
    if hasHumanShield() then boolWantCloak = false end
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
    if hasHumanShield() then return transitionToUncloaked() end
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
    if hasHumanShield() then return true end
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
        Signal(SIG_RAID)
        Signal(SIG_AIM)
        Signal(SIG_STAB)
        boolStartThread = false
        boolAiming = false
        humanShieldAnimation:Capture()
        Hide(FoldtopUnfolded)
        Show(FoldtopFolded)
        Show(Pistol)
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
    releaseHumanShield()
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

PistolMuzzleFlash = 1024

function pistolAimFunction(weaponID, heading, pitch, targetType, isUserTarget, targetID)
    if isManualAimActive() then showFireArm(); return true end
	StartThread(aimAutoReset)
    if boolWalking == true then
	   setOverrideAnimationState(eAnimState.aiming, eAnimState.walking,  true, nil, false)
    else
        setOverrideAnimationState(eAnimState.aiming, eAnimState.standing,  true, nil, false)
    end
    if isInvestigator then
		WTurn(center, y_axis,heading, 22)
	else
		WTurn(center, z_axis,heading, 22)
	end
	WaitForTurns(UpArm1, UpArm2, LowArm1,LowArm2)
	if hasHumanShield() then return false end
	-- echo("Aiming Pistol finnished")
	EmitSfx(MuzzleFlashPistol, PistolMuzzleFlash)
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
	Spring.PlaySoundFile("sounds/weapons/pistol/pistolreload.ogg", 0.5)
end

function delayedFlashBang( )
	Sleep(5000)
	Spring.PlaySoundFile("sounds/weapons/raid/flashbang.ogg", 1.0)
end

function raidFireFunction(weaponID, heading, pitch)
	StartThread(visibleAfterWeaponsFireTimer)
	StartThread(delayedFlashBang)
	return true
end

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

WeaponsTable = {}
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
    if hasHumanShield() then return false end
	return WeaponsTable[weaponID].firefunc(weaponID, heading, pitch)
end

boolInterrogated = false
function setBoolInterrogatedExternally(boolInterrogatedExternally)
    if boolInterrogatedExternally then releaseHumanShield() end
	boolInterrogated = boolInterrogatedExternally
end

function script.AimWeapon(weaponID, heading, pitch)
    if swimming and swimming.Active() then return false end
    if hasHumanShield() then return false end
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
    if hasHumanShield() then boolShowIcon = false end
    cigaretteSmoke.SetIconMode(boolShowIcon)
    if  boolShowIcon == true then
        hideAll(unitID)
        Show(Icon)
    else
    	showBody()
		Hide(Drone)
		hideT(TablesOfPiecesGroups["SoftRobot"])
		hideT(TablesOfPiecesGroups["Shell"])			
        if hasHumanShield() then
            Hide(FoldtopUnfolded)
            Show(FoldtopFolded)
            showFireArm()
        else
            Show(FoldtopUnfolded)
            Hide(FoldtopFolded)
        end
        Hide(Icon)
    end
    if hostagePoint then Hide(hostagePoint) end
end

-- Configuration for the trench coat bones

