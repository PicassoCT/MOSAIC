include "lib_OS.lua"
include "lib_UnitScript.lua"
if not GG.GameConfig then include "lib_mosaic.lua" end

local timeTotal = GG.GameConfig.police.riot.lifetimeSeconds * 1000
local cacheKey = "riot-police-keyframes-v1:" .. unitDefID
local random, rad = math.random, math.rad
local floor, max = math.floor, math.max
local spGetGameFrame = Spring.GetGameFrame
local center, Torso, BeatDown, Shield, Visor = piece("center", "Torso", "BeatDown", "Shield", "Visor")
local UpLeg1, LowLeg1, UpLeg2, LowLeg2 = piece("UpLeg1", "LowLeg1", "UpLeg2", "LowLeg2")
local UpArm1, UpArm2, LowArm2 = piece("UpArm1", "UpArm2", "LowArm2")
local SIG_GAIT, SIG_STRIKE = 2, 4
local striking = false
local animations

-- All police clips are rotations. Resolve the model's piece IDs once and
-- share only data, never a unit's script functions or playback state.
local function prepareModel()
    local model = GetSharedOneTimeResult(cacheKey)
    if model then return model end

    local clips = include("animations_police.lua")
    local map = Spring.GetUnitPieceMap(unitID)
    for _, clip in pairs(clips) do
        for i = 1, #clip do
            local frame = clip[i]
            for j = 1, #frame.commands do
                local cmd = frame.commands[j]
                assert(cmd.c == "turn" and not (cmd.r or cmd.ru or cmd.rl), "Unexpected police animation command")
                cmd.p = assert(map[cmd.p], cmd.p)
            end
            if i < #clip then frame.delay = (clip[i+1].time - frame.time) * 33 end
        end
    end
    local groups = getPieceTableByNameGroups(false, true)
    model = {animations = clips, faces = groups["Riot-Face_"]}
    SetSharedOneTimeResult(cacheKey, model)
    return model
end

-- The scheduler rounds each Sleep independently. Combine empty hold frames
-- only after rounding, keeping the next pose on exactly the authored tick.
local function holdFrames(ms)
    return max(1, floor(ms / 33))
end

local stance
local extraLegTurns = false
local function play(clip, speed, filter)
    local idle = clip == animations.FULLBODY_STANDING_IDLE
    local overridesLegs = not idle and clip ~= animations.FULLBODY_GUARD
    local scale = math.abs(1 / speed)
    local i = 1
    while i <= #clip do
        local frame = clip[i]
        local commands = frame.commands
        if overridesLegs then
            -- A strike or fall can change leg angles during a stride.
            stance = nil
            extraLegTurns = true
        end
        local skipBaton = idle and striking
        for j = 1, #commands do
            local cmd = commands[j]
            if not (skipBaton and cmd.p == LowArm2) and not (filter and filter[cmd.p]) then
                Turn(cmd.p, cmd.a, cmd.t, cmd.s * speed)
            end
        end
        if not frame.delay then break end
        local delay = frame.delay * scale
        i = i + 1
        if #clip[i].commands == 0 then
            local ticks = holdFrames(delay)
            repeat
                local rest = clip[i].delay
                if rest then ticks = ticks + holdFrames(rest * scale) end
                i = i + 1
            until i > #clip or #clip[i].commands > 0
            delay = ticks * 33
        end
        Sleep(delay)
    end
end

function PlayAnimation(name, filter, speed)
    local start = spGetGameFrame()
    play(animations[name], speed or 1, filter)
    return spGetGameFrame() - start
end

local moving, requestedMoving = false, false
local SIG_MOVEMENT = 1
local function delayedMovement()
    SetSignalMask(SIG_MOVEMENT)
    Sleep(500)
    moving = requestedMoving
end

local function requestMovement(value)
    if requestedMoving == value then return end
    requestedMoving = value
    Signal(SIG_MOVEMENT)
    if moving ~= value then StartThread(delayedMovement) end
end

function script.StartMoving() requestMovement(true) end
function script.StopMoving() requestMovement(false) end

local speed = 2.5
local legSpread = rad(10)
-- The shield rides with the shoulder. Keep its travel much smaller than
-- the free arm's so its lower edge stays clear of the leading knee.
local function carryArms(side)
    if striking then return end
    Turn(UpArm1, y_axis, rad(-67 + 2*side), 0.3)
    Turn(UpArm2, y_axis, rad(22 - 5*side), 0.75)
    Turn(UpArm1, x_axis, rad(14 + side), 0.2)
    Turn(UpArm2, x_axis, rad(-9*side), 1.25)
