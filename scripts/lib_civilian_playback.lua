-- Only the two stable body filters belong to the shared model bank. Equipment
-- and activity ownership are per-unit and can change between keyframes.
local M = {}
local random = math.random

-- Keep timing, callbacks and leg motion when a bag takes ownership mid-clip.
M.freeHandClips = {
    UPBODY_CONSUMPTION = true, UPBODY_PHONE = true, UPBODY_SWAT_AD = true,
    UPBODY_NORMAL_TALK = true, UPBODY_AGGRO_TALK = true, WALKCYCLE_UNLOADED = true,
}

local function filteredClip(clip, filter, key)
    if clip[key] then return clip[key] end
    local frames = {}
    for i = 1, #clip do
        local source = clip[i].commands
        local kept = {}
        for j = 1, #source do
            local command = source[j]
            if not filter[command.p] then
                kept[#kept+1] = command
            elseif command.r or command.ru or command.rl then
                -- Filtered commands still consume synced random numbers in order.
                kept[#kept+1] = {r=command.r, ru=command.ru, rl=command.rl}
            end
        end
        frames[i] = {time=clip[i].time, commands=kept}
    end
    clip[key] = frames
    return frames
end

function M.selectFrames(clip, filter, upper, lower)
    if not filter then return clip end
    if filter == upper then return filteredClip(clip, filter, "withoutUpper") end
    if filter == lower then return filteredClip(clip, filter, "withoutLower") end
    return clip, filter
end

-- The caller resolves the current owners after onFrame. No yields occur here.
function M.dispatch(commands, speed, actions, alignment, filter, protected, passenger, stunned)
    local bags = alignment.beginPose()
    for i = 1, #commands do
        local cmd = commands[i]
        local offset = 0
        if cmd.r then
            local range = cmd.r * 100
            offset = random(-range, range) / 100
        end
        if cmd.ru or cmd.rl then
            offset = random((cmd.rl or 0) * 100, (cmd.ru or 0.01) * 100) / 100
        end
        local piece = cmd.p
        if piece and not stunned and not (bags and bags[piece]) and not (filter and filter[piece])
            and not (passenger and passenger:OwnsPiece(piece)) and not (protected and protected[piece]) then
            local axis, kind = cmd.a, cmd.c
            local target, rate = cmd.t + offset, cmd.s * speed
            if bags then alignment.trackCommand(piece, axis, target, rate, kind) end
            actions[kind](piece, axis, target, rate)
        end
    end
    if bags then alignment.finishPose() end
end
return M
