-- Room partitions use the eight authored walls and the existing door assemblies.
-- Endpoints, in arena half-span units, are shared at every corner/junction.
local M = {}
local outer = {
    {-.8,-.8,-.8,.8}, {-.8,.8,.8,.8}, {.8,.8,.8,-.8}, {-.56,-.8,.8,-.8},
}
M.layouts = {
    {name='Offset L-room and side chamber', walls={
        {-.56,.18,.12,.18}, {.12,.18,.12,.8},
        {.12,-.8,.12,-.24}, {.12,-.24,.56,-.24},
    }, doors={{-.8,.18,-.56,.18},{.56,-.24,.8,-.24}}},
    {name='Staggered rooms and bent corridor', walls={
        {-.8,.28,-.48,.28}, {-.24,.28,-.24,.8},
        {.24,-.8,.24,-.28}, {.48,-.28,.8,-.28},
    }, doors={{-.48,.28,-.24,.28},{.24,-.28,.48,-.28}}},
    {name='T-junction', walls={
        {-.12,-.8,-.12,-.12}, {-.12,.12,-.12,.8},
        {-.12,.28,.22,.28}, {.46,.28,.8,.28},
    }, doors={{-.12,-.12,-.12,.12},{.22,.28,.46,.28}}},
    {name='Apartment rooms and shared hall', walls={
        {-.8,-.12,-.12,-.12}, {.12,-.12,.8,-.12},
        {.12,-.12,.12,.22}, {.12,.46,.12,.8},
    }, doors={{-.12,-.12,.12,-.12},{.12,.22,.12,.46}}},
}
local identity={1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1}
local function multiply(a,b)
    local c={}
    for col=0,3 do for row=1,4 do
        local v=0
        for k=0,3 do v=v+a[k*4+row]*b[col*4+k+1] end
        c[col*4+row]=v
    end end
    return c
end
local function inverse(m)
    local a,b,c,d,e,f,g,h,i=m[1],m[5],m[9],m[2],m[6],m[10],m[3],m[7],m[11]
    local det=a*(e*i-f*h)-b*(d*i-f*g)+c*(d*h-e*g)
    assert(math.abs(det)>1e-12,'raid piece has a singular parent transform')
    local r={(e*i-f*h)/det,(f*g-d*i)/det,(d*h-e*g)/det,0,
        (c*h-b*i)/det,(a*i-c*g)/det,(b*g-a*h)/det,0,
        (b*f-c*e)/det,(c*d-a*f)/det,(a*e-b*d)/det,0,0,0,0,1}
    for row=1,3 do r[12+row]=-(r[row]*m[13]+r[4+row]*m[14]+r[8+row]*m[15]) end
    return r
end
local function point(m,p)
    return {m[1]*p[1]+m[5]*p[2]+m[9]*p[3]+m[13],
        m[2]*p[1]+m[6]*p[2]+m[10]*p[3]+m[14],
        m[3]*p[1]+m[7]*p[2]+m[11]*p[3]+m[15]}
end
local function center(info)
    return {(info.min[1]+info.max[1])*.5,(info.min[2]+info.max[2])*.5,(info.min[3]+info.max[3])*.5}
