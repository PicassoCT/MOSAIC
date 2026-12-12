local function harness()
 local h={orders={},cloaked=true,vx=1,vz=0,blocked=false,team=2,def=2,carDef=1,
  positions={[1]={x=1100,y=0,z=1000},[2]={x=1500,y=0,z=1000}}}
 local cfg={police={nearMiss={operativeNames={operativeasset=true},incidentKinds={violence=true},chancePercent=35,
 cooldownFrames=2700,durationFrames=600,minimumRemainingFrames=360,minimumEscapeDistance=100,
 maximumEscapeDistance=1000,minimumCarDistance=260,maximumCarDistance=850,minimumGap=140,sideOffset=300,passDistance=220}}}
 local spring={GetUnitDefID=function(id)return id==1 and h.carDef or h.def end,GetUnitTeam=function()return h.team end,
 GetUnitIsCloaked=function()return h.cloaked end,GetUnitTransporter=function()return h.carrier end,
 GetUnitVelocity=function()return h.vx,0,h.vz end,GetGroundHeight=function()return h.water and -20 or 0 end,
 TestMoveOrder=function()return not h.blocked end,SetUnitCloak=function()error('near misses must not expose')end}
 local mathEnv=setmetatable({random=function()return h.roll or 1 end},{__index=math})
 local env={Spring=spring,math=mathEnv,Game={mapSizeX=8000,mapSizeZ=8000},UnitDefNames={policetruck={id=1},operativeasset={id=2}}}
 setmetatable(env,{__index=_G})
 h.api=setfenv(assert(loadfile('luarules/gadgets/include/police_near_misses.lua')),env)().New(cfg,
 function(id)return h.positions[id]end,function(id,goal)h.orders[#h.orders+1]={id=id,goal=goal}end)
 function h.state()return {incident={attacker=2,kind='violence',location={x=1000,z=1000},expires=5000}}end
 return h
end
local h=harness();local state=h.state()
assert(h.api.Update(1,state,100) and #h.orders==1 and state.incident.nearMissTried)
local goal=state.nearMiss.goal
assert(goal.x>h.positions[2].x and math.abs(goal.z-h.positions[2].z)==300)
h.positions[2]={x=2400,y=0,z=2000}
assert(h.api.Update(1,state,200) and #h.orders==1 and state.nearMiss.goal==goal,'detour tracked suspect')
assert(not h.api.Update(1,state,700) and state.nextOrder==0 and not state.nearMiss)
h.positions[2]={x=1500,y=0,z=1000};assert(not h.api.Update(1,state,710),'same incident repeated')
assert(not h.api.Update(1,h.state(),720),'team cooldown ignored')
assert(h.api.Update(1,h.state(),2800),'cooldown never recovers')
for _,mode in ipairs({'uncloaked','stationary','approachingCrime','water','transported','notOperative','notCar','blocked','chanceMiss','wrongIncident','tooLate','tooFar'})do
 h=harness();state=h.state()
 if mode=='uncloaked' then h.cloaked=false
 elseif mode=='stationary' then h.vx=0
 elseif mode=='approachingCrime' then h.vx=-1
 elseif mode=='water' then h.water=true
 elseif mode=='transported' then h.carrier=99
 elseif mode=='notOperative' then h.def=9
 elseif mode=='notCar' then h.carDef=9
 elseif mode=='blocked' then h.blocked=true
 elseif mode=='chanceMiss' then h.roll=100
 elseif mode=='wrongIncident' then state.incident.kind='cybercrime'
 elseif mode=='tooLate' then state.incident.expires=150
 elseif mode=='tooFar' then h.positions[1].x=100 end
 assert(not h.api.Update(1,state,100) and #h.orders==0,mode)
end
h=harness();state=h.state();assert(h.api.Update(1,state,100));h.api.Cancel(state);assert(not state.nearMiss)
h=harness();state=h.state();assert(h.api.Update(1,state,100));h.positions[1]=state.nearMiss.goal
assert(not h.api.Update(1,state,115),'arrival failed to resume investigation')
print('PASS: rare fixed drive-bys, no forced exposure/tracking, fleeing/cloak/type gates, clear land route, chance, cooldown, expiry, cancellation and arrival')
