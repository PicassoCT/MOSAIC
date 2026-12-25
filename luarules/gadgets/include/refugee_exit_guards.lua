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
    warningSeconds = 4,
}

function M.New(Spring, Game, UnitDefs, UnitDefNames, CMD, getExit, isProtected, announce, disguised)
    local api = {}
    local gaia = Spring.GetGaiaTeamID()
    local ally = Spring.GetTeamAllyTeamID(gaia)
    local guardDefID = UnitDefNames[guardProfile.unitName].id
    local range = UnitDefs[guardDefID].maxWeaponRange * 0.9
    local refugees, guards, walkers, challenges = {}, {}, {}, {}
    local fps = Game.gameSpeed or 30
    local min, abs = math.min, math.abs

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
    function api.TurningBack(id)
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
        if depth>guardProfile.border or (isProtected and isProtected(id)) then return end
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

    function api.CanEngage(id)
        local state=challenges[id]
        if not state or not state.fire or guards[state.edge]~=state.guard or not eligible(id) then return false end
        local x,_,z=Spring.GetUnitPosition(id)
        local edge,depth=closedEdge(id,x,z)
        return edge==state.edge and depth<=state.depth+4 and inwardSpeed(id,edge)<=0.05
    end

    local function call(guard,id,frame,clip,line)
        if announce and frame>=(guard.nextCall or 0) then
            announce(guard.id,id,line,clip)
            guard.nextCall=frame+2*fps
        end
    end

    local function challenge(id,guard,edge,depth,frame,x,z)
        local state=challenges[id]
        if not state or state.guard~=guard or state.edge~=edge then
            state={guard=guard,edge=edge,depth=depth,start=frame}
            challenges[id]=state
            call(guard,id,frame,"closed","Border closed. Back to the city.")
            -- Stable individual reactions, without consuming synced random numbers.
            if walkers[id] and id%4~=0 then
                local tx,tz=x,z
                local inland=guardProfile.border+160
                if edge<=2 then tx=edge==1 and inland or Game.mapSizeX-inland
                else tz=edge==3 and inland or Game.mapSizeZ-inland end
                local ty=Spring.GetGroundHeight(tx,tz)
                if ty>=0 then
                    Spring.GiveOrderToUnit(id,CMD.MOVE,{tx,ty,tz},{})
                    state.turning=true
                end
            end
        end
        if inwardSpeed(id,edge)>0.05 or depth>state.depth+4 then
            if not state.retreat then call(guard,id,frame,"hold","Hold fire. They're turning.") end
            state.retreat,state.fire,state.turning=true,false,true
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
            if not state.fire then call(guard,id,frame,"fire","Still advancing. Open fire.") end
            state.fire,state.turning=true,false
        elseif age>=2*fps and not state.final then
            state.final=true
            call(guard,id,frame,"final","Final warning. Turn around.")
        end
        return state.fire
    end

    function api.Step(peacetime, streamExit, frame)
        if peacetime then api.StandDown(); return end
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
        for index = 1, 4 do
            if not active[index] then
                release(index)
            else
                local ex, ez = getExit(index)
                local group=groups[index]
                if group then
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
                for _,p in ipairs(group or {}) do
                    local d=ready and ((p.x-gx)^2+(p.z-gz)^2)
                    local los=d and d<=range*range and Spring.GetUnitLosState(p.id,ally)
                    if not los or not los.los then
                        challenges[p.id]=nil
                    elseif challenge(p.id,guard,index,p.depth,frame,p.x,p.z) and d<best then
                        target,best=p.id,d
                    end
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
