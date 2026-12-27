-- Only called for a funded wall order. A truck route that used the proposed
-- footprint must be able to go around it. Test all approaches with one local
-- flood, irrespective of how many vehicles or assemblies depend on that road.
local step,radius=16,16
local stride=2*radius+1
local abs,min,max,ceil,floor=math.abs,math.min,math.max,math.ceil,math.floor
local spTestMoveOrder,spGetGroundHeight=Spring.TestMoveOrder,Spring.GetGroundHeight
local spGetUnitBuildFacing,spGetUnitBlocking=Spring.GetUnitBuildFacing,Spring.GetUnitBlocking
local spGetUnitPosition,spGetUnitDefID=Spring.GetUnitPosition,Spring.GetUnitDefID
local truck=UnitDefNames.ground_truck_mg or UnitDefNames.truck_western0
local wall=UnitDefNames.brehmerwall
local function extent(def,facing)
    if facing%2==1 then return def.zsize*4,def.xsize*4 end
    return def.xsize*4,def.zsize*4
end
local function facing(id)
    return spGetUnitBuildFacing and spGetUnitBuildFacing(id) or 0
end

return function(safehouse,assembly)
    -- Safehouses can morph into assemblies without moving.
    local yards={[safehouse]=true,[assembly]=true}
    return function(slot,owned,pending,houses)
        if not truck or not spTestMoveOrder then return false end
        local x,z=slot.pos.x,slot.pos.z
        local rx,rz=extent(wall,slot.facing)
        -- Allow steering room for a convoy, not just a single truck centre.
        local clearance=max(40,(truck.xsize or 0)*4,(truck.zsize or 0)*4)
        local blocked={}
        local function stamp(px,pz,def,dir)
            local w,h=extent(def,dir)
            local dx,dz=px-x,pz-z
            local left=max(-radius,ceil((dx-w-clearance)/step))
            local right=min(radius,floor((dx+w+clearance)/step))
            for j=max(-radius,ceil((dz-h-clearance)/step)),min(radius,floor((dz+h+clearance)/step)) do
                for i=left,right do blocked[j*stride+i]=true end
            end
        end
        local function nearby(px,pz,def)
            local range=radius*step+max(def.xsize,def.zsize)*4+clearance
            return abs(px-x)<=range and abs(pz-z)<=range
        end
        local function include(name,px,pz,dir)
            if yards[name] then
                -- Keep clear of the spawn yard even on otherwise open terrain.
                if abs(px-x)<rx+128 and abs(pz-z)<rz+128 then return false end
            elseif name=='brehmerwall' then
                stamp(px,pz,wall,dir)
            end
            return true
        end
        for _,id in ipairs(owned) do
            local def=UnitDefs[spGetUnitDefID(id) or -1]
            if def and (yards[def.name] or def.name=='brehmerwall') then
                local px,_,pz=spGetUnitPosition(id)
                if px and not include(def.name,px,pz,facing(id)) then return false end
            elseif def and def.isImmobile and def.xsize and def.zsize then
                local px,_,pz=spGetUnitPosition(id)
                if px and nearby(px,pz,def) and spGetUnitBlocking(id) then stamp(px,pz,def,facing(id)) end
            end
        end
        for _,order in pairs(pending) do
            if order.pos and not include(order.target,order.pos.x,order.pos.z,order.facing or 0) then return false end
        end
        -- Only public buildings and our own construction. Transient traffic
        -- and hidden enemy units must not influence the road survey.
        for _,house in ipairs(houses) do
            local p,def=house.pos,house.def
            if def.xsize and def.zsize and nearby(p.x,p.z,def) and spGetUnitBlocking(house.id) then
                stamp(p.x,p.z,def,facing(house.id))
            end
        end
        stamp(x,z,wall,slot.facing)
        local function open(i,j)
            local key=j*stride+i
            if blocked[key]==nil then
                local px,pz=x+i*step,z+j*step
                if px<0 or pz<0 or px>=Game.mapSizeX or pz>=Game.mapSizeZ then blocked[key]=true
                else
                    local y=spGetGroundHeight(px,pz)
                    blocked[key]=y<0 or not spTestMoveOrder(truck.id,px,y,pz,0,0,0,true,false,false)
                end
            end
            return not blocked[key]
        end
        -- Every path through the removed rectangle enters and leaves through
        -- its rim. Reconnect those cells without diagonal corner cutting.
        local rim,remaining,start={},0,nil
        local function approach(i,j)
            if open(i,j) then
                local key=j*stride+i
                rim[key]=true
                remaining=remaining+1
                start=key
            end
        end
        local w,h=floor((rx+clearance)/step)+1,floor((rz+clearance)/step)+1
        for i=1-w,w-1 do approach(i,-h);approach(i,h) end
        for j=1-h,h-1 do approach(-w,j);approach(w,j) end
        if remaining<2 then return false end
        local queue,head={start},1
        blocked[start]=true
        local function visit(i,j)
            if abs(i)<=radius and abs(j)<=radius and open(i,j) then
                local key=j*stride+i
                blocked[key]=true
                queue[#queue+1]=key
            end
        end
        while head<=#queue do
            local key=queue[head]
            head=head+1
            if rim[key] then
                remaining=remaining-1
                if remaining==0 then return true end
            end
            local j=floor((key+radius)/stride)
            local i=key-j*stride
            visit(i+1,j);visit(i-1,j);visit(i,j+1);visit(i,j-1)
        end
        -- A distant or uncertain detour is not a reason to close a road.
        return false
    end
end
