local M={}
function M.New(S,G,Game,defs,names,CMD,policy,houseTypes)
    local api,posts,batches,trucks,paid={},{},{},{},{}
    G.SmugglerTraffic=G.SmugglerTraffic or {}
    trucks=G.SmugglerTraffic
    local cfg=policy.smuggler
    local postDef,productDef=names[cfg.name].id,names[cfg.product].id
    local truckDef=names[cfg.truck].id
    local gaia=S.GetGaiaTeamID()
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
            posts[id]={nextTruck=0,progress={}}
            if S.GetUnitRulesParam(id,'smuggler_revealed')~=1 then S.SetUnitCloak(id,true) end
        elseif def==productDef then
            local _,_,_,_,built=S.GetUnitHealth(id)
            if posts[builder] and (built or 0)<1 then
                batches[id]={post=builder,team=team}
                paid[id]=nil
            else paid[id]=true end
        end
    end
    function api.Finish(id,def,team)
        if def~=productDef then return end
        local batch=batches[id]
        batches[id]=nil
        if batch and posts[batch.post] then posts[batch.post].progress[id]=nil end
        if batch and not paid[id] and alive(batch.post) and ready(batch.post)
            and S.GetUnitTeam(batch.post)==team and batch.team==team
            and G.MaterialEconomy.Side(team)=='antagon' then
            S.AddTeamResource(team,'energy',cfg.batchMaterial)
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
    local function destination(x,z)
        local best,dist
        for _,id in ipairs(S.GetAllUnits()) do
            if houseTypes[S.GetUnitDefID(id)] and alive(id) then
                local hx,hy,hz=S.GetUnitPosition(id)
                if hx and not api.AtBorder(hx,hz) then
                    local d=(x-hx)^2+(z-hz)^2
                    if not dist or d<dist then best,dist={x=hx,y=hy,z=hz},d end
                end
            end
        end
        return best or {x=Game.mapSizeX/2,y=S.GetGroundHeight(Game.mapSizeX/2,Game.mapSizeZ/2),z=Game.mapSizeZ/2}
    end
    local function spawnTruck(post,frame)
        local count=0
        for _,r in pairs(trucks) do if r.post==post then count=count+1 end end
        if count>=cfg.maxTrucks then return end
        local px,_,pz=S.GetUnitPosition(post)
        if not px then return end
        local goal=destination(px,pz)
        local angle=math.atan2(goal.x-px,goal.z-pz)
        for _,offset in ipairs({0,0.6,-0.6,1.2,-1.2}) do
            local x,z=px+math.sin(angle+offset)*160,pz+math.cos(angle+offset)*160
            local y=S.GetGroundHeight(x,z)
            if x>32 and z>32 and x<Game.mapSizeX-32 and z<Game.mapSizeZ-32 and y>=0
                and S.TestMoveOrder(truckDef,x,y,z,0,0,0,true,true,false)
                and #(S.GetUnitsInCylinder(x,z,64) or {})==0 then
                local id=S.CreateUnit(cfg.truck,x,y,z,0,gaia)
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
                -- Gaia ownership makes this ordinary visible civilian traffic,
                -- without publishing the supplying faction or hidden factory.
                trucks[id]={post=post,payload=payload,goal=goal,expires=frame+cfg.truckLifetimeFrames}
                S.GiveOrderToUnit(id,CMD.MOVE,{goal.x,goal.y,goal.z},{})
                return
            end
        end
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
                local x,_,z=S.GetUnitPosition(id)
                if S.GetUnitRulesParam(id,'smuggler_revealed')~=1 then
                    for _,other in ipairs(S.GetUnitsInCylinder(x,z,cfg.revealRadius) or {}) do
                        local def=defs[S.GetUnitDefID(other)]
                        if def and policy.militaryNames[def.name] and not def.canFly and (def.speed or 0)>0
                            and not S.AreTeamsAllied(S.GetUnitTeam(id),S.GetUnitTeam(other)) then
                            api.Reveal(id);break
                        end
                    end
                end
                if ready(id) and G.MaterialEconomy.Side(S.GetUnitTeam(id))=='antagon' then
                    local making=S.GetUnitIsBuilding(id)
                    if making and batches[making] then
                        local _,_,_,_,progress=S.GetUnitHealth(making)
                        local old=post.progress[making] or 0
                        if (progress or 0)>old and frame>=post.nextTruck then
                            spawnTruck(id,frame)
                            post.nextTruck=frame+cfg.truckIntervalFrames
                        end
                        post.progress={[making]=progress or 0}
                    else post.progress={} end
                end
            end
        end
        for id,r in pairs(trucks) do
            if not alive(id) or S.GetUnitTeam(id)~=gaia then trucks[id]=nil
            else
                local x,_,z=S.GetUnitPosition(id)
                if frame>=r.expires or (x-r.goal.x)^2+(z-r.goal.z)^2<160^2 then
                    trucks[id]=nil
                    if alive(r.payload) and S.GetUnitTransporter(r.payload)==id then S.DestroyUnit(r.payload,false,true) end
                    S.DestroyUnit(id,false,true)
                elseif frame%90==0 then S.GiveOrderToUnit(id,CMD.MOVE,{r.goal.x,r.goal.y,r.goal.z},{}) end
            end
        end
    end
    return api
end
return M
