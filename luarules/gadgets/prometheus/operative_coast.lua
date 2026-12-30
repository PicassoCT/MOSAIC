-- Only public terrain is sampled. Swimming exposes the operative on the
-- scanner and prevents recloaking for a minute after returning to land.
return function(terrain)
    local height,testMove=Spring.GetGroundHeight,Spring.TestMoveOrder
    local sqrt,ceil,floor,min,max=math.sqrt,math.ceil,math.floor,math.min,math.max
    local offsets={96,192,320,512,768,1152,1728,2592}
    local water=VFS.Include("luarules/configs/operative_water.lua")
    local cooldown=water.cloakCooldownSeconds
    local waiting={}
    local function length(a,b)
        return sqrt((a.x-b.x)^2+(a.z-b.z)^2)
    end
    local function dry(a,b)
        local steps=min(512,max(1,ceil(length(a,b)/24)))
        for i=1,steps do
            if height(a.x+(b.x-a.x)*i/steps,a.z+(b.z-a.z)*i/steps)< -water.wadeDepth then return false end
        end
        return true
    end
    local function waypoint(def,p)
        if p.x<16 or p.z<16 or p.x>Game.mapSizeX-16 or p.z>Game.mapSizeZ-16 then return end
        local y=height(p.x,p.z)
        if y>=0 and (not testMove or testMove(def.id,p.x,y,p.z,0,0,0,true,false,false)) then
            return {p.x,y,p.z}
        end
    end
    local function cost(def,a,b,d2)
        if terrain.ready and terrain.Connected(a,b)==false then
            return (sqrt(d2)+cooldown*def.speed)^2
        end
        return d2
    end
    -- Sample only the first crossing for a flight. A second channel needs a
    -- new decision from the actual touchdown point, with current HP and cash.
    local function crossing(def,a,b,steps,first,last,deep)
        local d=length(a,b)
        local dx,dz=(b.x-a.x)/d,(b.z-a.z)/d
        local function along(t)
            return {x=a.x+dx*t,z=a.z+dz*t}
        end
        local duration=(deep+1)*d/steps / max(1,def.speed*water.swimSpeedFactor)
        -- Allow for acceleration, shore samples and one extra damage tick of
        -- reserve. Separate channels reset the actual drowning timer.
        local risk={damage=water.damage*(1+floor((duration+2)/water.intervalSeconds))}
        local takeoff=along(max(0,(first-1)*d/steps-64))
        if not waypoint(def,takeoff) or not dry(a,takeoff) then return risk end
        local shore=last*d/steps
        for offset=56,152,24 do
            local q=along(min(d,shore+offset))
            if height(q.x,q.z)<0 then break end
            local landing=waypoint(def,q)
            if landing and dry(along(shore),q) and
                height(q.x-12,q.z)>=0 and height(q.x+12,q.z)>=0 and
                height(q.x,q.z-12)>=0 and height(q.x,q.z+12)>=0 then
                risk.launch,risk.landing=takeoff,landing
                break
            end
        end
        return risk
    end

    local function plan(id,def,a,b,frame)
        if not a then return nil,true end
        if height(b.x,b.z)< -water.wadeDepth then return nil,true end
        if height(a.x,a.z)< -water.wadeDepth then return end
        local dx,dz=b.x-a.x,b.z-a.z
        local d=length(a,b)
        if d<1 then return end
        local steps=min(512,max(1,ceil(d/24)))
        local wet,deep,center=0,0,0
        local first,last
        for i=1,steps-1 do
            local y=height(a.x+dx*i/steps,a.z+dz*i/steps)
            if y< -water.wadeDepth then
                wet=wet+1;center=center+i
                first=first or i
            elseif first and not last and y>=0 then
                last=i
            end
            if y< -water.swimDepth then deep=deep+1 end
        end
        if wet==0 then waiting[id]=nil;return end
        -- Swimming takes about 3.33 times as long as walking, plus the cooldown.
        -- Wading exposes the disguise but does not start the full timer.
        local budget=d+deep*d/steps*(1/water.swimSpeedFactor-1)+def.speed*(deep>0 and cooldown or 5)
        local path,pending
        if terrain.ready then path,pending=terrain.LandRoute(a,b) end
        if path then
            -- Skip redundant survey cells only along a dry line. Cap both the
            -- queued commands and work on pathological winding coastlines.
            local via,point,travel={},a,0
            local index=0
            while index<#path and #via<8 do
                local j=#path
                while j>index and not dry(point,path[j]) do
                    j=index+floor((j-index)/2)
                end
                if j==index then break end
                local nextPoint=path[j]
                local order=waypoint(def,nextPoint)
                if not order then break end
                travel=travel+length(point,nextPoint)
                if travel+length(nextPoint,b)>budget then break end
                via[#via+1]=order
                if dry(nextPoint,b) then waiting[id]=nil;return via end
                index,point=j,nextPoint
            end
        end
        -- Short coastal inlets and narrow land bridges can fall between
        -- vehicle survey cells. Probe both banks, even during map warmup.
        local t=center/wet/steps
        local best
        for _,offset in ipairs(offsets) do
            for sign=-1,1,2 do
                local p={x=a.x+t*dx-sign*offset*dz/d,z=a.z+t*dz+sign*offset*dx/d}
                local travel=length(a,p)+length(p,b)
                if travel<budget then
                    local order=waypoint(def,p)
                    if order and dry(a,p) and dry(p,b) then best,budget={order},travel end
                end
            end
            if best then waiting[id]=nil;return best end
        end
        if pending then
            waiting[id]=waiting[id] or frame
            if frame-waiting[id]<3*Game.gameSpeed then return nil,true end
        end
        waiting[id]=nil
        if deep>0 then
            return nil,false,crossing(def,a,b,steps,first,last or steps,deep)
        end
    end
    -- An engine path can deviate from the requested line. If an injured
    -- swimmer is already in trouble, seek the closest passable bank.
    local function bank(def,p)
        for radius=24,1536,24 do
            for i=0,11 do
                local angle=i*math.pi/6
                local q={x=p.x+radius*math.cos(angle),z=p.z+radius*math.sin(angle)}
                local target=waypoint(def,q)
                if target then return target end
            end
        end
    end
    local function withdraw(def,p,goal)
        local d=length(p,goal)
        if d<1 then return end
        for step=240,60,-60 do
            local t=min(step/d,1)
            local q={x=p.x+(goal.x-p.x)*t,z=p.z+(goal.z-p.z)*t}
            if dry(p,q) then return waypoint(def,q) end
        end
    end
    local function forget(id) waiting[id]=nil end
    return {Cost=cost,Plan=plan,Dry=dry,Bank=bank,Withdraw=withdraw,Forget=forget}
end
