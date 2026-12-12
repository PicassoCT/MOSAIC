-- Only called by an existing travel, arrival or evacuation update. The owner
-- keeps the clock with its trip, so a reused unit ID cannot inherit a timeout.
local dynamics = VFS.Include("luarules/configs/civilian_vehicle_dynamics.lua")
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitIsTransporting = Spring.GetUnitIsTransporting
local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
local spDestroyUnit = Spring.DestroyUnit
local spGiveOrderToUnit = Spring.GiveOrderToUnit
local sort = table.sort

return function(context)
    local api, life, gaia = {}, context.life, Spring.GetGaiaTeamID()
    local policy = context.config.movement
    local vehicles, cargo = {}, {}
    for name in pairs(dynamics.models) do
        if UnitDefNames[name] then vehicles[UnitDefNames[name].id] = true end
    end
    for name in pairs(dynamics.payloadDefaults) do
        if UnitDefNames[name] then cargo[UnitDefNames[name].id] = true end
    end

    local function protected(id, evacuating)
        local state = GG.CivilianUnitInternalLogicActive and GG.CivilianUnitInternalLogicActive[id]
        local activity = type(state) == "table" and state.state or state
        return spGetUnitTeam(id) ~= gaia or life:IsProtected(id)
            or context.stopped[id]
            or (GG.DisguiseCivilianFor and GG.DisguiseCivilianFor[id])
            or (GG.AerosolAffectedCivilians and GG.AerosolAffectedCivilians[id])
            or (GG.CityParade and GG.CityParade:OwnsUnit(id))
            or (GG.CivilianGatherings and GG.CivilianGatherings:OwnsUnit(id))
            or (activity == context.config.activityStates.started
                and not (evacuating and type(state) == "table" and state.behaviour == "anarchy"))
    end

    -- Inspect the entire load before removing anything. An actual passenger,
    -- a disguise or any unknown cargo vetoes retirement of the whole vehicle.
    local function collectCargo(id, removal)
        for _, child in ipairs(spGetUnitIsTransporting(id) or {}) do
            if not cargo[spGetUnitDefID(child)] or spGetUnitTeam(child) ~= gaia
                or (GG.DisguiseCivilianFor and GG.DisguiseCivilianFor[child])
                or not collectCargo(child, removal) then return false end
        end
        removal[#removal+1] = id
        return true
    end

    local function nearer(a,b)
        return a.distance < b.distance or (a.distance == b.distance and a.id < b.id)
    end
    function api.Nearby(x,z,walking,frame)
        local candidates = {}
        for _, other in ipairs(spGetUnitsInCylinder(x,z,policy.shelterRadius,gaia)) do
            local house = context.houses[spGetUnitDefID(other)]
            if house or (walking and life:StoppedBus(other,frame)) then
                local ox,oy,oz = spGetUnitPosition(other)
                if ox then
                    candidates[#candidates+1] = {id=other, bus=not house, x=ox, y=oy, z=oz,
                        distance=(x-ox)^2+(z-oz)^2}
                end
            end
        end
        sort(candidates,nearer)
        return candidates
    end

    local function destination(id,defID,x,z,frame,boarding,excluded)
        local walking = context.walkers[defID]
        for _, candidate in ipairs(api.Nearby(x,z,walking and boarding,frame)) do
            if candidate.id ~= excluded and not spGetUnitIsDead(candidate.id)
                and not (GG.CityConstructionSites and GG.CityConstructionSites[candidate.id]) then
                if candidate.bus then return candidate end
                local point
                if walking then
                    point = life:ShelterPoint(id,candidate.id,x,z)
                else
                    point = context.curb(candidate.id,defID,id)
                end
                if point then
                    point.id = candidate.id
                    return point
                end
            end
        end
    end

    function api.NewDestination(id,defID,x,z,frame,excluded)
        return destination(id,defID,x,z,frame,false,excluded)
    end

    local function visible(x,y,z)
        local _,_,_,_,_,gaiaAlly = Spring.GetTeamInfo(gaia,false)
        for _, ally in ipairs(Spring.GetAllyTeamList()) do
            if ally ~= gaiaAlly and Spring.IsPosInLos(x,y,z,ally) then return true end
        end
        return false
    end

    local function retire(id,defID,state,frame,x,z)
        local goal = state.shelter
        if goal and (spGetUnitTeam(goal.id) ~= gaia or spGetUnitIsDead(goal.id) or
            (goal.bus and not life:StoppedBus(goal.id,frame)) or
            (not goal.bus and not context.houses[spGetUnitDefID(goal.id)])) then
            state.shelter, state.arrived, state.searchAfter, goal = nil, nil, nil, nil
        end
        if not goal and frame >= (state.searchAfter or 0) then
            goal = destination(id,defID,x,z,frame,true)
            state.shelter, state.searchAfter = goal, frame+90
            if goal then
                spGiveOrderToUnit(id,CMD.MOVE,{goal.x,goal.y,goal.z},{})
            end
        end
        local deadline = state.since + policy.shelterFrames + policy.shelterGraceFrames
        if goal and (x-goal.x)^2+(z-goal.z)^2 <= life.doorDistance^2 then
            state.arrived = state.arrived or frame
            if frame < state.arrived+15 and frame < deadline then return "leaving" end
        elseif frame < deadline then
            state.arrived = nil
            if goal then return "leaving" end
            local _,y = spGetUnitPosition(id)
            if visible(x,y,z) then return "leaving" end
        end
        local removal = {}
        if not collectCargo(id,removal) then return "protected" end
        for _, unit in ipairs(removal) do
            GG.DiedPeacefully[unit] = true
            spDestroyUnit(unit,false,true)
        end
        return "removed"
    end

    function api.Step(id,owner,frame,x,z,evacuating)
        local state = owner.stranded
        if not state then
            owner.stranded = {x=x,z=z,since=frame}
            return
        end
        if not state.leaving and (x-state.x)^2+(z-state.z)^2 >= policy.minProgressDistance^2 then
            state.x, state.z, state.since = x, z, frame
            state.retried, state.rerouted = nil, nil
            return
        end
        local elapsed = frame-state.since
        if elapsed < policy.retryFrames then return end
        local defID = spGetUnitDefID(id)
        if not (context.walkers[defID] or vehicles[defID]) or protected(id,evacuating) then
            owner.stranded = nil
            return
        end
        if elapsed >= policy.shelterFrames then
            if not state.leaving and not collectCargo(id,{}) then
                owner.stranded = nil
                return
            end
            state.leaving = true
            local action = retire(id,defID,state,frame,x,z)
            if action ~= "protected" then return action end
            owner.stranded = nil
        elseif elapsed >= policy.rerouteFrames and not state.rerouted then
            state.retried, state.rerouted = true, true
            return "reroute"
        elseif not state.retried then
            state.retried = true
            return "retry"
        end
    end
    return api
end
