-- Execute the production gadget with an explicit engine boundary.
local source='luarules/gadgets/game_eye_for_an_eye.lua'
local function eq(a,b,label) assert(a==b,(label or '')..': '..tostring(a)..' ~= '..tostring(b)) end
local function fixture()
 local w={units={},frame=0,rules={},shots={},destroyed={},masks={}}
 local e=setmetatable({}, {__index=_G});e._G=e;e.gadget={};e.GG={GlobalGameState='anarchy',WarHeadState={},CivilianEscapePointTable={.5,.5,.5,.5}}
 e.Game={mapSizeX=4096,mapSizeZ=4096};e.CMD={STOP=0,MOVE=10,FIRE_STATE=45,INSERT=1,ATTACK=20};e.CMDTYPE={ICON_UNIT=1}
 e.gadgetHandler={IsSyncedCode=function() return true end};e.Script={SetWatchWeapon=function() end}
 e.SendToUnsynced=function(_,id,hidden) w.masks[id]=hidden end
 e.UnitDefs={};e.UnitDefNames={};e.WeaponDefNames={godrod={id=1}}
 local names={'physicspayload','biopayload','informationpayload','potemkinpayload','nimrod','objective_airport','objective_spaceport','operativeinvestigator','operativepropagator','ground_truck_mg','ground_turret_mg','satelliteanti','noone','warheadfactory','civiliantruck','civilianagent','ground_walker_mg','satellitegodrod'}
 for id,name in ipairs(names) do
  local def={id=id,name=name,speed=40,weapons={{weaponDef=1}},transportCapacity=0}
  if name=='civiliantruck' or name=='ground_truck_mg' then def.transportCapacity=3 end
  e.UnitDefs[id]=def;e.UnitDefNames[name]=def
 end
 local function def(name) return e.UnitDefNames[name].id end
 local function ids() local t={};for id,u in pairs(w.units) do if not u.dead then t[#t+1]=id end end;table.sort(t);return t end
 local function cargo(parent) local t={};for _,id in ipairs(ids()) do if w.units[id].parent==parent then t[#t+1]=id end end;return t end
 local S={};e.Spring=S
 S.GetGaiaTeamID=function() return 0 end
 S.ValidUnitID=function(id) return w.units[id]~=nil and not w.units[id].dead end
 S.GetUnitIsDead=function(id) return not w.units[id] or w.units[id].dead end
 S.GetUnitDefID=function(id) return w.units[id] and w.units[id].def end
 S.GetUnitTeam=function(id) return w.units[id] and w.units[id].team end
 S.GetUnitPosition=function(id) local u=w.units[id];if u and not u.dead then return u.x,u.y,u.z end end
 S.GetUnitHealth=function(id) local u=w.units[id];if u then return u.hp,5000,0,0,u.built end end
 S.GetAllUnits=ids;S.GetUnitIsTransporting=cargo
 S.GetUnitTransporter=function(id) return w.units[id] and w.units[id].parent end
 S.GetUnitRulesParam=function(id,k) return w.units[id] and w.units[id].rules[k] end
 S.SetUnitRulesParam=function(id,k,v) w.units[id].rules[k]=v end
 S.GetTeamInfo=function(team) return team,0,false,false,({[0]='gaia',[1]='antagon',[2]='protagon'})[team],team end
 S.GetTeamUnitsByDefs=function() return {} end
 S.AreTeamsAllied=function(a,b) return a==b end
 S.GetGameFrame=function() return w.frame end
 S.GetGroundHeight=function() return 0 end
 S.SetGameRulesParam=function(k,v) w.rules[k]=v end
 S.GetUnitStates=function(id) return {firestate=w.units[id].firestate} end
 S.GiveOrderToUnit=function(id,cmd,p)
  local u=w.units[id]
  if cmd==e.CMD.FIRE_STATE then u.firestate=p[1] else u.order={cmd,p} end
 end
 S.GetUnitWeaponState=function(id,slot,key) eq(key,'reloadState');return w.units[id].reload end
 S.SetUnitWeaponState=function(id,slot,p) w.units[id].reload=p.reloadState end
 S.TestMoveOrder=function() return not w.blockedTerrain end
 S.GetUnitSensorRadius=function(id,k) return w.units[id].sensors[k] or 300 end
 S.SetUnitSensorRadius=function(id,k,v) w.units[id].sensors[k]=v end
 S.GetUnitBlocking=function(id) return unpack(w.units[id].blocking) end
 S.SetUnitBlocking=function(id,...) w.units[id].blocking={...} end
 S.SetUnitAlwaysVisible=function(id,v) w.units[id].visible=v end
 S.SetUnitCloak=function(id,v) w.units[id].cloak=v end
 S.GetUnitHeight=function() return 9000 end
 S.GetUnitDefDimensions=function() return {maxy=60} end
 S.SetUnitPosition=function(id,x,z) w.units[id].x=x;w.units[id].z=z;w.units[id].y=0 end
 S.SetUnitMoveGoal=function(id,x,y,z) w.units[id].goal={x,y,z} end
 S.UnitDetach=function(id) w.units[id].parent=nil end
 S.FindUnitCmdDesc=function(id) return w.units[id].command and 1 end
 S.InsertUnitCmdDesc=function(id,desc) w.units[id].command=desc end
 S.SpawnProjectile=function(weapon,p) eq(weapon,1);w.shots[#w.shots+1]=p;return #w.shots end
 S.DestroyUnit=function(id) w.destroyed[#w.destroyed+1]=id;w.units[id].dead=true;e.gadget:UnitDestroyed(id) end
 S.MoveCtrl={
  IsEnabled=function(id) return w.units[id].moveControlled end,
  Enable=function(id) w.units[id].moveControlled=true end,
  Disable=function(id) w.units[id].moveControlled=false end,
  SetVelocity=function() end,
  SetPosition=function(id,x,y,z) local u=w.units[id];u.x,u.y,u.z=x,y,z end,
 }
 e.VFS={Include=function(path) return setfenv(assert(loadfile(path)),e)() end}
 function w:add(id,name,team,x,z,parent)
  self.units[id]={def=def(name),team=team,x=x or 100,y=0,z=z or 100,parent=parent,hp=1234,built=1,
   rules={},sensors={},firestate=2,reload=50,blocking={true,true,true,true,false,true,true}}
  return id
 end
 w:add(1,'warheadfactory',1,500,700);w:add(10,'physicspayload',1,100,100,11)
 w:add(11,'civiliantruck',1);w:add(20,'objective_airport',0)
 w:add(30,'ground_truck_mg',2,1000,1000);w:add(31,'ground_turret_mg',2,1000,1000,30)
 w:add(32,'operativeinvestigator',2,1000,1000,30);w:add(33,'ground_turret_mg',2)
 w:add(34,'satelliteanti',2);w:add(35,'ground_truck_mg',1)
 w:add(36,'ground_walker_mg',2);w.units[36].built=.5
 e.GG.WarHeadState[10]='dormant'
 setfenv(assert(loadfile(source)),e)();e.gadget:UnitCreated(10,def('physicspayload'),1,1);e.gadget:Initialize()
 function w:install()
  assert(e.gadget:AllowCommand(11,def('civiliantruck'),1,e.CMD_INSTALL_STANDOFF,{20}))
  local used,done=e.gadget:CommandFallback(11,def('civiliantruck'),1,e.CMD_INSTALL_STANDOFF,{20});assert(used and done)
 end
 function w:tick(frame) self.frame=frame;e.gadget:GameFrame(frame) end
 w.e=e;w.g=e.gadget;w.def=def;return w
end
local tests=0
local function test(name,fn) fn();tests=tests+1;print('PASS '..name) end

test('install is explicit, mounted publicly on model height, and launcher phase is untouched',function()
 local w=fixture();local e=w.e
 eq(w.rules.standoff_active,nil)
 eq(w.g:AllowCommand(11,w.def('civiliantruck'),2,e.CMD_INSTALL_STANDOFF,{999}),false)
 w:install();eq(w.rules.standoff_active,1);eq(e.GG.GlobalGameState,'anarchy')
 eq(w.units[10].y,72);eq(w.units[10].parent,nil);eq(w.units[10].visible,true)
 eq(w.g:AllowUnitTransport(11,1,1,10),false)
 eq(w.g:AllowUnitCloak(20),false)
 eq(w.g:AllowCommand(11,1,1,e.CMD_INSTALL_STANDOFF,{20}),false)
 eq(w.units[32].parent,nil,'operative remains in city')
 eq(w.units[33].firestate,2,'fixed defence remains armed');eq(w.units[34].firestate,2,'interceptor remains armed')
 eq(w.units[35].firestate,2,'Antagon army unaffected');eq(w.units[36].rules.standoff_withdrawing,nil,'unfinished army paused in place')
end)
test('disarm covers attached weapons, commands, cargo and production including queued insert',function()
 local w=fixture();w:install();local e=w.e
 eq(w.units[30].firestate,0);eq(w.units[31].firestate,0)
 eq(w.g:AllowWeaponTarget(31),false)
 eq(w.g:UnitPreDamaged(35,1,1,100,false,1,1,31),0)
 eq(w.g:AllowCommand(30,1,2,e.CMD.ATTACK,{35}),false)
 eq(w.g:AllowUnitCreation(w.def('ground_truck_mg'),33,2),false)
 eq(w.g:AllowUnitCreation(w.def('satelliteanti'),33,2),true)
 eq(w.g:AllowUnitCreation(w.def('ground_turret_mg'),33,2),true)
 eq(w.g:AllowUnitCreation(w.def('operativeinvestigator'),33,2),true)
 eq(w.g:AllowCommand(33,1,2,e.CMD.INSERT,{0,-w.def('ground_truck_mg'),0}),false)
 eq(w.g:AllowUnitBuildStep(33,2,36,w.def('ground_walker_mg'),.01),false)
 eq(w.g:AllowUnitBuildStep(33,2,36,w.def('ground_walker_mg'),-.01),true)
end)
test('reserve preserves IDs health cargo sensors and reload, and defusal makes exactly two delayed strikes',function()
 local w=fixture();w:install();w:tick(2700)
 eq(w.units[30].rules.standoff_parked,1);eq(w.units[31].rules.standoff_parked,1)
 eq(w.units[30].y,-10000);eq(w.masks[30],1);eq(w.units[30].sensors.los,0)
 eq(w.g:UnitPreDamaged(30,1,2,900,false,1,1,35),0)
 eq(w.e.GG.EyeForAnEye.Defused(10,35),false)
 eq(w.e.GG.EyeForAnEye.Defused(10,32),true)
 eq(w.e.GG.EyeForAnEye.Defused(10,32),false)
 eq(w.units[30].hp,1234);eq(w.units[31].parent,30);eq(w.units[30].sensors.los,300)
 eq(w.units[30].reload,2750);eq(w.units[30].firestate,2);eq(w.masks[30],0)
 eq(w.units[30].rules.standoff_withdrawing,0)
 eq(w.rules.standoff_announcement,2);eq(w.rules.standoff_active,0)
 eq(w.g:AllowUnitCreation(w.def('ground_truck_mg'),33,2),true)
 w.e.Spring.DestroyUnit(10);w:tick(4049);eq(#w.shots,0)
 w:tick(4050);eq(#w.shots,2);eq(w.shots[2].pos[1],500);eq(w.shots[2].pos[3],700)
 w.g:ProjectileDestroyed(1);w.g:ProjectileDestroyed(2);w:tick(4051)
 eq(w.units[20].dead,true);eq(w.units[1].dead,true);eq(w.rules.standoff_strike_frame,0)
 w:tick(9999);eq(#w.shots,2)
end)
test('factory destruction and ID reuse cannot relocate or redirect retaliation',function()
 local w=fixture();w:install();w.e.Spring.DestroyUnit(1);w:add(1,'civiliantruck',1,3500,3500)
 w.e.GG.EyeForAnEye.Defused(10,32);w:tick(1350)
 eq(w.shots[2].pos[1],500);eq(w.shots[2].pos[3],700)
 w.g:ProjectileDestroyed(2);eq(w.units[1].dead,nil)
end)
test('host destruction releases armies without defusal retaliation; reload retains active state',function()
 local w=fixture();w:install();w:tick(2700)
 w.g:Shutdown();w.e.gadget={};setfenv(assert(loadfile(source)),w.e)();w.g=w.e.gadget;w.g:Initialize()
 eq(w.e.GG.EyeForAnEye.IsRestricted(30),true)
 w.e.Spring.DestroyUnit(20);eq(w.rules.standoff_active,0);eq(w.units[30].firestate,2)
 eq(w.rules.standoff_announcement,3);w:tick(9000);eq(#w.shots,0)
end)
test('capture releases or enrolls forces and stolen host ends doctrine',function()
 local w=fixture();w:install();w.units[30].team=1;w.g:UnitGiven(30,w.def('ground_truck_mg'),1)
 eq(w.units[30].rules.standoff_withdrawing,0)
 w.units[35].team=2;w.g:UnitGiven(35,w.def('ground_truck_mg'),2)
 eq(w.units[35].rules.standoff_withdrawing,1)
 w.units[20].team=2;w.g:UnitGiven(20,w.def('objective_airport'),2)
 eq(w.rules.standoff_active,0);eq(w.units[35].rules.standoff_withdrawing,0)
end)
test('blocked terrain evacuation is bounded and returns the same units',function()
 local w=fixture();w.blockedTerrain=true;w:install();w:tick(2700)
 eq(w.units[30].rules.standoff_parked,1)
 w.e.Spring.DestroyUnit(20);eq(w.units[30].x,1000);eq(w.units[30].z,1000)
end)
print('Eye for an Eye: '..tests..' lifecycle scenarios PASS')

test('real warhead defusal callback completes doctrine before destroying the mounted payload',function()
 local w=fixture();w:install();local e=w.e
 e.include=function() end;e.script={};e.unitID=10;e.unitDefID=w.def('physicspayload')
 e.piece=function() return 1 end;e.StartThread=function() end
 e.UnitDefNames.launcher={id=999}
 e.getDefusalCapableTypeTable=function() return {[w.def('operativeinvestigator')]=true} end
 e.getCultureUnitModelTypes=function() return {} end;e.getLoadAbleTruckTypes=function() return {} end
 e.getChemTrailInfluencedTypes=function() return {} end
 e.getAutomationPayloadDisabledType=function() return {} end;e.getAutomationPayloadDestroyedType=function() return {} end
 e.isTeamAITeam=function() return false end
 local cfg={game={culture='arab'},military={warheads={defusalTimeMs=100,defusalStartRange=75},payloads={defusedRewardMoney=50}},
  espionage={raids={revealedGraphLifetimeFrames=100}}}
 e.getGameConfig=function() return cfg end;e.GG.GameConfig=cfg
 e.getAllNearUnit=function() return {32} end
 e.foreach=function(list,fn) for _,v in ipairs(list) do fn(v) end end
 e.doesUnitExistAlive=e.Spring.ValidUnitID
 e.Spring.GetUnitBasePosition=e.Spring.GetUnitPosition
 e.Spring.GetUnitDefDimensions=function(defID) eq(defID,w.def('physicspayload'),'dimensions need definition ID');return {radius=80} end
 e.GG.Bank={TransferToTeam=function(_,amount,team,id) eq(amount,50);eq(team,2);eq(id,32) end}
 setfenv(assert(loadfile('scripts/warheadpayloadscript.lua')),e)()
 e.displayProgressBar=function() end
 e.GG.RaidersActive,e.GG.CloseCombatInvolved,e.GG.InterrogationTable={},{},{}
 e.Spring.GetUnitIsStunned=function()return false end
 e.Spring.GetAllyTeamList=function()return {} end
 local exposure=dofile('luarules/gadgets/include/raid_exposure.lua')(e.Spring,e.GG,true)
 e.GG.WarheadDefusal=dofile('luarules/gadgets/include/warhead_defusal.lua')(
    e.Spring,e.GG,exposure,e.getDefusalCapableTypeTable(),{InWater=function()return false end},function()return false end)
 local pack={soundStart=true}
 e.updateDefusal(pack)
 assert(e.GG.DefusersActive[32])
 e.updateDefusal(pack)
 assert(not e.GG.DefusersActive[32])
 eq(w.units[10].dead,true);eq(w.rules.standoff_announcement,2);eq(#e.GG.EyeForAnEyeState.strikes,2)
 eq(w.rules.standoff_active,0)
end)

test('surviving cargo returns even if its reserve transport was destroyed',function()
 local w=fixture();w:install();w:tick(2700)
 w.e.Spring.DestroyUnit(30);w.units[31].parent=nil;w.units[31].y=-10000
 w.e.Spring.DestroyUnit(20)
 eq(w.units[31].rules.standoff_parked,0);assert(w.units[31].y>=0)
end)
