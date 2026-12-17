local path='luarules/gadgets/gfx_raid_interiors.lua'
local alive={[1]=true,[2]=true,[3]=true,[4]=true,[5]=true}
local params,products={}, {[2]=3}
local shared={HouseRaidIconMap={[1]=4},houseHasSafeHouseTable={[1]=2}}
local spring={ValidUnitID=function(id)return alive[id]==true end,GetUnitIsDead=function(id)return not alive[id] end,
 GetUnitIsBuilding=function(id)return products[id]end,
 SetUnitRulesParam=function(id,key,v,access)assert(access.inlos and not access.public);params[id]=v end}
local env=setmetatable({gadget={},GG=shared,Spring=spring,gadgetHandler={IsSyncedCode=function()return true end}},{__index=_G})
assert(loadfile(path,'t',env))();env.gadget:Initialize()
assert(params[1]==1 and params[2]==1 and params[3]==1 and not params[4], 'hide all host geometry, interior and production; keep the raid board visible')
products[2]=5;env.gadget:GameFrame(5);assert(params[3]==0 and params[5]==1,'follow production changes')
shared.houseHasSafeHouseTable[1]=3;env.gadget:GameFrame(10)
assert(params[2]==0 and params[5]==0 and params[3]==1,'follow transformed interiors')
local function client(team)
 local draw,icons,noSelect={[3]=false,[5]=true},{[3]=true,[5]=false},{[3]=false}
 local f=0
 local S={ValidUnitID=spring.ValidUnitID,GetGameFrame=function()return f end,
  GetAllUnits=function()return {1,2,3,4,5}end,GetUnitRulesParam=function(id)return params[id]end,
  GetUnitNoDraw=function(id)return draw[id] or false end,UnitIconGetDraw=function(id)return icons[id]~=false end,
  GetUnitNoSelect=function(id)return noSelect[id] or false end,SetUnitNoSelect=function(id,v)noSelect[id]=v end,
  SetUnitNoDraw=function(id,v)draw[id]=v end,UnitIconSetDraw=function(id,v)icons[id]=v end}
 local E=setmetatable({gadget={},Spring=S,gadgetHandler={IsSyncedCode=function()return false end}},{__index=_G})
 assert(loadfile(path,'t',E))();E.gadget:Update()
 assert(draw[3] and not icons[3] and noSelect[3],team..' still sees/picks interior')
 assert(draw[1] and not icons[1] and noSelect[1],team..' still sees retained host walls')
 return function()f=f+5;E.gadget:Update();assert(draw[3]==false and icons[3]==true and not noSelect[3]);assert(not draw[1] and icons[1] and not noSelect[1],'host rendering not restored');assert(draw[5] and not icons[5],'unrelated rendering changed')end
end
local attacker,defender=client('attacker'),client('defender')
alive[4]=false;env.gadget:UnitDestroyed(4);assert(params[3]==0 and params[1]==0,'icon death must restore interior and host')
attacker();defender()
shared.HouseRaidIconMap[1]=5;env.gadget:GameFrame(15);assert(params[3]==1)
shared.houseHasSafeHouseTable[1]=nil;env.gadget:GameFrame(20)
assert(params[1]==1 and params[3]==0,'host remnants must stay hidden even without a surviving occupant')
env.gadget:Shutdown();assert(params[3]==0 and params[1]==0,'gadget shutdown leaked suppression')
print('PASS: interior/production/morph lifecycle, both clients hide models and icons, visibility restoration and private LOS-scoped publication')

-- Transparent launcher-step models have a separate Lua renderer that bypasses
-- engine noDraw. Exercise both renderer paths, not just the suppression flag.
for _,version in ipairs({'105.0','105.1.1'})do
 local rendered,masked={},true
 local noop=function()end
 local gl=setmetatable({CreateShader=function()return 1 end,GetUniformLocation=function()return 1 end,
  UnitRaw=function(id)rendered[id]=true end},{__index=function()return noop end})
 local S={ValidUnitID=function()return true end,GetAllUnits=function()return {2,3}end,
  GetUnitDefID=function(id)return id end,GetUnitRulesParam=function(id)return id==3 and masked and 1 or 0 end,
  UnitRendering={SetUnitLuaDraw=noop},SetUnitNoDraw=noop,SetUnitAlwaysUpdateMatrix=noop,Echo=noop,
  GetSpectatingState=function()return false,false end,GetMyAllyTeamID=function()return 1 end,
  GetCameraPosition=function()return 0,0,0 end,IsUnitInView=function()return true end,
  GetUnitIsCloaked=function()return false end,GetUnitLosState=function()return {los=true}end,
  GetUnitDrawPosition=function()return 0,0,0 end,GetGameSeconds=function()return 1 end,
  GetTeamColor=function()return 1,1,1 end,GetUnitTeam=function()return 1 end}
 local E=setmetatable({gadget={},Spring=S,gl=gl,GL={},Engine={version=version},UnitDefs={},UnitDefNames={icon_emc={id=88}},
  VFS={Include=noop,LoadFile=function()return ''end},getIconTypes=function()return {[2]=true,[3]=true}end,
  gadgetHandler={IsSyncedCode=function()return false end,AddSyncAction=noop}}, {__index=_G})
 assert(loadfile('luarules/gadgets/gfx_iconalphadraw.lua','t',E))();E.gadget:Initialize()
 local function draw()
  if version=='105.0' then E.gadget:DrawUnit(2);E.gadget:DrawUnit(3)else E.gadget:DrawWorld()end
 end
 draw();assert(rendered[2] and not rendered[3],version..': custom renderer drew hidden production model')
 masked=false;draw();assert(rendered[3],version..': production model failed to return after raid')
end
print('PASS: legacy and Recoil transparent icon renderers honor raid suppression and restoration')
