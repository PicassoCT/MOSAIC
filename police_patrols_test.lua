local function harness()
 local h={frame=0,nextID=100,units={[10]={x=1000,y=0,z=1000,team=0}},officers={},orders={},destroyed={},spawns=0,blocked=false}
 local cfg={game={states={normal='normal'}},police={dispatch={durationFrames=2000},patrol={maxPatrols=1,
 firstVisitFrames=30,intervalFrames=2700,legTimeoutFrames=2700,visitTimeoutFrames=10800}}}
 local gg={BuildingTable={[10]={x=1000,z=1000}},GlobalGameState='normal',PoliceBribes={}}
 local spring={GetGaiaTeamID=function()return 0 end,GetGameFrame=function()return h.frame end,
 GetUnitTeam=function(id)return h.units[id] and h.units[id].team end,GetUnitRadius=function()return 100 end,
 GetGroundHeight=function()return h.water and -20 or 0 end,TestMoveOrder=function()return not h.blocked end,
 SetUnitRulesParam=function(id,k,v)h.units[id][k]=v end,
 GiveOrderToUnit=function(id,cmd,p)h.orders[id]={cmd=cmd,p=p}end}
 local function position(id)return h.units[id]end
 local function move(id,p)h.orders[id]={cmd=10,p={p.x,0,p.z}}end
 spring.CreateUnit=function(name,x,y,z,_,team)
  assert(gg.PoliceRoutineSpawn,'unit scripts need silent-mode flag during Create')
  h.nextID=h.nextID+1;local id=h.nextID;h.spawns=h.spawns+1
  h.units[id]={x=x,y=y,z=z,team=team,name=name};h.officers[id]={patrol=true};return id
 end
 spring.DestroyUnit=function(id,selfd,reclaimed)
  assert(not selfd and reclaimed and gg.PoliceRoutineBoarding==id,'boarding must not look like police casualties')
  h.destroyed[id]=true;h.units[id]=nil;h.officers[id]=nil
 end
 local env={Spring=spring,GG=gg,Game={mapSizeX=8000,mapSizeZ=8000},UnitDefNames={policetruck={id=1},riotpolice={id=2}},CMD={FIRE_STATE=45,MOVE_STATE=50,STOP=0}}
 setmetatable(env,{__index=_G});h.api=setfenv(assert(loadfile('luarules/gadgets/include/police_patrols.lua')),env)().New(cfg,h.officers,position,move)
 h.gg=gg
 function h.tick(f)h.frame=f;h.api.Update(f)end
 function h.arrive(id)local p=h.orders[id].p;h.units[id].x=p[1];h.units[id].z=p[3]end
 return h
end
local h=harness();h.tick(15);assert(h.spawns==0);h.tick(30);assert(h.spawns==1)
local car=101;assert(h.officers[car].patrol and h.gg.PoliceRoutinePatrol[car])
h.arrive(car);h.tick(45);assert(h.spawns==3,'exactly two officers exit')
local g=h.gg.PoliceRoutineGroups[car];assert(g.phase=='walking')
for leg=2,8 do
 for id in pairs(g.walkers)do h.arrive(id)end
 h.tick(45+leg*100)
end
h.tick(900);assert(g.phase=='returning','one complete circuit, not endless PATROL orders')
for id in pairs(g.walkers)do h.arrive(id)end
h.gg.GlobalGameState='anarchy';h.tick(1000)
assert(h.destroyed[102] and h.destroyed[103] and not h.destroyed[car])
assert(not h.officers[car].patrol and not next(h.gg.PoliceRoutineGroups))
h.tick(5000);assert(h.spawns==3,'crisis must not generate routine patrols')
for _,mode in ipairs({'blocked','water'})do
 h=harness();h[mode]=true;h.tick(30);assert(h.spawns==0,'unusable route spawned patrol: '..mode)
end
h=harness();h.tick(30);h.arrive(101);h.tick(45)
h.units[101]=nil;h.officers[101]=nil;h.tick(60)
assert(h.units[102] and h.units[103] and not h.officers[102].patrol,'car loss must release living pedestrians')
h=harness();h.tick(30);h.arrive(101);h.tick(45)
h.gg.PoliceBribes[102]=77;local order=h.orders[102];h.tick(200)
assert(h.orders[102]==order,'patrol overwrote a bribe')
h.gg.GlobalGameState='anarchy';h.tick(210);h.tick(220)
assert(h.units[102] and not h.officers[102].patrol,'bribed pedestrian must not vanish on return')
h=harness();h.tick(30);h.tick(2800)
assert(not h.officers[101].patrol,'unreachable parking must time out')
print('PASS: independent routine pool, two walkers, one block circuit, safe boarding, crisis stop, route rejection, car loss, bribery and timeout')
