-- Arena-only collision and contact routing. City houses intentionally do not
-- block ordinary traffic, so native pathfinding cannot protect a fighting pair.
local M={}
local abs,min,max,sqrt=math.abs,math.min,math.max,math.sqrt
local bodyNames={'Torso','UpBody','Head','Head1','UpArm1','UpArm2','LowArm1','LowArm2',
    'Hand1','Hand2','UpLeg1','UpLeg2','LowLeg1','LowLeg2','Feet1','Feet2'}
local previewVehicleNames={}
for prefix,last in pairs({truck_arab=9,truck_western=4}) do
    for index=0,last do previewVehicleNames[prefix..index]=true end
end
function M.previewVehicles(defs)
    local types={}
    for id,def in pairs(defs) do if previewVehicleNames[def.name] then types[id]=true end end
    return types
end
local function localPoint(box,x,z)
    x,z=x-box.x,z-box.z
    return x*box.ux+z*box.uz,x*box.vx+z*box.vz
end
local function expanded(box,body)
    if body.points then
        local u1,u2,v1,v2=math.huge,-math.huge,math.huge,-math.huge
        for i=1,#body.points,2 do
            local x,z=body.points[i],body.points[i+1]
            local u,v=x*box.ux+z*box.uz,x*box.vx+z*box.vz
            u1,u2,v1,v2=min(u1,u),max(u2,u),min(v1,v),max(v2,v)
        end
        return {-box.hu-u2-.5,box.hu-u1+.5,-box.hv-v2-.5,box.hv-v1+.5}
    end
    local cx,cz=(body.minX+body.maxX)*.5,(body.minZ+body.maxZ)*.5
    local hx,hz=(body.maxX-body.minX)*.5,(body.maxZ-body.minZ)*.5
    local u=cx*box.ux+cz*box.uz
    local v=cx*box.vx+cz*box.vz
    local du=abs(box.ux)*hx+abs(box.uz)*hz+.5
    local dv=abs(box.vx)*hx+abs(box.vz)*hz+.5
    return {-box.hu-u-du,box.hu-u+du,-box.hv-v-dv,box.hv-v+dv}
end
-- Swept point against the obstacle expanded by the entire animated pair.
-- Return earliest entry and an outward world normal; tangential motion is safe.
function M.sweep(box,body,ax,az,bx,bz)
    local x,z=localPoint(box,ax,az)
    local ex,ez=localPoint(box,bx,bz)
    local bounds=expanded(box,body)
    local enter,leave,nx,nz=0,1,0,0
    for axis,values in ipairs({{x,ex-x,bounds[1],bounds[2]},{z,ez-z,bounds[3],bounds[4]}})do
        local origin,delta,lo,hi=unpack(values)
        if abs(delta)<1e-8 then
            if origin<=lo or origin>=hi then return end
        else
            local a,b=(lo-origin)/delta,(hi-origin)/delta
            local sign=-1
            if a>b then a,b=b,a;sign=1 end
            if a>enter then
                enter=a
                nx,nz=axis==1 and sign*box.ux or sign*box.vx,axis==1 and sign*box.uz or sign*box.vz
            end
            leave=min(leave,b)
            if enter>leave then return end
        end
    end
    if leave<=0 or enter>=1 or nx==0 and nz==0 then return end
    return max(0,enter),nx,nz
end
function M.penetration(box,body,x,z)
    local u,v=localPoint(box,x,z)
    local b=expanded(box,body)
    if u<=b[1] or u>=b[2] or v<=b[3] or v>=b[4] then return end
    local pushes={{b[1]-u,box.ux,box.uz},{b[2]-u,box.ux,box.uz},
        {b[3]-v,box.vx,box.vz},{b[4]-v,box.vx,box.vz}}
    local best=pushes[1]
    for i=2,4 do if abs(pushes[i][1])<abs(best[1]) then best=pushes[i] end end
    local amount=best[1]+(best[1]<0 and -.02 or .02)
    return amount*best[2],amount*best[3]
