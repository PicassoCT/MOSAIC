-- The exported meshes, not just their small ground-contact footprints, must
-- clear other props belonging to the SAME house on both placement passes.
VFS={Include=dofile}
local base=dofile('scripts/lib_house_asian_placeables.lua')
local standalone=base.withCatalogue(dofile('scripts/house_asian_standalone_placeable_catalog.lua'))
local function pool(planner)
    local names,pieces={},{}
    for name in pairs(planner.catalogue.pieces)do names[#names+1]=name end
    table.sort(names);for id,name in ipairs(names)do pieces[name]=id end
    return pieces
end
local road={aX=-100000,aZ=0,bX=100000,bZ=0,width=100000}
local function bounds(planner,p)
    local pose=planner.catalogue.pieces[p.name].poses[math.floor(p.rotation/(math.pi/4)+.5)+1]
    return {minX=p.moveX+pose.min[1],maxX=p.moveX+pose.max[1],
        minZ=p.moveZ+pose.min[3],maxZ=p.moveZ+pose.max[3]}
end
local function check(planner,result)
    assert(#result>=2,'clearance lost the minimum prop count on open dry ground')
    local large=false
    for i,p in ipairs(result)do
        large=large or planner.isLarge(p.name)
        local a=bounds(planner,p)
        for j=i+1,#result do
            local b=bounds(planner,result[j])
            assert(not (a.minX<b.maxX and a.maxX>b.minX and a.minZ<b.maxZ and a.maxZ>b.minZ),
                'same-house visible meshes overlap: '..p.name..' and '..result[j].name)
        end
    end
    assert(large,'clearance removed the required large prop')
end
-- This seed previously put Placeable9's lamp arm through Placeable037's tanks
-- while their base footprints remained disjoint.
local pieces=pool(standalone)
check(standalone,standalone.plan{pieces=pieces,seed=151,count=5,roads={road}})
for _,planner in ipairs({base,standalone})do
    local pieces=pool(planner)
    for seed=1,250 do
        check(planner,planner.plan{pieces=pieces,seed=seed,count=5})
        check(planner,planner.plan{pieces=pieces,seed=seed,count=5,roads={road}})
    end
    -- Separate units may reuse exactly the same space. Clearance is local to
    -- each plan, with no global spatial reservation or hidden selection state.
    local first=planner.plan{pieces=pieces,seed=151,count=5,roads={road}}
    local second=planner.plan{pieces=pieces,seed=151,count=5,roads={road}}
    assert(#first==#second)
    for i,p in ipairs(first)do
        local q=second[i]
        assert(p.name==q.name and p.x==q.x and p.z==q.z and p.rotation==q.rotation,
            'another house changed this unit\'s allowed prop placement')
    end
end
print('PASS: same-unit full-mesh clearance, known lamp/tank regression, 1000 normal/fallback layouts, large props and independent houses')
