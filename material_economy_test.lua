VFS={Include=function(path) return dofile(path) end}
local policy=dofile('luarules/configs/material_economy.lua')
local defs,names={},{}
for i,name in ipairs({'protagonsafehouse','antagonsafehouse','propagandaserver','ground_walker_mg','operativepropagator','operativeinvestigator',policy.trade.buy,policy.trade.sell,'launcher',policy.fieldTrade.product}) do
 defs[i]={id=i,name=name,energyCost=100,customParams={}}
 names[name]=defs[i]
end
defs[1].customParams.mosaic_material_income=2
defs[2].customParams.mosaic_material_income=2
defs[3].customParams.mosaic_material_income=10
defs[3].customParams.mosaic_server_money=5
local u,teams,rules,paid={},{[0]='gaia',[1]='protagon',[2]='antagon',[3]='random'},{},{}
local balances={[1]={metal=3000,energy=2000},[2]={metal=3000,energy=2000}}
local guarded,standoff=false,0
local G={GlobalGameState='normal',RefugeeExitGuards={IsBorderGuarded=function() return guarded end}}
local S={SetGameRulesParam=function(key,value) rules[key]=value end,GetGaiaTeamID=function() return 0 end,GetTeamInfo=function(t) return t,nil,false,false,teams[t] end,
 GetTeamRulesParam=function(t,key) return t==3 and names.operativepropagator.id end,
 GetGameRulesParam=function() return standoff end,GetTeamList=function() return {0,1,2,3} end,
 ValidUnitID=function(id) return u[id]~=nil end,GetUnitIsDead=function(id) return not u[id] or u[id].dead end,
 GetUnitTeam=function(id) return u[id].team end,GetUnitDefID=function(id) return u[id].def end,
 DestroyUnit=function(id) u[id].dead=true end,GetUnitIsActive=function(id) return u[id].active end,
 GetUnitHealth=function(id) if u[id] then return 100,100,u[id].stun or 0,0,u[id].built end end,
 SetUnitCosts=function(id,c) u[id].cost=c.energyCost end,
 SetUnitRulesParam=function(id,key,v) u[id][key]=v end,
 SetTeamRulesParam=function(team,key,v) rules[team]=rules[team] or {};rules[team][key]=v end,
 SetUnitResourcing=function(id,key,v)
   if key=='umm' then assert(u[id].def==3);u[id].money=v
   else assert(key=='ume');u[id].income=v end
 end,
 AddUnitResource=function(id,res,amount) paid[#paid+1]={id=id,res=res,amount=amount} end,
 GetTeamResources=function(t,res) return balances[t][res],10000 end,
 UseTeamResource=function(t,res,v) if balances[t][res]<v then return false end;balances[t][res]=balances[t][res]-v;return true end,
 AddTeamResource=function(t,res,v) balances[t][res]=balances[t][res]+v end}
local api=dofile('luarules/gadgets/include/material_economy.lua').New(S,G,defs,names,policy)
G.MaterialEconomy=api
local function add(id,def,team,built)
 u[id]={def=def,team=team,built=built or 1,active=true};api.Track(id,def,team)
end
add(10,1,1);add(11,2,2);add(12,3,2);add(13,3,2,.5);add(14,3,1)
add(20,4,1);add(21,4,2);add(22,5,1)
assert(u[20].cost==140 and u[21].cost==100 and u[22].cost==nil,'faction military costs before threat discovery')
assert(api.Factor(3)==1);api.Frame(30)
assert(G.Propgandaservers[2]==1 and G.Propgandaservers[1]==1,'unfinished server counted')
assert(u[12].income==10 and u[14].income==10)
G.GlobalGameState='anarchy';api.Frame(31)
assert(u[12].income==1 and u[11].income==.2 and u[14].income==20 and u[10].income==4 and api.Factor(3)==.1)
guarded=true;api.Frame(32);assert(rules.border_blockade_active==1);assert(u[12].income==0 and u[11].income==0 and u[14].income==20)
paid={};api.Frame(60)
for _,p in ipairs(paid) do if u[p.id].team==2 and p.res=='e' then assert(p.amount==0) end end
G.GlobalGameState='normal';api.Frame(61);assert(rules.border_blockade_active==0);assert(u[12].income==10 and u[14].income==10,'peace did not restore income')
standoff=1;api.Frame(62);assert(u[12].income==0 and u[14].income==20,'standoff during normal phase')
assert(rules[2].material_income_reason=='standoff')
standoff=0;G.GlobalGameState='anarchy';api.Frame(63);assert(rules[2].material_income_reason=='blockade')
standoff=1;api.Frame(64);assert(rules[2].material_income_reason=='standoff','same-rate restriction change was not published')
G.GlobalGameState='normal'
standoff=0;guarded=false
-- Captures reassign network accounting and per-instance prices.
u[12].team=1;api.Track(12,3,1);api.Frame(90)
assert(G.Propgandaservers[2]==0 and G.Propgandaservers[1]==2)
u[20].team=2;api.Track(20,4,2);assert(u[20].cost==100)
u[13].built=1;api.Frame(120);assert(G.Propgandaservers[2]==1)
api.Remove(13);assert(G.Propgandaservers[2]==0)
local trade=policy.trade
assert(api.CanCreate(7,11,2) and api.CanCreate(8,10,1))
assert(not api.CanCreate(7,11,1) and not api.CanCreate(7,20,2))
add(30,7,2,.1);api.Track(30,7,2,11)
assert(api.BuildStep(11,2,30,7,.1));assert(not api.BuildStep(10,2,30,7,.1))
u[11].built=.5;assert(not api.CanCreate(7,11,2) and not api.BuildStep(11,2,30,7,.1))
u[11].built=1;u[11].stun=100;assert(not api.BuildStep(11,2,30,7,.1));u[11].stun=0
assert(balances[2].energy==2000,'unfinished conversion paid early')
u[30].built=1;api.Finish(30,7,2);assert(balances[2].energy==2100)
api.Finish(30,7,2);assert(balances[2].energy==2100,'conversion paid twice')
api.Frame(121);assert(u[30].dead,'completed conversion blocked factory queue')
add(31,8,1,.1);api.Track(31,8,1,10);u[31].built=1;api.Finish(31,8,1);assert(balances[1].metal==3100+policy.trade.moneyDeposit)
add(32,7,2,.5);api.Track(32,7,2,11);api.Remove(32);api.Finish(32,7,2)
assert(balances[2].energy==2100,'cancelled batch paid out')
add(33,7,2,.5);api.Track(33,7,2,11);u[11].team=1;api.Capture(11,2,1)
api.Finish(33,7,1);assert(balances[1].energy==2000,'capture credited an old batch')
add(34,7,2);api.Finish(34,7,2);assert(balances[2].energy==2100,'orphan product generated income')
-- Verify the actual post-loader transfers raw income instead of adding a second
-- income stream beside the engine's immutable energyMake field.
local raw={propagandaserver={metalmake=5},producer={energymake=7},other={energymake=0},consumer={energymake=-2}}
local env=setmetatable({UnitDefs=raw,Spring={GetModOptions=function() return {startmetal=1} end},
 VFS={ZIP=1,Include=function(path) if path=='gamedata/sidedata.lua' then return {} end end}},{__index=_G})
setfenv(assert(loadfile('gamedata/unitdefs_post.lua')),env)()
assert(raw.producer.energymake==0 and raw.producer.customparams.mosaic_material_income==7)
assert(raw.consumer.energymake==-2)
assert(raw.propagandaserver.metalmake==0 and raw.propagandaserver.customparams.mosaic_server_money==5)
print('PASS: faction costs, complete/captured propaganda network, crisis/blockade/standoff income, restoration, queued exchange completion/cancellation/capture and native-income migration')

local describe=dofile('luaui/configs/material_status.lua')
local label,text=describe('blockade');assert(label:find('0%%') and text:find('border guards') and text:find('Safehouse'))
label,text=describe('standoff');assert(label:find('STANDOFF') and text:find('otherwise normal'))
label,text=describe('crisis');assert(label:find('10%%') and text:find('Smuggler Outpost'))
label,text=describe('unrestricted');assert(text:find('Escalation') and text:find('1.4x',1,true))
label,text=describe('unrestricted',1);assert(text:find('discovered') and text:find('base material price'))
assert(describe(nil)==nil,'unavailable team state must not invent a restriction')
print('PASS: player-facing restriction causes, recovery instructions, and same-rate blockade/standoff transitions')

-- Protagon mobilization: ordinary income doubles, money does not; purchases
-- use the live completion phase, while Antagon and material sales keep 10:1.
G.GlobalGameState='anarchy';standoff=0;api.Frame(150)
assert(rules[1].material_income_reason=='mobilization' and rules[1].material_income_factor==2)
assert(rules[1].material_buy_return==2000 and rules[2].material_buy_return==100)
for _,payment in ipairs(paid) do
 if payment.id==14 and payment.res=='m' then assert(payment.amount<=2,'money income doubled') end
end
local before=balances[1].energy
add(40,7,1,.1);api.Track(40,7,1,10);u[40].built=1;api.Finish(40,7,1)
assert(balances[1].energy==before+2000,'mobilization purchase not credited')
api.Finish(40,7,1);assert(balances[1].energy==before+2000,'bonus paid twice')
add(41,7,1,.1);api.Track(41,7,1,10)
G.GlobalGameState='normal';api.Frame(151);u[41].built=1;api.Finish(41,7,1)
assert(balances[1].energy==before+2100,'peace completion retained emergency price')
assert(u[14].income==10 and rules[1].material_buy_return==100)
add(42,7,1,.1);api.Track(42,7,1,10)
standoff=1;u[42].built=1;api.Finish(42,7,1)
assert(balances[1].energy==before+4100,'standoff completion did not use emergency price')
local money=balances[1].metal
add(43,8,1,.1);api.Track(43,8,1,10);u[43].built=1;api.Finish(43,8,1)
assert(balances[1].metal==money+101,'mobilization changed sell rate')
label,text=describe('mobilization')
assert(label:find('200%%') and text:find('2000') and text:find('completion') and not text:find('Smuggler'))
print('PASS: Protagon mobilization income, live purchase prices, phase restoration, unchanged sales and HUD guidance')

-- Operatives have no activation switch. Payment belongs only to the actual
-- Antagon builder, once, and must never inherit the mobilization multiplier.
do
 local cfg=policy.fieldTrade
 local id=names[cfg.product].id
 assert(cfg.material*policy.smuggler.batchMoney<cfg.money*policy.smuggler.batchMaterial)
 add(150,5,2);u[150].active=false
 add(151,5,1)
 assert(api.CanCreate(id,150,2) and not api.CanCreate(id,151,1))
 assert(not api.CanCreate(id,10,1) and not api.CanCreate(7,150,2))
 local before=balances[2].energy
 add(152,id,2,.1);api.Track(152,id,2,150)
 assert(api.BuildStep(150,2,152,id,.1) and not api.BuildStep(11,2,152,id,.1))
 u[152].built=1;api.Finish(152,id,2);api.Finish(152,id,2)
 assert(balances[2].energy==before+cfg.material)
 add(153,id,2,.1);api.Track(153,id,2,150);api.Remove(153);api.Finish(153,id,2)
 assert(balances[2].energy==before+cfg.material)
 print('PASS: field exchange builder, faction, rate, cancellation and single credit')
end

-- A production halt interrupts only the affected server. Changing phase
-- cannot restore it early. Resuming uses the current income multiplier.
G.GlobalGameState='normal';guarded=false;standoff=0
add(501,3,2);api.Frame(3000)
local before=G.Propgandaservers[2]
assert(u[501].income==10 and u[501].money==5)
G.SurveillancePaused={[501]=true}
api.SurveillanceChanged(501,true)
assert(u[501].income==0 and u[501].money==0 and G.Propgandaservers[2]==before-1)
G.GlobalGameState='anarchy';paid={};api.Frame(3030)
for _,payment in ipairs(paid) do assert(payment.id~=501) end
assert(u[501].income==0 and u[501].money==0 and G.Propgandaservers[2]==before-1)
G.SurveillancePaused[501]=nil;api.SurveillanceChanged(501,false)
api.Frame(3060)
assert(u[501].income==1 and u[501].money==5 and G.Propgandaservers[2]==before)
print('PASS surveillance pauses and restores server money, materials and propaganda network income')
