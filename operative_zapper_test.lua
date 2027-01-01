local frame,units,descs,rules,goals,events,destroyed=100,{},{},{},{},0,0
CMD={INSERT=1,ATTACK=20}; CMDTYPE={ICON_UNIT=12};Game={gameSpeed=30,maxUnits=32000};GG={}
VFS={Include=dofile}
gadgetHandler={IsSyncedCode=function()return true end,RegisterCMDID=function(_,c)assert(c==33469)end}
UnitDefNames={}
for i,name in ipairs({'operativeasset','operativeinvestigator','operativepropagator','civilianagent','antagonsafehouse','ground_turret_mg','ground_walker_drone','air_copter_scoutlett','civilian_arab0','ground_tank_day','ground_truck_mg'})do
 UnitDefNames[name]={id=i}
 units[i]={team=i<5 and 1 or 2,def=i,x=0,y=0,z=0,cloak=i<4}
end
function SendToUnsynced(key,x,y,z) assert(key=='MosaicZapperContact');events=events+1 end
Spring={
 GetGaiaTeamID=function()return 0 end,GetAllUnits=function()local a={} for i,u in ipairs(units) do if not u.dead then a[#a+1]=i end end return a end,
 GetUnitTeam=function(i)return units[i].team end,GetUnitAllyTeam=function(i)return units[i].team end,
 AreTeamsAllied=function(a,b)return a==b end,GetGameFrame=function()return frame end,
 ValidUnitID=function(i)return units[i]~=nil end,GetUnitIsDead=function(i)return units[i].dead end,
 GetUnitDefID=function(i)return units[i].def end,GetUnitPosition=function(i)local u=units[i];return u.x,u.y,u.z,u.x,u.y+10,u.z end,
 GetUnitIsStunned=function(i)return units[i].stun end,GetUnitIsCloaked=function(i)return units[i].cloak end,
 GetUnitTransporter=function(i)return units[i].carrier end,GetUnitLosState=function(i,t)assert(t==1);return {los=not units[i].hidden}end,
 ClearUnitGoal=function(i)goals[i]=nil end,SetUnitMoveGoal=function(i,x,y,z,r)goals[i]={x,r} end,
 FindUnitCmdDesc=function(i,c)if descs[i]then return 1 end end,
 EditUnitCmdDesc=function(i,j,p)for k,v in pairs(p)do descs[i][k]=v end end,
 InsertUnitCmdDesc=function(i,c)assert(not descs[i]);descs[i]={};Spring.EditUnitCmdDesc(i,1,c) end,
 GetUnitRulesParam=function(i,key)return rules[i..key] end,SetUnitRulesParam=function(i,k,v,access)
 rules[i..k]=v;if k=='zapper_ready_frame' then assert(access.allied);rules[i]=v end end,
 GetUnitHealth=function()return 100,200,0 end,
 SetUnitHealth=function(i,h)assert(h.paralyze>200);units[i].stun=true end,
 GetUnitStates=function(i)return units[i].fire or 1 end,
 GetUnitCurrentCommand=function(i)return units[i].cmd end,
 GetUnitsInSphere=function()return {1,2,3,4,5,6,7,8,9,10,11} end,
 SpawnCEG=function(name)assert(name=='interrogation_stun' or name=='zapper_sparks');if name=='zapper_sparks' then flashes=(flashes or 0)+1 end end,
 DestroyUnit=function(t,s,r,i)assert(not s and not r and not units[t].dead );units[t].dead=true;destroyed=destroyed+1 end,
}
local function reload()
 gadget={};dofile('luarules/gadgets/game_operative_zapper.lua');gadget:Initialize()
end
reload()
local c=CMD_OPERATIVE_ZAPPER
local function allow(i,t) return gadget:AllowCommand(i,units[i].def,1,c,{t})end
local function tick(i,t)local used,done=gadget:CommandFallback(i,units[i].def,1,c,{t});assert(used);return done end
for i=1,11 do assert((descs[i]~=nil)==(i<=3)) end
for _,t in ipairs({1,4,5,9,-1,0/0,1.7,32000,99,'6'})do assert(not allow(1,t)) end
assert(not allow(4,6));assert(gadget:AllowCommand(1,1,1,CMD.ATTACK,{5}))
assert(not gadget:AllowCommand(1,1,1,1,{0,c,0,9}))
assert(gadget:AllowCommand(1,1,1,1,{0,c,0,7}))
GG.HumanShield={HasShield=function()return true end};assert(not allow(1,6));GG.HumanShield=nil
units[6].x=240;assert(allow(1,6) and not tick(1,6) and goals[1][1]==240)
units[6].hidden=true;assert(tick(1,6) and not goals[1] and not rules[1]);units[6].hidden=nil
for _,team in ipairs({0,1})do units[6].team=team;assert(not allow(1,6) and tick(1,6)) end
units[6].team=2;units[6].x=175;units[6].cloak=true;assert(not allow(1,6));units[6].cloak=false
units[1].carrier=88;assert(not allow(1,6));units[1].carrier=nil
units[1].stun=true;assert(not tick(1,6) and not rules[1]);units[1].stun=false
assert(tick(1,6) and rules[1]==1900 and descs[1].name=='Zapper 60s' and units[6].stun and not units[6].dead and destroyed==0)
assert(tick(2,6) and not rules[2])
units[8].y=150;assert(tick(2,8) and units[8].stun)
frame=130;gadget:GameFrame(frame);assert(descs[1].name=='Zapper 59s')
frame=140;reload()
for f=141,189 do frame=f;gadget:GameFrame(f);assert(not units[6].dead) end
frame=190;gadget:GameFrame(frame);assert(units[6].dead and units[8].dead and destroyed==2)
frame=340;reload();assert(descs[1].name=='Zapper 52s' and not allow(1,7))
GG.UnitReplacement={oldID=1};gadget:UnitCreated(3,3);GG.UnitReplacement=nil;assert(rules[3]==1900)
frame=1899;assert(not allow(1,7) and not tick(1,7));frame=1900;gadget:GameFrame(frame)
assert(descs[1].name=='Zapper' and allow(1,7) and tick(1,7))
assert(allow(3,10) and tick(3,10) and events==4 and destroyed==2)
print('PASS: three operative types, target policy, invalid/inserted orders, LOS loss, transfer, approach, cooldown, reloading, replacement, independent uses')

gadget:UnitDestroyed(3)
frame=1990;gadget:GameFrame(frame);assert(destroyed==4)
units[1].cloak=false;units[1].fire=0
units[11].x=100
for f=2000,2010 do frame=f;gadget:GameFrame(f) end
assert(not units[11].stun)
units[1].fire=2;units[1].cmd=c
for f=2011,2020 do frame=f;gadget:GameFrame(f) end
assert(not units[11].stun)
units[1].cmd=nil;units[11].hidden=true
for f=2021,2030 do frame=f;gadget:GameFrame(f) end
assert(not units[11].stun)
units[11].hidden=false
for f=2031,2040 do frame=f;gadget:GameFrame(f) end
assert(not units[11].stun)
local before=flashes
units[2].cloak=false
for f=2041,2150 do frame=f;gadget:GameFrame(f) end
assert(units[11].dead and flashes-before==10 and destroyed==5 and not goals[2])
print('PASS: hold fire, current command, hidden targets, shared reload, 10 spark bursts, automatic fire and delayed death')
