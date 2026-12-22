-- Civilian rigs are Z-up beneath their baked root transform. Native Y lowers
-- shoulders; native Z swings them forward. The script header swaps Y/Z names.
local M = {}
local armPieces = {'UpArm1','UpArm2','LowArm1','LowArm2','Hand1','Hand2'}
local profiles = {
    {name='relaxed', drop=78, shoulder=0, forward=3, elbow=-12, fold=0},
    {name='crossed_arms', drop=85, shoulder=-35, forward=5, elbow=-20, fold=95, stagger=true},
    {name='hands_on_hips', drop=42, shoulder=0, forward=0, elbow=0, fold=105},
    {name='one_hand_on_hip', drop=78, shoulder=0, forward=3, elbow=-12, fold=0, oneHip=true},
    {name='hands_clasped', drop=72, shoulder=-8, forward=20, elbow=-12, fold=55},
}
M.profiles = profiles

-- Parent scales measured before normalizing the twelve civilian scenes.
-- Recruited civilians share the same rig as their street counterparts.
local function movementProfile(modelName)
    local key = 'civilian-motion-scales'
    local rigs = GetSharedOneTimeResult(key)
    if not rigs then
        rigs = {
            civilian0_arab    = {center=0.0254,       letters=0.025400008},
            civilian0_western = {center=0.0225622358, letters=0.022562243},
            civilian1_arab    = {center=0.0254,       letters=0.025400177},
            civilian1_western = {center=0.02336546,   letters=0.023365481},
            civilian2_arab    = {center=0.02736596,   letters=0.027366047},
            civilian2_western = {center=0.02413,      letters=0.024129990},
            civilian3_arab    = {center=0.02336546,   letters=0.023365448},
            civilian3_western = {center=0.030560645,  letters=0.029032594},
            civilian4_arab    = {center=0.0254,       letters=0.020776845},
            civilian4_western = {center=0.02785745,   letters=0.025626067},
            civilian5_arab    = {center=0.3809999746, letters=0.025399755},
            civilian5_western = {center=0.0254,       letters=0.025626067},
        }
        SetSharedOneTimeResult(key, rigs)
    end
    return rigs[modelName:lower():match('([^/\\]+)%.dae$')]
end

function M.calibrate(Spring, unitID, modelName)
    local map = Spring.GetUnitPieceMap(unitID)
    local result = {axisSigns={}, rootScale=1, centerScale=1, letterScale=1}
    for side=1,2 do
        local info = map['LowArm'..side] and Spring.GetUnitPieceInfo(unitID,map['LowArm'..side])
        local offset = info and info.offset
        result[side] = offset and math.deg(math.atan2(-offset[3],math.abs(offset[1]))) or 45
    end
    -- Some imported limbs have a reflected local Y basis (civilian_arab4).
    -- Read bind matrices before Create starts animating, relative to the torso.
    -- Rotations are axial vectors: reflecting Y reverses X/Z rotation signs.
    if Spring.GetUnitPieceMatrix and map.UpBody then
        local body = {Spring.GetUnitPieceMatrix(unitID,map.UpBody)}
        if #body==16 then
            -- Reuse the torso matrix already sampled for arm calibration.
            -- Older variants in a mixed export retain their inherited scale.
            local lengthSquared = body[1]^2 + body[2]^2 + body[3]^2
            if modelName and math.abs(lengthSquared - 1) < 0.0001 then
                local profile = movementProfile(modelName)
                if profile then
                    result.rootScale = 0.0254
                    result.centerScale = profile.center
                    result.letterScale = profile.letters
                end
            end
            for _,name in ipairs(armPieces) do
                local matrix = map[name] and {Spring.GetUnitPieceMatrix(unitID,map[name])}
                if matrix and #matrix==16 then
                    local basis = {}
                    for axis=1,3 do
                        local first=(axis-1)*4+1
                        local dot=0
                        for i=first,first+2 do dot=dot+matrix[i]*body[i] end
                        basis[axis]=dot<0 and -1 or 1
                    end
                    result.axisSigns[name]={basis[2]*basis[3],basis[1]*basis[3],basis[1]*basis[2]}
                end
            end
        end
    end
    return result
end

function M.correctAnimationAxes(animations, calibration)
    -- Source Y/Z will be swapped by setupAnimation; convert signs likewise.
    local sourceAxes = {[x_axis]=x_axis,[y_axis]=z_axis,[z_axis]=y_axis}
    for _,clip in pairs(animations) do
        for _,frame in ipairs(clip) do
            for _,cmd in ipairs(frame.commands) do
                local signs = calibration.axisSigns and calibration.axisSigns[cmd.p]
                if cmd.c=='move' and cmd.p=='center' then
                    -- Convert absolute targets before setupAnimation subtracts
                    -- the new bind offset. Playback reuses the converted bank.
                    cmd.t = cmd.t * calibration.centerScale
                    cmd.s = cmd.s * calibration.centerScale
                elseif cmd.c=='turn' and signs and signs[sourceAxes[cmd.a]]==-1 then
                    cmd.t=-cmd.t
                    if cmd.rl or cmd.ru then cmd.rl,cmd.ru=-(cmd.ru or .01),-(cmd.rl or 0) end
                end
            end
        end
    end
end

function M.conversationRest(calibration)
    -- Profile field Z becomes native Y after setupAnimation swaps axes.
    return {UpArm1={0,0,-(78-calibration[1])},UpArm2={0,0,78-calibration[2]}}
end

local rad, sin, walkSpeed = math.rad, math.sin, math.pi*2
local function pose(pieces, signs, turn, speed, name, x, y, z)
    local piece = pieces[name]
    if not piece then return end
    local axes = signs and signs[name]
    -- Native Turn axes, independent of the unit-script header aliases.
    turn(piece, 1, rad(x)*(axes and axes[1] or 1), speed)
    turn(piece, 2, rad(y)*(axes and axes[2] or 1), speed)
    turn(piece, 3, rad(z)*(axes and axes[3] or 1), speed)
end

function M.apply(pieces, unitID, speed, turn, calibration, carrying)
    local left = carrying and profiles[1] or profiles[(unitID % #profiles)+1]
    local right = left.oneHip and profiles[3] or left
    local signs = calibration.axisSigns
    speed = speed or 3
    pose(pieces, signs, turn, speed, 'Head1', 0, 0, 0)
    pose(pieces, signs, turn, speed, 'UpBody', 0, 0, 0)
    pose(pieces, signs, turn, speed, 'UpArm1', left.shoulder, -(left.drop-calibration[1]), left.forward)
    pose(pieces, signs, turn, speed, 'UpArm2', right.shoulder, right.drop-calibration[2], -right.forward)
    pose(pieces, signs, turn, speed, 'LowArm1', left.elbow-(left.stagger and 8 or 0), -left.fold, 0)
    pose(pieces, signs, turn, speed, 'LowArm2', right.elbow+(right.stagger and 8 or 0), right.fold, 0)
    return left.name
end

function M.walk(pieces, unitID, frame, turn, calibration)
    local swing = 16*sin(unitID+frame/15)
    local signs = calibration.axisSigns
    pose(pieces, signs, turn, walkSpeed, 'UpArm1', swing, -(78-calibration[1]), 3)
    pose(pieces, signs, turn, walkSpeed, 'LowArm1', -12, 0, 0)
    pose(pieces, signs, turn, walkSpeed, 'UpArm2', -swing, 78-calibration[2], -3)
    pose(pieces, signs, turn, walkSpeed, 'LowArm2', -12, 0, 0)
end
return M
