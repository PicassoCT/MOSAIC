local function loadIn(path,env)
    env.VFS={Include=dofile}
    setmetatable(env,{__index=_G})
    return setfenv(assert(loadfile(path)),env)()
end
local pos={0,0,0};local ground,carrier,frame=-100,nil,0
local turns,moves,cloaks={},{},{}
local swimRules,reports,ruleWrites={},0,0
local names={'center','Torso','Head','UpArm1','UpArm2','LowArm1','LowArm2','UpLeg1','UpLeg2','LowLeg1','LowLeg2'}
local pieces={};for i,name in ipairs(names) do pieces[name]=i end
local damage=0
local spring={AddUnitDamage=function(id,hp) damage=damage+hp end, GetUnitIsDead=function() return false end,
 GetUnitPosition=function()return unpack(pos)end,GetGroundHeight=function()return ground end,
 GetUnitTransporter=function()return carrier end,GetGameFrame=function()return frame end,
 SetUnitCloak=function(_,value)cloaks[#cloaks+1]=value end,GetUnitPieceMap=function()return pieces end,
 GetUnitVelocity=function()return 1,0,0 end,
 GetUnitRulesParam=function(_,key)return swimRules[key]end,
 SetUnitRulesParam=function(_,key,value)swimRules[key]=value;ruleWrites=ruleWrites+1 end}
local policy=loadIn('scripts/lib_operative_swimming.lua',{Spring=spring,GG={
 ReportSwimming=function(id)assert(id==1);reports=reports+1;return true end}})
local swim=policy.New(1,function(piece,axis,value)turns[piece..':'..axis]=value end,
 function(piece,axis,value)moves[piece..':'..axis]=value end)
assert(policy.InWater(1));swim.Update(false);assert(swim.Active() and cloaks[1]==false)
assert(reports==1 and ruleWrites==1,'one report and wet-state write on entry')
local arm=turns[pieces.UpArm1..':1'];frame=12;swim.Update(false)
assert(reports==1 and ruleWrites==1,'swimming spammed scanner or timer writes')
assert(turns[pieces.UpArm1..':1']~=arm,'arms must actually stroke')
assert(turns[pieces.UpLeg1..':1']*turns[pieces.UpLeg2..':1']<0,'alternating kicks')
carrier=9;assert(not swim.InWater());swim.Update(false);assert(not swim.Active())
carrier=nil;pos[2]=80;swim.Update(false);assert(not swim.Active(),'airborne over ocean must not swim')
pos[2]=0;ground=-4;swim.Update(false);assert(swim.InWater() and not swim.Active(),'wading blocks cloak without prone pose')
ground=-100;swim.Update(false);assert(swim.Active())
turns={};swim.Update(true);assert(not swim.Active() and next(turns)==nil,'combat/death/hostage owns the body')
local beforeReports=reports
swim.Update(false);ground=5;pos[2]=5;swim.Update(false)
assert(reports==beforeReports,'animation resumption duplicated water-entry report')
assert(not swim.Active() and moves[pieces.center..':2']==0,'restore shore pose')
local exitFrame=frame
frame=exitFrame+1799;assert(policy.CloakBlocked(1),'cooldown ended early')
frame=exitFrame+1800;assert(not policy.CloakBlocked(1),'cooldown did not expire after sixty seconds')
ground=-4;pos[2]=0;swim.Update(false);ground=5;pos[2]=5;swim.Update(false)
assert(not policy.CloakBlocked(1) and reports==beforeReports,'shallow wading started a swim cooldown/report')
ground=-100;pos[2]=0;swim.Update(false)
assert(reports==beforeReports+1,'a second swim needs a fresh scanner report')
frame=frame+2000;swim.Update(false)
ground=5;pos[2]=5
assert(policy.CloakBlocked(1),'engine cloak request before animation tick bypassed exit cooldown')
local newDeadline=swimRules.swim_cloak_until
assert(newDeadline==frame+1800,'long swim must start cooldown on exit, not initial entry')
local reloaded=loadIn('scripts/lib_operative_swimming.lua',{Spring=spring})
assert(reloaded.CloakBlocked(1),'reloading the policy lost cooldown state')
for _,path in ipairs({'scripts/operativeInvestigatorScript.lua','scripts/operativePropagatorScript.lua','scripts/operativeassetscript.lua'}) do
 local f=assert(io.open(path));local source=f:read('*a');f:close()
 local wanted
 local env={swimming=swim,GG={},unitID=1,Spring=spring,COB={WANT_CLOAK=1},
  hasHumanShield=function()return false end,SetUnitValue=function(_,v)wanted=v end,
  setSpeedEnv=function()end,setSpeedEnvCached=function()end,restoreCollide=function()end,
  doesUnitExistAlive=function()return false end}
 spring.UnitScript={SetUnitValue=env.SetUnitValue}
 env.VFS={Include=dofile}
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
 ground=5;pos[2]=5;env.setWantCloak(true);assert(wanted==0,path..' bypassed drying cooldown')
 frame=swimRules.swim_cloak_until;env.setWantCloak(true);assert(wanted==1,path..' blocked cloak after cooldown')
end
-- Exposure uses simulation time and outlives combat animation ownership.
local exposed=policy.New(1,function()end,function()end)
ground=-20;pos[2]=0;damage=0
local start=frame
local function check(dt,expected)
    frame=start+dt
    exposed.Update(true)
    assert(damage==expected,'unexpected swim damage at '..dt..': '..damage)
end
check(0,0);check(299,0);check(300,100);check(300,100);check(601,200)
ground=-4;check(895,200);check(1300,200)
ground=-20;check(1301,200);carrier=99;check(1601,200);carrier=nil
check(1700,200);ground=5;check(1950,200);ground=-20;check(2000,200)
check(2299,200);check(2300,300)
-- Exercise the engine cloak veto and direct command gate from the real gadget.
local projectile=assert(io.open('luarules/gadgets/game_ProjectileImpacts.lua'))
local projectileSource=projectile:read('*a'):gsub('\r\n','\n');projectile:close()
local gate={gadget={},GG={RaidersActive={}},swimmingPolicy=policy,swimmingDefs={[1]=true},
    Spring={GetUnitDefID=function(id)return id==1 and 1 or 2 end},CMD={CLOAK=37382}}
setmetatable(gate,{__index=_G})
for _,name in ipairs({'AllowUnitCloak','AllowCommand'})do
    local code=assert(projectileSource:match('(function gadget:'..name..'%([^\n]*\n.-\n    end)'))
    setfenv(assert(loadstring(code)),gate)()
end
ground=-100;pos[2]=0
assert(not gate.gadget:AllowUnitCloak(1),'engine allowed swimming cloak')
ground=5;pos[2]=5
assert(not gate.gadget:AllowCommand(1,1,0,gate.CMD.CLOAK,{1}),'direct command bypassed drying cooldown')
assert(not gate.gadget:AllowUnitCloak(1),'automatic cloak bypassed drying cooldown')
assert(gate.gadget:AllowCommand(1,1,0,gate.CMD.CLOAK,{0}),'uncloak command blocked')
assert(gate.gadget:AllowUnitCloak(2),'non-swimmer cloak changed')
frame=swimRules.swim_cloak_until
assert(gate.gadget:AllowUnitCloak(1) and gate.gadget:AllowCommand(1,1,0,gate.CMD.CLOAK,{1}))
gate.GG.RaidersActive[1]=true
assert(not gate.gadget:AllowUnitCloak(1),'cooldown expiry bypassed raid exposure')
print('PASS: one scanner report per swim, 60-second shore cooldown, reload persistence, command and engine cloak gates')

local defs=dofile('gamedata/movedefs.lua');local water,land
for _,def in ipairs(defs) do if def.name=='OPERATIVE_SWIM' then water=def elseif def.name=='BIPEDAL' then land=def end end
assert(land.maxWaterDepth==5 and water.maxWaterDepth>10000)
assert(math.abs(1/water.depthModParams.constantCoeff-.3)<1e-8 and water.depthModParams.linearCoeff==0)
local f=assert(io.open('scripts/lib_UnitScript.lua'));local source=f:read('*a');f:close()
local env={Spring=spring};env.VFS={Include=dofile}
    setmetatable(env,{__index=_G})
setfenv(assert(loadstring(source:match('(function isUnitFlying%([^\n]*\n.-\nend)'))),env)()
pos[2]=0;ground=-500;assert(env.isUnitFlying(1)==false,'sea surface mistaken for flight')
pos[2]=100;assert(env.isUnitFlying(1)==true)
local abstract={New=function(self,t)return setmetatable(t or {},{__index=self})end}
local stage=loadIn('units/antagon/launcherstep.lua',{Abstract=abstract,lowerkeys=function(t)return t end}).launcherstep
assert(stage.buildtime*7==14*60,'funded rocket stages must total fourteen minutes')
print('PASS: swimming, water cloak rejection in three real scripts, animation ownership, shore restoration, surface flight detection and 14-minute rocket')

-- Sample at the real unit scripts' 100 ms cadence. Compare both shoulders,
-- phases and kicks, including the shared Asset's override on either team.
local function swimCycle(name,side,state,cmd,hit)
    local f,pose=0,{}
    local api=setmetatable({
        GetGameFrame=function()return f end,
        GetUnitPosition=function()return 0,0,0 end,GetGroundHeight=function()return -100 end,
        GetUnitTransporter=function()end,GetUnitRulesParam=function()return 1 end,
        SetUnitCloak=function()end,GetUnitVelocity=function()return 1,0,0 end,
        GetUnitTeam=function()return 4 end,
        GetTeamInfo=function()return 4,0,false,false,side end,
        GetUnitStates=function(_,asTable)assert(asTable==false);return state end,
        GetUnitCurrentCommand=function()return cmd end,
    },{__index=spring})
    local p=loadIn('scripts/lib_operative_swimming.lua',{Spring=api,GG={},unitDefID=2,
        UnitDefs={[2]={name=name}},CMD={ATTACK=20,FIGHT=16}})
    local swimmer=p.New(17,function(piece,axis,value)
        pose[piece..':'..axis]=math.deg(value)
    end,function()end)
    local function angle(piece,axis)return pose[pieces[piece]..':'..axis] end
    local maxSweep,minSweep,highest=-999,999,-999
    local opposite,sweeps,kicks=false,0,0
    local last,leg=0,0
    if hit then swimmer.Hit() end
    for i=0,119 do
        f=i*3
        swimmer.Update(false)
        local a,b=angle('UpArm1',2),angle('UpArm2',2)
        local knee=angle('UpLeg1',1)
        if math.abs(a+b)>10 then opposite=true end
        if a<45 and last>=45 then sweeps=sweeps+1 end
        if knee>0 and leg<=0 then kicks=kicks+1 end
        if name=='operativeasset' then
            assert(math.abs(a+b)<.001 and math.abs(knee-angle('UpLeg2',1))<.001,'asymmetric butterfly')
        end
        last,leg=a,knee
        highest=math.max(highest,angle('UpArm1',1))
        maxSweep=math.max(maxSweep,a);minSweep=math.min(minSweep,a)
    end
    return {alternating=opposite,arc=maxSweep-minSweep,kicks=kicks,sweeps=sweeps,highest=highest}
end
local free=swimCycle('operativeinvestigator','Protagon',2)
assert(free.alternating and free.arc>140,'front crawl needs a full alternating pull')
local breast=swimCycle('operativepropagator','Antagon',2)
assert(not breast.alternating and breast.arc>95 and breast.arc<120,'breaststroke must sweep both arms out and in')
for _,side in ipairs({'Protagon','Antagon'}) do
    local fly=swimCycle('operativeasset',side,2)
    assert(not fly.alternating and fly.highest>20 and fly.arc>145,'Asset needs wide butterfly recovery')
    assert(math.abs(fly.kicks-2*fly.sweeps)<=1,'two kicks per butterfly cycle')
end
local quiet=swimCycle('operativeinvestigator','Protagon',0)
local rush=swimCycle('operativeinvestigator','Protagon',0,20)
local burst=swimCycle('operativeinvestigator','Protagon',0,nil,true)
assert(quiet.arc<free.arc and quiet.sweeps<free.sweeps and rush.sweeps==free.sweeps)
assert(burst.sweeps>quiet.sweeps and burst.sweeps<rush.sweeps,'temporary burst after damage')
print('PASS: faction strokes, shared butterfly, two-beat kick and fire stance, attack and damage effort')
