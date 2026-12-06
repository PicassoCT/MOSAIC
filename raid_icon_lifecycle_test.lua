local function noop() end
local groups = {}
for _, name in ipairs({'Whirl','Ring','Blue','Red','Step','Wall','OutPost','DoorPost','Door','Corner','RaidUploadInProgress','RaidUploadRotor'}) do
 groups[name]={}; for i=1,10 do groups[name][i]=name..i end
end
local started, commands = {}, {}
local env=setmetatable({script={},unitID=1,unitDefID=1,UnitDefs={},x_axis=1,y_axis=3,z_axis=2,
 GG={HouseRaidIconMap={},DisguiseCivilianFor={[3]=4}}, include=noop,piece=function(n)return n end,
 getGameConfig=function()return {game={culture='western'},espionage={raids={maxRoundDurationMs=1000},sniping={aggressorStartPoints=3,defenderStartPoints=3}}}end,
 getRaidStates=function()return {OnGoing='ongoing'}end,getRaidResultStates=function()return {}end,
 getPieceTableByNameGroups=function()return groups end,
 getAllNearUnit=function()return {2,3,4}end, distanceUnitToUnit=function()return 10 end,
 Command=function(id)commands[id]=true end, randSign=function()return 1 end,
 StartThread=function(fn,...)assert(type(fn)=='function','missing raid thread');started[fn]={...}end,
 Sleep=function(ms)coroutine.yield(ms)end,
 Spring={GetUnitTeam=function()return 1 end,SetUnitAlwaysVisible=noop,SetUnitStealth=noop,SetUnitNeutral=noop,SetUnitNoSelect=noop,
 MoveCtrl={Enable=noop},GetUnitPosition=function()return 0,0,0 end,
 GetUnitDefID=function(id)return id==4 and 99 or 2 end,AddUnitImpulse=noop,
 GetUnitPiecePosition=function(_,p)local i=tonumber(p:match('%d+'));return i%2==0 and 10 or -10,0,i<5 and -10 or 10 end},
},{__index=_G})
-- Geometry is exercised against the real DAE in raid_rooms_test.lua. This
-- fixture isolates lifecycle/timer behaviour from the renderer's model API.
env.include=function(path)
 if path~='lib_raid_rooms.lua' then return end
 return {New=function()
  return {Place=function()return {walls={1,2,3,4,5,6,7,8},doors={1,2,3},wallHeight=6}end,
   Raise=noop,ClearShot=function()return true end}
 end}
end
for _,n in ipairs({'getECMIconTypes','getSatteliteTypes','getSafeHouseUpgradeTypeTable','getSafeHouseTypeTable','getRaidIconTypeTable','getHouseTypeTable'}) do env[n]=function()return {}end end
env.getOperativeTypeTable=function()return {[99]=true}end
for _,n in ipairs({'showAll','Hide','Show','Spin','Move','Turn','WMove','hideT','showT','resetAll','resetT'})do env[n]=noop end
env.foreach=function(t,fn,nextFn)for _,id in ipairs(t)do local result=fn(id);if result and nextFn then nextFn(result)end end end
local f=assert(loadfile('scripts/raidiconscript.lua','t',env));f()
env.script.Create()
assert(started[env.watchRaidIconTable] and started[env.ringringUpOffset], 'Create failed before registering lifecycle threads')
env.waveSpins();assert(started[env.waveSpin],'ring and whirl animation was lost')
local co=coroutine.create(env.raidAnimationLoop)
local elapsed=0
for _=1,30 do
 local ok,ms=coroutine.resume(co);assert(ok,ms);elapsed=elapsed+(ms or 0)
 if env.getRoundProgressBar()==100 then break end
end
assert(env.getRoundProgressBar()==100 and elapsed>=1000,'raid never completed its timed placement phase')
env.setRoundProgressBar(0)
assert(coroutine.resume(co)); assert(env.getRoundProgressBar()<100,'next round failed to reset')
local clear=coroutine.create(env.shoveAllNonCombatantsOut)
assert(coroutine.resume(clear));assert(coroutine.resume(clear))
assert(commands[2] and not commands[3] and not commands[4], 'clear civilians without pushing operative/disguise out of their raid')
print('PASS: complete icon Create, all restored thread targets, timer completion/reset, crowd clearance and operative disguises')