end
function M.Plan(index,xMin,xMax,zMin,zMax,height)
    local layout=assert(M.layouts[index])
    local span=math.min(xMax-xMin,zMax-zMin)
    local cx,cz=(xMin+xMax)*.5,(zMin+zMax)*.5
    local function segment(s)
        return {cx+s[1]*span*.5,cz+s[2]*span*.5,cx+s[3]*span*.5,cz+s[4]*span*.5}
    end
    local plan={name=layout.name,walls={},doors={},height=height,wallHeight=span*.055,thickness=span*.012,index=index}
    for _,s in ipairs(outer) do plan.walls[#plan.walls+1]=segment(s) end
    for _,s in ipairs(layout.walls) do plan.walls[#plan.walls+1]=segment(s) end
    plan.doors[1]=segment({-.8,-.8,-.56,-.8})
    for _,s in ipairs(layout.doors) do plan.doors[#plan.doors+1]=segment(s) end
    return plan
end

function M.New(owner,groups)
    local R={}
    local map=Spring.GetUnitPieceMap(owner)
    local info,bind,parent,localBind={},{},{},{}
    for _,id in pairs(map) do
        info[id]=Spring.GetUnitPieceInfo(owner,id)
        bind[id]={Spring.GetUnitPieceMatrix(owner,id)}
    end
    for _,id in pairs(map) do
        parent[id]=map[info[id].parent]
        localBind[id]=multiply(inverse(bind[parent[id]] or identity),bind[id])
    end
    local function bounds()
        local xmin,xmax,zmin,zmax,y=math.huge,-math.huge,math.huge,-math.huge,0
        for _,id in ipairs(groups.Corner) do
            -- Matrices are raw model space. GetUnitPiecePosition would reflect
            -- X, and Move offsets would still be in the unscaled parent space.
            local m=bind[id]
            xmin,xmax=math.min(xmin,m[13]),math.max(xmax,m[13])
            zmin,zmax=math.min(zmin,m[15]),math.max(zmax,m[15]);y=y+m[14]
        end
        return xmin,xmax,zmin,zmax,y/#groups.Corner
    end
    local targets,order={},{}
    local function target(id,m)
        targets[id]=m;order[#order+1]=id
    end
    local function box(id,s,width,height,floorY)
        local b=info[id];local mid=center(b)
        local dx,dz=s[3]-s[1],s[4]-s[2]
        local length=math.sqrt(dx*dx+dz*dz);dx,dz=dx/length,dz/length
        -- Wall geometry is X-long, Y-thick, Z-up in the authored mesh.
        -- Explicit model-space bases replace its baked -90-degree X rotation.
        local sx=length/(b.max[1]-b.min[1])
        local sy=width/(b.max[2]-b.min[2])
        local sz=height/(b.max[3]-b.min[3])
        local m={dx*sx,0,dz*sx,0, -dz*sy,0,dx*sy,0, 0,sz,0,0,0,0,0,1}
        m[13]=(s[1]+s[3])*.5-m[1]*mid[1]-m[5]*mid[2]
        m[14]=floorY-sz*b.min[3]
        m[15]=(s[2]+s[4])*.5-m[3]*mid[1]-m[7]*mid[2]
        target(id,m)
    end
    function R.Place(index)
        targets,order={},{}
        local plan=M.Plan(index,bounds())
        assert(#groups.Wall>=#plan.walls and #groups.Door>=#plan.doors,'raid model lacks room pieces')
        for _,name in ipairs({'Wall','OutPost','Door','DoorPost'}) do
            for _,id in ipairs(groups[name]) do
                Hide(id)
                -- Restore descendants before positioning their assembly roots.
                Spring.SetUnitPieceMatrix(owner,id,localBind[id])
            end
        end
        for n,s in ipairs(plan.walls) do
            local id=groups.Wall[n]
            box(id,s,plan.thickness,plan.wallHeight,plan.height)
            Show(id)
            -- Authored endpoint meshes have off-centre pivots. Fit their actual
            -- bounds, rather than treating an emitter vertex as the wall end.
            for _,childName in ipairs(info[id].children or {}) do
                if childName:match('^OutPost') then
                    local child=map[childName]
                    local c=center(info[child])
                    local p=point(multiply(inverse(bind[id]),bind[child]),c)
                    local x,z=s[1],s[2]
                    if p[1]>center(info[id])[1] then x,z=s[3],s[4] end
                    local half=plan.thickness*.5
                    box(child,{x-half,z,x+half,z},plan.thickness,plan.wallHeight,plan.height)
                    Show(child)
                end
            end
        end
        for n,s in ipairs(plan.doors) do
            -- Rotate the mesh selection across variants so all four authored
            -- door assemblies remain in use, despite three openings per room.
            local leaf=groups.Door[(index+n-2)%#groups.Door+1]
            local root=parent[leaf]
            local other
            for _,name in ipairs(info[leaf].children or {}) do
                if name:match('^DoorPost') then other=map[name];break end
            end
            assert(root and other,'raid door hierarchy is incomplete')
            local a=center(info[root])
            local b=point(multiply(inverse(bind[root]),bind[other]),center(info[other]))
            local ex,ey=b[1]-a[1],b[2]-a[2]
            local native=math.sqrt(ex*ex+ey*ey);ex,ey=ex/native,ey/native
            local dx,dz=s[3]-s[1],s[4]-s[2]
            local length=math.sqrt(dx*dx+dz*dz);dx,dz=dx/length,dz/length
            local scale=length/native
            local sz=plan.wallHeight/(info[root].max[3]-info[root].min[3])
            local m={(dx*ex+dz*ey)*scale,0,(dz*ex-dx*ey)*scale,0,
                (dx*ey-dz*ex)*scale,0,(dz*ey+dx*ex)*scale,0,0,sz,0,0,0,0,0,1}
            m[13]=s[1]-m[1]*a[1]-m[5]*a[2]
            m[14]=plan.height-sz*info[root].min[3]
            m[15]=s[2]-m[3]*a[1]-m[7]*a[2]
            target(root,m)
            Show(root);Show(leaf);Show(other)
        end
        R.plan=plan
        return plan
    end
    function R.Raise(lift)
        local lifted={}
        for _,id in ipairs(order) do
            local m={unpack(targets[id])};m[14]=m[14]+lift
            lifted[id]=m
            -- Parents precede children, so marker offsets do not receive the
            -- global lift twice. Root conversion includes the imported scale.
            local p=lifted[parent[id]] or bind[parent[id]] or identity
            Spring.SetUnitPieceMatrix(owner,id,multiply(inverse(p),m))
        end
    end
    function R.ClearShot(x,z,tx,tz)
        if not R.plan then return true end
        local front,up,right=Spring.GetUnitVectors(owner)
        local ux,uy,uz=Spring.GetUnitPosition(owner)
        local function world(px,pz)
            return ux-right[1]*px+up[1]*R.plan.height+front[1]*pz,
                uz-right[3]*px+up[3]*R.plan.height+front[3]*pz
        end
        for _,s in ipairs(R.plan.walls) do
            local ax,az=world(s[1],s[2]);local bx,bz=world(s[3],s[4])
            if get_line_intersection(x,z,tx,tz,ax,az,bx,bz) then return false end
        end
        return true
    end
    return R
end
return M
