-- Only public terrain is sampled. Swimming exposes the operative on the
-- scanner and prevents recloaking for a minute after returning to land.
return function(terrain)
    local height,testMove=Spring.GetGroundHeight,Spring.TestMoveOrder
    local sqrt,ceil,floor,min,max=math.sqrt,math.ceil,math.floor,math.min,math.max
    local offsets={96,192,320,512,768,1152,1728,2592}
    local cooldown=60
    local waiting={}
    local function length(a,b)
        return sqrt((a.x-b.x)^2+(a.z-b.z)^2)
    end
    local function dry(a,b)
        local steps=min(512,max(1,ceil(length(a,b)/24)))
        for i=1,steps do
            if height(a.x+(b.x-a.x)*i/steps,a.z+(b.z-a.z)*i/steps)< -1 then return false end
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
    local function plan(id,def,a,b,frame)
        if not a or height(a.x,a.z)< -1 or height(b.x,b.z)< -1 then return end
        local dx,dz=b.x-a.x,b.z-a.z
        local d=length(a,b)
        if d<1 then return end
        local steps=min(512,max(1,ceil(d/24)))
        local wet,deep,center=0,0,0
        for i=1,steps-1 do
            local y=height(a.x+dx*i/steps,a.z+dz*i/steps)
            if y< -1 then wet=wet+1;center=center+i end
            if y< -8 then deep=deep+1 end
        end
        if wet==0 then waiting[id]=nil;return end
        -- Swimming takes about 3.33 times as long as walking, plus the cooldown.
        -- Wading exposes the disguise but does not start the full timer.
        local budget=d+deep*d/steps*2.33+def.speed*(deep>0 and cooldown or 5)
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
        -- No affordable dry approach. Keep the original amphibious order.
    end
    return {Cost=cost,Plan=plan}
end
