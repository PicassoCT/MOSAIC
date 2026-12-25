VFS={Include=dofile}
local policy=dofile('luarules/configs/material_economy.lua')
local newConfiscator=dofile('scripts/lib_checkpoint_confiscation.lua')
local defs,names={},{}
for _,name in ipairs({'checkpoint','truck_arab6','truck_western3','ground_truck_mg','policetruck',
    'truckpayload','truckpayloadrefugee','truckpayloadservice','truckpayloadparade','truckpayloadfortnox','civilianloot',
    'physicspayload','operativeasset','civilian_arab0','protagonsafehouse','antagonsafehouse',
    'propagandaserver','operativepropagator','operativeinvestigator','launcher',policy.fieldTrade.product,policy.trade.buy,policy.trade.sell}) do
 local def={id=#defs+1,name=name,customParams={}}
 defs[def.id]=def;names[name]=def
end
local truckDefs={[names.truck_arab6.id]=true,[names.truck_western3.id]=true}
local function world()
 local w={units={},balances={[1]=0,[2]=0,[3]=0},destroyed={},frame=0,standoff=0,guarded=false,queries=0}
 local teams={[0]='gaia',[1]='protagon',[2]='antagon',[3]='Antagon'}
 function w.add(id,name,team,parent)
  w.units[id]={def=names[name].id,team=team or 0,parent=parent,cargo={},built=1,active=true,x=100,rules={}}
  if parent then table.insert(w.units[parent].cargo,id) end
  return w.units[id]
 end
 local S={GetGaiaTeamID=function() return 0 end,ValidUnitID=function(id) return w.units[id]~=nil end,
  GetUnitIsDead=function(id) return not w.units[id] or w.units[id].dead end,
  GetUnitDefID=function(id) return w.units[id] and w.units[id].def end,
  GetUnitTeam=function(id) return w.units[id] and w.units[id].team end,
  GetUnitIsActive=function(id) return w.units[id].active end,
  GetUnitHealth=function(id) local u=w.units[id];return 100,100,u.stun or 0,0,u.built end,
  GetUnitTransporter=function(id) return w.units[id].parent end,
  GetUnitIsTransporting=function(id) w.queries=w.queries+1;local r={};for _,child in ipairs(w.units[id].cargo) do r[#r+1]=child end;return r end,
  GetUnitSeparation=function(a,b,flat) assert(flat);return math.abs(w.units[a].x-w.units[b].x) end,
  GetUnitRulesParam=function(id,k) return w.units[id].rules[k] end,
  SetUnitRulesParam=function(id,k,v) w.units[id].rules[k]=v end,
  GetTeamList=function() return {0,1,2,3} end,
  GetTeamInfo=function(id) return id,0,false,false,teams[id] end,
  GetTeamRulesParam=function() end,GetGameRulesParam=function() return w.standoff end,
  AddTeamResource=function(team,res,value) assert(res=='energy');w.balances[team]=w.balances[team]+value end,
  GetGameFrame=function() return w.frame end,
  DestroyUnit=function(id,selfd,reclaimed)
   assert(not selfd and reclaimed,'confiscation must not detonate/explode cargo')
   w.destroyed[#w.destroyed+1]=id
   if w.onDestroy then w.onDestroy(id) end
   if not w.deferDeletion then
    local u=w.units[id];u.dead=true
    if u.parent then local cargo=w.units[u.parent].cargo;for i=#cargo,1,-1 do if cargo[i]==id then table.remove(cargo,i) end end end
   end
  end}
 local G={GlobalGameState='normal',RefugeeExitGuards={IsBorderGuarded=function() return w.guarded end}}
 G.MaterialEconomy=dofile('luarules/gadgets/include/material_economy.lua').New(S,G,defs,names,policy)
 w.S,w.G=S,G
 w.add(10,'checkpoint',2);w.add(11,'checkpoint',3);w.add(20,'truck_arab6');w.add(30,'truckpayload',0,20)
 function w.gate(id) return newConfiscator(S,G,names,id,truckDefs,policy.checkpointConfiscation,125) end
 w.api=w.gate(10)
 return w
end
local reward=policy.checkpointConfiscation.materialPerPayload
-- Crisis, blockade and a standoff during normalcy all allow direct material income.
for _,phase in ipairs({'crisis','blockade','standoff'}) do
 local w=world();assert(not w.api.Active() and w.api.Take(20)==0 and w.queries==0)
 if phase=='standoff' then w.standoff=1 else w.G.GlobalGameState='anarchy';w.guarded=phase=='blockade' end
 assert(w.G.MaterialEconomy.Restriction(2)==phase)
 assert(w.api.Take(20)==1 and w.balances[2]==reward and w.units[30].dead and not w.units[20].dead)
 assert(w.api.Take(20)==0 and w.balances[2]==reward)
 assert(w.units[10].rules.checkpoint_confiscated_payloads==1 and w.units[10].rules.checkpoint_confiscated_material==reward)
end
-- Completion, on/off, stun, range and current ownership are authoritative.
for _,block in ipairs({'unfinished','off','stunned','protagon','gaia','range','dead'}) do
 local w=world();w.G.GlobalGameState='anarchy';local gate=w.units[10]
 if block=='unfinished' then gate.built=.5 elseif block=='off' then gate.active=false
 elseif block=='stunned' then gate.stun=100 elseif block=='protagon' then gate.team=1
 elseif block=='gaia' then gate.team=0 elseif block=='range' then w.units[20].x=226 else gate.dead=true end
 assert(w.api.Take(20)==0 and not w.units[30].dead and w.balances[2]==0,block)
end
do
 local w=world();w.G.GlobalGameState='anarchy';w.units[20].x=225
 w.units[10].team=1;assert(w.api.Take(20)==0)
 w.units[10].team=3;assert(w.api.Take(20)==1 and w.balances[3]==reward and w.balances[2]==0)
 w.add(31,'truckpayload',0,20);w.G.GlobalGameState='normal';assert(w.api.Take(20)==0)
end
-- Eligible vehicle types and Gaia ownership are filtered before cargo queries.
for _,name in ipairs({'ground_truck_mg','policetruck','operativeasset','truckpayload'}) do
 local w=world();w.G.GlobalGameState='anarchy';w.units[20].def=names[name].id
 assert(w.api.Take(20)==0 and w.queries==0 and not w.units[30].dead,name)
end
for _,team in ipairs({1,2,3}) do
 local w=world();w.G.GlobalGameState='anarchy';w.units[20].team=team
 assert(w.api.Take(20)==0 and w.queries==0)
end
-- Every explicitly configured cargo family vanishes; unattached cargo is ignored.
for name in pairs(policy.checkpointConfiscation.payloadNames) do
 local w=world();w.G.GlobalGameState='anarchy';w.units[30].def=names[name].id
 assert(w.api.Take(30)==0 and w.api.Take(20)==1,name)
end
-- Nested baggage belongs to one load, and is destroyed first. Arbitrary
-- passengers, weapons and foreign-owned cargo are not converted into material.
do
 local w=world();w.G.GlobalGameState='anarchy';w.units[30].def=names.truckpayloadrefugee.id
 w.add(31,'civilianloot',0,30);w.add(32,'operativeasset',1,20);w.add(33,'physicspayload',2,20)
 assert(w.api.Take(20)==1 and #w.destroyed==2 and w.destroyed[1]==31 and w.destroyed[2]==30)
 assert(not w.units[32].dead and not w.units[33].dead and w.balances[2]==reward)
end
for _,child in ipairs({'operativeasset','physicspayload','civilian_arab0'}) do
 local w=world();w.G.GlobalGameState='anarchy';w.add(31,child,0,30)
 assert(w.api.Take(20)==0 and #w.destroyed==0,child)
end
for _,bad in ipairs({'foreign','unfinished','detached','foreign baggage'}) do
 local w=world();w.G.GlobalGameState='anarchy'
 if bad=='foreign' then w.units[30].team=2 elseif bad=='unfinished' then w.units[30].built=.5
 elseif bad=='detached' then w.units[30].parent=nil else w.add(31,'civilianloot',1,30) end
 assert(w.api.Take(20)==0 and not w.units[30].dead,bad)
end
-- Concurrent gates, reentrant destruction, delayed deletion and reload pay once.
do
 local w=world();w.G.GlobalGameState='anarchy';w.deferDeletion=true;local other=w.gate(11)
 w.onDestroy=function() assert(other.Take(20)==0) end
 assert(w.api.Take(20)==1 and other.Take(20)==0)
 w.api=w.gate(10);assert(w.api.Take(20)==0 and #w.destroyed==1)
 assert(w.balances[2]==reward and w.balances[3]==0)
end
print('PASS: crisis confiscation, live ownership, checkpoint readiness/range, Gaia-only carriers, cargo policy, nested baggage and once-only payout')

-- Run the real checkpoint coroutine. A peace-time non-interest cache and zero
-- money must not prevent seizure when crisis begins. No new threads/call-ins.
do
 local w=world();local fees,lights=0,{}
 local e=setmetatable({script={},unitID=10,UnitDefs=defs,UnitDefNames=names,Spring=w.S,GG=w.G,VFS=VFS,
  Cultures={international='international'},include=function() end,
  getCultureUnitModelTypes=function(culture,kind) assert(culture=='international' and kind=='truck');return truckDefs end,
  getGameConfig=function() return {police={checkpoints={revealRange=125,propagandaCostMoney=75}}} end,
  getCivilianTypeTable=function() return {[names.truck_arab6.id]=true} end,
  getHouseTypeTable=function() return {} end,getCultureName=function() return 'international' end,
  getAllNearUnit=function(_,range) assert(range==125);return {20} end,waitTillComplete=function() end,
  hasFunding=function() fees=fees+1;return false end,
  StartThread=function(_,light) lights[#lights+1]=light end,Sleep=coroutine.yield,
  foreach=function(t,...)
   local callbacks={...};for _,id in ipairs(t) do for _,fn in ipairs(callbacks) do id=fn(id);if not id then break end end end
  end},{__index=_G})
 setfenv(assert(loadfile('scripts/checkpointscript.lua')),e)()
 local co=coroutine.create(e.revelioThread)
 assert(coroutine.resume(co));assert(coroutine.resume(co));assert(fees==1 and not w.units[30].dead)
 e.boolActive=false;w.G.GlobalGameState='anarchy';assert(coroutine.resume(co));assert(not w.units[30].dead)
 e.boolActive=true;assert(coroutine.resume(co))
 assert(w.units[30].dead and w.balances[2]==reward and fees==1 and lights[#lights]=='bad')
 -- A fresh load must be inspected even inside the previous 30-second cache.
 w.add(31,'truckpayloadservice',0,20);assert(coroutine.resume(co));assert(w.units[31].dead and w.balances[2]==2*reward)
 w.add(32,'truckpayload',0,20);w.units[10].team=1;assert(coroutine.resume(co));assert(not w.units[32].dead)
 w.units[10].team=3;assert(coroutine.resume(co));assert(w.units[32].dead and w.balances[3]==reward)
end
print('PASS: existing checkpoint loop confiscates without money, bypasses fee cache, respects off state and follows captures')
