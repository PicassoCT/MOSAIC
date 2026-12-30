-- Destination dwell and bounded junction holds. The engine owns braking and
-- paths. This controller issues no movement orders: the existing travel loop
-- issues exactly the next leg when Step releases an arrival.
local defaults=VFS.Include("luarules/configs/civilian_traffic.lua")
local geometry=VFS.Include("luarules/gadgets/include/civilian_traffic_routes.lua")
return function(context)
    local S,G=Spring,GG
    local spGetUnitIsTransporting=S.GetUnitIsTransporting
    local spGetUnitRulesParam=S.GetUnitRulesParam
    local spGetUnitsInCylinder=S.GetUnitsInCylinder
    local spGetUnitDefID=S.GetUnitDefID
    local spGetUnitTransporter=S.GetUnitTransporter
    local spGetUnitPosition=S.GetUnitPosition
    local config=context.config or defaults
    local gaia=S.GetGaiaTeamID()
    local records,holds,crossings,gates,gateNext={},{},{},{},{}
    local vehicleCount,parkedCount,nextDeparture=0,0,0
    local network,junctions=nil,{}
    local service={}
    local public={inlos=true}
    local function alive(id)
        return type(id)=="number" and S.ValidUnitID(id) and not S.GetUnitIsDead(id)
    end
    local function publish(id,state,untilFrame)
        if not alive(id) then return end
        S.SetUnitRulesParam(id,"traffic_activity",state,public)
        S.SetUnitRulesParam(id,"traffic_activity_until",untilFrame or 0,public)
    end
    local function radius(id) return S.GetUnitRadius(id) or 32 end
    local function releaseHold(id)
        local h=holds[id]
        if h and not h.junction then parkedCount=parkedCount-1 end
        holds[id]=nil
        if h then publish(id,"driving",0) end
    end
    function service:Register(id,defID)
        if not context.types[defID] or records[id] then return end
        records[id]={trip=0};vehicleCount=vehicleCount+1
    end
    function service:Cancel(id,avoidUntil)
        releaseHold(id)
        local crossing=crossings[id]
        if crossing then
            if gates[crossing.junction.id]==id then gates[crossing.junction.id]=nil end
            crossings[id]=nil
        end
        local r=records[id]
        if r then
            if r.queuedGoal then r.queuedGoal=nil;publish(id,"driving",0) end
            r.avoidUntil=math.max(r.avoidUntil or 0,avoidUntil or 0)
        end
    end
    function service:Remove(id)
        self:Cancel(id)
        if records[id] then records[id]=nil;vehicleCount=vehicleCount-1 end
    end
    function service:IsHolding(id) return holds[id]~=nil end
    function service:PrepareRoute(id,route)
        self:Register(id,spGetUnitDefID(id))
        self:Cancel(id)
        local r=records[id]
        if not r then return route end
        r.trip=r.trip+1;r.seenGoal=nil
        if G.CityRoadNetworkFrozen and G.CityRoadNetwork~=network then
            network=G.CityRoadNetwork
            junctions=network and geometry.junctions(network,config) or {}
        end
        return geometry.decorate(route,junctions,config,radius(id),function(p)
            return p.y>=0 and S.TestMoveOrder(spGetUnitDefID(id),p.x,p.y,p.z)
        end,S.GetGroundHeight)
    end
    local function externallyOwned(id,pack,frame)
        local state=(G.CivilianUnitInternalLogicActive or {})[id]
        state=type(state)=="table" and state.state or state
        return not alive(id) or S.GetUnitTeam(id)~=gaia or spGetUnitTransporter(id)
            or (G.CityParade and G.CityParade:OwnsUnit(id))
            or (G.CivilianGatherings and G.CivilianGatherings:OwnsUnit(id))
            or (G.DisguiseCivilianFor or {})[id] or (G.AerosolAffectedCivilians or {})[id]
            or state==context.gameConfig.civilians.activityStates.started
            or G.GlobalGameState~=context.gameConfig.game.states.normal
            or pack.boolRefugee or pack.boolTraumatized
            or frame<(records[id].avoidUntil or 0)
    end
    local meals=config.meals
    local day=context.gameConfig.game.dayLengthFrames
    local function vendorBody(id)
        for _,body in ipairs(spGetUnitIsTransporting(id) or {}) do
            if spGetUnitRulesParam(body,"vehicle_meal_vendor")==1 then return body end
        end
    end

    -- The end frame also identifies this particular meal, including the day.
    -- No payload or crowd queries for ordinary traffic or between meals.
    local function mealWindow(id,defID,frame)
        local r=records[id]
        if not r or not context.freight[defID] or not day or not meals
            or frame<(r.avoidUntil or 0) or G.GlobalGameState~=context.gameConfig.game.states.normal then return end
        local now=(frame+day/2)%day
        local hour=now*24/day
        for _,window in ipairs(meals.windows) do
            if hour>=window[1] and hour<window[2] then
                local deadline=frame-now+window[2]*day/24
                if deadline~=r.lastMeal and deadline-frame>=meals.min then
                    local body=vendorBody(id)
                    if body then return deadline,body end
                end
                return
            end
        end
    end

    local function crowdScore(house,x,z)
        if G.CityAreaState and G.CityAreaState:IsDangerous(x,z) then return 0 end
        local count,workers=0,0
        local people=G.CivilianLife and G.CivilianLife.people
        for _,person in ipairs(spGetUnitsInCylinder(x,z,meals.radius,gaia) or {}) do
            if context.walkers[spGetUnitDefID(person)] and not spGetUnitTransporter(person)
                and not (G.DisguiseCivilianFor and G.DisguiseCivilianFor[person])
                and not (G.AerosolAffectedCivilians and G.AerosolAffectedCivilians[person]) then
                count=count+1
                if people and people[person] and people[person].work==house then workers=workers+1 end
            end
        end
        if count<meals.officeCrowd then return 0 end
        -- Mixed-use blocks can be workplaces even without an office facade.
        if workers>=meals.coworkers or spGetUnitRulesParam(house,"civilian_office")==1 then
            return count+meals.crowd
        end
        return count>=meals.crowd and count or 0
    end

    -- Prefer busy workplaces among existing destinations. Sample a bounded
    -- slice starting at the normal random choice, then recheck at the curb.
    function service:MealTarget(id,defID,candidates,choice,frame)
        if #candidates<2 or not mealWindow(id,defID,frame) then return end
        local best,score=nil,0
        for offset=0,math.min(meals.sampleSize,#candidates)-1 do
            local house=candidates[(choice-1+offset)%#candidates+1]
            local x,_,z=spGetUnitPosition(house)
            local value=x and crowdScore(house,x,z) or 0
            if value>score then best,score=house,value end
        end
        return best
    end

    local function clearAt(id,x,z,range,mealHouse)
        local bodyClearance=mealHouse and radius(id)+12
        for _,other in ipairs(spGetUnitsInCylinder(x,z,range) or {}) do
            -- Route curbs already sit outside their host's footprint. Leave
            -- the truck's body clear, but allow customers along the sidewalk.
            if other~=id and other~=mealHouse and alive(other) and not spGetUnitTransporter(other) then
                local defID=spGetUnitDefID(other)
                local def=UnitDefs[defID]
                if mealHouse and context.walkers[defID] then
                    local ox,_,oz=spGetUnitPosition(other)
                    if ox and (ox-x)^2+(oz-z)^2<bodyClearance^2 then return false end
                elseif def and (def.isImmobile or def.canMove or context.types[defID]) then
                    return false
                end
            end
        end
        return true
    end
    local function profile(id)
        local kind=spGetUnitRulesParam(id,"vehicle_profile")
        if not config.profiles[kind] then
            local defID=spGetUnitDefID(id)
            if context.motorcycles[defID] then kind="motorcycle"
            elseif context.freight[defID] then kind="rigid"
            else kind="car" end
        end
        return config.profiles[kind]
    end
    function service:IsFreightDelivery(id, pack, frame)
        return records[id] and profile(id).freight == true and not externallyOwned(id, pack, frame)
    end
    local function parkingAvailable(id,goal,mealHouse)
        local limit=math.min(config.maxParked,math.max(1,math.floor(vehicleCount*config.maxParkedFraction)))
        if parkedCount>=limit then return false end
        local clearance=config.parkingClearance+radius(id)
        for other,h in pairs(holds) do
            if not h.junction then
                local dx,dz=goal.x-h.goal.x,goal.z-h.goal.z
                if dx*dx+dz*dz<(clearance+radius(other))^2 then return false end
            end
        end
        return clearAt(id,goal.x,goal.z,clearance,mealHouse)
    end
    local function eligibleDestination(id,goal,frame)
        return goal.trafficDestination and alive(goal.trafficDestination)
            and not (G.CityAreaState and G.CityAreaState:IsDangerous(goal.x,goal.z))
    end
    local function newHold(id,pack,goal,frame)
        local r=records[id]
        if r.seenGoal==goal then return end
        r.seenGoal=goal
        local j=goal.trafficJunction
        local p,seed,duration,deadline,body
        if not j then
            if not eligibleDestination(id,goal,frame) then return end
            p=profile(id)
            seed=geometry.hash(id..":"..r.trip..":"..pack.goalIndex)
            deadline,body=mealWindow(id,pack.mydefID,frame)
            if deadline and crowdScore(goal.trafficDestination,goal.x,goal.z)==0 then deadline,body=nil,nil end
            if not deadline and seed%100>=p.chance then return end
            if not parkingAvailable(id,goal,deadline and goal.trafficDestination) then return end
            local low,high=p.min,p.max
            if deadline then
                low,high=meals.min,meals.max
            elseif p.freight then
                low=context.gameConfig.civilians.traffic.truckBreakMinSeconds*30
                high=context.gameConfig.civilians.traffic.truckBreakMaxSeconds*30
            end
            duration=low+math.floor(seed/100)%(high-low+1)
        end
        local h={goal=goal,route=pack.goalList,index=pack.goalIndex,junction=j,
            profile=p,duration=duration,phase="approaching",started=frame,
            pack=pack,mealEnd=deadline,body=body}
        holds[id]=h
        if not j then parkedCount=parkedCount+1 end
        publish(id,"approaching",0)
        return h
    end
    local function crossingClear(id,h,frame)
        local j=h.junction
        if gates[j.id] or frame<(gateNext[j.id] or 0) then return false end
        -- Oldest arrived vehicle wins, independent of EventStream order.
        for other,waiting in pairs(holds) do
            if other~=id and waiting.junction and waiting.junction.id==j.id and waiting.phase~="approaching"
                and (waiting.arrived<h.arrived or (waiting.arrived==h.arrived and other<id)) then return false end
        end
        local exit=h.goal.trafficExit
        return clearAt(id,j.x,j.z,config.junctionRadius+radius(id))
            and clearAt(id,exit.x,exit.z,config.exitClearance+radius(id))
    end
    local function waitingBehindHold(id,goal,x,z)
        if not goal.trafficJunction then return false end
        local exit=goal.trafficExit
        local dx,dz=exit.x-goal.x,exit.z-goal.z
        local length=math.sqrt(dx*dx+dz*dz);dx,dz=dx/length,dz/length
        local behind=(goal.x-x)*dx+(goal.z-z)*dz
        local across=math.abs((goal.x-x)*dz-(goal.z-z)*dx)
        if behind<=0 or behind>config.queueDistance or across>radius(id)+32 then return false end
        if gates[goal.trafficJunction.id] then return true end
        for other,h in pairs(holds) do
            if other~=id and h.junction and h.junction.id==goal.trafficJunction.id then
                local ox,_,oz=spGetUnitPosition(other)
                if ox then
                    local ahead=(ox-x)*dx+(oz-z)*dz
                    local lateral=math.abs((ox-x)*dz-(oz-z)*dx)
                    if ahead>0 and lateral<radius(id)+radius(other)+16 then return true end
                end
            end
        end
        return false
    end
    function service:Step(id,pack,frame)
        local r=records[id]
        if not r then return false end
        if externallyOwned(id,pack,frame) then self:Cancel(id);return false end
        local goal=pack.goalList and pack.goalList[pack.goalIndex]
        local h=holds[id]
        if h and (h.route~=pack.goalList or h.index~=pack.goalIndex) then self:Cancel(id);h=nil end
        if not goal then return false end
        local x,_,z=spGetUnitPosition(id)
        if not x then self:Remove(id);return false end
        if G.CityAreaState and G.CityAreaState:IsDangerous(x,z) then
            self:Cancel(id,frame+30*30);return false
        end
        local dx,dz=x-goal.x,z-goal.z
        local distanceSq=dx*dx+dz*dz
        if not h and distanceSq>=config.arrivalRadius^2 and waitingBehindHold(id,goal,x,z) then
            if r.queuedGoal~=goal then r.queuedGoal=goal;publish(id,"queued",0) end
            pack.stuckCounter=0;pack.currPos={x=x,y=S.GetGroundHeight(x,z),z=z}
            return true,frame+config.pollFrames
        end
        if r.queuedGoal then r.queuedGoal=nil;publish(id,"driving",0) end
        if not h and distanceSq<config.arrivalRadius^2 then h=newHold(id,pack,goal,frame) end
        if not h then return false end
        if not h.junction and not eligibleDestination(id,goal,frame) then self:Cancel(id);return false end
        if h.mealEnd and (frame>=h.mealEnd or not alive(h.body) or spGetUnitTransporter(h.body)~=id
            or spGetUnitRulesParam(h.body,"vehicle_meal_vendor")~=1) then
            self:Cancel(id);return false
        end
        local command=S.GetUnitCurrentCommand(id)
        local vx,vy,vz=S.GetUnitVelocity(id)
        local stopped=vx and vx*vx+vy*vy+vz*vz<=config.stoppedSpeed^2
        if h.phase=="approaching" then
            -- Do not stop/reissue a still-active move. Let its native goal
            -- completion and braking determine when the activity can begin.
            if frame-h.started>config.approachTimeout or distanceSq>(config.arrivalRadius*2)^2 then
                self:Cancel(id);return false
            end
            if command~=nil and command~=CMD.MOVE then self:Cancel(id);return false end
            if command==nil and stopped and distanceSq<config.arrivalRadius^2 then
                h.arrived=frame
                h.untilFrame=frame+(h.junction and config.junctionStopFrames or h.duration)
                if h.mealEnd then
                    if h.mealEnd-frame<meals.min or crowdScore(goal.trafficDestination,x,z)==0 then
                        self:Cancel(id);return false
                    end
                    r.lastMeal=h.mealEnd
                    h.untilFrame=math.min(h.untilFrame,h.mealEnd)
                    h.phase="serving"
                else
                    h.phase=h.junction and "intersection" or h.profile.activity
                end
                publish(id,h.phase,h.untilFrame)
            end
        else
            -- A new order, displacement, or external movement relinquishes
            -- this activity; never erase another system's command queue.
            if command~=nil or not stopped or distanceSq>(config.arrivalRadius*2)^2 then
                self:Cancel(id);return false
            end
            if h.profile and h.profile.freight and h.phase=="unloading"
                and frame>=h.arrived+math.floor(h.duration/2) then
                h.phase="loading";publish(id,h.phase,h.untilFrame)
            end
            if frame>=h.untilFrame and frame>=nextDeparture
                and (not h.junction or crossingClear(id,h,frame)) then
                nextDeparture=frame+config.departureSpacing
                if h.junction then
                    local exit=h.goal.trafficExit
                    local ex,ez=exit.x-goal.x,exit.z-goal.z
                    local length=math.sqrt(ex*ex+ez*ez)
                    crossings[id]={junction=h.junction,dx=ex/length,dz=ez/length,started=frame}
                    gates[h.junction.id]=id
                    gateNext[h.junction.id]=frame+config.junctionHeadway
                end
                releaseHold(id)
                pack.stuckCounter=0;pack.currPos={x=x,y=S.GetGroundHeight(x,z),z=z}
                return false
            end
        end
        pack.stuckCounter=0;pack.currPos={x=x,y=S.GetGroundHeight(x,z),z=z}
        return true,frame+config.pollFrames
    end
    function service:Frame(frame)
        if frame%config.pollFrames~=0 then return end
        -- Only active reservations need housekeeping. Native lifecycle
        -- callbacks maintain the vehicle census without scanning moving cars.
        local ids={}
        for id in pairs(holds) do ids[#ids+1]=id end
        for id in pairs(crossings) do if not holds[id] then ids[#ids+1]=id end end
        table.sort(ids)
        for _,id in ipairs(ids) do
            if not alive(id) or S.GetUnitTeam(id)~=gaia then self:Remove(id)
            else
                local h=holds[id]
                if h and externallyOwned(id,h.pack,frame) then self:Cancel(id) end
                local c=crossings[id]
                if c then
                    local x,_,z=spGetUnitPosition(id)
                    local j=c.junction
                    if (x-j.x)*c.dx+(z-j.z)*c.dz>config.junctionRadius+radius(id)
                        or (frame-c.started>config.crossingTimeout and clearAt(id,j.x,j.z,config.junctionRadius)) then
                        if gates[j.id]==id then gates[j.id]=nil end
                        crossings[id]=nil
                    end
                end
            end
        end
    end
    function service:Shutdown()
        local ids={};for id in pairs(records) do ids[#ids+1]=id end
        for _,id in ipairs(ids) do self:Remove(id) end
    end
    return service
end
