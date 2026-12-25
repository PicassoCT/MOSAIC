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
    -- Each layout combines the authored walls, end posts and door assemblies.
    -- Recoil's piece transforms have only uniform scale. The different wall
    -- lengths are baked into the meshes, and only the lift is animated.
    local layouts = assert(groups.RaidLayout, 'RaidIcon lacks room layouts')
    assert(#layouts == #M.layouts, 'incomplete raid room layouts')
    local active
    local function bounds()
        local xmin,xmax,zmin,zmax,y=math.huge,-math.huge,math.huge,-math.huge,0
        for _,id in ipairs(groups.Corner) do
            local m={Spring.GetUnitPieceMatrix(owner,id)}
            xmin,xmax=math.min(xmin,m[13]),math.max(xmax,m[13])
            zmin,zmax=math.min(zmin,m[15]),math.max(zmax,m[15])
            y=y+m[14]
        end
        return xmin,xmax,zmin,zmax,y/#groups.Corner
    end
    -- The four meshes have identity binds under the same Y-up import root.
    -- Move uses parent units, while the plan uses scaled model units.
    local scale = select(6, Spring.GetUnitPieceMatrix(owner,layouts[1]))
    assert(scale > 0, 'invalid raid model scale')
    function R.Place(index)
        R.plan=M.Plan(index,bounds())
        if active then Hide(active) end
        active=layouts[index]
        Show(active)
        return R.plan
    end
    function R.Raise(lift)
        Move(active, z_axis, lift / scale, 0)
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
