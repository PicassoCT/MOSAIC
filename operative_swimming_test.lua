local function loadIn(path,env)
    setmetatable(env,{__index=_G})
    return setfenv(assert(loadfile(path)),env)()
end
local pos={0,0,0};local ground,carrier,frame=-100,nil,0
local turns,moves,cloaks={},{},{}
local names={'center','Torso','Head','UpArm1','UpArm2','LowArm1','LowArm2','UpLeg1','UpLeg2','LowLeg1','LowLeg2'}
local pieces={};for i,name in ipairs(names) do pieces[name]=i end
local spring={GetUnitPosition=function()return unpack(pos)end,GetGroundHeight=function()return ground end,
 GetUnitTransporter=function()return carrier end,GetGameFrame=function()return frame end,
 SetUnitCloak=function(_,value)cloaks[#cloaks+1]=value end,GetUnitPieceMap=function()return pieces end,
 GetUnitVelocity=function()return 1,0,0 end}
local policy=loadIn('scripts/lib_operative_swimming.lua',{Spring=spring})
local swim=policy.New(1,function(piece,axis,value)turns[piece..':'..axis]=value end,
 function(piece,axis,value)moves[piece..':'..axis]=value end)
assert(policy.InWater(1));swim.Update(false);assert(swim.Active() and cloaks[1]==false)
local arm=turns[pieces.UpArm1..':1'];frame=12;swim.Update(false)
assert(turns[pieces.UpArm1..':1']~=arm,'arms must actually stroke')
assert(turns[pieces.UpLeg1..':1']*turns[pieces.UpLeg2..':1']<0,'alternating kicks')
carrier=9;assert(not swim.InWater());swim.Update(false);assert(not swim.Active())
carrier=nil;pos[2]=80;swim.Update(false);assert(not swim.Active(),'airborne over ocean must not swim')
pos[2]=0;ground=-4;swim.Update(false);assert(swim.InWater() and not swim.Active(),'wading blocks cloak without prone pose')
ground=-100;swim.Update(false);assert(swim.Active())
turns={};swim.Update(true);assert(not swim.Active() and next(turns)==nil,'combat/death/hostage owns the body')
swim.Update(false);ground=5;pos[2]=5;swim.Update(false)
assert(not swim.Active() and moves[pieces.center..':2']==0,'restore shore pose')
for _,path in ipairs({'scripts/operativeInvestigatorScript.lua','scripts/operativePropagatorScript.lua','scripts/operativeassetscript.lua'}) do
 local f=assert(io.open(path));local source=f:read('*a');f:close()
 local wanted
 local env={swimming=swim,GG={},unitID=1,Spring=spring,COB={WANT_CLOAK=1},
  hasHumanShield=function()return false end,SetUnitValue=function(_,v)wanted=v end,
  setSpeedEnv=function()end,setSpeedEnvCached=function()end,restoreCollide=function()end,
  doesUnitExistAlive=function()return false end}
 spring.GetUnitRulesParam=function()return 0 end
 spring.UnitScript={SetUnitValue=env.SetUnitValue}
 setmetatable(env,{__index=_G})
 local library=assert(io.open('scripts/lib_mosaic.lua'))
 local guard=assert(library:read('*a'):match('(function ownsCivilianDisguise%b().-\n            end)'))
 library:close()
 setfenv(assert(loadstring(guard)),env)()
 for _,name in ipairs({'setWantCloak','transitionToUncloaked','transitionToCloaked'}) do
  local code=assert(source:match('(function '..name..'%([^\n]*\n.-\nend)'))
  setfenv(assert(loadstring(code)),env)()
 end
 ground=-20;pos[2]=0
 env.setWantCloak(true);assert(wanted==0,path..' accepted water cloak')
 assert(env.transitionToCloaked()=='decloaked' and wanted==0,path..' entered disguised state')
 ground=5;pos[2]=5;env.setWantCloak(true);assert(wanted==1,path..' blocked shore cloak')
end
local defs=dofile('gamedata/movedefs.lua');local water,land
for _,def in ipairs(defs) do if def.name=='OPERATIVE_SWIM' then water=def elseif def.name=='BIPEDAL' then land=def end end
assert(land.maxWaterDepth==5 and water.maxWaterDepth>10000)
assert(math.abs(1/water.depthModParams.constantCoeff-.3)<1e-8 and water.depthModParams.linearCoeff==0)
local f=assert(io.open('scripts/lib_UnitScript.lua'));local source=f:read('*a');f:close()
local env={Spring=spring};setmetatable(env,{__index=_G})
setfenv(assert(loadstring(source:match('(function isUnitFlying%([^\n]*\n.-\nend)'))),env)()
pos[2]=0;ground=-500;assert(env.isUnitFlying(1)==false,'sea surface mistaken for flight')
pos[2]=100;assert(env.isUnitFlying(1)==true)
local abstract={New=function(self,t)return setmetatable(t or {},{__index=self})end}
local stage=loadIn('units/antagon/launcherstep.lua',{Abstract=abstract,lowerkeys=function(t)return t end}).launcherstep
assert(stage.buildtime*7==14*60,'funded rocket stages must total fourteen minutes')
print('PASS: swimming, water cloak rejection in three real scripts, animation ownership, shore restoration, surface flight detection and 14-minute rocket')
