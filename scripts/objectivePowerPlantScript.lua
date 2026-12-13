include "createCorpse.lua"
include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"
--include "lib_Build.lua"

TablesOfPiecesGroups = {}
center= piece"PowerPlant"
local orbitalRay, beam = include('lib_objective_ribbon_flames.lua')(unitID,'orbital')
local childScale
local collectorActive = true
local spGetUnitPiecePosDir = Spring.GetUnitPiecePosDir
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spSpawnCEG = Spring.SpawnCEG
local mathMin, mathMax = math.min, math.max

-- Explicit aircraft membership keeps satellites, civilian air traffic, parachutes
-- and flying icons out of the collector even at the same altitude.
local function collectorAircraftTypes()
    local types = {}
    for _, name in ipairs({
        "air_copter_antiarmor", "air_copter_mg", "air_copter_scoutlett",
        "air_copter_ssied", "air_parachut_dropdrone", "air_copter_blackhawk",
        "air_copter_aerosol_orgyanyl", "air_copter_aerosol_wanderlost",
        "air_copter_aerosol_tollwutox", "air_copter_aerosol_depressol",
        "air_plane_artillery", "air_plane_fighterjet", "air_plane_rocket", "air_plane_sniper",
    }) do
        local def = UnitDefNames[name]
        if def then types[def.id] = true end
    end
    return types
end

-- Coordinates are relative to the tilted shaft at the aircraft's height.
-- Sweep the last short flight segment so jets cannot skip the hot core.
local function crossesCollector(last, x, y, z, height, radiusSquared)
    if y >= 0 and y <= height and x*x + z*z <= radiusSquared then return true end
    if not last then return false end
    local dx, dy, dz = x-last.x, y-last.y, z-last.z
    local lo, hi = 0, 1
    if dy ~= 0 then
        local a, b = -last.y/dy, (height-last.y)/dy
        lo, hi = mathMax(0, mathMin(a,b)), mathMin(1, mathMax(a,b))
        if lo > hi then return false end
    elseif y < 0 or y > height then
        return false
    end
    local distanceSquared = dx*dx + dz*dz
    local t = distanceSquared > 0 and mathMax(lo, mathMin(hi,
        -(last.x*dx + last.z*dz)/distanceSquared)) or lo
    local closestX, closestZ = last.x+t*dx, last.z+t*dz
    return closestX*closestX + closestZ*closestZ <= radiusSquared
end

local function monitorCollector(receiver)
    local eligible = collectorAircraftTypes()
    local slopeX = beam.direction[1] / beam.direction[2]
    local slopeZ = beam.direction[3] / beam.direction[2]
    local slopeSquared = slopeX*slopeX + slopeZ*slopeZ
    local height = beam.length / math.sqrt(1 + slopeSquared)
    local radius = beam.width * 0.5
    -- Enclose the projected shaft and one fast flight step on either side.
    local queryRadius = height * math.sqrt(slopeSquared) * 0.5 + radius + 96
    local previous = {}
    while collectorActive do
        local ox, oy, oz = spGetUnitPiecePosDir(unitID, receiver)
        if not ox then return end
        local nearby = spGetUnitsInCylinder(ox + slopeX*height*0.5, oz + slopeZ*height*0.5, queryRadius)
        local current = {}
        for i = 1, #nearby do
            local id = nearby[i]
            if eligible[spGetUnitDefID(id)] and not spGetUnitRulesParam(id, "aircraft_crash_deadline") then
                local x, y, z = spGetUnitPosition(id)
                if x then
                    local altitude = y - oy
                    local rx, rz = x - ox - slopeX*altitude, z - oz - slopeZ*altitude
                    local last = previous[id]
                    if crossesCollector(last, rx, altitude, rz, height, radius*radius)
                        and GG.AircraftCrash and GG.AircraftCrash(id) then
                        -- Crash physics owns the fall, impact and wreck.
                        spSpawnCEG("orbital_scorch", x, y, z, 0, 1, 0)
                    else
                        local sample = last or {}
                        sample.x, sample.y, sample.z = rx, altitude, rz
                        current[id] = sample
                    end
                end
            end
        end
        previous = current
        Sleep(100)
    end
end

function script.Create()
    Spring.SetUnitBlocking(unitID,false)
    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
    hideT(TablesOfPiecesGroups["Mirror"])
    local receiver = TablesOfPiecesGroups["Mirror"][math.random(1,#TablesOfPiecesGroups["Mirror"])]
    Show(receiver)

    childScale = normalizedMoveScale(center, 0.0254)
    -- The root is in world units. Its nested pieces used the plant scale.
    local heightOffset = getObjectiveAboveGroundOffset(unitID)
    Move(center, y_axis, heightOffset, 0)
    orbitalRay.Start(receiver)
    StartThread(monitorCollector, receiver)
    sensorTurn(TablesOfPiecesGroups["PowerTower"][1], heightOffset)
    tValue = math.random(1, 10) / 10
    for i = 2, #TablesOfPiecesGroups["PowerPillar"], 1 do
        Turn(TablesOfPiecesGroups["PowerPillar"][i], y_axis, math.rad(tValue), 0)
    end

    StartThread(camAnimation)
end

function sensorTurn(tower, heightOffset)
    hideT(TablesOfPiecesGroups["PowerPillar"])
    lowestDeg= 0
    local x, y, z = spGetUnitPosition(unitID)
    lowestValue=Spring.GetGroundHeight(x,z)
   
    for k = 1, #TablesOfPiecesGroups["PowerPillar"] do
        Show(TablesOfPiecesGroups["PowerPillar"][k])
        for i = 1, 360, 10 do
            WTurn(tower, y_axis, math.rad(i), 0)

            x, y, z = spGetUnitPiecePosDir(unitID, TablesOfPiecesGroups["PowerPillar"][k])

            if k == #TablesOfPiecesGroups["PowerPillar"] then
                hval = Spring.GetGroundHeight(x,z)
                if hval < lowestValue then
                    lowestValue = hval
                    lowestDeg = i
                end
            end

            if x < 0 or x > Game.mapSizeX or z < 0 or z > Game.mapSizeZ then
                break
            end
        end
    end

    u = math.random(1, 360)
    WTurn(tower, y_axis, math.rad(u), 0)

    WTurn (TablesOfPiecesGroups["PowerPillar"][1],y_axis,math.rad(lowestDeg),0)
    for k = 1, #TablesOfPiecesGroups["PowerPillar"] do
        Move(TablesOfPiecesGroups["PowerPillar"][k], y_axis, -heightOffset * childScale, 0)
    end

end

function camAnimation()
    while true do
        for i = 1, #TablesOfPiecesGroups["Cam"] do
            local cam = TablesOfPiecesGroups["Cam"][i]

            if i ~= 3 and i ~= 5 then
                Move(cam, z_axis, math.random(0, 250) * childScale, math.random(3, 12) * childScale)
            else
                Move(cam, x_axis, math.random(-750, 0) * childScale, math.random(3, 25) * childScale)
            end
        end
        WaitForMoves(TablesOfPiecesGroups["Cam"])
        Sleep(1000)
    end
end

function script.Killed(recentDamage, _)
    collectorActive = false
    orbitalRay.Shutdown()
    for k, v in pairs(TablesOfPiecesGroups) do
        if maRa() == true then
            explodeT(v, SFX.SHATTER)
        else
            explodeT(v, SFX.FALL)
        end
        hideT(v)
    end
    return 1
end

