VFS={Include=function(path) return dofile(path) end}
local policy=dofile('luarules/configs/material_economy.lua')
local cfg=policy.smuggler
local defs,names={},{}
for i,name in ipairs({cfg.name,cfg.product,cfg.carriers[1],cfg.payload,'ground_tank_day','air_copter_mg','operativeinvestigator','house_asian0',cfg.destination}) do
 defs[i]={id=i,name=name,speed=(i==5 or i==6) and 60 or 0,canFly=i==6}
 names[name]=defs[i]
end
local carriers={}
for _,name in ipairs(cfg.carriers) do
 assert(name:match('^truck_arab[0-5]$'), 'cargo must ride in an older pickup')
 local f=assert(io.open('objects3d/'..name..'.dae'))
 assert(f:read('*a'):find('name="attachPoint"',1,true))
 f:close()
 if not names[name] then
  names[name]={id=#defs+1,name=name}
  defs[#defs+1]=names[name]
 end
 carriers[names[name].id]=true
end
local u,pay,orders,nextID={},0,{},100
local function add(id,def,team,x,z,built)
 u[id]={id=id,def=def,team=team,x=x or 100,z=z or 1000,built=built or 1,active=true,rules={}}
 return u[id]
end
local function all() local r={};for id,v in pairs(u) do if not v.dead then r[#r+1]=id end end;table.sort(r);return r end
-- Team 4 shares team 1's sight. Team 3 is a separate, dynamic ally of team 2.
local allyOf={[0]=10,11,12,13,11}
local vision,queries,allied=false,0,true
local S={GetGaiaTeamID=function() return 0 end,ValidUnitID=function(id) return u[id]~=nil end,
 GetTeamList=function() return {0,1,2,3,4} end,
 GetTeamAllyTeamID=function(team) return allyOf[team] end,
 IsPosInLos=function(x,y,z,ally)
  assert(x==100 and y==0 and z==1000)
  queries=queries+1
  if ally==11 then return vision end
  assert(ally==13,'owner, Gaia or invalid sight query')
  return true
 end,
 GetUnitIsDead=function(id) return not u[id] or u[id].dead end,GetUnitTeam=function(id) return u[id].team end,
 GetUnitDefID=function(id) return u[id] and u[id].def end,GetAllUnits=function()error('departure scanned the whole city')end,
 GetTeamUnitsByDefs=function(team,def)
  assert(team==2 and def==9)
  local r={}
  for _,id in ipairs(all())do if u[id].team==team and u[id].def==def then table.insert(r,1,id)end end
  return r
 end,
 GetUnitHealth=function(id) if u[id] and not u[id].dead then return 100,100,u[id].stun or 0,0,u[id].built end end,
 GetUnitIsActive=function(id) return u[id].active end,GetUnitPosition=function(id) return u[id].x,0,u[id].z end,
 GetUnitRulesParam=function(id,k) return u[id].rules[k] end,SetUnitRulesParam=function(id,k,v) u[id].rules[k]=v end,
 SetUnitNeutral=function(id,v) u[id].neutral=v end,
 SetUnitAlwaysVisible=function(id,v) u[id].visible=v end,
 SetUnitCloak=function(id,v) u[id].cloaked=v end,SetUnitStealth=function(id,v) u[id].stealth=v end,
 AreTeamsAllied=function(a,b)
  return allyOf[a]==allyOf[b] or (allied and ((a==2 and b==3) or (a==3 and b==2)))
 end,GetUnitIsBuilding=function(id) return u[id].making end,
 GetUnitsInCylinder=function(x,z,r) local a={};for _,id in ipairs(all()) do
  if (u[id].x-x)^2+(u[id].z-z)^2<=r*r then a[#a+1]=id end end;return a end,
 GetGroundHeight=function() return 0 end,TestMoveOrder=function() return true end,
 CreateUnit=function(name,x,y,z,facing,team) nextID=nextID+1;add(nextID,names[name].id,team,x,z);return nextID end,
 GetUnitPieceMap=function() return {attachPoint=1} end,
 UnitAttach=function(id,payload) u[payload].parent=id end,GetUnitTransporter=function(id) return u[id].parent end,
 GiveOrderToUnit=function(id,cmd,p) orders[#orders+1]={id=id,cmd=cmd,p=p} end,
 DestroyUnit=function(id) u[id].dead=true end,
 AddTeamResource=function(team,res,v) assert(team==2 and res=='energy');pay=pay+v end}
local G={MaterialEconomy={Side=function(t) return t==2 and 'antagon' or 'protagon' end}}
local api=dofile('luarules/gadgets/include/smuggler_outposts.lua').New(S,G,{mapSizeX=4000,mapSizeZ=4000},defs,names,{MOVE=10,STOP=0},policy)
assert(api.CanCreate(1,99,2,100,1000));assert(not api.CanCreate(1,99,2,2000,2000))
assert(not api.CanCreate(1,99,1,100,1000));assert(not api.CanCreate(1,99,2,-100,1000))
assert(not api.CanCreate(2,99,2));assert(api.CanCreate(3,99,2))
add(10,1,2);api.Track(10,1,2);assert(u[10].cloaked)
assert(api.CanCreate(2,10,2));u[10].built=.5;assert(not api.CanCreate(2,10,2));u[10].built=1
add(20,2,2,100,1000,.1);api.Track(20,2,2,10);u[10].making=20
assert(api.BuildStep(10,2,20,2,.1));assert(not api.BuildStep(11,2,20,2,.1))
u[10].active=false;assert(not api.BuildStep(10,2,20,2,.1));u[10].active=true
add(30,8,0,1800,1000)
add(31,8,0,390,1000) -- just inland, too close to the departure area
add(32,9,3,480,1000) -- wrong team
add(33,9,2,520,1000,.83) -- still building
add(34,9,2,1800,1000)
add(35,9,2,2400,1000)
add(36,9,2,100,2700) -- exact tie, higher ID visited first
api.Frame(15)
assert(#orders==1 and carriers[u[orders[1].id].def],'productive batch must send a refugee truck')
local truck=orders[1].id;assert(orders[1].p[1]==1800 and orders[1].p[3]==1000,'truck not going into city')
local payload=truck+1;assert(u[payload].parent==truck and u[truck].team==0)
assert(u[truck].neutral and u[payload].neutral,'Gaia ownership alone permits automatic fire at the refugee convoy')
local before=nextID
api.Frame(315);assert(nextID==before,'stalled production spawned trucks')
u[20].built=.4;api.Frame(330);assert(nextID==before+2,'resumed production failed to send traffic')
u[20].built=1;api.Finish(20,2,2);assert(pay==cfg.batchMaterial)
api.Finish(20,2,2);assert(pay==cfg.batchMaterial,'duplicate completion paid twice')
api.Frame(331);assert(u[20].dead)
u[10].making=nil
api.Frame(345)
assert(nextID==before+4 and u[nextID].parent==nextID-1 and u[nextID-1].visible and u[nextID].visible,
 'completion must send one visible loaded truck even while idle')
api.Frame(375);assert(nextID==before+4,'duplicate completion sent another truck')
add(23,2,2,100,1000,.1);api.Track(23,2,2,10);u[23].built=1;api.Finish(23,2,2)
assert(pay==2*cfg.batchMaterial)
S.TestMoveOrder=function() return false end
api.Frame(390);assert(nextID==before+4,'truck spawned on impassable terrain')
S.TestMoveOrder=function(_,x,_,z) return (x-100)^2+(z-1000)^2>200^2 end
api.Frame(420);assert(nextID==before+6 and u[nextID].parent==nextID-1,'blocked delivery did not retry')
api.Frame(450);assert(nextID==before+6 and pay==2*cfg.batchMaterial)

-- Foreign or unfinished/captured factories cannot cash free products.
add(21,2,2);api.Finish(21,2,2);assert(pay==2*cfg.batchMaterial)
add(22,2,2,100,1000,.5);api.Track(22,2,2,10);api.Capture(10);u[10].team=1
assert(not api.BuildStep(10,2,22,2,.1));api.Finish(22,2,1);assert(pay==2*cfg.batchMaterial)
u[10].team=2
-- Without LOS, proximity alone still requires hostile mobile ground military.
add(40,5,2,110,1000);add(41,6,1,120,1000);add(42,7,1,130,1000)
api.Frame(465);assert(u[10].cloaked and api.Cloak(10))
add(43,5,0,150,1000);api.Frame(480)
assert(not u[10].cloaked and u[10].rules.smuggler_revealed==1 and not api.Cloak(10))
assert(not u[43].neutral,'hostile vehicles must remain valid targets')
for id,route in pairs(G.SmugglerTraffic) do
 assert(u[id].neutral and u[route.payload].neutral,'reveal exposed a pickup or its passengers to automatic fire')
end
u[43].dead=true;api.Frame(495);assert(not api.Cloak(10),'discovered outpost recloaked')
-- Destroying the outpost does not magically remove trucks already en route.
api.Remove(10);assert(not u[truck].dead)
u[truck].x=1800;api.Frame(510);assert(u[truck].dead and u[payload].dead,'arriving convoy leaked units')
-- Target changes after departure, including losing all eligible safehouses.
local second=truck+2
assert(carriers[u[second].def] and u[truck].def~=u[second].def)
u[34].team=3
api.Frame(525)
assert(G.SmugglerTraffic[second].goal.id==36)
u[35].dead=true;u[36].dead=true;api.Frame(540)
assert(not G.SmugglerTraffic[second].goal and orders[#orders].cmd==0)
-- A completed batch waits for a valid receiver, never the map centre.
add(50,1,2);api.Track(50,1,2)
add(51,2,2,100,1000,.1);api.Track(51,2,2,50);api.Finish(51,2,2)
local last=nextID;api.Frame(555);assert(nextID==last)
u[33].built=1
api.Frame(585);assert(nextID==last+2)
local r=G.SmugglerTraffic[nextID-1]
assert(r and r.goal.id==33 and r.team==2 and carriers[u[nextID-1].def])
assert((u[nextID-1].x-r.goal.x)^2+(u[nextID-1].z-r.goal.z)^2>160^2)
api.Frame(630);assert(G.SmugglerTraffic[second].goal.id==33)
-- The vehicle gadget clears neutrality on hijack. The route must not reapply it.
local stolen=nextID-1
u[stolen].team=1;S.SetUnitNeutral(stolen,false)
api.Frame(645)
assert(not G.SmugglerTraffic[stolen] and not u[stolen].neutral and not u[stolen].dead)
api.Frame(9000);assert(not next(G.SmugglerTraffic))
-- A disguised scout provides sight even though the cloaked post is not yet a visible unit.
u[42].cloaked=true
u[41].dead=true
queries=0
api.Frame(9015)
assert(queries==1 and api.Cloak(50),'shared sight must be checked once, allied sight ignored')
vision=true
api.Frame(9030)
assert(not api.Cloak(50) and u[50].cloaked==false and u[50].stealth==false)
assert(u[50].rules.smuggler_revealed==1 and u[42].cloaked,'scouting exposed the observer')
vision=false
queries=0
api.Frame(9045)
assert(queries==0 and not api.Cloak(50),'lost sight retriggered discovery or allowed recloak')
add(52,1,2);api.Track(52,1,2)
allied=false
api.Frame(9060)
assert(not api.Cloak(52),'changed alliances did not update discovery')
print('PASS: enemy sight, shared vision, live alliances and permanent discovery')
print('PASS: older pickups, nearest completed team safehouse, capture, rerouting and waiting')
print('PASS: border and faction placement, paid production, stalls, bounded inbound traffic, one-time payout, captures, ground military discovery and convoy cleanup')
