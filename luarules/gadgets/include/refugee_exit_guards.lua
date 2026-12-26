-- Wartime checkpoints share Gaia with the civilians. Explicit user targets
-- allow the guards to engage refugees without changing any team alliances.
local M = {}
local guardProfile = {
    unitName = "ground_tank_day",
    inland = 240,
    clearance = 96,
    arrivalRadius = 48,
    border = 256,
    exitHalfWidth = 160,
    corner = 120,
    warningSeconds = 8,
    crowdSize = 5,
    crowdRadius = 160,
    crossingDepth = 48,
    incidentCooldown = 120,
}

-- Ground targets for the checkpoint cannon. No operatives, civilian traffic,
-- strategic structures or armsdealersmuggleroutpost, even when armed.
local borderMilitary = {
    "ground_tank_day", "ground_tank_night",
    "ground_walker_mg", "ground_walker_drone", "ground_walker_flame",
    "ground_truck_mg", "ground_truck_mortar", "ground_truck_rocket",
    "ground_truck_antiarmor", "ground_truck_ssied",
    "civilian_truck_mg", "civilian_truck_mortar", "civilian_truck_rocket", "civilian_truck_ssied",
    "ground_turret_mg", "ground_turret_mortar", "ground_turret_rocket",
    "ground_turret_sniper", "ground_turret_antiarmor", "ground_turret_ssied",
    "ground_turret_dronegrenade", "ground_turret_cm_airstrike", "ground_turret_cm_transport",
    "ground_turret_cm_antiarmor", "ground_turret_cm_airtransport",
}

