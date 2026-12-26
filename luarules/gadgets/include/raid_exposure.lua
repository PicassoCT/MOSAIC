-- Temporary raid or defusal exposure. Own only the LOS bit, leaving other visibility
-- mechanisms (radar, permanent discovery, betrayal) intact.
return function(Spring, GG, defusal)
    local key = defusal and "DefusersActive" or "RaidersActive"
    local param = defusal and "defusal_active" or "raid_active"
    GG[key] = GG[key] or {}
    local active = GG[key]
    local M = {}
    function M.Begin(id, interrupt)
        if active[id] then return end
        if not Spring.ValidUnitID(id) or Spring.GetUnitIsDead(id) then return end
        local previous = {}
        active[id] = {previous=previous, interrupt=interrupt}
        Spring.SetUnitRulesParam(id, param, 1, {inlos=true})
        for _, ally in ipairs(Spring.GetAllyTeamList()) do
            local raw = Spring.GetUnitLosState(id, ally, true) or 0
            previous[ally] = {masked=math.floor(raw / 16) % 2 == 1, los=raw % 2 == 1}
            Spring.SetUnitLosMask(id, ally, {los=true})
            Spring.SetUnitLosState(id, ally, {los=true})
        end
        Spring.SetUnitCloak(id, false)
    end
    function M.End(id)
        local raid = active[id]
        if not raid then return end
        active[id] = nil
        if not Spring.ValidUnitID(id) or Spring.GetUnitIsDead(id) then return end
        Spring.SetUnitRulesParam(id, param, 0, {inlos=true})
        if (GG.OperativesDiscovered or {})[id] == true
            or Spring.GetUnitRulesParam(id, 'betrayal_defector') == 1
            or Spring.GetUnitRulesParam(id, 'betrayal_pending') == 1 then return end
        for ally, state in pairs(raid.previous) do
            if state.masked then Spring.SetUnitLosState(id, ally, {los=state.los}) end
            -- Removing our override lets the engine recompute natural LOS.
            Spring.SetUnitLosMask(id, ally, {los=state.masked})
        end
    end
    return M
end
