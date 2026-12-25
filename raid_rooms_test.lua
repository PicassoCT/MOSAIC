-- Run tests/raid_rooms_model_test.py to load the real COLLADA fixture.
local fixture=assert(RAID_FIXTURE,'run with the real RaidIcon.DAE fixture')
local function mul(a,b)
    local r={}
    for c=0,3 do for row=1,4 do
        local v=0;for k=0,3 do v=v+a[k*4+row]*b[c*4+k+1] end
        r[c*4+row]=v
    end end
    return r
end
local function point(m,p)
    return {m[1]*p[1]+m[5]*p[2]+m[9]*p[3]+m[13],
        m[2]*p[1]+m[6]*p[2]+m[10]*p[3]+m[14],m[3]*p[1]+m[7]*p[2]+m[11]*p[3]+m[15]}
end
local function cross(ax,az,bx,bz) return ax*bz-az*bx end
local function intersection(ax,az,bx,bz,cx,cz,dx,dz)
    local den=cross(bx-ax,bz-az,dx-cx,dz-cz)
    if math.abs(den)<1e-10 then return nil end
    local t=cross(cx-ax,cz-az,dx-cx,dz-cz)/den
    local u=cross(cx-ax,cz-az,bx-ax,bz-az)/den
    if t>=0 and t<=1 and u>=0 and u<=1 then return ax+t*(bx-ax),az+t*(bz-az) end
end
local map,groups,matrices,visible={},{},{},{}
for id,p in ipairs(fixture) do
    map[p.name]=id
    local name,index=p.name:match('^(%a+)(%d+)$')
    if name then groups[name]=groups[name] or {};groups[name][tonumber(index)]=id end
    matrices[id]=p.matrix
end
local function model(id)
    local parent=map[fixture[id].parent]
    return parent and mul(model(parent),matrices[id]) or matrices[id]
end
local heading=0
local env=setmetatable({Spring={},
    get_line_intersection=intersection},{__index=_G})
env.Spring.GetUnitPieceMap=function() return map end
env.Spring.GetUnitPieceInfo=function(_,id) return fixture[id] end
env.Spring.GetUnitPieceMatrix=function(_,id) return unpack(model(id)) end
env.Spring.SetUnitPieceMatrix=function() error('Recoil cannot apply anisotropic room transforms') end
env.Spring.GetUnitPosition=function() return 100,7,200 end
env.Spring.GetUnitVectors=function()
    return {math.sin(heading),0,math.cos(heading)},{0,1,0},{math.cos(heading),0,-math.sin(heading)}
end
-- The engine prepends this header to native includes. Hide/Show are locals,
-- so even VFS.Include with the correct environment cannot supply them.
env.unitID=1;env.unitDefID=1;env.UnitDefs={[1]={}}
env.TablesOfPiecesGroups=groups
env.Spring.GetUnitTeam=function() return 0 end
env.Spring.UnitScript={Move=function(id,axis,target,speed)
    assert(axis==2 and speed==0,'use native model Y for the lift')
    matrices[id][14]=target
end, Hide=function(id) visible[id]=nil end,
    Show=function(id) visible[id]=true end,StartThread=function() end}
local function read(path)
    local file=assert(io.open(path));local contents=file:read('*a');file:close();return contents
end
local header=read('gamedata/unit_script_header.lua')
env.include=function(path)
    return setfenv(assert(loadstring(header..'\n'..read('scripts/'..path),path)),env)()
end
env.VFS={Include=function(path,scope)
    return setfenv(assert(loadfile(path)),scope or env)()
end}
assert(env.Hide==nil and env.Show==nil,'unit-script primitives must remain header-local')
local source=assert(io.open('scripts/raidiconscript.lua'));local code=source:read('*a');source:close()
local placement=assert(code:match('(function placeWallAndDoors%(%).*\nend)\n\nfunction testTwoUnits'))
local chunk=assert(loadstring(header..'\nlocal raidRooms;local roomBuildSerial=0;local raiseRoomLayout=function()end\n'
    ..placement..'\nplaceWallAndDoors();return raidRooms'))
local renderer=setfenv(chunk,env)()

local function world(x,z)
    return 100-math.cos(heading)*x+math.sin(heading)*z,
        200+math.sin(heading)*x+math.cos(heading)*z
