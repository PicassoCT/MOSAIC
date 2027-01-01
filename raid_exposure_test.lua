local alive,cloaked=true,true
local los={[0]=0,[1]=2,[2]=16} -- natural fog, radar, and pre-existing forced LOS-off
local GG, rules={},{}
local function bit(raw,p)return math.floor(raw/p)%2==1 end
local function setbit(raw,p,value)return raw+(value and (bit(raw,p) and 0 or p) or (bit(raw,p) and -p or 0))end
local S={ValidUnitID=function()return alive end,GetUnitIsDead=function()return not alive end,
 GetAllyTeamList=function()return {0,1,2}end,GetUnitLosState=function(_,ally)return los[ally]end,
 SetUnitLosMask=function(_,ally,t)
  los[ally]=setbit(los[ally],16,t.los)
  if not t.los then los[ally]=setbit(los[ally],1,false)end -- native recomputation in fog
 end,
 SetUnitLosState=function(_,ally,t)los[ally]=setbit(los[ally],1,t.los)end,
 SetUnitCloak=function(_,v)cloaked=v end,GetUnitRulesParam=function(_,key)return rules[key]end,
 SetUnitRulesParam=function(_,key,value)rules[key]=value end}
local expose=dofile('luarules/gadgets/include/raid_exposure.lua')(S,GG)
expose.Begin(20);expose.Begin(20)
assert(GG.RaidersActive[20] and not cloaked)
assert(rules.raid_active==1,'active raid must reach the unsynced AI')
for ally=0,2 do assert(bit(los[ally],16) and bit(los[ally],1),'raider not visible/targetable to every ally team')end
expose.End(20);expose.End(20)
assert(not GG.RaidersActive[20] and los[0]==0 and los[1]==2 and los[2]==16,'raid overwrote prior LOS/radar state')
assert(not cloaked,'release must not forcibly cloak during another exposure')
assert(rules.raid_active==0,'completed raid must release the AI reservation')
expose.Begin(20);GG.OperativesDiscovered={[20]=true};expose.End(20)
assert(not GG.RaidersActive[20] and bit(los[0],1),'raid erased permanent discovery')
assert(rules.raid_active==0,'permanent discovery must not retain an active raid')
GG.OperativesDiscovered=nil
expose.Begin(20);rules.betrayal_defector=1;expose.End(20)
assert(bit(los[0],1),'raid erased betrayal exposure')
rules={};expose.Begin(20);alive=false;expose.End(20);assert(not GG.RaidersActive[20])

local function read(path)local f=assert(io.open(path));local s=f:read('*a'):gsub('\r\n','\n');f:close();return s end
for _,path in ipairs({'scripts/operativeassetscript.lua','scripts/operativePropagatorScript.lua','scripts/operativeInvestigatorScript.lua'})do
 local src=read(path)
 local shared={RaidersActive={[20]=true}}
 local wanted,spawned
 local function set(_,value)wanted=value end
 local env=setmetatable({unitID=20,GG=shared,COB={WANT_CLOAK=1},SetUnitValue=set,
  Spring={GetUnitRulesParam=function()return 0 end,UnitScript={SetUnitValue=set}},
  hasHumanShield=function()return false end,transitionToUncloaked=function()return 'decloaked'end,
  setSpeedEnv=function()end,setSpeedEnvCached=function()end,setNoneCollide=function()return {}end,
  StartThread=function()spawned=true end}, {__index=_G})
 for _,name in ipairs({'OperativesDiscovered','setWantCloak','transitionToCloaked'})do
  local fn=assert(src:match('(function '..name..'%b().-\nend)'))
  assert(load(fn,path,'t',env))()
 end
 assert(env.OperativesDiscovered(),'cloak loop ignores active raid')
 env.setWantCloak(true);assert(wanted==0,'script requested cloak while raiding')
 assert(env.transitionToCloaked()=='decloaked' and not spawned,'script created a new disguise while raiding')
 shared.RaidersActive[20]=nil
 shared.DefusersActive={[20]=true}
 env.setWantCloak(true)
 assert(wanted==0 and env.OperativesDiscovered(),'defusal permits disguise')
 assert(env.transitionToCloaked()=='decloaked' and not spawned)
 shared.DefusersActive[20]=nil
 assert(not env.OperativesDiscovered(),'raid permanently discovered operative')
 env.setWantCloak(true);assert(wanted==1,'cloak request still blocked after raid')
 env.transitionToCloaked();assert(spawned,'normal disguise did not return after raid')
end
local src=read('luarules/gadgets/game_ProjectileImpacts.lua')
local env=setmetatable({gadget={},swimmingDefs={},Spring={GetUnitDefID=function()return 1 end},GG={RaidersActive={[20]=true}},CMD={CLOAK=95}},{__index=_G})
for _,name in ipairs({'AllowUnitCloak','AllowCommand'})do
 local fn=assert(src:match('(function gadget:'..name..'%b().-\n    end)'))
 assert(load(fn,'raid native guards','t',env))()
end
assert(not env.gadget:AllowUnitCloak(20) and env.gadget:AllowUnitCloak(21))
assert(not env.gadget:AllowCommand(20,1,1,95,{1}))
assert(env.gadget:AllowCommand(20,1,1,95,{0}) and env.gadget:AllowCommand(20,1,1,10,{}))
env.GG.RaidersActive[20]=nil;assert(env.gadget:AllowUnitCloak(20) and env.gadget:AllowCommand(20,1,1,95,{1}))
print('PASS: temporary all-team raid LOS, preserved radar/discovery, native cloak veto, all operative disguise guards and normal post-raid recovery')