end
local function setStance(walking)
    if stance == walking then return end
    if stance and not walking then carryArms(0) end
    stance = walking
    Turn(UpLeg2, z_axis, walking and -legSpread or 0, speed)
    Turn(UpLeg1, z_axis, walking and legSpread or 0, speed)
end

local function waitLeg(id, spread)
    WaitForTurn(id, x_axis)
    -- Recheck after each yield in case a baton swing started mid-step.
    if extraLegTurns then WaitForTurn(id, y_axis) end
    if extraLegTurns or spread then WaitForTurn(id, z_axis) end
end

local function step(back, lowerBack, front, lowerFront, side, spread)
    local backAngle = random(20,30)
    Turn(back, x_axis, rad(backAngle), speed)
    Turn(lowerBack, x_axis, rad(backAngle * 0.5), speed)
    local frontAngle = -random(35,45)
    Turn(front, x_axis, rad(frontAngle), speed)
    Turn(lowerFront, x_axis, rad(frontAngle * -0.5), speed)
    carryArms(side)

    waitLeg(LowLeg1)
    waitLeg(LowLeg2)
    waitLeg(UpLeg1, spread)
    waitLeg(UpLeg2, spread)
    if stance ~= nil then extraLegTurns = false end
end

local function moveAnimation()
    SetSignalMask(SIG_GAIT)
    while true do
        if moving then
            Turn(Torso, x_axis, rad(12), speed)
            local spread = stance ~= true
            setStance(true)
            step(UpLeg2, LowLeg2, UpLeg1, LowLeg1, 1, spread)
            Turn(Torso, x_axis, rad(10), speed)
            step(UpLeg1, LowLeg1, UpLeg2, LowLeg2, -1)
        else
            setStance(false)
            play(animations.FULLBODY_STANDING_IDLE, random(75,100) / 100)
        end
        Sleep(250)
    end
end

local function officerLifetime()
    -- Routine walkers live for their visit; response officers retain their timer.
    Sleep(100)
    while GG.PoliceRoutinePatrol and GG.PoliceRoutinePatrol[unitID] do Sleep(1000) end
    lifeTime(unitID, timeTotal - 5000 - 1000, false, true)
end

function script.Create()
    setupPrintf(unitID)
    local model = prepareModel()
    animations = model.animations
    hideT(model.faces)
    showOnePiece(model.faces, random(1,100))
    Hide(center)
    -- One local bind correction. The model inherits all further motion
    -- through the forearm, so no per-frame shield tracking is needed.
    Move(Shield, x_axis, -0.447)
    Move(Shield, z_axis, -4.036)
    Move(Shield, y_axis, -9.054)
    play(animations.FULLBODY_GUARD, 1)
    Show(Visor)
    Show(BeatDown)
    Show(Shield)
    if maRa() then Turn(Visor, x_axis, rad(90), 15) end
    StartThread(officerLifetime)
    StartThread(moveAnimation)
    Spring.SetUnitTooltip(unitID, "Riotpolice: Id "..unitID)
end

function script.HitByWeapon(x, z, weaponDefID, damage) end

function script.Killed(recentDamage, _)
    Signal(SIG_GAIT + SIG_STRIKE + SIG_MOVEMENT)
    play(animations.FULLBODY_DEATH, 1)
    Sleep(100)
    return 1
end

function script.Activate() return 1 end
function script.Deactivate() return 0 end
function script.AimFromWeapon1() return BeatDown end
function script.QueryWeapon1() return BeatDown end
function script.BlockShot1(targetID)
    return GG.BlockPoliceShot and GG.BlockPoliceShot(unitID, targetID) or false
end

function script.AimWeapon1(Heading, pitch) return true end

function script.FireWeapon1()
    Signal(SIG_STRIKE)
    SetSignalMask(SIG_STRIKE)
    striking = true
    play(animations.FULLBODY_BEATDOWN, random(80,150) / 50)
    striking = false
    return true
end

function script.AimFromWeapon2() return BeatDown end
function script.QueryWeapon2() return BeatDown end
function script.AimWeapon2(Heading, pitch) return false end
function script.FireWeapon2() return true end