end
function M.new(S,G,defs,owner,vehicleTypes,mapSize)
    local getPosition,getVectors=S.GetUnitPosition,S.GetUnitVectors
    local getMatrix,getInfo=S.GetUnitPieceMatrix,S.GetUnitPieceInfo
    local alive=function(id)return S.ValidUnitID(id) and not S.GetUnitIsDead(id) end
    local pieces,participants,attachments={},{},{}
    local previousBodyPoints
    local goal,pending,holding,cooldown,lastFrame=nil,nil,nil,0,nil
    local pad=64
    for id in pairs(vehicleTypes)do
        local def=defs[id]
        pad=max(pad,(def.radius or 0)+32,(def.xsize or 1)*8,(def.zsize or 1)*8)
    end
    for _,def in pairs(defs)do
        if def.isBuilding then pad=max(pad,(def.xsize or 1)*8,(def.zsize or 1)*8) end
    end
    local function boxFor(id,kind)
        if not alive(id) or S.GetUnitTransporter(id) then return end
        local x,y,z,mx,my,mz=getPosition(id,true)
        if not x then return end
        if kind=='car' and abs(y-S.GetGroundHeight(x,z))>10 then return end
        local sx,sy,sz,ox,oy,oz=S.GetUnitCollisionVolumeData(id)
        if not sx or sx<=0 or sz<=0 then return end
        local front,up,right=getVectors(id)
        -- Buildings/cars use live physical collision bounds, not hidden model
        -- variants. Collision offsets are relative to the unit's midpoint.
        local ux,uz=-right[1],-right[3]
        local len=sqrt(ux*ux+uz*uz)
        if len<.1 then return end
        ux,uz=ux/len,uz/len
        local vx,vz=-uz,ux
        if vx*front[1]+vz*front[3]<0 then vx,vz=-vx,-vz end
        x,z=(mx or x)-right[1]*ox+up[1]*oy+front[1]*oz,
            (mz or z)-right[3]*ox+up[3]*oy+front[3]*oz
        return {id=id,kind=kind,x=x,z=z,ux=ux,uz=uz,vx=vx,vz=vz,
            hu=sx*.5+abs(up[1])*sy*.5,hv=sz*.5+abs(up[3])*sy*.5,
            top=(my or y)+oy+sy*.5}
    end
    local function index(frame)
        local cache=G.MeleeEnvironmentBuildings
        if cache and frame-cache.frame<30 then return cache end
        cache={frame=frame,buckets={},boxes={}}
        for id in pairs(G.BuildingTable or {})do
            local box=boxFor(id,'wall')
            if box then
                cache.boxes[id]=box
                local hx,hz=abs(box.ux)*box.hu+abs(box.vx)*box.hv,abs(box.uz)*box.hu+abs(box.vz)*box.hv
                for ix=math.floor((box.x-hx)/256),math.floor((box.x+hx)/256)do
                    for iz=math.floor((box.z-hz)/256),math.floor((box.z+hz)/256)do
                        local key=ix..':'..iz
                        cache.buckets[key]=cache.buckets[key] or {}
                        cache.buckets[key][#cache.buckets[key]+1]=box
                    end
                end
            end
        end
        G.MeleeEnvironmentBuildings=cache
        return cache
    end
    local function nearby(ax,az,bx,bz,body,frame)
        local x1,x2=min(ax,bx)+body.minX-2,max(ax,bx)+body.maxX+2
        local z1,z2=min(az,bz)+body.minZ-2,max(az,bz)+body.maxZ+2
        local cache=index(frame)
        local result,seen={},{}
        for ix=math.floor(x1/256),math.floor(x2/256)do for iz=math.floor(z1/256),math.floor(z2/256)do
            for _,box in ipairs(cache.buckets[ix..':'..iz] or {})do
                if not seen[box.id] and alive(box.id) then seen[box.id]=true;result[#result+1]=box end
            end
        end end
        for _,id in ipairs(S.GetUnitsInRectangle(x1-pad,z1-pad,x2+pad,z2+pad) or {})do
            if not participants[id] and id~=owner and not seen[id] then
                local def=defs[S.GetUnitDefID(id)]
                local kind=vehicleTypes[S.GetUnitDefID(id)] and 'car' or def and def.isBuilding and 'wall'
                if kind then
                    local box=boxFor(id,kind)
                    if box then result[#result+1]=box;seen[id]=true end
                end
            end
        end
        table.sort(result,function(a,b)return a.id<b.id end)
        return result
    end
    local function bodyBounds(x,z,frame)
        local body={minX=-3,maxX=3,minZ=-3,maxZ=3,points={-3,-3,-3,3,3,-3,3,3}}
        for id,samples in pairs(pieces)do if alive(id) then
            local px,py,pz=getPosition(id)
            local front,up,right=getVectors(id)
            if attachments[id] then
                -- Passenger vectors/positions can lag the transport by one
                -- tick. Predict the carrier's current attachment transform.
                local m={getMatrix(owner,attachments[id])}
                local f,u,r=getVectors(owner)
                local columns={{},{},{}}
                for col=1,3 do for axis=1,3 do
                    columns[col][axis]=-r[axis]*m[(col-1)*4+1]+u[axis]*m[(col-1)*4+2]+f[axis]*m[(col-1)*4+3]
                end end
                front,up,right=columns[3],columns[2],{-columns[1][1],-columns[1][2],-columns[1][3]}
                -- UnitAttach uses the matrix origin; GetUnitPiecePosDir can
                -- return an off-centre emitter vertex on the carrier mesh.
                local ox,oy,oz=getPosition(owner)
                px=ox-r[1]*m[13]+u[1]*m[14]+f[1]*m[15]
                py=oy-r[2]*m[13]+u[2]*m[14]+f[2]*m[15]
                pz=oz-r[3]*m[13]+u[3]*m[14]+f[3]*m[15]
            end
            for _,sample in ipairs(samples)do
                local m={getMatrix(id,sample.id)}
                for corner=0,7 do
                    local a=corner%2==0 and sample.min[1] or sample.max[1]
                    local b=math.floor(corner/2)%2==0 and sample.min[2] or sample.max[2]
                    local c=corner<4 and sample.min[3] or sample.max[3]
                    local lx=m[1]*a+m[5]*b+m[9]*c+m[13]
                    local ly=m[2]*a+m[6]*b+m[10]*c+m[14]
                    local lz=m[3]*a+m[7]*b+m[11]*c+m[15]
                    local wx=px-right[1]*lx+up[1]*ly+front[1]*lz-x
                    local wz=pz-right[3]*lx+up[3]*ly+front[3]*lz-z
                    body.minX,body.maxX=min(body.minX,wx),max(body.maxX,wx)
                    body.minZ,body.maxZ=min(body.minZ,wz),max(body.maxZ,wz)
                    body.points[#body.points+1]=wx;body.points[#body.points+1]=wz
                end
            end
        end end
        -- Fast pose changes and transported-unit updates can straddle frames.
        -- Include a short continuation of the pose's motion so the carrier
        -- clears the surface before the passenger catches up. Keep current
        -- points too, and cap anticipation when an authored pose snaps.
        local current=body.points
        if previousBodyPoints and #previousBodyPoints==#current then
            local projected={}
            local advance=2/max(1,frame-(lastFrame or frame-1))
            for i=1,#current,2 do
                local dx=(current[i]-previousBodyPoints[i])*advance
                local dz=(current[i+1]-previousBodyPoints[i+1])*advance
                local length=sqrt(dx*dx+dz*dz)
                if length>12 then dx,dz=dx*12/length,dz*12/length end
                local px,pz=current[i]+dx,current[i+1]+dz
                projected[#projected+1]=current[i];projected[#projected+1]=current[i+1]
                projected[#projected+1]=px;projected[#projected+1]=pz
                body.minX,body.maxX=min(body.minX,px),max(body.maxX,px)
                body.minZ,body.maxZ=min(body.minZ,pz),max(body.maxZ,pz)
            end
            body.points=projected
        end
        previousBodyPoints=current
        return body
    end
    local api={}
    function api:Start(a,b,attachmentPieces)
        attachments=attachmentPieces or {}
        for _,id in ipairs({a,b})do
            participants[id]=true;pieces[id]={}
            local map=S.GetUnitPieceMap(id)
            for _,name in ipairs(bodyNames)do if map[name] then
                local info=getInfo(id,map[name])
                pieces[id][#pieces[id]+1]={id=map[name],min=info.min,max=info.max}
            end end
        end
        S.MoveCtrl.Enable(owner)
        S.MoveCtrl.SetVelocity(owner,0,0,0)
    end
    function api:Valid(contact)
        local box=contact and boxFor(contact.id,contact.kind)
        if not box or (box.x-contact.x)^2+(box.z-contact.z)^2>4 then return false end
        if contact.ux and box.ux*contact.ux+box.uz*contact.uz<.995 then return false end
        if contact.kind=='car' then
            local vx,_,vz=S.GetUnitVelocity(contact.id)
            if not vx or vx*vx+vz*vz>.01 then return false end
        end
        return true
    end
    function api:Goal(x,z,speed)goal={x=x,z=z,speed=speed and max(1,min(40,speed)) or 10} end
    function api:Contact()
        if pending and self:Valid(pending) then return pending end
        pending=nil
    end
    function api:Hold(contact)holding=contact;pending=nil;goal=nil end
    function api:Release()
        local contact=holding or pending
        holding,pending=nil,nil
        cooldown=S.GetGameFrame()+180
        if contact then
            local x,_,z=getPosition(owner)
            goal={x=x+contact.nx*20,z=z+contact.nz*20}
        end
    end
    function api:Step(frame)
        local x,y,z=getPosition(owner)
        if not x then return end
        local originX,originZ=x,z
        local body=bodyBounds(x,z,frame)
        local dt=min(3,max(1,frame-(lastFrame or frame-1)))/30
        lastFrame=frame
        if holding and not self:Valid(holding) then self:Release() end
        local target=holding and {x=x-holding.nx*4,z=z-holding.nz*4} or goal
        local tx,tz=x,z
        if target then
            local dx,dz=target.x-x,target.z-z
            local distance=sqrt(dx*dx+dz*dz)
            local step=min(distance,holding and 20*dt or (target.speed or 10)*dt)
            if distance>.01 then tx,tz=x+dx/distance*step,z+dz/distance*step end
        end
        tx=max(-body.minX+1,min(mapSize[1]-body.maxX-1,tx))
        tz=max(-body.minZ+1,min(mapSize[2]-body.maxZ-1,tz))
        local boxes=nearby(x,z,tx,tz,body,frame)
        -- A changing pose can enter a surface even when the arena is still.
        -- Resolve that overlap before sweeping the next movement segment.
        for iteration=1,8 do
            local changed=false
            for _,box in ipairs(boxes)do
                local dx,dz=M.penetration(box,body,x,z)
                if dx then x,z=x+dx,z+dz;tx,tz=tx+dx,tz+dz;changed=true end
            end
            if not changed then break end
        end
        for _,box in ipairs(boxes)do
            if M.penetration(box,body,x,z) then
                -- A closing gap can be narrower than the current pose. Do
                -- not let repeated depenetrations teleport through a wall.
                goal,pending,holding=nil,nil,nil
                return
            end
        end
        local first,nx,nz,hit=1,nil,nil,nil
        for _,box in ipairs(boxes)do
            local t,ux,uz=M.sweep(box,body,x,z,tx,tz)
            if t and t<first then first,nx,nz,hit=t,ux,uz,box end
        end
        local sx,sz=x+(tx-x)*max(0,first-.001),z+(tz-z)*max(0,first-.001)
        local ground=S.GetGroundHeight(sx,sz)
        -- Pose correction must obey the same terrain/map constraints as travel.
        -- Refuse the move rather than clamping it back into an obstacle.
        if sx+body.minX<0 or sx+body.maxX>mapSize[1]
            or sz+body.minZ<0 or sz+body.maxZ>mapSize[2]
            or ground<0 or abs(ground-S.GetGroundHeight(originX,originZ))>2 then
            goal,pending,holding=nil,nil,nil
            return
        end
        S.MoveCtrl.SetPosition(owner,sx,S.GetGroundHeight(sx,sz),sz)
        if hit and frame>=cooldown and not holding then
            -- Normals belong to this encounter, never to the shared building
            -- index: another arena can reach the same wall from another side.
            local contact={id=hit.id,kind=hit.kind,x=hit.x,z=hit.z,ux=hit.ux,uz=hit.uz,nx=nx,nz=nz}
            if self:Valid(contact) then pending=contact end
            goal=nil
        end
        return hit
    end
    function api:Seek(frame)
        if holding or pending then return end
        local x,_,z=getPosition(owner)
        if frame>=cooldown then
            local boxes=nearby(x-120,z-120,x+120,z+120,{minX=0,maxX=0,minZ=0,maxZ=0},frame)
            local best,distance
            for _,box in ipairs(boxes)do
                local u,v=localPoint(box,x,z)
                local d=max(0,abs(u)-box.hu)^2+max(0,abs(v)-box.hv)^2
                if self:Valid(box) and d<120^2 and (not distance or d<distance) then best,distance=box,d end
            end
            if best then goal={x=best.x,z=best.z};return end
        end
        goal={x=x+math.random(-100,100),z=z+math.random(-100,100)}
    end
    function api:Stop()
        goal,pending,holding=nil,nil,nil
        if alive(owner) then S.MoveCtrl.Disable(owner) end
    end
    return api
end
return M