end
local function near(a,b) assert(math.abs(a-b)<1e-5,tostring(a)..' differs from '..tostring(b)) end
local results={}
for index=1,4 do
    local p=renderer.Place(index);renderer.Raise(0)
    assert(#p.walls==8 and #p.doors==3)
    local id=groups.RaidLayout[index]
    assert(visible[id])
    for shown in pairs(visible) do assert(shown==id,'overlapping layouts') end
    local vertices=fixture[id].vertices
    local m=model(id)
    -- Vertex groups in the baked mesh follow numeric source-piece order:
    -- three leaves, six doorposts, sixteen wall posts, then eight walls.
    local function bounds(start,count)
        local lo,hi={math.huge,math.huge,math.huge},{-math.huge,-math.huge,-math.huge}
        for i=start,start+count-1 do
            local v=point(m,vertices[i])
            for k=1,3 do lo[k]=math.min(lo[k],v[k]);hi[k]=math.max(hi[k],v[k]) end
        end
        return lo,hi
    end
    local off=1+3*#fixture[groups.Door[1]].vertices
    local seen={}
    for n=1,6 do
        local count=#fixture[groups.DoorPost[n]].vertices
        local lo,hi=bounds(off,count)
        off=off+count
        local x,z=(lo[1]+hi[1])/2,(lo[3]+hi[3])/2
        local found=false
        for _,s in ipairs(p.doors) do
            for k=1,3,2 do
                if math.abs(x-s[k])<1e-5 and math.abs(z-s[k+1])<1e-5 then
                    seen[s]=seen[s] or {}
                    assert(not seen[s][k],'duplicate post at doorway')
                    seen[s][k]=true
                    found=true
                end
            end
        end
        assert(found,'doorpost outside doorway')
    end
    for _,post in ipairs(groups.OutPost) do off=off+#fixture[post].vertices end
    for n,s in ipairs(p.walls) do
        local count=#fixture[groups.Wall[n]].vertices
        local lo,hi=bounds(off,count)
        off=off+count
        local dx=s[1]==s[3] and p.thickness/2 or 0
        local dz=s[2]==s[4] and p.thickness/2 or 0
        near(lo[1],math.min(s[1],s[3])-dx);near(hi[1],math.max(s[1],s[3])+dx)
        near(lo[3],math.min(s[2],s[4])-dz);near(hi[3],math.max(s[2],s[4])+dz)
        near(lo[2],p.height);near(hi[2],p.height+p.wallHeight)
    end
    assert(off==#vertices+1)
    -- Check joins: every wall endpoint meets another wall or a doorway, with
    -- no isolated partitions. A T junction may meet the middle of a wall.
    local all={};for _,s in ipairs(p.walls) do all[#all+1]=s end
    for _,s in ipairs(p.doors) do all[#all+1]=s end
    for _,s in ipairs(all) do for e=0,1 do
        local x,z=s[e*2+1],s[e*2+2];local found=false
        for _,t in ipairs(all) do if t~=s then
            local dx,dz=t[3]-t[1],t[4]-t[2]
            local u=((x-t[1])*dx+(z-t[2])*dz)/(dx*dx+dz*dz)
            if u>=-1e-6 and u<=1+1e-6 and math.abs(cross(x-t[1],z-t[2],dx,dz))<1e-5 then found=true end
        end end
        assert(found,'unconnected room endpoint')
    end end
    for _,angle in ipairs({0,.7,math.pi/2,math.pi}) do
        heading=angle
        for _,s in ipairs(p.walls) do
            local mx,mz=(s[1]+s[3])*.5,(s[2]+s[4])*.5
            local dx,dz=s[3]-s[1],s[4]-s[2];local l=math.sqrt(dx*dx+dz*dz)
            local ax,az=world(mx-dz/l,mz+dx/l);local bx,bz=world(mx+dz/l,mz-dx/l)
            assert(not renderer.ClearShot(ax,az,bx,bz),'visible wall must block fire')
        end
        for _,s in ipairs(p.doors) do
            local mx,mz=(s[1]+s[3])*.5,(s[2]+s[4])*.5
            local dx,dz=s[3]-s[1],s[4]-s[2];local l=math.sqrt(dx*dx+dz*dz)
            local ax,az=world(mx-dz/l,mz+dx/l);local bx,bz=world(mx+dz/l,mz-dx/l)
            assert(renderer.ClearShot(ax,az,bx,bz),'door opening must admit fire')
        end
    end
    renderer.Raise(3);near(model(id)[14],m[14]+3)
    renderer.Raise(0);near(model(id)[14],m[14])
    local exported={};for id in pairs(visible) do exported[fixture[id].name]=model(id) end
    results[#results+1]={plan=p,visible=exported}
end
-- Rebuilding a previous variant cannot compound parent/child transforms.
renderer.Place(1);renderer.Raise(0)
for name,m in pairs(results[1].visible) do for i,v in ipairs(model(map[name])) do near(v,m[i]) end end
local function json(v)
    if type(v)=='number' then return tostring(v) end
    if type(v)=='string' then return string.format('%q',v) end
    local parts={}
    if #v>0 then for _,x in ipairs(v) do parts[#parts+1]=json(x) end;return '['..table.concat(parts,',')..']' end
    for k,x in pairs(v) do parts[#parts+1]=json(k)..':'..json(x) end
    return '{'..table.concat(parts,',')..'}'
end
if RAID_RESULTS then
    local out=assert(io.open(RAID_RESULTS,'w'))
    out:write(json(results));out:close()
end
print('PASS: all four real-model room layouts, connected corners, baked meshes, rotated line-of-fire, whole-room lift and rebuild stability')
