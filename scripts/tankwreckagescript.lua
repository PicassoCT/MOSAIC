include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"

--include "lib_Build.lua"
include "lib_mosaic.lua"


center = piece "Body1"
aimpiece = piece "Turret1"
Cannon1 = piece "Cannon1"
emitfire = aimpiece

myTeamID = Spring.GetUnitTeam(unitID)
gaiaTeamID = Spring.GetGaiaTeamID()



explo = {}
for i = 1, 7, 1 do
    explo[i] = aimpiece
end

SIG_DEATH = 32
stmax = 20

-- "custom:330rlexplode",1024
-- "custom:flames",
-- "custom:glowsmoke",
-- "custom:blackerThenSmoke",
-- "custom:LightUponSmoke",
-- "custom:vortflames",--1029
-- "custom:volcanolightsmall",--1030

function onFire(times, endtimes)
    Time = math.ceil(math.random(100, 160))
    StartThread(dustCloudPostExplosion, unitID, 1, Time, 50, 0, 1, 0)

    for i = 1, 3 do
        EmitSfx(emitfire, 1024)
        Sleep(90)
    end
    -- One simulation clock for the pressure jet, hot steel and ordinary
    -- fire. Even a short burn leaves time for the jet to settle.
    local burningSteps = math.min(times, math.max(0, endtimes - 1))
    local fps = Game.gameSpeed or 30
    local started = Spring.GetGameFrame()
    local duration = math.ceil(burningSteps * 200 * fps / 1000)
    local jetFrames = math.min(math.ceil(1.2 * fps), math.ceil(duration / 3))
    local inLos = {inlos=true}
    Spring.SetUnitRulesParam(unitID, "mosaic_fire_piece", emitfire, inLos)
    Spring.SetUnitRulesParam(unitID, "mosaic_fire_started", started, inLos)
    Spring.SetUnitRulesParam(unitID, "mosaic_fire_cookoff_until", started + jetFrames, inLos)
    Spring.SetUnitRulesParam(unitID, "mosaic_fire_until", started + duration, inLos)
    for i = 1, times, 1 do
        if i < endtimes then

            EmitSfx(emitfire, 1025)
            EmitSfx(emitfire, 1028)
            EmitSfx(emitfire, 1026)
        else
            EmitSfx(emitfire, 1028)
        end
    Sleep(200)
    end
end

-- The wreck's Body1 is Y-up in Recoil. Its uniform scale also multiplies
-- Turret1 movements. Cannon1 is a child, so it travels with the turret.
local lateral, vertical, roll = 1, 2, 3
local spGetUnitPieceMatrix = Spring.GetUnitPieceMatrix
local spGetGroundHeight = Spring.GetGroundHeight

local function settleTurret(eject, side)
    -- The tank sets direction and transfers its heading after CreateUnit returns.
    Sleep(33)
    local headings = GG.WreckageTurretTankRotation
    if headings and headings[unitID] then
        Turn(aimpiece, vertical, math.rad(headings[unitID]), 0)
        headings[unitID] = nil
    end
    if not eject then return end
    Sleep(267)
    local x,y,z = Spring.GetUnitPosition(unitID)
    if not x then return end
    local front,up,right = Spring.GetUnitVectors(unitID)
    local scale = spGetUnitPieceMatrix(unitID,center)
    local socket = {spGetUnitPieceMatrix(unitID,aimpiece)}
    if not scale or scale <= 0 or not socket[15] then return end

    local offset = side * 24
    local dx,dz = socket[13]+offset*scale, socket[15]
    local ground = spGetGroundHeight(x - right[1]*dx + front[1]*dz,
                                     z - right[3]*dx + front[3]*dz)
    -- The housing comes to rest on its side, half a turret width above ground.
    local landing = (ground - y - socket[14])/scale + 6.6
    Turn(aimpiece, vertical, side*math.pi/2, 2.4)
    Turn(aimpiece, roll, side*math.pi/2, 1.15)
    Turn(Cannon1, lateral, 0, 1.5)
    Move(aimpiece, lateral, offset, math.abs(offset)/1.5)
    -- Fifteen short interpolated moves approximate one ballistic arc.
    local previous = 0
    for step=1,15 do
        local t=step/15
        local height=landing*t+4*27*t*(1-t)
        Move(aimpiece, vertical, height, math.abs(height-previous)*10)
        previous=height
        Sleep(100)
    end
    Move(aimpiece, vertical, landing+1.4, 14)
    Sleep(100)
    Move(aimpiece, vertical, landing, 14)
end

function script.Create()
    Spring.SetUnitNeutral(unitID, true)
    Spring.SetUnitAlwaysVisible(unitID, true)
    local eject,side = false,1
    if getUnitGroundHeigth(unitID) > -5 then
        local fireTime = math.random(40,360)
        local endTimes = math.random(0,500)
        -- Retain the old half-chance, only for a burning wreck.
        local left = maRa()
        eject = left == maRa() and endTimes > 1
        side = left and -1 or 1
        if eject then emitfire = center end
        EmitSfx(emitfire, 1024)
        StartThread(onFire, fireTime, endTimes)
    end
    StartThread(lifeTime, unitID, GG.GameConfig.military.wreckage.lifetimeMs*3)
    Turn(aimpiece, vertical, math.rad(math.random(-180,180)),0)
    Turn(Cannon1, lateral, math.rad(15), 0.7)
    StartThread(settleTurret, eject, side)
end

function script.Killed()
    if GG.WreckageTurretTankRotation then GG.WreckageTurretTankRotation[unitID]=nil end
    return 1
end
