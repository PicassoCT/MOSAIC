local function harness(control)
 local h={frame=0,nextID=100,units={[10]={x=1000,y=0,z=1000,team=0}},officers={},orders={},destroyed={},spawns=0,blocked=false}
 local cfg={game={states={normal='normal'}},police={dispatch={durationFrames=2000},patrol={trafficControl=control,maxPatrols=1,
 firstVisitFrames=30,intervalFrames=2700,legTimeoutFrames=2700,visitTimeoutFrames=10800}}}
 local gg={BuildingTable={[10]={x=1000,z=1000}},GlobalGameState='normal',PoliceBribes={}}
 local spring={GetGaiaTeamID=function()return 0 end,GetGameFrame=function()return h.frame end,
 GetUnitTeam=function(id)return h.units[id] and h.units[id].team end,GetUnitRadius=function()return 100 end,
 GetGroundHeight=function()return h.water and -20 or 0 end,TestMoveOrder=function()return not h.blocked end,
 SetUnitRulesParam=function(id,k,v)h.units[id][k]=v end,
 GiveOrderToUnit=function(id,cmd,p)h.orders[id]={cmd=cmd,p=p}end}
 if control then
  h.near,h.scans,h.limits,h.changes={11,12,13,14,15,16,17},0,{},0
  gg.CivilianTable={}
  for i=11,17 do gg.CivilianTable[i]={defID=i==12 and 4 or 3} end
  gg.CityParade={OwnsUnit=function(_,id) return id==13 end}
  gg.DisguiseCivilianFor={[14]=42}
  gg.CivilianVehicles={
   HasPoliceSpeed=function(id) return id==15 or h.limits[id]~=nil end,
   SetPoliceSpeed=function(id,record,factor)
    assert(id==11,'non-traffic vehicle affected')
    h.changes=h.changes+1;h.limits[id]=factor;return true
   end}
  spring.GetUnitsInCylinder=function(x,z,r,team)
   assert(team==0 and r==control.radius and x==h.units[101].x and z==h.units[101].z)
   h.scans=h.scans+1;return h.near
  end
  spring.GetUnitVelocity=function(id) return id==16 and 0 or 3,0,0 end
  spring.GetUnitTransporter=function(id) if id==17 then return 42 end end
 end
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
 setmetatable(env,{__index=_G});h.api=setfenv(assert(loadfile('luarules/gadgets/include/police_patrols.lua')),env)().New(cfg,h.officers,position,move,{[3]=true})
 h.gg=gg
 function h.tick(f)h.frame=f;h.api.Update(f)end
 function h.arrive(id)local p=h.orders[id].p;h.units[id].x=p[1];h.units[id].z=p[3]end
 return h
end
do
 local p=harness();p.tick(30)
 assert(p.api.Available(101))
 p.api.Reassign(101)
 assert(not p.officers[101].patrol and not p.gg.PoliceRoutinePatrol[101] and not p.gg.PoliceRoutineGroups[101])
 assert(p.units[101] and p.officers[101].expires==2030)
end
local h=harness();h.tick(15);assert(h.spawns==0);h.tick(30);assert(h.spawns==1)
local car=101;assert(h.officers[car].patrol and h.gg.PoliceRoutinePatrol[car])
h.arrive(car);h.tick(45);assert(h.spawns==3,'exactly two officers exit')
assert(not h.api.Available(car),'never strand a walking patrol')
h.api.Reassign(car)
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

local f=assert(io.open('scripts/lib_mosaic.lua'))
local settings=assert(f:read('*a'):match('trafficControl%s*=%s*(%b{})'))
f:close()
local control=assert(loadstring('return '..settings))()
assert(control.durationFrames==600 and control.speedFactor>0 and control.speedFactor<1)
local function checkpoint()
 local scene=harness(control)
 scene.tick(30);scene.tick(60);assert(scene.scans==0,'moving patrol queried traffic')
 scene.arrive(101);scene.tick(75);scene.tick(90)
 assert(scene.limits[11]==control.speedFactor and not scene.orders[11])
 return scene
end
h=checkpoint()
for frame=105,675,15 do h.tick(frame) end
assert(h.changes==1 and h.scans==20,'expected one scan per second and no repeated speed writes')
h.tick(690);assert(not h.limits[11] and h.changes==2)
h.tick(720);h.tick(750);assert(h.changes==2,'parked traffic retriggered')
h.near={};h.tick(780);h.tick(810);h.near={11};h.tick(840)
assert(h.changes==3 and h.limits[11],'returning vehicle missed a new pass')
h.api.Shutdown();assert(not h.limits[11])
h=checkpoint();h.near={};h.tick(300);assert(h.limits[11])
h.tick(690);assert(not h.limits[11],'car leaving radius never recovered')
h=checkpoint();h.gg.GlobalGameState='anarchy';h.tick(120);assert(not h.limits[11])
h=checkpoint();h.gg.CivilianTable[11]=nil;h.tick(120);assert(not h.limits[11])
print('PASS: patrol traffic control, single timed slowdown, exclusions, re-entry and recovery')
h=checkpoint()
-- Two parked cars in range see the same passer-by on successive scans.
local g=h.gg.PoliceRoutineGroups[101]
h.units[104]={x=h.units[101].x,z=h.units[101].z,team=0}
h.units[105]={x=h.units[102].x,z=h.units[102].z,team=0}
h.gg.PoliceRoutineGroups[104]={car=104,phase='walking',route=g.route,expires=g.expires,
    walkers={[105]={leg=2,nextOrder=1000,deadline=2000}}}
h.tick(120);assert(h.scans==3 and h.changes==1)
h.tick(690);assert(h.scans==5 and h.changes==2 and not h.limits[11])
h.tick(720);assert(h.changes==2)
print('PASS: overlapping traffic patrols do not stack or extend the same pass')
