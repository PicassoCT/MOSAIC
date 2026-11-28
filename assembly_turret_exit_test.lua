-- Production gadget with a native factory-release boundary and physical obstacles.
local function world()
    local w={frame=10,units={},moves={},logs={},buildTests=0}
    local defs={
        [1]={name='antagonassembly',xsize=8,zsize=8},
        [2]={name='protagonassembly',xsize=8,zsize=8},
        [3]={name='ground_turret_mg',xsize=2,zsize=2,speed=0,customParams={baseclass='turret'}},
        [4]={name='house_asian0',xsize=8,zsize=8},
        [5]={name='sandbags',xsize=2,zsize=2},
        [6]={name='walker',xsize=2,zsize=2,speed=60},
        [7]={name='otherfactory',xsize=8,zsize=8},
        [8]={name='moving_turret',xsize=2,zsize=2,speed=30,customParams={baseclass='turret'}},
    }
    function w:add(id,def,x,z,sx,sz)
        self.units[id]={def=def,team=1,x=x,z=z,y=0,sx=sx or 16,sy=20,sz=sz or 16,
            ox=0,oy=0,oz=0,heading=0,blocking=true,front={0,0,1},up={0,1,0},right={1,0,0},
            hp=100,experience=3,firestate=0,orders={{id=20,params={99}}}}
        return self.units[id]
    end
    local S={
        GetUnitDefID=function(id)return w.units[id] and w.units[id].def end,
        ValidUnitID=function(id)return w.units[id]~=nil end,
        GetUnitIsDead=function()return false end,
        GetUnitTeam=function(id)return w.units[id].team end,
        GetUnitPosition=function(id)
            local u=w.units[id];if u then return u.x,u.y,u.z,u.mx or u.x,u.y,u.mz or u.z end
        end,
        GetUnitCollisionVolumeData=function(id)local u=w.units[id];return u.sx,u.sy,u.sz,u.ox,u.oy,u.oz end,
        GetUnitVectors=function(id)local u=w.units[id];return u.front,u.up,u.right end,
        GetUnitBuildFacing=function(id)return w.units[id].facing or 0 end,
        GetUnitHeading=function(id)return w.units[id].heading end,
        GetUnitTransporter=function(id)return w.units[id].transport end,
        GetUnitBlocking=function(id)return w.units[id].blocking end,
        GetAllUnits=function()local ids={};for id in pairs(w.units)do ids[#ids+1]=id end;table.sort(ids);return ids end,
        GetGroundHeight=function(x,z)return 0 end,
        Pos2BuildPos=function(def,x,y,z)return math.floor(x/8+.5)*8,y,math.floor(z/8+.5)*8 end,
        TestBuildOrder=function(def,x,y,z,facing)
            w.buildTests=w.buildTests+1
            assert(x>=0 and z>=0 and x<=2048 and z<=2048)
            if w.ground then return w.ground(x,z) end
            return 2
        end,
        GetGameFrame=function()return w.frame end,
        SetUnitPosition=function(id,x,z)
            assert(w.frame>10,'do not relocate during factory callbacks')
            local u=w.units[id];u.x,u.z,u.y=x,z,0
            w.moves[#w.moves+1]={id=id,x=x,z=z}
        end,
        MoveCtrl={IsEnabled=function(id)return w.units[id].controlled end},
        Echo=function(line)w.logs[#w.logs+1]=line end,
    }
    local env=setmetatable({gadget={},Spring=S,UnitDefs=defs,Game={mapSizeX=2048,mapSizeZ=2048,squareSize=8},
        GG={houseHasSafeHouseTable={[50]=10}},VFS={Include=function()end},
        getHouseTypeTable=function()return {[4]=true}end,
        gadgetHandler={IsSyncedCode=function()return true end}}, {__index=_G})
    local file='luarules/gadgets/game_assembly_turret_exit.lua'
    local chunk
    if setfenv then chunk=setfenv(assert(loadfile(file)),env) else chunk=assert(loadfile(file,'t',env)) end
    chunk();w.gadget=env.gadget;w.env=env
    w:add(10,1,1024,1024,100,100).blocking=false
    w:add(50,4,1024,1024,180,140).blocking=false
    w:add(20,3,1024,1024).y=80
    function w:finish(id,factory)
        factory=factory or 10
        self.gadget:UnitFromFactory(id,self.units[id].def,self.units[id].team,factory,self.units[factory].def)
    end
    function w:tick(frame)self.frame=frame;self.gadget:GameFrame(frame)end
    return w
end
local w=world()
w:finish(20);assert(#w.moves==0);w:tick(10);assert(#w.moves==0);w:tick(11)
assert(#w.moves==1 and w.units[20].y==0)
assert(w.units[20].z>1024+70+8,'turret must be outside the actual host, not only the assembly')
assert(w.units[20].hp==100 and w.units[20].experience==3 and w.units[20].firestate==0)
assert(w.units[20].orders[1].params[1]==99,'placement must preserve player orders')
local first=w.moves[1]
w:add(21,3,1024,1024);w:finish(21);w:tick(12)
assert(#w.moves==2 and (math.abs(w.units[21].x-first.x)>=24 or math.abs(w.units[21].z-first.z)>=24),
    'successive turrets must not stack')
w:tick(60);assert(#w.moves==2,'delivery must happen once')

-- Sandbags, nonblocking adjacent houses and native terrain/feature checks.
w=world()
w:add(60,5,1024,1128,100,24)
w:add(61,4,1150,1100,120,120).blocking=false
w.ground=function(x,z)
    if x<=1024 then return 0 end -- water/slope/build-mask rejection
    if z<900 then return 2,77 end -- reclaimable feature is not a clear destination
    if z<1000 then return 1 end -- mobile obstruction
    return 3
end
w:finish(20);w:tick(11);assert(#w.moves==1)
local p=w.moves[1]
assert(p.x>1024 and p.z>=1000)
assert(math.abs(p.x-1024)>=66 or math.abs(p.z-1128)>=28,'must clear sandbags')
assert(math.abs(p.x-1150)>=76 or math.abs(p.z-1100)>=76,'must clear nonblocking houses')

-- The live rotated collision box includes mid-position and local offsets.
w=world()
local host=w.units[50]
host.sx,host.sz,host.ox,host.oz=360,100,80,20
host.front,host.right={1,0,0},{0,0,-1};host.mx,host.mz=1040,1048
w:finish(20);w:tick(11);assert(#w.moves==1)
p=w.moves[1]
assert(math.abs(p.x-1060)>=50+8 or math.abs(p.z-968)>=180+8,'must clear rotated offset host')

-- A map-edge assembly searches its other sides; blocked exits retry without
-- forcing an overlap, destroying the turret or repeatedly flooding the log.
w=world();w.units[10].x,w.units[10].z=70,70;w.units[50].x,w.units[50].z=70,70
w.units[20].x,w.units[20].z=70,70;w.units[10].heading=32768
w.ground=function()return 0 end
w:finish(20);w:tick(11);assert(#w.moves==0 and #w.logs==1)
local calls=w.buildTests;w:tick(12);assert(w.buildTests==calls)
w:tick(41);assert(#w.moves==0 and #w.logs==1)
w.ground=nil;w:tick(71);assert(#w.moves==1 and w.units[20].x>=8 and w.units[20].z>=8)

-- Only stationary turrets released by the two building assemblies qualify.
for _,change in ipairs({
    function(s)s.units[20].def=6 end,
    function(s)s.units[20].def=8 end,
    function(s)s.units[10].def=7 end,
}) do
    w=world();change(w);w:finish(20);w:tick(11);assert(#w.moves==0)
end
w=world();w.units[10].def=2;w:finish(20);w:tick(11);assert(#w.moves==1)
-- The native completion event works without a house for standalone assemblies.
w=world();w.env.GG.houseHasSafeHouseTable={};w.units[50]=nil
w:finish(20);w:tick(11);assert(#w.moves==1)
for _,change in ipairs({
    function(s)s.units[20].team=2 end,
    function(s)s.units[20].transport=99 end,
    function(s)s.units[20].controlled=true end,
    function(s)s.gadget:UnitDestroyed(20);s.units[20]=nil end,
}) do
    w=world();w:finish(20);change(w);w:tick(11);assert(#w.moves==0)
end
print('PASS: assembly turret release, host bounds, rotated offsets, sandbags, terrain/features, map edges, retries, spacing, preserved state and eligibility')
