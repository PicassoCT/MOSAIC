-- Completed Protagon border checkpoints are the only successful ground exits
-- during anarchy. Protection is local; travelling refugees remain vulnerable.
local M = {}
function M.New(S, G, Game, defs, names, CMD, policy, walkers, trucks)
    local api, checkpoints, refugees, nextOrder, labels = {}, {}, {}, {}, {}
    local trips = {}
    local gaia = S.GetGaiaTeamID()
    local checkpoint = names.checkpoint.id
    local payload = names.truckpayloadrefugee.id
    local ignoredCargo = {}
    local factions = {protagon=true,antagon=false}
    if names.civilianloot then ignoredCargo[names.civilianloot.id]=true end
    local function alive(id) return id and S.ValidUnitID(id) and not S.GetUnitIsDead(id) end
    local function civilian(id)
        return alive(id) and S.GetUnitTeam(id)==gaia and not (G.DisguiseCivilianFor or {})[id]
    end
    local function protagon(team)
        if team==gaia then return false end
        local _,_,dead,_,side = S.GetTeamInfo(team,false)
        if dead then return false end
        local known = side and factions[side:lower()]
        if known~=nil then return known end
        local operative = names.operativeinvestigator
        return operative and (tonumber(S.GetTeamRulesParam(team,'startUnit'))==operative.id
            or #(S.GetTeamUnitsByDefs(team,operative.id) or {})>0)
    end
    function api.Active() return G.GlobalGameState=='anarchy' end
    local function validExit(id)
        if not checkpoints[id] or not alive(id) then return false end
        local team = S.GetUnitTeam(id)
        local _,_,_,_,built = S.GetUnitHealth(id)
        if not protagon(team) or (built or 0)<1 or not S.GetUnitIsActive(id) then return false end
        local x,y,z = S.GetUnitPosition(id)
        if not x or x<0 or z<0 or x>Game.mapSizeX or z>Game.mapSizeZ then return false end
        if math.min(x,z,Game.mapSizeX-x,Game.mapSizeZ-z)>policy.borderDistance then return false end
        return true,x,y,z,team
    end
    function api.IsExit(id)
        if not api.Active() then return false end
        return validExit(id)
    end
    function api.Track(id,defID)
        if defID==checkpoint then checkpoints[id]=true end
    end
    function api.Remove(id)
        if labels[id] and alive(id) then
            S.SetUnitTooltip(id,labels[id])
            S.SetUnitRulesParam(id,'evacuation_exit_active',0,{public=true})
        end
        trips[id]=nil
        labels[id]=nil
        checkpoints[id],refugees[id],nextOrder[id]=nil,nil,nil
    end
    function api.Register(id)
        if not civilian(id) then return false end
        local defID = S.GetUnitDefID(id)
        if not walkers[defID] and not trucks[defID] then return false end
        refugees[id]=true
        return true
    end
    local function closest(id,radius,excluded)
        local x,_,z = S.GetUnitPosition(id)
        if not x then return end
        local best,bestDistance,bestPoint
        for gate in pairs(checkpoints) do
            local valid,gx,gy,gz,team = api.IsExit(gate)
            if valid and gate~=excluded then
                local d=(x-gx)^2+(z-gz)^2
                if (not radius or d<=radius^2)
                    and (not bestDistance or d<bestDistance or (d==bestDistance and gate<best)) then
                    best,bestDistance,bestPoint=gate,d,{x=gx,y=gy,z=gz,team=team}
                end
            end
        end
        return best,bestPoint
    end
    local function passengers(root)
        local people,remove,seen=0,{},{}
        local function visit(id)
            if seen[id] or not civilian(id) then return false end
            seen[id]=true
            local defID = S.GetUnitDefID(id)
            if walkers[defID] or (id==root and trucks[defID]) then people=people+1
            elseif defID==payload then people=people+policy.refugeePayloadPeople
            elseif not ignoredCargo[defID] then return false end
            for _,child in ipairs(S.GetUnitIsTransporting(id) or {}) do
                if not visit(child) then return false end
            end
            remove[#remove+1]=id -- passengers first, carrier last
            return true
        end
        if visit(root) then return people,remove end
    end
    -- A launch suspends evacuation rewards, but leaves the passage safe.
    function api.InExitLane(id,x,z)
        if not api.Active() and G.GlobalGameState~='postlaunch' and G.GlobalGameState~='launchleak' then return false end
        if not x then
            local y
            x,y,z=S.GetUnitPosition(id)
        end
        if not x then return false end
        for gate in pairs(checkpoints) do
            local valid,gx,_,gz=validExit(gate)
            if valid then
                local side=math.min(gx,Game.mapSizeX-gx,gz,Game.mapSizeZ-gz)
                if side==gx or side==Game.mapSizeX-gx then
                    if math.abs(z-gz)<=160 and math.abs(x-gx)<=policy.borderDistance then return true end
                elseif math.abs(x-gx)<=160 and math.abs(z-gz)<=policy.borderDistance then return true end
            end
        end
        return false
    end
    function api.IsProtected(id)
        if not api.Active() or not alive(id) then return false end
        if api.IsExit(id) then return true end
        if not civilian(id) then return false end
        local defID=S.GetUnitDefID(id)
        if not walkers[defID] and not (trucks[defID] and refugees[id]) then return false end
        return passengers(id)~=nil and closest(id,policy.protectionRadius)~=nil
    end
    function api.TryEscape(id)
        if not api.Active() or not refugees[id] or not civilian(id) or S.GetUnitTransporter(id) then return false end
        local gate,point = closest(id,policy.arrivalRadius)
        if not gate then return false end
        local people,remove=passengers(id)
        if not people then return false end -- never erase a hidden agent or warhead cargo
        for _,unit in ipairs(remove) do refugees[unit],nextOrder[unit],trips[unit]=nil,nil,nil end
        -- Reclaimed removal is not a combat death and must not drop loot or bodies.
        for _,unit in ipairs(remove) do if alive(unit) then S.DestroyUnit(unit,false,true) end end
        S.AddTeamResource(point.team,'metal',people*policy.moneyPerPerson)
        local total=(S.GetTeamRulesParam(point.team,'evacuated_civilians') or 0)+people
        S.SetTeamRulesParam(point.team,'evacuated_civilians',total,{public=true})
        S.SetTeamRulesParam(point.team,'evacuation_income',
            (S.GetTeamRulesParam(point.team,'evacuation_income') or 0)+people*policy.moneyPerPerson,{public=true})
        return true
    end
    function api.Route(id,frame)
        if not api.Active() or not api.Register(id) or S.GetUnitTransporter(id) or not passengers(id) then
            trips[id]=nil
            return false
        end
        if api.TryEscape(id) then return true end
        local guards=G.RefugeeExitGuards
        if guards and walkers[S.GetUnitDefID(id)] then
            guards.RegisterWalker(id)
            if guards.ControlsMovement(id) or guards.TurningBack(id) then return true end
        end
        local recovery = G.CivilianTraffic and G.CivilianTraffic.Recovery
        local trip = trips[id]
        if recovery then
            if not trip or frame-trip.last > 150 then
                trip = {}
                trips[id] = trip
            end
            trip.last = frame
            local x,_,z = S.GetUnitPosition(id)
            if not x then return false end
            local action = recovery.Step(id,trip,frame,x,z,true)
            if action == "leaving" or action == "removed" then return true end
            if action == "reroute" then trip.avoid = trip.gate end
            if action then nextOrder[id] = nil end
        end
        local gate,point = closest(id,nil,trip and trip.avoid)
        if trip then
            if not gate and trip.avoid then
                trip.avoid = nil
                gate,point = closest(id)
            end
            trip.gate = gate
        end
        if not gate then return false end
        if G.RefugeeExitGuards then
            local distances={point.x,Game.mapSizeX-point.x,point.z,Game.mapSizeZ-point.z}
            local side=1
            for i=2,4 do if distances[i]<distances[side] then side=i end end
            G.RefugeeExitGuards.Register(id,side)
        end
        if frame >= (nextOrder[id] or 0) then
            nextOrder[id]=frame+policy.orderFrames
            S.GiveOrderToUnit(id,CMD.MOVE,{point.x,point.y,point.z},{})
        end
        return true
    end
    function api.Frame(frame)
        if frame%30~=0 then return end
        for id in pairs(checkpoints) do
            if not alive(id) then api.Remove(id)
            else
                local active=api.IsExit(id)
                S.SetUnitRulesParam(id,'evacuation_exit_active',active and 1 or 0,{public=true})
                if active and not labels[id] then
                    labels[id]=S.GetUnitTooltip(id) or 'Checkpoint'
                    S.SetUnitTooltip(id,'Evacuation exit — '..policy.moneyPerPerson..' money per rescued civilian')
                elseif not active and labels[id] then
                    S.SetUnitTooltip(id,labels[id]);labels[id]=nil
                end
            end
        end
        local ordered={}
        for id in pairs(refugees) do ordered[#ordered+1]=id end
        table.sort(ordered)
        for _,id in ipairs(ordered) do
            if not civilian(id) then api.Remove(id) else api.TryEscape(id) end
        end
        if not api.Active() then refugees,nextOrder,trips={},{},{} end
    end
    function api.Shutdown()
        for id in pairs(checkpoints) do api.Remove(id) end
        refugees,nextOrder,trips={},{},{}
    end
    return api
end
return M
