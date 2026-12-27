-- Persistent, single-entrance perimeters and bounded defensive assignments.
-- Uses normal owned-unit commands and the strategy's visible threat snapshot.
local config = VFS.Include('luarules/configs/prometheus/security.lua')
local abs, floor, max = math.abs, math.floor, math.max
local spGetUnitIsTransporting = Spring.GetUnitIsTransporting
local spGetUnitDefID = Spring.GetUnitDefID
local function distance(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end
local directions = {{x=0,z=1},{x=1,z=0},{x=0,z=-1},{x=-1,z=0}}

return function(side)
    local airspace = side=='protagon'
    local policy = airspace and setmetatable(config.protagon,{__index=config}) or config
    local waitingForSite = airspace and 'waiting: Helion site' or 'waiting: launch sites'
    local M = {status=waitingForSite}
    local plans, retries, reserved, jobs = {}, {}, {}, {}
    local sites, structures, builder = {}, {}, nil
    local construction
    local regroup
    -- Damage supplies identity, not visibility. The strategy admits these
    -- contacts to its threat snapshot only while they are visible/uncloaked.
    local convoyAttackers = {}
    function M.Damaged(id, name, damage, attacker, frame)
        if side~='antagon' or not attacker or not damage or damage<=0 then return end
        local protectsPayload = name==policy.payload
        if not protectsPayload then
            for _,cargo in ipairs(spGetUnitIsTransporting(id) or {}) do
                local def=UnitDefs[spGetUnitDefID(cargo) or -1]
                if def and def.name==policy.payload then protectsPayload=true;break end
            end
        end
        if protectsPayload then convoyAttackers[attacker]=frame+policy.convoyAttackerMemoryFrames end
    end
    function M.ConvoyAttacker(id, frame)
        local expires=convoyAttackers[id]
        if expires and frame<expires then return true end
        convoyAttackers[id]=nil
        return false
    end
    function M.Forget(id) convoyAttackers[id]=nil end
    local function convoyUnderAttack(frame)
        local attacked=false
        for id in pairs(convoyAttackers) do
            if M.ConvoyAttacker(id,frame) then attacked=true end
        end
        return attacked
    end
    local wall, checkpoint = UnitDefNames.brehmerwall, UnitDefNames.checkpoint
    local geometryEnabled = wall and wall.xsize and wall.zsize
        and Spring.Pos2BuildPos and Spring.TestBuildOrder and Spring.TestMoveOrder
    local function localPoint(plan, across, forward)
        return {x=plan.pos.x+plan.dir.z*across+plan.dir.x*forward,
            z=plan.pos.z-plan.dir.x*across+plan.dir.z*forward}
    end
    local function at(slot)
        for _,u in ipairs(structures) do
            if u.name==slot.name and distance(u.pos,slot.pos)<8^2 then return u end
        end
    end
    local function extent(slot)
        local def=UnitDefNames[slot.name]
        local rx,rz=def.xsize*4,def.zsize*4
        if slot.facing%2==1 then rx,rz=rz,rx end
        return rx,rz
    end
    local function overlaps(a,b)
        local ax,az=extent(a)
        local bx,bz=extent(b)
        return abs(a.pos.x-b.pos.x)<ax+bx-.1 and abs(a.pos.z-b.pos.z)<az+bz-.1
    end
    local function buildable(slot)
        local p=slot.pos
        local result,feature=Spring.TestBuildOrder(UnitDefNames[slot.name].id,p.x,p.y,p.z,slot.facing)
        return result and result>1 and not feature
    end
    local function laneClear(plan)
        local vehicle=UnitDefNames.truck_western0
        if not vehicle then return false end
        for forward=0,plan.radius+192,32 do
            for across=-policy.laneHalfWidth,policy.laneHalfWidth,32 do
                local p=localPoint(plan,across,forward)
                if p.x<16 or p.z<16 or p.x>Game.mapSizeX-16 or p.z>Game.mapSizeZ-16
                    or not Spring.TestMoveOrder(vehicle.id,p.x,Spring.GetGroundHeight(p.x,p.z),p.z,
                        0,0,0,true,false,false) then return false end
            end
        end
        return true
    end
    local function candidate(site,dir,inner)
        local length=max(wall.xsize,wall.zsize)*8
        local width=math.min(wall.xsize,wall.zsize)*8
        -- An odd number of full segments spans each front/back edge. Side
        -- segments terminate at their inner faces, so corners meet, not overlap.
        local n=2*math.ceil((inner+width)/length-.5)+1
        local outer=n*length/2
        local sideLength=outer*2-width*2
        if abs(sideLength/length-floor(sideLength/length+.5))>.001 then return end
        local center={x=floor(site.pos.x/16+.5)*16,z=floor(site.pos.z/16+.5)*16}
        local plan={pos=center,dir=dir,radius=outer-width/2,slots={},site=site.id}
        local function add(name,across,forward,alongAcross)
            local p=localPoint(plan,across,forward)
            -- CheckPoint.dae has its drive-through along X at facing zero.
            -- The gate runs along the exit, perpendicular to the front wall.
            local facing=dir.x~=0 and 0 or 1
            if name=='brehmerwall' then
                local alongX=alongAcross and dir.z~=0 or not alongAcross and dir.x~=0
                facing=(wall.xsize>=wall.zsize)==alongX and 0 or 1
            end
            local def=UnitDefNames[name]
            local x,y,z=Spring.Pos2BuildPos(def.id,p.x,Spring.GetGroundHeight(p.x,p.z),p.z,facing)
            if not x or abs(x-p.x)>.1 or abs(z-p.z)>.1 then return false end
            local slot={name=name,pos={x=x,y=y,z=z},facing=facing,retry=0}
            local rx,rz=extent(slot)
            if x-rx<16 or z-rz<16 or x+rx>Game.mapSizeX-16 or z+rz>Game.mapSizeZ-16 then return false end
            for _,other in ipairs(plan.slots) do if overlaps(slot,other) then return false end end
            for _,otherPlan in pairs(plans) do
                for _,other in ipairs(otherPlan.slots) do if overlaps(slot,other) then return false end end
                -- Never build across an existing site's only exit corridor.
                local dx,dz=x-otherPlan.pos.x,z-otherPlan.pos.z
                local forward=dx*otherPlan.dir.x+dz*otherPlan.dir.z
                local across=dx*otherPlan.dir.z-dz*otherPlan.dir.x
                if forward>=0 and forward<otherPlan.radius+192
                    and abs(across)<policy.laneHalfWidth+max(rx,rz) then return false end
            end
            if not at(slot) and not buildable(slot) then return false end
            plan.slots[#plan.slots+1]=slot
            return true
        end
        -- Factory enclosures have an open vehicle entrance, without a
        -- checkpoint. Other sites may explicitly request one in their policy.
        plan.gate=localPoint(plan,0,plan.radius)
        if policy.checkpointSites[site.name] then
            if not checkpoint or not add('checkpoint',0,plan.radius,true) then return end
            plan.gate=plan.slots[1].pos
        end
        for i=1,n do
            if not add('brehmerwall',(i-(n+1)/2)*length,-plan.radius,true) then return end
        end
        local sideCount=floor(sideLength/length+.5)
        for _,sign in ipairs({-1,1}) do
            for i=1,sideCount do
                if not add('brehmerwall',sign*plan.radius,(i-(sideCount+1)/2)*length,false) then return end
            end
        end
        for i=1,n do
            local across=(i-(n+1)/2)*length
            if abs(across)-length/2>=policy.passageWidth/2 then
                if not add('brehmerwall',across,plan.radius,true) then return end
            end
        end
        -- Snapping must preserve a closed wall line, not introduce small gaps.
        for _,slot in ipairs(plan.slots) do
            local dx,dz=slot.pos.x-center.x,slot.pos.z-center.z
            local across=dx*dir.z-dz*dir.x
            local forward=dx*dir.x+dz*dir.z
            if slot.name=='brehmerwall' and forward>0 and abs(across)<policy.laneHalfWidth+width/2 then return end
        end
        if not laneClear(plan) then return end
        -- Pending walls do not appear in TestMoveOrder yet. Keep this new
        -- entrance clear of other planned perimeters as well.
        for _,otherPlan in pairs(plans) do
            for _,other in ipairs(otherPlan.slots) do
                if other.name=='brehmerwall' then
                    local rx,rz=extent(other)
                    local dx,dz=other.pos.x-center.x,other.pos.z-center.z
                    local forward=dx*dir.x+dz*dir.z
                    local across=dx*dir.z-dz*dir.x
                    if forward>=0 and forward<plan.radius+192
                        and abs(across)<policy.laneHalfWidth+max(rx,rz) then return end
                end
            end
        end
        for i,slot in ipairs(plan.slots) do slot.key='security:'..site.id..':'..i end
        return plan
    end
    function M.Reserved(id) return reserved[id]==true end
    function M.Prepare(c)
        reserved,sites,structures,builder={},{},{},nil
        -- No perimeter work during Protagon's opening. Run cleanup once if
        -- the last site was just lost, even when the owner no longer has it.
        if airspace and c.count('armybase')+c.count('helion')==0 and not construction and not next(plans) then
            M.status=waitingForSite
            return
        end
        local active,ownedSet,builders,workingBuilder={},{},{},false
        for _,id in ipairs(c.owned) do
            ownedSet[id]=true
            local def=c.definition(id)
            local pending=c.pending[id]
            local siteName=pending and pending.morph and pending.target or def.name
            local p=(policy.siteNames[siteName] or policy.structureNames[def.name] or def.name==policy.builder)
                and c.position(id)
            if p and policy.siteNames[siteName] then
                sites[#sites+1]={id=id,name=siteName,pos=p}
            end
            if p and policy.structureNames[def.name] then
                structures[#structures+1]={id=id,name=def.name,pos=p,ready=c.ready[id]}
            end
            if p and def.name==policy.builder and c.available(id)
                and not c.productionBusy(id) then builders[#builders+1]={id=id,pos=p} end
            if def.name==policy.builder and c.available(id) and
                (pending and pending.security or c.busy(id) and
                    (c.job(id)=='produce brehmerwall' or c.job(id)=='produce checkpoint')) then
                reserved[id]=true;workingBuilder=true
            end
        end
        table.sort(sites,function(a,b)
            if a.name~=b.name then return policy.sitePriority[a.name]<policy.sitePriority[b.name] end
            return a.id<b.id
        end)
        while #sites>policy.maximumSites do table.remove(sites) end
        for _,site in ipairs(sites) do active[site.id]=true end
        for id,plan in pairs(plans) do
            local p=active[id] and c.position(id)
            if not active[id] or not p or distance(p,plan.pos)>16^2 then plans[id]=nil;retries[id]=nil end
        end
        if construction and not active[construction.site] then
            local id=construction.builder
            if c.available(id) then
                c.send(id,CMD.STOP,{},'cancel lost launch perimeter',true)
                if c.pending[id] and c.pending[id].security then c.pending[id]=nil end
            end
            reserved[id]=nil;workingBuilder=false;construction=nil
        elseif construction and (not ownedSet[construction.builder]
            or not c.busy(construction.builder) and not c.pending[construction.builder]) then
            construction=nil
        end
        if #sites==0 then M.status=waitingForSite;return end
        if geometryEnabled then
            for _,site in ipairs(sites) do
                if not plans[site.id] and c.frame>=(retries[site.id] or 0) then
                    local preferred
                    for _,other in ipairs(sites) do if other.id~=site.id then preferred=other.pos;break end end
                    local options={}
                    for i,dir in ipairs(directions) do
                        local score=preferred and (preferred.x-site.pos.x)*dir.x+(preferred.z-site.pos.z)*dir.z or 0
                        options[#options+1]={dir=dir,score=score,index=i}
                    end
                    table.sort(options,function(a,b) if a.score~=b.score then return a.score>b.score end return a.index<b.index end)
                    for _,inner in ipairs(policy.innerRadii) do
                        for _,option in ipairs(options) do
                            plans[site.id]=candidate(site,option.dir,inner)
                            if plans[site.id] then break end
                        end
                        if plans[site.id] then break end
                    end
                    retries[site.id]=c.frame+policy.retryFrames
                end
            end
        end
        -- Leave at least one operative for recruitment, expansion and recovery.
        if workingBuilder or c.count(policy.builder)<2 then return end
        local best
        for _,site in ipairs(sites) do
            local plan=plans[site.id]
            if plan then
                for _,slot in ipairs(plan.slots) do
                    if not at(slot) and c.frame>=slot.retry then
                        for _,u in ipairs(builders) do
                            local d=distance(u.pos,slot.pos)
                            if d<policy.maximumBuilderDistance^2 and (not best or d<best) then builder=u.id;best=d end
                        end
                        break
                    end
                end
            end
        end
        if builder then reserved[builder]=true end
    end
    function M.Recruitment(c)
        if #sites==0 then return end
        local wanted=#sites*policy.guardsPerSite+policy.convoyGuards
        local have=0
        for name in pairs(policy.guardNames) do have=have+c.count(name) end
        if have<wanted then return policy.guardProduction end
    end
    local function construct(c,reserveM,reserveE)
        local pending={}
        for _,p in pairs(c.pending) do if p.security then pending[p.security]=true end end
        local totals={checkpoint=0,brehmerwall=0}
        for _,u in ipairs(structures) do totals[u.name]=totals[u.name]+1 end
        for _,p in pairs(c.pending) do if totals[p.target] then totals[p.target]=totals[p.target]+1 end end
        local complete,total=0,0
        local reason
        for _,site in ipairs(sites) do
            local plan=plans[site.id]
            if not plan then reason=reason or 'waiting: clear perimeter / truck exit'
            else
                -- A planned compound in open ground is not yet a chokepoint.
                -- Recheck on retries and after breaches, including unfinished walls.
                local enclosed=true
                for _,segment in ipairs(plan.slots) do
                    if segment.name=='brehmerwall' then
                        local u=at(segment)
                        if not u or not u.ready then enclosed=false;break end
                    end
                end
                for _,slot in ipairs(plan.slots) do
                    total=total+1
                    local existing=at(slot)
                    if existing and existing.ready then complete=complete+1
                    elseif existing or pending[slot.key] then reason=reason or 'constructing perimeter'
                    elseif slot.name=='checkpoint' and not enclosed then reason=reason or 'waiting: perimeter walls'
                    elseif builder and c.frame>=slot.retry then
                        local def=UnitDefNames[slot.name]
                        local limit=slot.name=='checkpoint' and policy.maximumCheckpoints or policy.maximumWalls
                        if totals[slot.name]>=limit then reason='at perimeter limit'
                        elseif not c.funded((def.metalCost or 0)+reserveM,(def.energyCost or 0)+reserveE) then
                            reason='waiting: perimeter budget'
                        elseif c.risk(slot.pos,500)>=2 or not laneClear(plan) or not buildable(slot) then
                            slot.retry=c.frame+policy.retryFrames;reason='waiting: safe perimeter site / clear exit'
                        elseif slot.name=='brehmerwall' and c.wallAllowed and not c.wallAllowed(slot) then
                            slot.retry=c.frame+policy.retryFrames
                            return 'waiting: preserve vehicle access'
                        elseif c.build(builder,slot.name,{pos=slot.pos,facing=slot.facing,security=slot.key}) then
                            construction={builder=builder,site=site.id}
                            slot.retry=c.frame+policy.retryFrames
                            return 'building '..slot.name
                        end
                    else reason=reason or 'waiting: available fortification builder' end
                end
            end
        end
        return reason or ('holding perimeter '..complete..'/'..total)
    end
    function M.Update(c,reserveM,reserveE,courier)
        M.protectedHelion=nil
        if airspace and #sites==0 and not next(jobs) then return end
        local oldJobs=jobs;jobs={}
        local force={}
        for _,id in ipairs(c.owned) do
            if policy.guardNames[c.definition(id).name] and c.available(id) and not c.pending[id] then
                local hp,maxHP=Spring.GetUnitHealth(id)
                if hp and maxHP and hp>=maxHP*policy.guardHealth then force[#force+1]=id end
            end
        end
        local assigned=0
        local function guard(target,key,post)
            local best,score
            for _,id in ipairs(force) do
                local p=c.position(id)
                if p and not reserved[id] then
                    local d=oldJobs[id]==key and -1 or distance(p,post)
                    if not score or d<score then best,score=id,d end
                end
            end
            if not best then return end
            reserved[best],jobs[best]=true,key;assigned=assigned+1
            local p=c.position(best)
            -- A guard assignment must preserve the walkers' hold-fire policy.
            if not (c.walkers and c.walkers[c.definition(best).name]) then
                c.send(best,CMD.FIRE_STATE,{2},'defend launch fire state')
            end
            c.send(best,CMD.MOVE_STATE,{0},'defend launch hold position')
            local intruder,nearest
            for _,t in ipairs(c.threats) do
                local d=distance(t.pos,target)
                if (not t.def.canFly or t.convoyAttacker) and d<policy.guardRadius^2 and distance(p,t.pos)<policy.guardRadius^2
                    and (not intruder or (t.convoyAttacker and not intruder.convoyAttacker)
                        or ((t.convoyAttacker==true)==(intruder.convoyAttacker==true) and d<nearest)) then
                    intruder=t;nearest=d
                end
            end
            if intruder and distance(p,target)<policy.guardRadius^2 then
                c.send(best,CMD.ATTACK,{intruder.id},'defend launch intruder')
            elseif distance(p,post)>64^2 then c.move(best,post,'defend launch post')
            else c.send(best,CMD.STOP,{},'defend launch hold') end
            return best
        end
        -- A loaded truck still needs protection if its launcher was destroyed
        -- or is not yet complete, before the launch logistics has a destination.
        local loaded=false
        if not airspace then
            for _,id in ipairs(c.owned) do
                if c.ready[id] and c.definition(id).name==policy.payload then
                    local carrier=Spring.GetUnitTransporter(id)
                    if carrier and c.available(carrier) and (not courier or courier==carrier) then
                        courier=carrier;loaded=true;break
                    end
                end
            end
        end
        local convoy=not airspace and courier and c.available(courier) and c.position(courier)
        local escorts={}
        -- Cover each site before assigning its second sentry; first escort has
        -- priority so a scarce force cannot leave a moving warhead alone.
        for rank=1,max(policy.guardsPerSite,policy.convoyGuards) do
            if convoy and rank<=policy.convoyGuards then
                local escort=guard(convoy,'convoy:'..courier..':'..rank,{x=convoy.x+(rank==1 and -112 or 112),z=convoy.z})
                if escort then escorts[#escorts+1]=escort end
            end
            for _,site in ipairs(sites) do
                if rank<=policy.guardsPerSite then
                    local plan=plans[site.id]
                    local post=plan and localPoint(plan,rank==1 and -112 or 112,plan.radius-64)
                        or {x=site.pos.x+(rank==1 and -160 or 160),z=site.pos.z+160}
                    local sentry=guard(site.pos,'site:'..site.id..':'..rank,post)
                    if airspace and sentry and distance(c.position(sentry),site.pos)<=policy.guardRadius^2 then
                        site.present=(site.present or 0)+1
                        if site.present==policy.guardsPerSite and c.ready[site.id]
                            and c.definition(site.id).name=='helion' then M.protectedHelion=site end
                    end
                end
            end
        end
        local waiting=false
        if convoy and loaded and #escorts>0 and not convoyUnderAttack(c.frame) and c.risk(convoy,600)==0 then
            if not regroup or regroup.courier~=courier then regroup={courier=courier,retry=0} end
            local gap=0
            for _,id in ipairs(escorts) do gap=max(gap,distance(c.position(id),convoy)) end
            if regroup.untilFrame and (c.frame>=regroup.untilFrame or gap<=policy.escortRegroupDistance^2) then
                regroup.untilFrame=nil;regroup.retry=c.frame+policy.escortRetryFrames
            end
            if not regroup.untilFrame and c.frame>=regroup.retry and gap>policy.escortMaximumGap^2 then
                regroup.untilFrame=c.frame+policy.escortWaitFrames
            end
            if regroup.untilFrame then
                waiting=c.send(courier,CMD.STOP,{},'launch escort regroup')
            end
        else regroup=nil end
        -- Released units must not retain old attack orders, or hold-position
        -- settings after their site/cargo is lost. Ordinary tactics can reuse them.
        for id in pairs(oldJobs) do
            if not jobs[id] and c.available(id) then
                c.send(id,CMD.STOP,{},'release launch guard',true)
                c.send(id,CMD.MOVE_STATE,{1},'release launch move state')
            end
        end
        if #sites>0 or convoy then
            if airspace then
                M.status='Helion '..construct(c,reserveM,reserveE)..'; guards='..assigned
                return
            end
            M.status=(#sites>0 and construct(c,reserveM,reserveE) or 'protecting stranded cargo')
                ..'; guards='..assigned..'; escort='..(waiting and 'regrouping' or convoy and 'active' or 'idle')
        end
    end
    function M.GetPlans() return plans end
    return M
end
