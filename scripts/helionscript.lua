local buildingBase = piece('BuildingBase')
local turret = piece('Turret')
local laser = piece('HelionLaser')
local emitter = piece('Emitor')
local petals = {
    {piece('CupolaPetal01'), 1.210549, -1.570796, 1.210549},
    {piece('CupolaPetal02'), 0.369707, 1.570796, -0.369707},
    {piece('CupolaPetal03'), 1.139152, 1.570796, -1.139152},
    {piece('CupolaPetal04'), 0.398563, -1.570796, 0.398563},
    {piece('CupolaPetal05'), -0.417194, -1.570796, -0.417194},
    {piece('CupolaPetal06'), -1.147152, 1.570796, 1.147152},
    {piece('CupolaPetal07'), -0.387279, 1.570796, 0.387279},
    {piece('CupolaPetal08'), -1.217482, -1.570796, -1.217482},
}
-- Exported camera yaw is local Z; each optical swivel pitches around local X.
local sensors = {
    {piece('CamHead1'), piece('CamSwivel1'), math.pi},
    {piece('CamHead002'), piece('CamSwivel002'), 0},
    {piece('CamHead003'), piece('CamSwivel003'), -math.pi / 2},
    {piece('CamHead004'), piece('CamSwivel004'), math.pi / 2},
}
local spGetGameFrame = Spring.GetGameFrame
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local inLos = {inlos = true}
local spGetUnitPiecePosDir = Spring.GetUnitPiecePosDir
local spGetUnitVectors = Spring.GetUnitVectors
local spIsInTurn = Spring.UnitScript.IsInTurn
local mathAtan2, mathSqrt = math.atan2, math.sqrt
local SIG_CUPOLA = 1
local cupolaState = 'closed'
local lastTargetFrame, lastAimFrame = -1000, -1000
local axes = {x_axis, y_axis, z_axis}

local function foldPetals(open)
    -- These rotations account for the authored shared pivot and baked axes.
    -- The open pose folds all eight sectors below the cupola into the building.
    for _, petal in ipairs(petals) do
        for index, axis in ipairs(axes) do
            local angle = open and petal[index + 1] or 0
            Turn(petal[1], axis, angle, math.abs(petal[index + 1]) / 1.5)
        end
    end
    for _, petal in ipairs(petals) do
        for _, axis in ipairs(axes) do WaitForTurn(petal[1], axis) end
    end
end

local function cupolaCycle()
    SetSignalMask(SIG_CUPOLA)
    foldPetals(true)
    cupolaState = 'open'
    spSetUnitRulesParam(unitID, 'helion_lens_lit', 1, inLos)
    -- One finite job per engagement, never an idle per-building poller.
    repeat Sleep(250) until spGetGameFrame() - lastTargetFrame > 90
    cupolaState = 'closing'
    spSetUnitRulesParam(unitID, 'helion_lens_lit', 0, inLos)
    Turn(laser, z_axis, 0, math.pi)
    Turn(turret, z_axis, 0, math.pi * 2)
    WaitForTurn(laser, z_axis)
    WaitForTurn(turret, z_axis)
    foldPetals(false)
    cupolaState = 'closed'
end

local function anglesToTarget(origin, x, y, z)
    local sx, sy, sz = spGetUnitPiecePosDir(unitID, origin)
    if not sx then return end
    local front, up, right = spGetUnitVectors(unitID)
    local dx, dy, dz = x - sx, y - sy, z - sz
    local forward = dx * front[1] + dy * front[2] + dz * front[3]
    local side = -(dx * right[1] + dy * right[2] + dz * right[3])
    local vertical = dx * up[1] + dy * up[2] + dz * up[3]
    return mathAtan2(side, forward), mathAtan2(vertical, mathSqrt(side * side + forward * forward))
end

-- Called by the interception controller in unit context; only the spawned
-- thread waits. Returning false prevents both charge spending and interception.
function AimHelion(x, y, z)
    local frame = spGetGameFrame()
    lastTargetFrame = frame
    if cupolaState == 'closed' or cupolaState == 'closing' then
        Signal(SIG_CUPOLA)
        cupolaState = 'opening'
        StartThread(cupolaCycle)
    end
    if frame - lastAimFrame >= 3 then
        lastAimFrame = frame
        for _, sensor in ipairs(sensors) do
            local heading, elevation = anglesToTarget(sensor[1], x, y, z)
            if heading then
                Turn(sensor[1], z_axis, sensor[3] - heading, math.pi * 2)
                Turn(sensor[2], x_axis, -elevation, math.pi)
            end
        end
        local heading, elevation = anglesToTarget(turret, x, y, z)
        if heading then
            Turn(turret, z_axis, -heading, math.pi * 2)
            Turn(laser, z_axis, math.pi / 2 - elevation, math.pi)
        end
    end
    return cupolaState == 'open' and not spIsInTurn(turret, z_axis)
        and not spIsInTurn(laser, z_axis)
end

function script.Create()
    Hide(emitter) -- The interception controller still reads its beam origin.
    Spring.SetUnitNanoPieces(unitID, {buildingBase})
    SetUnitValue(COB.YARD_OPEN, 1)
    SetUnitValue(COB.INBUILDSTANCE, 1)
end
function script.QueryBuildInfo() return buildingBase end
function script.Activate() return 1 end
function script.Deactivate() return 0 end
function script.Killed() return 1 end