-- Feed the real script timer into the real minigame through its engine boundary.
-- This catches the original failure: placement succeeds but no reveal/resolution.
local units={[1]={def=1,team=2},[10]={def=5,team=0},[11]={def=4,team=1}}
local shared={HouseRaidIconMap={[10]=1},houseHasSafeHouseTable={[10]=11}}
local defs={icon_raid={id=1},snipeicon={id=2},objectiveicon={id=3}}
local nextID, objectives, reveals, dead=20,0,0,0
local S={GetGaiaTeamID=function()return 0 end,
 GetUnitTeam=function(id)return units[id] and units[id].team end,
 GetUnitAllyTeam=function(id)return units[id] and units[id].team end,
 GetUnitDefID=function(id)return units[id] and units[id].def end,
 GetUnitPosition=function(id)if units[id]then return 0,0,0 end end,
 GetTeamList=function()return {0,1,2}end,GetTeamInfo=function(id)return id,nil,false,false end,
 SetUnitAlwaysVisible=function(_,yes)if yes then reveals=reveals+1 end end,
 SetUnitStealth=noop,SetUnitCloak=noop,
 UnitScript={GetScriptEnv=function(id)if id==1 then return env end;return {getUnitsInTriangle=function()return {}end}end,
 CallAsUnit=function(_,fn,...)return fn(...)end}}
S.CreateUnit=function(name,_,_,_,_,team)
 nextID=nextID+1;units[nextID]={def=defs[name].id,team=team}
 if name=='objectiveicon' then objectives=objectives+1 end
 return nextID
end
S.DestroyUnit=function(id)units[id]=nil;dead=dead+1 end
local G=setmetatable({gadget={},GG=shared,Spring=S,UnitDefs={},UnitDefNames=defs,VFS={Include=noop},
 gadgetHandler={IsSyncedCode=function()return true end},
 getRaidStates=function()return {OnGoing='ongoing',WaitingForUplink='uplink'}end,
 getRaidResultStates=function()return {Unknown='unknown',DefenderWins='defender'}end,
 getSafeHouseTypeTable=function()return {[4]=true}end,getGameConfig=env.getGameConfig,
 getAllNearUnit=function()return {11}end,foreach=env.foreach,randSign=env.randSign,
 doesUnitExistAlive=function(id)return units[id]~=nil end,distanceUnitToUnit=function()return 20 end,
 spawnCegAtUnit=noop,
},{__index=_G})
assert(loadfile('luarules/gadgets/game_snipe_minigame.lua','t',G))()
env.registerPlaceUnit=noop;env.updateShownPoints=noop;env.testTwoUnits=function()return true end
G.gadget:Initialize();G.gadget:UnitCreated(1,1,2)
local a=S.CreateUnit('snipeicon',0,0,0,0,2)
local d=S.CreateUnit('snipeicon',0,0,0,0,1)
assert(shared.SniperIcon:Register(a,2,1) and shared.SniperIcon:Register(d,1,1))
local frame=0
for round=1,3 do
 for _,threshold in ipairs({50,85,100})do
  local ticks=0
  while env.getRoundProgressBar()<threshold do
   local ok,err=coroutine.resume(co);assert(ok,err);ticks=ticks+1;assert(ticks<40,'timer stalled')
  end
  frame=frame+30;G.gadget:GameFrame(frame)
 end
 if round==1 then assert(not units[a] and not units[d] and reveals>=3,'round never revealed/cleared its placed figures')end
end
assert(objectives==3 and dead>=5 and shared.raidStatus[1].state=='uplink'
 and shared.raidStatus[1].result=='defender','rounds failed to reach a terminal result')
print('PASS: production timer drives placement, objectives, reveal, resolution, subsequent rounds and terminal result')
