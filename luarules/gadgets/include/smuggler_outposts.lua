local M={}
function M.New(S,G,Game,defs,names,CMD,policy)
    local api,posts,batches,trucks,paid={},{},{},{},{}
    G.SmugglerTraffic=G.SmugglerTraffic or {}
    trucks=G.SmugglerTraffic
    local cfg=policy.smuggler
    local postDef,productDef=names[cfg.name].id,names[cfg.product].id
    local receiverDef=names[cfg.destination].id
    local getTeamUnitsByDefs=S.GetTeamUnitsByDefs
    local gaia=S.GetGaiaTeamID()
    -- Each ally team shares one sight map. Keep a representative team for
    -- live alliance checks, and exclude the city's Gaia sight altogether.
    local observers={}
    local gaiaAlly=S.GetTeamAllyTeamID(gaia)
    for _,team in ipairs(S.GetTeamList()) do
        local ally=S.GetTeamAllyTeamID(team)
        if ally~=gaiaAlly then observers[ally]=team end
    end
    local function discovered(owner,x,y,z)
        -- Test the location: the outpost itself is still cloaked.
        for ally,team in pairs(observers) do
            if not S.AreTeamsAllied(owner,team) and S.IsPosInLos(x,y,z,ally) then return true end
        end
        for _,other in ipairs(S.GetUnitsInCylinder(x,z,cfg.revealRadius) or {}) do
            local def=defs[S.GetUnitDefID(other)]
            if def and policy.militaryNames[def.name] and not def.canFly and (def.speed or 0)>0
                and not S.AreTeamsAllied(owner,S.GetUnitTeam(other)) then return true end
        end
        return false
    end
    local function alive(id) return id and S.ValidUnitID(id) and not S.GetUnitIsDead(id) end
    local function ready(id)
        local hp,_,stun,_,built=S.GetUnitHealth(id)
        return hp and hp>0 and (built or 0)>=1 and (stun or 0)<hp and S.GetUnitIsActive(id)
    end
    function api.AtBorder(x,z)
        return x and z and x>=0 and z>=0 and x<=Game.mapSizeX and z<=Game.mapSizeZ
            and math.min(x,z,Game.mapSizeX-x,Game.mapSizeZ-z)<=cfg.borderDistance
    end
    function api.CanCreate(def,builder,team,x,z)
        if def==postDef then return G.MaterialEconomy.Side(team)=='antagon' and api.AtBorder(x,z) end
        if def==productDef then
            return posts[builder]~=nil and alive(builder) and S.GetUnitTeam(builder)==team and ready(builder)
                and G.MaterialEconomy.Side(team)=='antagon'
        end
        return true
    end
    function api.Track(id,def,team,builder)
        if def==postDef then
            posts[id]={nextTruck=0,pending=0,retryAt=0}
            if S.GetUnitRulesParam(id,'smuggler_revealed')~=1 then S.SetUnitCloak(id,true) end
        elseif def==productDef then
            local _,_,_,_,built=S.GetUnitHealth(id)
            if posts[builder] and (built or 0)<1 then
                batches[id]={post=builder,team=team,progress=0}
                paid[id]=nil
            else paid[id]=true end
        end
    end
    function api.Finish(id,def,team)
        if def~=productDef then return end
        local batch=batches[id]
        batches[id]=nil
        local post=batch and posts[batch.post]
        if post and not paid[id] and alive(batch.post) and ready(batch.post)
            and S.GetUnitTeam(batch.post)==team and batch.team==team
            and G.MaterialEconomy.Side(team)=='antagon' then
            S.AddTeamResource(team,'energy',cfg.batchMaterial)
            -- UnitFinished can fall between progress samples. Keep the departure
            -- due until a loaded truck actually leaves, even if the queue is idle.
            post.pending=post.pending+1
        end
        paid[id]=true -- deferred removal avoids destroying a unit inside its completion callback
    end
    function api.BuildStep(builder,team,id,def,part)
        if def~=productDef then return true end
        local batch=batches[id]
        return part>0 and batch and batch.post==builder and batch.team==team and alive(builder)
            and S.GetUnitTeam(builder)==team and ready(builder)
            and G.MaterialEconomy.Side(team)=='antagon' or false
    end
    function api.Reveal(id)
        if posts[id] and alive(id) then
            S.SetUnitRulesParam(id,'smuggler_revealed',1,{inlos=true})
            S.SetUnitCloak(id,false)
            S.SetUnitStealth(id,false)
        end
    end
    function api.Cloak(id) return not posts[id] or S.GetUnitRulesParam(id,'smuggler_revealed')~=1 end
    local function receiver(id,team)
        if not alive(id) or S.GetUnitTeam(id)~=team or S.GetUnitDefID(id)~=receiverDef then return false end
        local hp,_,_,_,built=S.GetUnitHealth(id)
        return hp and hp>0 and built==1
    end
    local function destination(team,x,z)
        local best,dist
        for _,id in ipairs(getTeamUnitsByDefs(team,receiverDef) or {}) do
            if receiver(id,team) then
                local hx,hy,hz=S.GetUnitPosition(id)
                if hx then
                    local d=(x-hx)^2+(z-hz)^2
                    if not dist or d<dist or (d==dist and id<best.id) then
                        best,dist={id=id,x=hx,y=hy,z=hz},d
                    end
                end
            end
        end
        return best
    end
    local arrivalRadius=160
    local departureAngles={0,0.6,-0.6,1.2,-1.2,1.8,-1.8,2.4,-2.4,math.pi}
    local function departurePoint(px,pz,goal,truckDef)
        local angle=math.atan2(goal.x-px,goal.z-pz)
        for radius=160,256,48 do
            for _,offset in ipairs(departureAngles) do
                local x,z=px+math.sin(angle+offset)*radius,pz+math.cos(angle+offset)*radius
                if x>32 and z>32 and x<Game.mapSizeX-32 and z<Game.mapSizeZ-32 then
                    local y=S.GetGroundHeight(x,z)
                    -- A nearby safehouse is valid too. Leave room to drive.
                    if (x-goal.x)^2+(z-goal.z)^2>=(arrivalRadius+80)^2
                        and y>=0 and S.TestMoveOrder(truckDef,x,y,z,0,0,0,true,true,false)
                        and #(S.GetUnitsInCylinder(x,z,64) or {})==0 then
                        return x,y,z
                    end
                end
            end
        end
    end
    local function spawnTruck(post,frame,px,pz)
        local count=0
        for _,r in pairs(trucks) do if r.post==post then count=count+1 end end
        if count>=cfg.maxTrucks then return end
        local state=posts[post]
        local team=S.GetUnitTeam(post)
        local goal=destination(team,px,pz)
        if not goal then return end
        local variant=state.variant or (post % #cfg.carriers + 1)
        local carrier=cfg.carriers[variant]
        local x,y,z=departurePoint(px,pz,goal,names[carrier].id)
        if not x then return end
        local id=S.CreateUnit(carrier,x,y,z,0,gaia)
        if not id then return end
        local payload=S.CreateUnit(cfg.payload,x,y,z,0,gaia)
        local attach=(S.GetUnitPieceMap(id) or {}).attachPoint
        if not payload or not attach then
            if payload then S.DestroyUnit(payload,false,true) end
            S.DestroyUnit(id,false,true)
            return
        end
        S.UnitAttach(id,payload,attach)
        if S.GetUnitTransporter(payload)~=id then
            S.DestroyUnit(payload,false,true)
            S.DestroyUnit(id,false,true)
            return
        end
        -- Gaia ownership hides the supplier. Recoil checks neutrality separately
        -- for automatic targeting. Set it once so a hijack can clear it.
        S.SetUnitNeutral(id,true)
        S.SetUnitNeutral(payload,true)
        S.SetUnitAlwaysVisible(id,true)
        S.SetUnitAlwaysVisible(payload,true)
        trucks[id]={post=post,team=team,payload=payload,goal=goal,expires=frame+cfg.truckLifetimeFrames}
        S.GiveOrderToUnit(id,CMD.MOVE,{goal.x,goal.y,goal.z},{})
        state.variant=variant % #cfg.carriers + 1
        return true
    end
    function api.Remove(id)
        posts[id],batches[id],paid[id]=nil,nil,nil
        local truck=trucks[id]
        trucks[id]=nil
        -- Detached refugee loads are handled by the civilian vehicle gadget.
        if truck and alive(truck.payload) and S.GetUnitTransporter(truck.payload)==id then
            S.DestroyUnit(truck.payload,false,true)
        end
    end
    function api.Capture(id)
        local post=posts[id]
        if post then post.pending=0 end
        for batch,record in pairs(batches) do
            if record.post==id or batch==id then batches[batch]=nil;paid[batch]=true end
        end
    end
    function api.Frame(frame)
        for id in pairs(paid) do
            paid[id]=nil
            if alive(id) then S.DestroyUnit(id,false,true) end
        end
        if frame%15~=0 then return end
        for id,post in pairs(posts) do
            if alive(id) then
                local x,y,z=S.GetUnitPosition(id)
                local owner=S.GetUnitTeam(id)
                if x and S.GetUnitRulesParam(id,'smuggler_revealed')~=1 and discovered(owner,x,y,z) then
                    api.Reveal(id)
                end
                if ready(id) and G.MaterialEconomy.Side(owner)=='antagon' then
                    local making=S.GetUnitIsBuilding(id)
                    local producing=false
                    local batch=batches[making]
                    if batch and batch.post==id then
                        local _,_,_,_,progress=S.GetUnitHealth(making)
                        producing=(progress or 0)>batch.progress
                        batch.progress=progress or 0
                    end
                    local due=post.pending>0 or (producing and frame>=post.nextTruck)
                    if due and frame>=post.retryAt and x then
                        if spawnTruck(id,frame,x,z) then
                            if post.pending>0 then post.pending=post.pending-1 end
                            post.nextTruck=frame+cfg.truckIntervalFrames
                            if post.pending>0 then post.retryAt=frame+30 end
                        else
                            post.retryAt=frame+30
                        end
                    end
                end
            end
        end
        for id,r in pairs(trucks) do
            if not alive(id) or S.GetUnitTeam(id)~=gaia then trucks[id]=nil
            else
                local x,_,z=S.GetUnitPosition(id)
                -- Keep the original customer even if the outpost changes hands.
                -- A lost receiver never counts as delivery to the new owner.
                local rerouted=false
                if r.goal and not receiver(r.goal.id,r.team) then
                    r.goal=nil
                    S.GiveOrderToUnit(id,CMD.STOP,{},{})
                    rerouted=true
                end
                if not r.goal and r.team and (rerouted or frame%90==0) then
                    r.goal=destination(r.team,x,z)
                end
                if frame>=r.expires or (r.goal and (x-r.goal.x)^2+(z-r.goal.z)^2<arrivalRadius^2) then
                    trucks[id]=nil
                    if alive(r.payload) and S.GetUnitTransporter(r.payload)==id then S.DestroyUnit(r.payload,false,true) end
                    S.DestroyUnit(id,false,true)
                elseif r.goal and (rerouted or frame%90==0) then S.GiveOrderToUnit(id,CMD.MOVE,{r.goal.x,r.goal.y,r.goal.z},{}) end
            end
        end
    end
    return api
end
return M
