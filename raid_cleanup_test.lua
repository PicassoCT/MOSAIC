local file=assert(io.open('luarules/gadgets/game_ProjectileImpacts.lua'));local text=file:read('*a'):gsub('\r\n','\n');file:close()
local first=assert(text:find('   raidEventStreamFunction = function(',1,true))
local last=assert(text:find('    function postInterrogationCleanUp(',first,true))
local source=dofile('tests/fixtures/gadget_api_caches.lua')(text,text:sub(first,last-1))
local function scenario(reason, mutate)
 local alive,distances,logs,destroyed={[10]=true,[11]=true,[20]=true,[21]=true},{},{},{}
 local callback,pack
 local GG={InterrogationTable={},HouseRaidIconMap={},raidStatus={},myParent={},DisguiseCivilianFor={[21]=20}}
 GG.EventStream={CreateEvent=function(_,fn,p)callback,pack=fn,p end}
 local exposure=false
 local raidExposure={Begin=function(id)assert(id==20);exposure=true end,End=function(id)assert(id==20);exposure=false end}
 local nextID=100
 local env=setmetatable({GG=GG,raidExposure=raidExposure,raidStates={Aborted='aborted'},raidResultStates={},
  GameConfig={espionage={raids={range=100}}},
  doesUnitExistAlive=function(id)return alive[id]==true end,
  distanceUnitToUnit=function(id)return distances[id] or 10 end,
  isEngagedInAnotherRaidAlready=function()return false end,
  conditionalEcho=function()end,echo=function()end,Command=function()end,makeHouseVisible=function()end,
  spGetUnitTeam=function(id)return id==10 and 1 or 2 end,
  createUnitAtUnit=function()nextID=nextID+1;alive[nextID]=true;return nextID end,
  Spring={GetGameFrame=function()return 1 end,SetUnitHealth=function()end,SetUnitNoSelect=function()end,SetUnitRulesParam=function()end,
   Echo=function(s)logs[#logs+1]=s end,DestroyUnit=function(id)alive[id]=false;destroyed[id]=true end},
 },{__index=_G})
 assert(load(source,'raid stream','t',env))()
 env.raidEventStreamFunction(10,1,1,0,false,1,20,2,2,'icon_raid',11)
 assert(exposure,'raid must expose its attacker immediately')
 assert(callback(1,2,pack)==33,'raid must keep ticking')
 local icon,plate=pack.IconID,pack.basePlateID
 assert(icon and plate and GG.HouseRaidIconMap[11]==icon and pack.visibleRaiderID==21)
 assert(logs[1]:find('raider=20 body=21',1,true),'audit must identify real and visible raider')
 mutate(alive,distances,pack,GG)
 assert(callback(1,33,pack)==nil,'ended raid must stop scheduling')
 assert(not exposure,'cleanup must release temporary exposure')
 assert(not GG.HouseRaidIconMap[11] and not GG.InterrogationTable[10] and not GG.raidStatus[icon])
 assert(not alive[icon] and not alive[plate],'raid objects survived cleanup')
 assert(logs[#logs]:find('reason='..reason,1,true),'missing end reason '..reason)
end
scenario('raider_out_of_range',function(_,d)d[21]=200 end)
scenario('raider_out_of_range',function(_,d)d[20]=200 end)
scenario('raider_body_destroyed',function(a)a[21]=false end)
scenario('raider_destroyed',function(a)a[20]=false end)
scenario('target_or_host_destroyed',function(a)a[10]=false end)
scenario('target_or_host_destroyed',function(a)a[11]=false end)
scenario('icon_destroyed',function(a,_,p)a[p.IconID]=false end)
print('PASS: raid cleanup after real/visible raider departure/death, target/host death and icon removal; auditable identities and reasons')
