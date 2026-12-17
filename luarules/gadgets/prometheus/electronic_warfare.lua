-- Optional software play. The ordinary managers spend and reserve first.
-- The synced gadgets own interception, successful locks, transfer and impact.
local rules = VFS.Include("luarules/configs/electronic_warfare.lua")
local spGetUnitLosState = Spring.GetUnitLosState
local spGetUnitNeutral = Spring.GetUnitNeutral
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetUnitTransporter = Spring.GetUnitTransporter
local spGetUnitIsTransporting = Spring.GetUnitIsTransporting
local spGetUnitIsStunned = Spring.GetUnitIsStunned
local spGetUnitVelocity = Spring.GetUnitVelocity
local spGetUnitIsCloaked = Spring.GetUnitIsCloaked
local spGetGroundHeight = Spring.GetGroundHeight
local manualFire = CMD.MANUALFIRE or CMD.DGUN
local software = {icon_emc=true, icon_honeypot=true}
local facility = {protagon="aicore", antagon="hivemind"}
local taxi = "house_vtol"
local safetyRadius = rules.honeypotRadius + 40
local decisionFrames = 90
local offsets = {{1,0},{0,1},{-1,0},{0,-1}}

local function distance(a,b)
    return (a.x-b.x)^2 + (a.z-b.z)^2
end

-- ECM movement charges along the straight segment, not a pathfinder route.
local function exposed(a,b,traps)
    local dx,dz = b.x-a.x,b.z-a.z
    local length = dx*dx + dz*dz
    for _,trap in ipairs(traps) do
        local x,z = trap.x-a.x,trap.z-a.z
        local t = length>0 and math.max(0,math.min(1,(x*dx+z*dz)/length)) or 0
        if (x-t*dx)^2 + (z-t*dz)^2 <= safetyRadius^2 then return true end
    end
    return false
end

local function nearest(origin,points)
    local best,score
    for _,p in ipairs(points) do
        local d = distance(origin,p)
        if not score or d<score then best,score=p,d end
    end
    return best
end

local function groundTarget(t)
    if t.kind~="enemy" or t.def.canFly then return false end
    local cat = t.def.modCategories or {}
    return not (cat.abstract or cat.notarget or cat.orbit
        or (t.def.customParams or {}).baseclass=="Abstract" or spGetUnitTransporter(t.id))
end

local function bestTarget(origin,targets,previous)
    local best,score
    for _,t in ipairs(targets) do
        if groundTarget(t) then
            if t.id==previous then return t end
            local value = t.value/(1+distance(origin,t.pos)/1000000)
            if not score or value>score then best,score=t,value end
        end
    end
    return best
end

