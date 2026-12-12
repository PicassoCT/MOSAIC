-- Called by the checkpoint's existing inspection loop; no additional poller.
return function(Spring, GG, names, checkpointID, civilianTruckDefs, policy, range)
    local spValidUnitID = Spring.ValidUnitID
    local spGetUnitIsDead = Spring.GetUnitIsDead
    local spGetUnitDefID = Spring.GetUnitDefID
    local spGetUnitTeam = Spring.GetUnitTeam
    local spGetUnitHealth = Spring.GetUnitHealth
    local spGetUnitIsActive = Spring.GetUnitIsActive
    local spGetUnitSeparation = Spring.GetUnitSeparation
    local spGetUnitIsTransporting = Spring.GetUnitIsTransporting
    local spGetUnitTransporter = Spring.GetUnitTransporter
    local spGetUnitRulesParam = Spring.GetUnitRulesParam
    local spSetUnitRulesParam = Spring.SetUnitRulesParam
    local spDestroyUnit = Spring.DestroyUnit
    local spAddTeamResource = Spring.AddTeamResource
    local tableSort = table.sort
    local gaia = Spring.GetGaiaTeamID()
    local confiscatablePayloadDefs = {}
    for name in pairs(policy.payloadNames) do
        if names[name] then confiscatablePayloadDefs[names[name].id] = true end
    end
    local function alive(id)
        return spValidUnitID(id) and not spGetUnitIsDead(id)
    end
    local api = {}
    function api.Active()
        local economy = GG.MaterialEconomy
        if not economy or not alive(checkpointID) then return end
        local team = spGetUnitTeam(checkpointID)
        if economy.Side(team) ~= 'antagon' or not policy.restrictions[economy.Restriction(team)] then return end
        local hp, _, stun, _, built = spGetUnitHealth(checkpointID)
        if hp and hp > 0 and (built or 0) >= 1 and (stun or 0) < hp
            and spGetUnitIsActive(checkpointID) then return team end
    end
    local function collectCargo(id, parent, remove, seen)
        if seen[id] or not alive(id) or not confiscatablePayloadDefs[spGetUnitDefID(id)]
            or spGetUnitTeam(id) ~= gaia or spGetUnitTransporter(id) ~= parent
            or spGetUnitRulesParam(id, 'checkpoint_confiscated') == 1 then return false end
        local _, _, _, _, built = spGetUnitHealth(id)
        if (built or 0) < 1 then return false end
        seen[id] = true
        local children = spGetUnitIsTransporting(id) or {}
        tableSort(children)
        for _, child in ipairs(children) do
            -- Do not destroy a cargo carrier with player units or non-cargo
            -- passengers inside. Baggage is removed with its enclosing load.
            if not collectCargo(child, id, remove, seen) then return false end
        end
        remove[#remove + 1] = id
        return true
    end
    function api.Take(truckID)
        -- Reduce the nearby population before faction, range or cargo queries.
        if not alive(truckID) or not civilianTruckDefs[spGetUnitDefID(truckID)]
            or spGetUnitTeam(truckID) ~= gaia then return 0 end
        local team = api.Active()
        if not team then return 0 end
        local distance = spGetUnitSeparation(checkpointID, truckID, true)
        if not distance or distance > range then return 0 end
        local payloads = spGetUnitIsTransporting(truckID) or {}
        tableSort(payloads)
        local count = 0
        for _, payloadID in ipairs(payloads) do
            local remove = {}
            if collectCargo(payloadID, truckID, remove, {}) then
                -- Claim the whole load before destruction callbacks run. The
                -- unit flag also prevents a second checkpoint/reload paying
                -- again while engine deletion is still pending.
                for _, id in ipairs(remove) do
                    spSetUnitRulesParam(id, 'checkpoint_confiscated', 1, {private=true})
                end
                for _, id in ipairs(remove) do spDestroyUnit(id, false, true) end
                count = count + 1
            end
        end
        if count > 0 then
            local material = count * policy.materialPerPayload
            spAddTeamResource(team, 'energy', material)
            spSetUnitRulesParam(truckID, 'checkpoint_cargo_confiscated', 1, {inlos=true})
            spSetUnitRulesParam(checkpointID, 'checkpoint_confiscated_payloads',
                (spGetUnitRulesParam(checkpointID, 'checkpoint_confiscated_payloads') or 0) + count, {allied=true})
            spSetUnitRulesParam(checkpointID, 'checkpoint_confiscated_material',
                (spGetUnitRulesParam(checkpointID, 'checkpoint_confiscated_material') or 0) + material, {allied=true})
        end
        return count
    end
    return api
end
