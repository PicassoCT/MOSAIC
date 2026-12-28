-- Operation Broken Arrow. Each public site gets one response, with no free
-- replacements for cars which are destroyed, diverted or bought off.
local M = {}
local sort = table.sort
local function sortedKeys(t)
    local keys={}
    for id in pairs(t) do keys[#keys+1]=id end
    sort(keys)
    return keys
end
local function distance(a,b)
    return (a.x-b.x)^2+(a.z-b.z)^2
end

function M.New(config,officers,position,move,patrols,scanner,canSee)
    local cfg=config.police.emergency
    local gaia,carDef = Spring.GetGaiaTeamID(),UnitDefNames.policetruck.id
    local factory,launcher = UnitDefNames.warheadfactory.id,UnitDefNames.launcher.id
    local labels={[factory]="warhead_lab",[launcher]="launcher_alert"}
    local starters={[UnitDefNames.operativepropagator.id]=true,[UnitDefNames.operativeinvestigator.id]=false}
    local getTeam,getDef = Spring.GetUnitTeam,Spring.GetUnitDefID
    local getFrame,order = Spring.GetGameFrame,Spring.GiveOrderToUnit
    local getInfo,getRule = Spring.GetTeamInfo,Spring.GetTeamRulesParam
    local getStates,create,height = Spring.GetUnitStates,Spring.CreateUnit,Spring.GetGroundHeight
    local roads=VFS.Include("luarules/gadgets/include/police_emergency_roads.lua").New(cfg,carDef,gaia,config.police.dispatch.minSpawnDistance)
    local seen,pending,cars,sides={},{},{},{}
    local api={}

    local function antagon(team)
        if not team or team==gaia then return false end
        if sides[team]==nil then
            local side=select(5,getInfo(team,false))
            side=type(side)=="string" and side:lower()
            if side=="antagon" or side=="protagon" then sides[team]=side=="antagon"
            else sides[team]=starters[tonumber(getRule(team,"startUnit"))] end
        end
        return sides[team]==true
    end

    local function report(site,p,kind)
        if not p or seen[site] or not antagon(getTeam(site)) then return end
        local frame=getFrame()
        seen[site]=true
        pending[site]={site=site,x=p.x,y=p.y,z=p.z,due=frame+config.police.dispatch.reportDelayFrames}
        scanner.Flush()
        scanner.Report(kind,p)
        scanner.Flush()
    end
    -- These entry points are called only by the public reveal paths. Neither
    -- private LOS nor knowing a construction order is cause for dispatch.
    function api.Site(id)
        if seen[id] then return end
        local kind=labels[getDef(id)]
        if kind then report(id,position(id),kind) end
    end
    function api.Payload(id)
        local team=getTeam(id)
        if not antagon(team) then return end
        for _,lab in ipairs(Spring.GetTeamUnitsByDefs(team,factory) or {}) do
            if Spring.GetUnitIsBuilding(lab)==id then
                -- Use the public payload fix. Never publish its hidden parent.
                report(lab,position(id),"warhead_sighting")
                return
            end
        end
    end

    function api.IsAssigned(id)
        return cars[id]~=nil
    end

    local function release(id,frame,removed)
        local car=cars[id]
        cars[id]=nil
        GG.PoliceInPursuit[id]=nil
        local state=officers[id]
        if state then
            state.emergency=nil
            state.expires=frame+config.police.dispatch.durationFrames
        end
        if removed or not position(id) or getTeam(id)~=gaia then return end
        if not GG.PoliceBribes[id] then order(id,CMD.STOP,{},{}) end
        order(id,CMD.MOVE_STATE,{car.moveState},{})
        order(id,CMD.FIRE_STATE,{car.fireState},{})
    end
    function api.Removed(id)
        if cars[id] then release(id,getFrame(),true) end
        if seen[id] then
            seen[id],pending[id]=nil,nil
            for _,car in pairs(cars) do
                if car.site==id then car.cancelled=true end
            end
        end
    end

    local function hold(id,car,p,frame)
        -- A late obstruction at the perimeter is a defensible post. A traffic
        -- jam across town is not a reason to grant special firing rules.
        if distance(p,car.fix)>(cfg.blockedRange+cfg.arrival)^2 then
            release(id,frame)
            return
        end
        order(id,CMD.STOP,{},{})
        car.post=p
        order(id,CMD.FIRE_STATE,{2},{})
    end

    -- The operation only protects Protagon against the responding cars.
    -- Restrict fire to visible enemies near their post, even for queued shots.
    function api.Target(car,target)
        if not car.post or car.cancelled or car.diverted or GG.PoliceBribes[car.car] then return false end
        return antagon(getTeam(target)) and canSee(car.car,target) or false
    end

    local function assign(site,frame)
        local available,count={},0
        local limit=config.police.population.maxOfficers
        for _,state in pairs(officers) do
            if not state.patrol then count=count+1 end
        end
        for id,state in pairs(officers) do
            if (not site.first or id~=site.first.car)
                and (not state.patrol or (count<limit and patrols.Available(id)))
                and not (state.cordon or state.chase or state.incident or state.emergency or GG.PoliceBribes[id])
                and getDef(id)==carDef and getTeam(id)==gaia then
                local p=position(id)
                if p and distance(p,site)>cfg.outer^2 then
                    p.id,p.distance=id,distance(p,site)
                    available[#available+1]=p
                end
            end
        end
        sort(available,function(a,b) return a.distance<b.distance or (a.distance==b.distance and a.id<b.id) end)
        if count>=limit and not available[1] then return end
        local route=roads.Plan(site,available,count<limit,site.first)
        if not route then return end
        local id=route.car
        if id then
            if officers[id].patrol then patrols.Reassign(id) end
        else
            local p=route.entry
            id=create("policetruck",p.x,height(p.x,p.z),p.z,0,gaia)
        end
        local state=id and officers[id]
        if not state or state.patrol then return end
        local old=getStates(id) or {}
        route.car,route.fix=id,{x=site.x,z=site.z}
        route.site,route.index,route.expires=site.site,1,frame+cfg.durationFrames
        route.fireState,route.moveState=old.firestate or 2,old.movestate or 1
        cars[id],state.emergency=route,route
        GG.PoliceInPursuit[id]=site.site
        order(id,CMD.STOP,{},{})
        order(id,CMD.FIRE_STATE,{0},{})
        order(id,CMD.MOVE_STATE,{0},{})
        GG.PoliceActionSoundInterVallStartFrame=frame
        return route
    end

    local function drive(id,car,p,frame)
        if GG.PoliceBribes[id] then
            car.diverted=true
            return
        end
        if car.diverted then
            -- Bribes can take a car off its street. Never shortcut back into
            -- a compound or replace the diverted officer.
            release(id,frame)
            return
        end
        if car.post then return end
        local path=car.path
        while path[car.index] and distance(p,path[car.index])<cfg.arrival^2 do
            car.index=car.index+1
        end
        local goal=path[car.index]
        local stalled=goal==car.goalSent and car.deadline and frame>=car.deadline
        if not goal or stalled or not roads.Clear(p,goal) then
            hold(id,car,p,frame)
        elseif goal~=car.goalSent then
            move(id,goal)
            car.goalSent,car.deadline=goal,frame+cfg.legFrames
        end
    end

    function api.Update(frame)
        if frame%30==0 and GG.RevealedLocations then
            -- Public raid and interrogation graphs can identify either site.
            for _,location in ipairs(GG.RevealedLocations) do
                if location.endFrame and location.endFrame>frame then
                    for id,data in pairs(location.revealedUnits or {}) do
                        if labels[data.defID] and not seen[id] and getDef(id)==data.defID then api.Site(id) end
                    end
                end
            end
        end
        if next(pending) then
            for _,siteID in ipairs(sortedKeys(pending)) do
                local site=pending[siteID]
                if frame>=site.due then
                    local route=assign(site,frame)
                    if route and not site.first then
                        site.first,site.due=route,frame+cfg.spacingFrames
                    else
                        pending[siteID]=nil
                    end
                    break -- at most one street search per police tick
                end
            end
        end
        if not next(cars) then return end
        for _,id in ipairs(sortedKeys(cars)) do
            local car,p=cars[id],position(id)
            if not p or not officers[id] or getTeam(id)~=gaia then
                release(id,frame,true)
            elseif car.cancelled or frame>=car.expires then
                release(id,frame)
            else
                drive(id,car,p,frame)
            end
        end
    end
    function api.Shutdown()
        for _,id in ipairs(sortedKeys(cars)) do release(id,getFrame()) end
    end
    return api
end
return M
