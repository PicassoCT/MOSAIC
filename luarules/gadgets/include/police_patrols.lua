-- Routine neighbourhood visits own a separate, bounded pool from dispatch.
local M = {}
function M.New(config, officers, position, move, trafficTypes)
    local cfg = config.police.patrol
    if not cfg then return {Update=function()end, Shutdown=function()end} end
    local spCreateUnit, spDestroyUnit = Spring.CreateUnit, Spring.DestroyUnit
    local spGetUnitTeam, spGetUnitRadius = Spring.GetUnitTeam, Spring.GetUnitRadius
    local spGetGroundHeight, spTestMoveOrder = Spring.GetGroundHeight, Spring.TestMoveOrder
    local spGiveOrderToUnit, spSetUnitRulesParam = Spring.GiveOrderToUnit, Spring.SetUnitRulesParam
    local spGetUnitsInCylinder, spGetUnitVelocity = Spring.GetUnitsInCylinder, Spring.GetUnitVelocity
    local spGetUnitTransporter = Spring.GetUnitTransporter
    local gaia = Spring.GetGaiaTeamID()
    local carDef, footDef = UnitDefNames.policetruck.id, UnitDefNames.riotpolice.id
    local groups = GG.PoliceRoutineGroups or {}
    local members = GG.PoliceRoutinePatrol or {}
    GG.PoliceRoutineGroups, GG.PoliceRoutinePatrol = groups, members
    local nextVisit, cursor = cfg.firstVisitFrames, 0
    local function close(p,q,range)
        return p and q and (p.x-q.x)^2+(p.z-q.z)^2 <= range*range
    end
    local function usable(def,x,z)
        if x<32 or z<32 or x>Game.mapSizeX-32 or z>Game.mapSizeZ-32 then return false end
        local y=spGetGroundHeight(x,z)
        return y>=0 and spTestMoveOrder(def,x,y,z)
    end
    local function mark(id)
        members[id]=true
        if officers[id] then officers[id].patrol=true end
        spSetUnitRulesParam(id,"police_routine_patrol",1,{inlos=true})
        spGiveOrderToUnit(id,CMD.FIRE_STATE,{1},{}) -- self-defence, no civilian hunting
        spGiveOrderToUnit(id,CMD.MOVE_STATE,{0},{})
    end
    local function release(id)
        members[id]=nil
        if officers[id] then
            officers[id].patrol=nil
            officers[id].expires=Spring.GetGameFrame()+config.police.dispatch.durationFrames
        end
        if position(id) then spSetUnitRulesParam(id,"police_routine_patrol",0,{inlos=true}) end
    end
    local function spawn(name,p)
        -- Both gadget UnitCreated and unit-script Create can run inside CreateUnit.
        GG.PoliceRoutineSpawn=true
        local id=spCreateUnit(name,p.x,spGetGroundHeight(p.x,p.z),p.z,0,gaia)
        GG.PoliceRoutineSpawn=nil
        if id then mark(id) end
        return id
    end
    local function routeFor(id)
        local b=position(id)
        if not b then return end
        local r=(spGetUnitRadius(id) or 100)+55
        local route={}
        -- An octagonal pavement circuit around one generated city block.
        local corners={{-1,-1},{0,-1},{1,-1},{1,0},{1,1},{0,1},{-1,1},{-1,0}}
        for i,c in ipairs(corners) do
            local p={x=b.x+c[1]*r,z=b.z+c[2]*r}
            if not usable(footDef,p.x,p.z) then return end
            route[i]=p
        end
        for i,p in ipairs(route) do
            local q=route[i%#route+1]
            local steps=math.ceil(r/48)
            for j=1,steps do
                local t=j/steps
                if not usable(footDef,p.x+(q.x-p.x)*t,p.z+(q.z-p.z)*t) then return end
            end
        end
        if not usable(carDef,route[1].x,route[1].z) or not usable(carDef,route[2].x,route[2].z) then return end
        -- Door exits are checked separately; never create officers inside the car.
        for _,offset in ipairs({-32,32}) do
            if not usable(footDef,route[1].x+offset,route[1].z-30) then return end
        end
        return route
    end
    local function chooseRoute()
        local ids={}
        for id in pairs(GG.BuildingTable or {}) do ids[#ids+1]=id end
        table.sort(ids)
        -- Stagger visits across the city; reject water and obstructed circuits.
        for step=1,#ids do
            cursor=cursor%#ids+1
            local id=ids[cursor]
            local occupied=false
            for _,g in pairs(groups) do if g.building==id then occupied=true;break end end
            if not occupied then
                local route=routeFor(id)
                if route then return id,route end
            end
        end
    end
    local function orderLeg(id,p,frame,g)
        move(id,p)
        g.deadline=frame+cfg.legTimeoutFrames
    end
    local function returnToCar(g,frame)
        g.phase="returning"
        g.deadline=frame+cfg.legTimeoutFrames
        local p=position(g.car)
        if p then
            for id in pairs(g.walkers) do
                if position(id) and not GG.PoliceBribes[id] then move(id,p) end
            end
        end
    end
    local function finish(g)
        -- Survivors keep their lives and any bribe/incident orders when a patrol
        -- is interrupted. Only officers that actually reach the car board it.
        for id in pairs(g.walkers) do release(id) end
        release(g.car)
        groups[g.car]=nil
    end
    -- Each passing vehicle gets a single limit, shared across overlapping patrols.
    -- Keep its registration until it leaves so a queue cannot restart its timer.
    local control, passes = cfg.trafficControl, {}
    local function ordinaryTraffic(id,record)
        return record and trafficTypes[record.defID] and not record.stranded and not record.retryFrame
            and not (GG.DisguiseCivilianFor and GG.DisguiseCivilianFor[id])
            and not (GG.AerosolAffectedCivilians and GG.AerosolAffectedCivilians[id])
            and not (GG.CityParade and GG.CityParade:OwnsUnit(id))
            and not (GG.CivilianGatherings and GG.CivilianGatherings:OwnsUnit(id))
            and not spGetUnitTransporter(id)
    end
    local function slowTraffic(p,frame)
        local vehicles, traffic = GG.CivilianVehicles, GG.CivilianTable
        if not vehicles or not traffic then return end
        for _,id in ipairs(spGetUnitsInCylinder(p.x,p.z,control.radius,gaia) or {}) do
            local record, pass = traffic[id], passes[id]
            if pass and pass.record == record then
                pass.lastSeen = frame
            elseif ordinaryTraffic(id,record) and not vehicles.HasPoliceSpeed(id) then
                local vx,_,vz = spGetUnitVelocity(id)
                if vx and vx*vx+vz*vz > 0.01 and vehicles.SetPoliceSpeed(id,record,control.speedFactor) then
                    passes[id] = {record=record, lastSeen=frame, expires=frame+control.durationFrames}
                end
            end
        end
    end
    local function releaseTraffic(frame,peaceful)
        local vehicles, traffic = GG.CivilianVehicles, GG.CivilianTable
        for id,pass in pairs(passes) do
            local record = traffic and traffic[id]
            if not peaceful or not vehicles or record ~= pass.record or not ordinaryTraffic(id,record) then
                if vehicles and pass.expires then vehicles.SetPoliceSpeed(id,pass.record,nil) end
                passes[id] = nil
            elseif pass.expires and frame >= pass.expires then
                vehicles.SetPoliceSpeed(id,pass.record,nil)
                pass.expires = nil
            elseif not pass.expires and frame-pass.lastSeen > 30 then
                passes[id] = nil
            end
        end
    end
    local api={}
    -- Reassign only a car with its crew aboard. Never strand a foot patrol.
    function api.Available(id)
        return groups[id] and not next(groups[id].walkers)
    end
    function api.Reassign(id)
        if api.Available(id) then finish(groups[id]) end
    end
    function api.Shutdown()
        releaseTraffic(0,false)
    end
    function api.Update(frame)
        local peaceful=GG.GlobalGameState==config.game.states.normal
        local count=0
        local carIDs={}
        for id in pairs(groups) do carIDs[#carIDs+1]=id end
        table.sort(carIDs)
        for _,car in ipairs(carIDs) do
            local g=groups[car]
            local p=position(car)
            count=count+1
            if not p or spGetUnitTeam(car)~=gaia then
                finish(g)
            elseif not peaceful or GG.PoliceBribes[car] then
                if g.phase~="returning" then returnToCar(g,frame) end
            end
            if groups[car] then
                if g.phase=="arriving" then
                    if close(p,g.route[1],35) then
                        spGiveOrderToUnit(car,CMD.STOP,{}, {})
                        g.phase="walking"
                        g.deadline=frame+cfg.legTimeoutFrames
                        for n=1,2 do
                            local offset=n==1 and -32 or 32
                            local id=spawn("riotpolice",{x=p.x+offset,z=p.z-30})
                            if id then
                                g.walkers[id]={leg=2,nextOrder=frame+90,deadline=g.deadline}
                                move(id,g.route[2])
                            end
                        end
                    elseif frame>=g.deadline then finish(g) end
                elseif g.phase=="walking" then
                    local complete=true
                    for id,w in pairs(g.walkers) do
                        local q=position(id)
                        if not q or spGetUnitTeam(id)~=gaia then release(id);g.walkers[id]=nil
                        elseif GG.PoliceBribes[id] then
                            complete=false -- bribery temporarily owns this officer
                        elseif w.leg<=#g.route then
                            complete=false
                            if close(q,g.route[w.leg],45) then
                                w.leg=w.leg+1;w.nextOrder=0;w.deadline=frame+cfg.legTimeoutFrames
                            elseif frame>=w.deadline then returnToCar(g,frame);break end
                            if w.leg<=#g.route and frame>=w.nextOrder then
                                -- Slight separation between the two walkers.
                                move(id,g.route[w.leg]);w.nextOrder=frame+90
                            end
                        end
                    end
                    if complete or frame>=g.expires then
                        returnToCar(g,frame)
                    elseif control and frame%30==0 and next(g.walkers) then
                        slowTraffic(p,frame)
                    end
                elseif g.phase=="returning" then
                    for id in pairs(g.walkers) do
                        local q=position(id)
                        if not q then release(id);g.walkers[id]=nil
                        elseif spGetUnitTeam(id)~=gaia or GG.PoliceBribes[id] then
                            release(id);g.walkers[id]=nil
                        elseif close(q,p,65) then
                            -- Boarding removes the pedestrian representation, not a casualty.
                            GG.PoliceRoutineBoarding=id
                            spDestroyUnit(id,false,true)
                            GG.PoliceRoutineBoarding=nil
                            release(id);g.walkers[id]=nil
                        end
                    end
                    if not next(g.walkers) or frame>=g.deadline then
                        if peaceful and not GG.PoliceBribes[car] then
                            local building,route=chooseRoute()
                            if route then
                                for id in pairs(g.walkers) do release(id) end
                                g.walkers={};g.building=building;g.route=route;g.phase="arriving"
                                g.expires=frame+cfg.visitTimeoutFrames
                                orderLeg(car,route[1],frame,g)
                            else finish(g) end
                        else finish(g) end
                    end
                end
            end
        end
        if peaceful and count<cfg.maxPatrols and frame>=nextVisit then
            nextVisit=frame+cfg.intervalFrames
            local building,route=chooseRoute()
            if route then
                local car=spawn("policetruck",route[2])
                if car then
                    local g={car=car,building=building,route=route,walkers={},phase="arriving",
                        expires=frame+cfg.visitTimeoutFrames}
                    groups[car]=g;orderLeg(car,route[1],frame,g)
                end
            end
        end
        if control and frame%30==0 and next(passes) then releaseTraffic(frame,peaceful) end
    end
    return api
end
return M
