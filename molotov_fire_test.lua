-- Real burn tick and client resource lifecycle. No game or GL driver required.
lowerkeys=function(t) return t end
local weapon=dofile('weapons/molotow.lua').molotow
assert(weapon.areaOfEffect==50 and weapon.customParams.spill_radius==50)
local civilian,vehicle={id=11,expires=21},{id=12,expires=28}
local damage,panic,ended={},0,0
GG={OnFire={[11]=civilian,[12]=vehicle},BurningOrder={civilian,vehicle}}
Spring={
    GetUnitIsDead=function() return false end, GetUnitDefID=function(id) return id end,
    GetUnitPosition=function() return 0,1,2 end,SetUnitNoSelect=function() end,
    SetUnitMoveGoal=function(id) assert(id==11);panic=panic+1 end,
    AddUnitDamage=function(id,n) damage[id]=(damage[id] or 0)+n end,
    SpawnCEG=function() error('legacy particle emitted') end,
}
gadget={};gadgetHandler={IsSyncedCode=function() return true end}
VFS={Include=function() end}
getGameConfig=function() return {game={culture='arabic'},military={fire={damagePerFrame=3}}} end
getCultureUnitModelTypes=function() return {[11]=true} end
setCivilianUnitInternalStateMode=function(id,mode) assert(id==11 and mode=='ENDED');ended=ended+1 end
dofile('luarules/gadgets/game_fire.lua')
for frame=1,28 do gadget:GameFrame(frame) end
assert(damage[11]==6 and damage[12]==9 and panic==2 and ended==1)
assert(next(GG.OnFire)==nil and #GG.BurningOrder==0)

local probes,allocated,deleted,submitted=0,0,0,{}
local noop=function() end
GL={QUADS=7,ONE=1}
Game={gameSpeed=30}
Spring.GetGameFrame=function() return 30 end
Spring.GetFrameTimeOffset=function() return 0 end
Spring.GetViewGeometry=function() return 1024,768,0,0 end
Spring.GetConfigInt=function() return 1 end
VFS.LoadFile=function(path) local f=assert(io.open(path));local text=f:read('*a');f:close();return text end
gl=setmetatable({
    CreateShader=function(config) assert(config.uniformInt.modelDepth==1);return 1 end,
    GetUniformLocation=function(_,name) return name end,
    CreateList=function(f) allocated=allocated+1;f();return allocated end,
    DeleteList=function() deleted=deleted+1 end,
    BeginEnd=function(_,fn) fn() end, CallList=function(id) submitted[#submitted+1]=id end,
    TextureInfo=function() probes=probes+1;return {xsize=1024,ysize=768} end,
    Texture=function() return true end,
},{__index=function() return noop end})
local renderer=assert(dofile('luaui/widgets_mosaic/include/fuel_fire_renderer.lua')())
local pool={fuelRadius=50,x=0,y=0,z=0,detail=0,opacity=1,seed=5,slope={0,0}}
local glow={burnRadius=8,x=0,y=0,z=0,opacity=1,seed=7}
renderer:Draw({pool},1)
assert(probes==0 and table.concat(submitted)=='2','far spill used scene depth or extra draws')
submitted={};pool.detail=.5
renderer:Draw({pool,pool,glow},1)
assert(probes==2 and table.concat(submitted)=='12123','depth must bind once per pass')
submitted={};pool.detail=1
Spring.GetConfigInt=function() return 0 end
renderer:Draw({pool},1)
assert(probes==2 and table.concat(submitted)=='2','no-deferred fallback lost fuel')
renderer:Shutdown()
assert(allocated==3 and allocated==deleted)
print('PASS: shared radius, burn damage, panic, expiry, depth budget, fallback and display list cleanup')
