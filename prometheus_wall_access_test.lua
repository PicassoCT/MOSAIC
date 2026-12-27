-- Simulate both bridge orientations without engine path requests or live blockers.
Game={mapSizeX=2048,mapSizeZ=2048}
UnitDefNames={ground_truck_mg={id=1,xsize=2,zsize=2},brehmerwall={id=2,xsize=4,zsize=8}}
UnitDefs={UnitDefNames.ground_truck_mg,UnitDefNames.brehmerwall,
    {name='protagonassembly'},{name='protagonsafehouse'},{name='antagonassembly'}}
UnitDefs[2].name='brehmerwall'
local units,water,impassable,solid,reads={},false,false,false,0
Spring={
    GetUnitDefID=function(id) return units[id].def end,
    GetUnitPosition=function(id) return units[id].x,0,units[id].z end,
    GetUnitBuildFacing=function(id) return units[id].facing end,
    GetUnitBlocking=function() return solid end,
    GetGroundHeight=function(x,z)
        reads=reads+1
        assert(reads<=33*33,'unbounded wall survey')
        return water and water(x,z) and -1 or 5
    end,
    TestMoveOrder=function(def,x,y,z,_,_,_,terrain,objects,center)
        assert(def==1 and terrain and not objects and not center)
        return not impassable or not impassable(x,z)
    end,
}
local factory=dofile('luarules/gadgets/prometheus/wall_access.lua')
local check=factory('protagonsafehouse','protagonassembly')
for dir=0,1 do
    local function pos(i,j) return {x=1024+(dir==0 and i or j),z=1024+(dir==0 and j or i)} end
    local slot={name='brehmerwall',facing=dir,pos=pos(0,0)}
    local function allowed(owned,pending,houses)
        reads=0
        return check(slot,owned or {},pending or {},houses or {})
    end
    local function outside(width)
        return function(x,z)return math.abs((dir==0 and z or x)-1024)>=width end
    end
    assert(allowed(),'open land')
    water=outside(64)
    assert(not allowed(),'last shore-to-shore crossing closed')
    water=false;impassable=outside(64)
    assert(not allowed(),'ignored engine truck passability')
    impassable=false;water=outside(160)
    assert(allowed(),'wide crossing still has room')
    units[1]=pos(0,-96);units[1].def=2;units[1].facing=dir
    local pending={{target='brehmerwall',pos=pos(0,96),facing=dir}}
    assert(allowed({1}) and allowed({},pending),'one flank should leave an exit')
    assert(not allowed({1},pending),'joint perimeter and containment orders closed the exit')
    local houses={{id=1,pos=units[1],def=UnitDefs[2]}}
    assert(allowed({},pending,houses),'passable house blocked road')
    solid=true;assert(not allowed({},pending,houses),'ignored solid house at shoreline')
    solid=false;water=false
    units[2]=pos(120,0);units[2].def=3
    assert(not allowed({2}) and reads==0,'assembly yard blocked')
    units[2].def=4
    assert(not allowed({2}),'future assembly at safehouse blocked')
    assert(not allowed({},{{target='protagonsafehouse',pos=units[2]}}),'pending yard blocked')
    units[2].def=5
    assert(not factory('antagonsafehouse','antagonassembly')(slot,{2},{},{}),'Antagon yard blocked')
end
print('PASS: engine truck passability, shore roads, overlapping plans, solid houses and assembly yards')
