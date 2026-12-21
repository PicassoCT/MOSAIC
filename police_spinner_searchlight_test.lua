local frame,active,cloaked,carrier=0,1,false,nil
local visible={1,2}
local pools,beams,headlightDraws=0,0,0
local lastOrigin,lastPool
local function noop()end
Spring={GetGameFrame=function()return frame end,GetGameSpeed=function()return 1,1,false end,GetVisibleUnits=function()return visible end,
 GetUnitDefID=function(id)return id end,GetUnitRulesParam=function(id,key)
  assert(id==1,'non-spinner queried for searchlight state')
  return ({police_water_searchlight=active,police_water_search_x=100,police_water_search_z=200})[key]
 end,
 GetUnitPosition=function()return 110,542,210 end,GetUnitRadius=function()return 25 end,
 GetUnitIsCloaked=function()return cloaked end,GetUnitTransporter=function()return carrier end,
 GetCameraPosition=function()return 300,600,700 end,GetGroundHeight=function()return -100 end,
 GetUnitHealth=function()return 1,1,0,0,1 end}
gl=setmetatable({},{__index=function()return noop end})
-- gfx_night caches gl.Vertex at load, so feed captured vertices through a stable function.
local vertices
gl.Vertex=function(x,y,z)vertices[#vertices+1]={x,y,z}end
gl.BeginEnd=function(_,fn,...)
 vertices={};fn(...)
 if vertices[1] and vertices[1][2]==542 then beams=beams+1;lastOrigin=vertices[1]
 else pools=pools+1;lastPool=vertices end
end
GL={TRIANGLE_FAN=1,POLYGON=2,DST_COLOR=3,ONE=4,SRC_ALPHA=5,ONE_MINUS_SRC_ALPHA=6}
UnitDefs={[1]={name='house_spinner'},[2]={name='unrelated'}}
widget={};widgetHandler={GetViewSizes=function()return 1000,800 end,AddAction=noop,RemoveAction=noop}
VFS={Include=function()return function()return {SetEmissionOptions=noop,Draw=function()headlightDraws=headlightDraws+1 end}end end}
dofile('luaui/widgets_mosaic/gfx_night.lua');widget:Initialize();widget:Update(.1);widget:DrawWorld()
assert(beams==0 and pools==0,'daytime searchlight drawn')
frame=14400;widget:Update(.1);widget:DrawWorld()
assert(beams==1 and pools==1 and headlightDraws==2,'night beam missing with modern headlights enabled')
assert(lastOrigin[1]==110 and lastOrigin[3]==210,'beam does not originate at spinner')
assert(lastPool[2][1]==150 and lastPool[2][2]==0 and lastPool[2][3]==200,'pool lost entry point/water surface')
active=0;widget:DrawWorld();assert(beams==1,'finished search left beam')
active=1;cloaked=true;widget:DrawWorld();assert(beams==1)
cloaked=false;carrier=9;widget:DrawWorld();assert(beams==1)
carrier=nil;visible={2};widget:DrawWorld();assert(beams==1,'offscreen spinner leaked beam')
print('PASS: existing night cone geometry, modern-headlight compatibility, fixed water pool, daylight/visibility/retirement gates')