function M.New(Spring, Game, UnitDefs, UnitDefNames, CMD, getExit, isProtected, announce, disguised, sprint, focus, faction)
    local api = {}
    local gaia = Spring.GetGaiaTeamID()
    local ally = Spring.GetTeamAllyTeamID(gaia)
    local guardDefID = UnitDefNames[guardProfile.unitName].id
    local range = UnitDefs[guardDefID].maxWeaponRange * 0.9
    local refugees, guards, walkers, challenges = {}, {}, {}, {}
    local incident, managed, nextIncident = nil, {}, 0
    local finishIncident, line
    local fps = Game.gameSpeed or 30
    local min, abs = math.min, math.abs

    local military = {}
    for _, name in ipairs(borderMilitary) do
        local def = UnitDefNames[name]
        if def then military[def.id] = true end
    end
    local getNearby, getDef = Spring.GetUnitsInCylinder, Spring.GetUnitDefID
    local getOwner, getLos = Spring.GetUnitTeam, Spring.GetUnitLosState
    local getPosition, cloaked = Spring.GetUnitPosition, Spring.GetUnitIsCloaked
    local transporter, dead = Spring.GetUnitTransporter, Spring.GetUnitIsDead

    local function hostile(id)
        if not military[getDef(id)] then return false end
        local team = getOwner(id)
        if not team or team == gaia or dead(id) or transporter(id) or cloaked(id)
            or faction(team) ~= "antagon" then return false end
        local los = getLos(id, ally)
        return los and los.los
    end

    local function nearestThreat(x,z)
        local nearby = getNearby(x,z,range)
        local target, best = nil, range * range
        for i = 1, #nearby do
            local id = nearby[i]
            if hostile(id) then
                local tx,_,tz = getPosition(id)
                if tx then
                    local d = (tx-x)^2 + (tz-z)^2
                    if d < best or (d == best and (not target or id < target)) then
                        target, best = id, d
                    end
                end
            end
        end
        return target
    end

    local function prepareWeapon(id)
        local original = Spring.GetUnitWeaponState(id, 1, "avoidFlags")
        local flags = original
        -- Engine Collision::NOFRIENDLIES (2) and NONEUTRALS (8). Otherwise
        -- the cannon's safety cone rejects the Gaia refugee itself. Retain
        -- the ordinary terrain and feature obstruction checks.
        for _, flag in ipairs({2, 8}) do
            if math.floor(flags / flag) % 2 == 0 then flags = flags + flag end
        end
        Spring.SetUnitWeaponState(id, 1, {avoidFlags = flags})
        return original
    end

    local function restoreWeapon(guard)
        if Spring.ValidUnitID(guard.id) and not Spring.GetUnitIsDead(guard.id) then
            Spring.SetUnitWeaponState(guard.id, 1, {avoidFlags = guard.originalAvoidFlags})
        end
    end

    local function ownedAlive(id)
        return id and Spring.ValidUnitID(id) and not Spring.GetUnitIsDead(id)
            and Spring.GetUnitTeam(id) == gaia
    end

    function api.Register(id, exitIndex)
        if id and exitIndex then refugees[id] = exitIndex end
    end
    function api.RegisterWalker(id)
        if id and ownedAlive(id) and not (disguised and disguised(id)) then walkers[id]=true end
    end
    function api.ControlsMovement(id)
        return managed[id]~=nil or (line and line.Owns(id))
    end
    function api.TurningBack(id)
        if managed[id] and managed[id].retreatUntil then return true end
        local state=challenges[id]
        return state and state.turning
    end
    function api.IsBorderGuarded()
        for _,guard in pairs(guards) do
            if ownedAlive(guard.id) then return true end
        end
        return false
    end
    function api.IsGuard(id)
        if not id then return false end
        for _,guard in pairs(guards) do if guard.id==id and ownedAlive(id) then return true end end
        return false
    end

    function api.UnitDestroyed(id)
        if line then line.Removed(id) end
        managed[id]=nil
        refugees[id], walkers[id], challenges[id] = nil,nil,nil
        for index = 1, 4 do
            if guards[index] and guards[index].id == id then guards[index] = nil end
        end
    end

    local function release(index)
        local guard = guards[index]
        guards[index] = nil
        if guard then restoreWeapon(guard) end
        if guard and ownedAlive(guard.id) then
            Spring.SetUnitTarget(guard.id, nil)
            Spring.DestroyUnit(guard.id, false, true)
        end
    end

    function api.StandDown()
        if line then line.Cancel() end
        if incident then finishIncident(nil) end
        if next(managed) then managed={} end
        for index = 1, 4 do release(index) end
        if next(refugees) or next(walkers) or next(challenges) then refugees,walkers,challenges = {},{},{} end
    end

    local function station(index, ex, ez)
        -- Search inland beside the exit, outside the refugees' 150-elmo
        -- arrival radius. Never spawn a ground guard in water or an obstacle.
        local margin = guardProfile.clearance
        for depth = guardProfile.inland, guardProfile.inland + 192, 96 do
            for side = -1, 1 do
                local x, z = ex, ez
                if index <= 2 then
                    x = ex + (index == 1 and depth or -depth)
                    z = ez + side * margin
                else
                    x = ex + side * margin
                    z = ez + (index == 3 and depth or -depth)
                end
                x = math.max(margin, math.min(Game.mapSizeX - margin, x))
                z = math.max(margin, math.min(Game.mapSizeZ - margin, z))
                local y = Spring.GetGroundHeight(x, z)
                if y >= 0 and Spring.TestMoveOrder(guardDefID, x, y, z, 0, 0, 0, true, true, false) then
                    return x, y, z
                end
            end
        end
    end

    local function eligible(id)
        return ownedAlive(id) and not (disguised and disguised(id))
            and not Spring.GetUnitTransporter(id) and not Spring.GetUnitIsCloaked(id)
    end

    -- Classify the actual position, never the assigned destination. Only the
    -- closed border strip can trigger a challenge. Exits win every overlap.
    local function closedEdge(id,x,z)
        if not x then return end
        local w,h=Game.mapSizeX,Game.mapSizeZ
        local depth=min(x,w-x,z,h-z)
        if depth>guardProfile.border or (isProtected and isProtected(id,x,z)) then return end
        if min(x,w-x)<=guardProfile.corner and min(z,h-z)<=guardProfile.corner then return 0 end
        local edge=depth==x and 1 or depth==w-x and 2 or depth==z and 3 or 4
        local ex,ez=getExit(edge)
        if abs(edge<=2 and z-ez or x-ex)<=guardProfile.exitHalfWidth then return end
        return edge,depth
    end

    -- Also check the impact, since a shell can arrive after a turn or hit a
    -- nearby person who was never warned.
    local function inwardSpeed(id,edge)
        local vx,_,vz=Spring.GetUnitVelocity(id)
        return vx and (edge==1 and vx or edge==2 and -vx or edge==3 and vz or -vz) or 0
    end

    function api.CanEngage(id,attacker)
        -- The evacuation damage filter also gates military hits.
        if faction and attacker then
            for _, guard in pairs(guards) do
                if guard.id == attacker and guard.threat then
                    return guard.threat == id and hostile(id)
                end
            end
        end
        if line and (line.Owns(id) or (line.guard and line.guard.id==attacker)) then
            return line.CanEngage(id,attacker)
        end
        local m,e=managed[id],incident
        if m then
            if not e or e.target~=id or guards[e.edge]~=e.guard or not eligible(id)
                or (attacker and e.guard.id~=attacker) then return false end
            local x,_,z=Spring.GetUnitPosition(id)
            local edge,depth=closedEdge(id,x,z)
            return edge==e.edge and depth>guardProfile.crossingDepth and depth<=m.depth-12 and inwardSpeed(id,edge)<=0.05
        end
        if e and attacker==e.guard.id then return false end
        local state=challenges[id]
        if not state or not state.fire or guards[state.edge]~=state.guard or not eligible(id) then return false end
        local x,_,z=Spring.GetUnitPosition(id)
        local edge,depth=closedEdge(id,x,z)
        return edge==state.edge and depth<=state.depth+4 and inwardSpeed(id,edge)<=0.05
    end

    local function call(guard,id,frame,clip,line)
        if announce and frame>=(guard.nextCall or 0) then
            announce(guard.id,id,line,clip)
            guard.nextCall=frame+guardProfile.warningSeconds*fps/2
        end
    end

    local function crossingGoal(p,edge)
        local tx,tz=p.x,p.z
        if edge<=2 then tx=edge==1 and 24 or Game.mapSizeX-24
        else tz=edge==3 and 24 or Game.mapSizeZ-24 end
        local ty=Spring.GetGroundHeight(tx,tz)
        if ty>=0 and closedEdge(p.id,tx,tz)==edge
            and Spring.TestMoveOrder(Spring.GetUnitDefID(p.id),tx,ty,tz,0,0,0,true,true,false) then
            return {tx,ty,tz}
        end
    end

    -- One citywide incident. Only use fresh contacts the patrol already sees.
    -- Unit IDs are sorted by Step, so ties and the local roll are reproducible.
    local function tryBreakaway(group,guard,edge,frame)
        if incident or (line and line.edge) or frame<nextIncident or frame<(guard.nextTrial or 0) or #group<guardProfile.crowdSize or frame<(guard.nextCall or 0) then return end
        local first
        for _,p in ipairs(group) do
            if p.visible and walkers[p.id] and not challenges[p.id] and not managed[p.id]
                and p.depth>=110 and (not first or p.depth<first.depth)
                and inwardSpeed(p.id,edge)<=0.05 and #(Spring.GetUnitIsTransporting(p.id) or {})==0 then
                first=p
            end
        end
        if not first then return end
        local crowd={}
        for _,p in ipairs(group) do
            if p.visible and walkers[p.id] and not challenges[p.id] and not managed[p.id]
                and p.depth>guardProfile.crossingDepth+12 and (p.x-first.x)^2+(p.z-first.z)^2<=guardProfile.crowdRadius^2 and inwardSpeed(p.id,edge)<=0.05
                and #(Spring.GetUnitIsTransporting(p.id) or {})==0 then
                crowd[#crowd+1]=p
            end
        end
        if #crowd<guardProfile.crowdSize then return end
        -- One chance per encounter, independent of other simulation RNG.
        guard.nextTrial=frame+30*fps
        if (first.id*31 + guard.id*17 + math.floor(frame/fps)*13)%5~=0 then return end
        -- Process the runner first so every witness reacts on the same tick.
        for i,p in ipairs(crowd) do
            if p==first then crowd[i],crowd[1]=crowd[1],p; break end
        end
        local goal=crossingGoal(first,edge)
        if not goal then return end
        nextIncident=frame+guardProfile.incidentCooldown*fps
        incident={guard=guard,edge=edge,start=frame,runner=first.id,goal=goal,
            crowd=crowd,deadline=frame+16*fps}
        for _,p in ipairs(crowd) do
            local cmd,_,_,x,y,z=Spring.GetUnitCurrentCommand(p.id)
            local m={depth=p.depth}
            if cmd==CMD.MOVE and z then m.resume={x,y,z} end
            managed[p.id]=m
            Spring.GiveOrderToUnit(p.id,CMD.STOP,{}, {})
        end
        call(guard,first.id,frame,"closed","Border closed. Back to the city.")
    end

    local function turnInland(id,edge,x,z,spread)
        local tx,tz=x,z
        local inland=guardProfile.border+160
        if edge<=2 then
            tx=edge==1 and inland or Game.mapSizeX-inland
            tz=z+spread
        else
            tz=edge==3 and inland or Game.mapSizeZ-inland
            tx=x+spread
        end
        local ty=Spring.GetGroundHeight(tx,tz)
        if ty<0 and spread~=0 then return turnInland(id,edge,x,z,0) end
        if ty<0 then return false end
        Spring.GiveOrderToUnit(id,CMD.MOVE,{tx,ty,tz},{})
        return true
    end

    function api.EnableSurrender(service,signal)
        if line then return end
        local function scatter(p,edge,frame)
            if walkers[p.id] and not managed[p.id] and turnInland(p.id,edge,p.x,p.z,(p.id%9-4)*16) then
                challenges[p.id]=nil
                managed[p.id]={retreatUntil=frame+15*fps}
            end
        end
        line=service.New(Spring,Game,CMD,eligible,closedEdge,scatter,signal)
    end

    -- Damage, not the fire order, is the cue. A missed shot, a disappearing
    -- contact or another attack must not fake a hit. Defer orders to Step.
    function api.GuardHit(id,attacker)
        if line then line.Hit(id,attacker) end
        if incident and incident.target==id and incident.guard.id==attacker then
            incident.hit,incident.target=true,nil
        end
    end

    local function releaseWalker(e,id,frame)
        local m=managed[id]
        if not m or m.retreatUntil then return end
        managed[id]=nil
        if not eligible(id) then return end
        if m.running and sprint then sprint(id,false) end
        local x,_,z=Spring.GetUnitPosition(id)
        if frame and closedEdge(id,x,z)==e.edge and (e.hit or m.running) then
            if turnInland(id,e.edge,x,z,(id%9-4)*16) then
                managed[id]={retreatUntil=frame+15*fps}
                return
            end
        end
        if frame and m.resume then Spring.GiveOrderToUnit(id,CMD.MOVE,m.resume,{})
        elseif m.running then Spring.GiveOrderToUnit(id,CMD.STOP,{}, {}) end
    end

    finishIncident=function(frame)
        local e=incident
        incident=nil
        for _,p in ipairs(e.crowd) do releaseWalker(e,p.id,frame) end
    end

    local function startRun(id,m,goal)
        m.running=true
        if sprint then sprint(id,true) end
        Spring.GiveOrderToUnit(id,CMD.MOVE,goal,{})
    end

    -- A real border crossing, not a miss, starts the rush. No checkpoint
    -- reward. Only the original witnesses get a chance to follow.
    local function updateBreakaway(frame,group)
        local e=incident
        if frame>=e.deadline then finishIncident(frame); return end
        for _,p in ipairs(group) do
            local m=managed[p.id]
            if m and not m.retreatUntil and p.visible then m.contact=p; m.frame=frame end
        end
        local age=frame-e.start
        local fireAt=guardProfile.warningSeconds*fps
        local remaining,best=0,nil
        e.target=nil
        for _,w in ipairs(e.crowd) do
            local id=w.id
            local m=managed[id]
            local p=m and m.frame==frame and m.contact
            if not p or inwardSpeed(id,e.edge)>0.05 or p.depth>m.depth+4
                or #(Spring.GetUnitIsTransporting(id) or {})~=0 then
                releaseWalker(e,id,frame)
                if id==e.runner and not e.rush then finishIncident(frame); return end
            elseif m.running and p.depth<=guardProfile.crossingDepth and p.depth<=m.depth-12 then
                managed[id],walkers[id],refugees[id]=nil,nil,nil
                Spring.DestroyUnit(id,false,true)
                if id==e.runner then
                    e.rush=true
                    e.deadline=frame+12*fps
                end
            else
                remaining=remaining+1
                if id==e.runner and not e.final and age>=fireAt/2 then
                    call(e.guard,id,frame,"final","Final warning. Turn around.")
                    e.final=true
                end
                if id==e.runner and not m.running and age>=fireAt-fps then
                    startRun(id,m,e.goal)
                elseif e.rush and not m.running then
                    local goal=crossingGoal(p,e.edge)
                    if goal then startRun(id,m,goal) else releaseWalker(e,id,frame) end
                end
                if m.running and age>=fireAt and p.depth<=m.depth-12 and (not best or p.depth<best) then
                    best,e.target=p.depth,id
                end
            end
        end
        if remaining==0 then finishIncident(frame); return end
        if e.target and not e.fired then
            call(e.guard,e.target,frame,"fire","Still advancing. Open fire.")
            e.fired=true
        end
        return e.target
    end

    local function challenge(id,guard,edge,depth,frame,x,z)
        local state=challenges[id]
        if not state or state.guard~=guard or state.edge~=edge then
            state={guard=guard,edge=edge,depth=depth,start=frame}
            challenges[id]=state
            call(guard,id,frame,"closed","Border closed. Back to the city.")
            -- Stable individual reactions, without consuming synced random numbers.
            if walkers[id] and id%4~=0 then
                state.turning=turnInland(id,edge,x,z,0)
            elseif walkers[id] then
                state.refused=true
            end
        end
        if inwardSpeed(id,edge)>0.05 or depth>state.depth+4 then
            if not state.retreat then call(guard,id,frame,"hold","Hold fire. They're turning.") end
            state.retreat,state.fire,state.turning=true,false,true
            state.refused,state.reported=nil,nil
            state.depth=depth
            return false
        end
        if state.retreat then
            if depth>=state.depth-4 then return false end
            state.retreat,state.start,state.final=false,frame,false
            call(guard,id,frame,"return","Turn back. Now.")
        end
        state.depth=min(state.depth,depth)
        local age=frame-state.start
        if age>=guardProfile.warningSeconds*fps then
            state.fire,state.turning=true,false
        elseif age>=guardProfile.warningSeconds*fps/2 and not state.final then
            state.final=true
            call(guard,id,frame,"final","Final warning. Turn around.")
        end
        return state.fire
    end

    function api.Step(peacetime, streamExit, frame)
        if peacetime then api.StandDown(); return end
        for id,m in pairs(managed) do
            if m.retreatUntil and (frame>=m.retreatUntil or not eligible(id)) then managed[id]=nil end
        end
        local active,groups,ordered = {[streamExit] = true},{},{}
        for id, index in pairs(refugees) do
            if ownedAlive(id) then
                active[index]=true
                if not walkers[id] then ordered[#ordered+1]=id end
            else refugees[id],challenges[id]=nil,nil end
        end
        for id in pairs(walkers) do ordered[#ordered+1]=id end
        table.sort(ordered)
        for _,id in ipairs(ordered) do
            local edge,depth,x,z,_
            if eligible(id) then
                x,_,z=Spring.GetUnitPosition(id)
                edge,depth=closedEdge(id,x,z)
            else
                walkers[id]=nil
            end
            if not edge or edge==0 then
                challenges[id]=nil
                if edge==0 and walkers[id] and #(Spring.GetUnitIsTransporting(id) or {})==0 then
                    walkers[id],refugees[id]=nil,nil
                    Spring.DestroyUnit(id,false,true)
                end
            else
                local group=groups[edge] or {}
                groups[edge],active[edge]=group,true
                group[#group+1]={id=id,x=x,z=z,depth=depth}
            end
        end
        if line and line.edge and (not groups[line.edge] or not ownedAlive(line.guard.id)) then line.Cancel() end
        if incident and (incident.hit or not groups[incident.edge] or not ownedAlive(incident.guard.id)) then
            finishIncident(frame)
        end
        for index = 1, 4 do
            if not active[index] then
                release(index)
            else
                local ex, ez = getExit(index)
                local group=groups[index]
                if line and line.edge==index then
                    ex,ez=line.guard.ex,line.guard.ez
                elseif incident and incident.edge==index then
                    ex,ez=incident.guard.ex,incident.guard.ez
                elseif group then
                    -- One patrol per edge. Stay at a stable station while the
                    -- crowd is in range instead of chasing individual walkers.
                    local prior=guards[index]
                    if index<=2 then ez=group[1].z else ex=group[1].x end
                    if prior and (prior.ex-ex)^2+(prior.ez-ez)^2<(range*.65)^2 then
                        ex,ez=prior.ex,prior.ez
                    end
                end
                local guard = guards[index]
                if guard and not ownedAlive(guard.id) then
                    restoreWeapon(guard)
                    guards[index], guard = nil, nil
                end
                if not guard or guard.ex ~= ex or guard.ez ~= ez then
                    local x, y, z = station(index, ex, ez)
                    if guard then Spring.SetUnitTarget(guard.id, nil) end
                    if x then
                        if not guard then
                            local id = Spring.CreateUnit(guardProfile.unitName, x, y, z, 0, gaia)
                            if id then
                                guard = {id = id, originalAvoidFlags = prepareWeapon(id)}
                                guards[index] = guard
                                Spring.SetUnitAlwaysVisible(id, true)
                                Spring.GiveOrderToUnit(id, CMD.MOVE_STATE, {0}, {})
                                Spring.GiveOrderToUnit(id, CMD.FIRE_STATE, {0}, {})
                            end
                        end
                        if guard then
                            guard.x, guard.y, guard.z, guard.ex, guard.ez = x, y, z, ex, ez
                            Spring.GiveOrderToUnit(guard.id, CMD.MOVE, {x, y, z}, {})
                        end
                    else
                        -- Retry on the next update if the exit has no usable shore.
                        if guard then Spring.GiveOrderToUnit(guard.id, CMD.STOP, {}, {}) end
                    end
                end
                local target,best=nil,range*range
                local gx,_,gz
                if guard then gx,_,gz=Spring.GetUnitPosition(guard.id) end
                local ready=gx and guard.ex==ex and guard.ez==ez
                    and (gx-guard.x)^2+(gz-guard.z)^2<=guardProfile.arrivalRadius^2
                local threat = gx and faction and nearestThreat(gx,gz)
                if guard and (guard.threat or threat) then
                    if threat and not guard.threat then
                        -- Cancel conflicting orders and restore the normal friendly-fire cone.
                        if line and line.edge == index then line.Cancel() end
                        if incident and incident.edge == index then finishIncident(frame) end
                        for id, state in pairs(challenges) do
                            if state.guard == guard then challenges[id] = nil end
                        end
                        restoreWeapon(guard)
                    elseif not threat then
                        guard.originalAvoidFlags = prepareWeapon(guard.id)
                    end
                    guard.threat = threat
                end
                if threat then
                    target = threat
                elseif group then
                    for _,p in ipairs(group) do
                        local d=ready and ((p.x-gx)^2+(p.z-gz)^2)
                        local los=d and d<=range*range and Spring.GetUnitLosState(p.id,ally)
                        if los and los.los then p.visible=d else challenges[p.id]=nil end
                    end
                    if line and line.edge==index then
                        target=line.Step(group,guard,frame)
                    else
                        if ready then tryBreakaway(group,guard,index,frame) end
                        if incident and incident.edge==index then
                            target=updateBreakaway(frame,group)
                        else
                            for _,p in ipairs(group) do
                                if p.visible and not managed[p.id]
                                    and challenge(p.id,guard,index,p.depth,frame,p.x,p.z) and p.visible<best then
                                    target,best=p.id,p.visible
                                end
                            end
                            if target and line and not incident and line.Try(group,guard,index,frame,challenges) then
                                target=nil
                            elseif target and not challenges[target].reported then
                                call(guard,target,frame,"fire","Still advancing. Open fire.")
                                challenges[target].reported=true
                            end
                        end
                    end
                end
                if guard and not threat and group and focus and not (line and line.edge==index) then
                    local subject=target
                    if not subject and incident and incident.edge==index then subject=incident.runner end
                    if not subject then
                        for _,p in ipairs(group) do
                            local state=challenges[p.id]
                            if (not ready or p.visible) and not managed[p.id]
                                and not (state and state.retreat) and inwardSpeed(p.id,index)<=0.05 then
                                subject=p.id; break
                            end
                        end
                    end
                    if subject then focus(guard.id,subject) end
                end
                if guard then
                    if target then Spring.SetUnitTarget(guard.id,target,false,true)
                    else Spring.SetUnitTarget(guard.id,nil) end
                end
            end
        end
    end

    return api
end

return M