return function(side,allyTeam,policy,morphOptions)
    local producer = facility[side]
    local safe,assembly = side.."safehouse", side.."assembly"
    local operative = side=="antagon" and "operativepropagator" or "operativeinvestigator"
    local morph
    for _,option in ipairs(morphOptions) do
        if option.into==producer then morph=option;break end
    end
    local M = {software=software, producer=producer, taxi=taxi}
    local traps,hostiles,flights,hubs
    local nextPurchase = 0

    -- Count live infrastructure, never queued orders, unfinished buildings
    -- or the safehouse already being consumed by a morph.
    function M.Begin(frame,debt,metal,energy,owned,ready,pending,definition)
        M.active=false
        if frame<policy.establishFrames then M.status="opening";return end
        local reserve=UnitDefNames[safe]
        if debt>0 or metal<reserve.metalCost or energy<reserve.energyCost then
            M.status="rebuilding reserves";return
        end
        local servers,assembled=0,false
        hubs={}
        for _,id in ipairs(owned) do
            if ready[id] and not (pending[id] and pending[id].morph) then
                local name=definition(id).name
                if name==safe then hubs[#hubs+1]=id
                elseif name==assembly then assembled=true
                elseif name=="propagandaserver" then servers=servers+1 end
            end
        end
        if #hubs==0 or not assembled or servers<policy.minimumServers then
            M.status="establishing economy";return
        end
        traps,hostiles,flights={},{},{}
        M.active=true
        M.status="watching"
    end

    -- Called only for visible, uncloaked opponents from the existing scan.
    function M.ObserveSoftware(name,pos)
        local list=name=="icon_honeypot" and traps or hostiles
        list[#list+1]=pos
    end

    function M.Hijacked(id,name)
        return name==taxi and spGetUnitRulesParam(id,"vtol_hijacked")==1
            and not spGetUnitRulesParam(id,"aircraft_crash_deadline")
    end

    function M.ObserveTaxi(id,position)
        local los=spGetUnitLosState(id,allyTeam)
        if not (los==true or (type(los)=="table" and los.los)) or not spGetUnitNeutral(id)
            or spGetUnitIsCloaked(id) or spGetUnitTransporter(id) or spGetUnitIsStunned(id)
            or spGetUnitRulesParam(id,"aircraft_crash_deadline") then return end
        local passengers=spGetUnitIsTransporting(id)
        if passengers and #passengers>0 then return end
        local pos=position(id)
        if pos then flights[#flights+1]={id=id,pos=pos} end
    end

    local function deployECM(c,id,pos)
        local best,score,fire
        local lock=rules.lockSeconds*Game.gameSpeed
        local lead=decisionFrames+lock/2
        for _,flight in ipairs(flights) do
            local p=flight.pos
            local vx,_,vz=spGetUnitVelocity(flight.id)
            local finish={x=p.x+(vx or 0)*lock,z=p.z+(vz or 0)*lock}
            local inRange=distance(pos,p)<=rules.hijackRadius^2 and distance(pos,finish)<=rules.hijackRadius^2
            -- Meet moving traffic on the next decision, allowing for the lock.
            local dest=inRange and p or {
                x=math.max(16,math.min(Game.mapSizeX-16,p.x+(vx or 0)*lead)),
                z=math.max(16,math.min(Game.mapSizeZ-16,p.z+(vz or 0)*lead))}
            local d=distance(pos,dest)
            if (not best or (inRange and not fire) or (inRange==fire and d<score))
                and not exposed(pos,dest,traps) then
                best,score,fire={id=flight.id,pos=dest},d,inRange
            end
        end
        if fire then
            c.send(id,manualFire,{best.id},"hack civilian taxi")
        elseif best then
            -- The ECM moves via MoveCtrl, even over blocked city rooftops.
            local p=best.pos
            c.send(id,CMD.MOVE,{p.x,spGetGroundHeight(p.x,p.z),p.z},"intercept civilian taxi")
        elseif c.orders[id] and c.orders[id].job=="intercept civilian taxi" and c.busy(id) then
            c.send(id,CMD.STOP,{},"break unsafe intercept")
        end
    end

    local function shutdownTarget(origin,targets,assigned)
        local best,score
        for _,target in ipairs(targets) do
            if target.kind=='enemy' and rules.shutdownTargets[target.def.name]
                and not (assigned and assigned[target.id]) and not spGetUnitIsStunned(target.id)
                and not exposed(origin,target.pos,traps) then
                local value=target.value/(1+distance(origin,target.pos)/1000000)
                if not score or value>score then best,score=target,value end
            end
        end
        return best
    end

    local function deployTrap(c,id,pos)
        -- Protect the network first. Trade with the closest opposing trap
        -- when there is no incoming ECM to intercept.
        local p=nearest(c.home,hostiles) or nearest(pos,traps) or c.home
        if distance(pos,p)>(rules.honeypotRadius/2)^2 and not c.move(id,p,"position honeypot") then
            -- Ground movement may be blocked at the exact software position.
            for _,offset in ipairs(offsets) do
                local r=rules.honeypotRadius*.75
                if c.move(id,{x=p.x+r*offset[1],z=p.z+r*offset[2]},"position honeypot") then break end
            end
        end
    end

    local function expand(c,funded)
        if not morph or not funded(morph.metal,morph.energy) then return end
        if #hubs>=2 then
            for _,id in ipairs(hubs) do
                if c.available(id) and not c.pending[id] and c.upgrade(id,producer) then return "upgrading "..producer end
            end
        elseif c.count(safe)<2 then
            local def=UnitDefNames[safe]
            if not funded(morph.metal+def.metalCost,morph.energy+def.energyCost) then return end
            for _,id in ipairs(c.owned) do
                if c.definition(id).name==operative and c.available(id) and not c.reserved(id)
                    and not c.productionBusy(id) then
                    local h=c.site(id,producer)
                    if h and c.build(id,safe,h) then return "building spare safehouse" end
                end
            end
        end
    end

    function M.Update(c)
        local reserve=UnitDefNames[safe]
        local function funded(m,e)
            return c.metal>=m+reserve.metalCost+c.reserveMetal and c.energy>=e+reserve.energyCost+c.reserveEnergy
        end
        if not funded(0,0) then M.status="protecting reserves";return end
        local needTrap=#hostiles>0 or #traps>0
        local needShutdown=shutdownTarget(c.home,c.targets)
        local needECM=needShutdown or (manualFire and #flights>0 and c.count(taxi)==0 and bestTarget(c.home,c.targets))
        if not needTrap and not needECM and c.count(taxi)==0 and c.count("icon_emc")==0
            and c.count("icon_honeypot")==0 then return end
        local factory
        local assignedShutdowns={}
        for _,id in ipairs(c.owned) do
            local name=c.definition(id).name
            if (name==producer or software[name] or name==taxi) and c.available(id) then
                local pos=c.position(id)
                if name==producer then factory=id
                elseif pos and name=="icon_honeypot" then deployTrap(c,id,pos)
                elseif pos and name=="icon_emc" then
                    local target=shutdownTarget(pos,c.targets,assignedShutdowns)
                    if target then
                        assignedShutdowns[target.id]=true
                        c.send(id,CMD.ATTACK,{target.id},"stun enemy production")
                    elseif not needShutdown and needECM then deployECM(c,id,pos)
                    elseif c.busy(id) and c.orders[id] and (c.orders[id].job=="intercept civilian taxi"
                        or c.orders[id].job=="stun enemy production") then
                        c.send(id,CMD.STOP,{},"end intercept")
                    end
                elseif pos and M.Hijacked(id,name) then
                    -- Impact is handled by the synced gadget outside the engine
                    -- order queue. Keep a visible target through the approach.
                    local last=c.orders[id]
                    local goal=bestTarget(pos,c.targets,last and last.impact)
                    if goal and c.send(id,CMD.ATTACK,{goal.id},"captured taxi impact") then
                        c.orders[id].impact=goal.id
                    end
                end
            end
        end
        if c.priority or c.emergency or c.frame<nextPurchase then M.status="holding purchases";return end
        local product
        if needTrap and c.count("icon_honeypot")==0 then product="icon_honeypot"
        elseif needECM and c.count("icon_emc")==0 then product="icon_emc" end
        if not product then return end
        if c.count(producer)==0 then
            M.status=expand(c,funded) or "waiting for spare capacity"
            return
        end
        local def=UnitDefNames[product]
        if factory and def and funded(def.metalCost,c.materialCost(def)) and c.build(factory,product) then
            nextPurchase=c.frame+60*Game.gameSpeed
            M.status="building "..product
        end
    end
    return M
end
