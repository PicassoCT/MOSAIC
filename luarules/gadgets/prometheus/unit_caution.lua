-- Sparse memory for our own walkers and their current assignments.
-- Sampled by the existing strategy tick. Never inspect a hidden unit.
local walkers = {ground_walker_mg=true, ground_walker_drone=true, ground_walker_flame=true}
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetUnitLosState = Spring.GetUnitLosState
local spGetUnitHealth = Spring.GetUnitHealth
local min, max, ceil = math.min, math.max, math.ceil
local idleFrames, retryFrames = 30*30, 60*30

return function(allyTeam)
    local units, jobs = {}, {}
    local M = {walkers=walkers, fines=0, withdrawals=0, stalled=0}

    function M.Forget(id)
        units[id], jobs[id] = nil, nil
    end

    function M.Paused(id, frame)
        local state = units[id]
        return state and frame < state.resume
    end

    function M.Avoid(id, frame)
        local job = jobs[id]
        return job and frame < job.retry
    end

    -- A shared timeout keeps another walker from immediately repeating the
    -- same failed assignment. Restoration is a separate, noncombat job.
    function M.Progress(id, frame)
        local job = jobs[id]
        if job and frame < job.retry then return false end
        if job and job.seen == frame then return true end
        local los = spGetUnitLosState(id, allyTeam)
        local hp = (los == true or (type(los) == 'table' and los.los)) and spGetUnitHealth(id)
        if not job or frame - job.seen > 180 then
            jobs[id] = {seen=frame, progress=frame, hp=hp, retry=0}
            return true
        end
        job.seen = frame
        if hp and (not job.hp or hp < job.hp) then
            job.hp, job.progress = hp, frame
        end
        if frame - job.progress < idleFrames then return true end
        job.retry = frame + retryFrames
        M.stalled, M.lastStalled = M.stalled + 1, id
        return false
    end

    function M.Observe(id, frame)
        local total = spGetUnitRulesParam(id, 'collateral_fines') or 0
        local state = units[id]
        if not state and total <= 0 then return end
        if not state then
            state = {total=0, heat=0, last=frame, resume=0}
            units[id] = state
        end
        -- Cool by one point per minute. A small accident triggers a short
        -- pause, repeated or expensive incidents extend it up to a minute.
        local delta = total - state.total
        state.total = total
        if delta <= 0 then return end
        state.heat = min(4, max(0, state.heat - (frame-state.last)/1800) + max(1, delta/250))
        local newPause = frame >= state.resume
        state.last, state.resume = frame, frame + ceil(state.heat*450)
        M.fines, M.lastOffender, M.lastFine = M.fines + delta, id, delta
        if newPause then M.withdrawals = M.withdrawals + 1 end
        return newPause
    end
    return M
end
