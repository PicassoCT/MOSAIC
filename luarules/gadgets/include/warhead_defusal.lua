-- One repair/defusal clock per payload, one assignment per operator.
-- Only payload scripts poll their existing 75-unit neighborhood.
return function(Spring, GG, exposure, capable, swimming, interrogating)
    local spGetUnitTeam, spGetUnitDefID = Spring.GetUnitTeam, Spring.GetUnitDefID
    local spGetUnitTransporter, spGetUnitIsStunned = Spring.GetUnitTransporter, Spring.GetUnitIsStunned
    local spGetUnitIsDead, spAreTeamsAllied = Spring.GetUnitIsDead, Spring.AreTeamsAllied
    local states = GG.WarHeadState or {}
    GG.WarHeadState = states
    local payloads, assigned, interrupted = {}, {}, {}
    local api = {}

    local function release(r, id)
        if assigned[id] ~= r then return end
        assigned[id], r.workers[id] = nil, nil
        exposure.End(id)
    end

    local function stop(r)
        for id in pairs(r.workers) do release(r, id) end
    end

    function api.Interrupt(id)
        local r = assigned[id]
        if not r then return end
        -- Proximity is automatic. Otherwise a shot would only cost one tick.
        interrupted[id], r.blocked[id] = r, true
        release(r, id)
    end

    function api.Remove(id)
        local r = payloads[id]
        if r then
            stop(r)
            for actor in pairs(r.blocked) do interrupted[actor] = nil end
            payloads[id], states[id] = nil, nil
        end
        if assigned[id] then release(assigned[id], id) end
        if interrupted[id] then
            interrupted[id].blocked[id], interrupted[id] = nil, nil
        end
    end

    local function available(r, id)
        if interrupted[id] or (assigned[id] and assigned[id] ~= r)
            or spGetUnitIsDead(id) or spGetUnitTransporter(id) or spGetUnitIsStunned(id)
            or GG.CloseCombatInvolved[id] or GG.RaidersActive[id]
            or GG.InterrogationTable[id] or interrogating(id)
            or (GG.DisguiseCivilianFor and GG.DisguiseCivilianFor[id])
            or (GG.HumanShield and (GG.HumanShield.HasShield(id) or GG.HumanShield.IsHostage(id)))
            or swimming.InWater(id) then return false end
        return not GG.EyeForAnEye or GG.EyeForAnEye.CanDefuse(r.id, id)
    end

    function api.Update(id, team, nearby, full)
        local r = payloads[id]
        if not r then
            r = {id=id, remaining=full, workers={}, blocked={}, candidates={}, present={}}
            payloads[id] = r
        end
        local candidates, present = r.candidates, r.present
        local first, friendly = nil, false
        for i = 1, #nearby do
            local actor = nearby[i]
            if capable[spGetUnitDefID(actor)] then
                present[actor] = true
                if available(r, actor) then
                    local owner = spGetUnitTeam(actor)
                    if owner and spAreTeamsAllied(team, owner) then
                        friendly = true
                        candidates[actor] = "repair"
                    elseif owner then
                        first = first or actor
                        candidates[actor] = "defuse"
                    end
                end
            end
        end
        for actor in pairs(r.blocked) do
            if not present[actor] then
                interrupted[actor], r.blocked[actor] = nil, nil
            end
        end
        local old = states[id]
        local mode
        if first and friendly then
            mode = "contested"
        elseif first then
            mode = "defuse_in_progress"
        elseif friendly and r.remaining < full then
            mode = "repair_in_progress"
        else
            mode = r.remaining < full and "kaputt" or "dormant"
        end
        for actor, job in pairs(r.workers) do
            if candidates[actor] ~= job or mode == "dormant" then release(r, actor) end
        end
        for actor, job in pairs(candidates) do
            -- A contest pauses existing work without hiding the defuser.
            if not assigned[actor] and (mode == "defuse_in_progress" or mode == "repair_in_progress") then
                assigned[actor], r.workers[actor] = r, job
                if job == "defuse" then exposure.Begin(actor) end
            end
            candidates[actor] = nil
        end
        for actor in pairs(present) do present[actor] = nil end

        if mode == "defuse_in_progress" then
            if not r.reported then
                if GG.ReportDefusal then GG.ReportDefusal(id) end
                r.reported = true
            end
            if old == mode then r.remaining = math.max(0, r.remaining - 100) end
            if r.remaining == 0 then mode = "defused" end
        elseif mode == "repair_in_progress" then
            if old == mode then r.remaining = math.min(full, r.remaining + 100) end
            if r.remaining == full then mode = "dormant" end
        end
        if not first then r.reported = nil end
        if mode == "dormant" or mode == "defused" then stop(r) end
        states[id] = mode
        return mode, r.remaining, first
    end
    return api
end
