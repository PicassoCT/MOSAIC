local function read(path)local f=assert(io.open(path));local s=f:read('*a'):gsub('\r\n','\n');f:close();return s end
local impacts=read('luarules/gadgets/game_ProjectileImpacts.lua')
local first=assert(impacts:find('   raidEventStreamFunction = function(',1,true))
local last=assert(impacts:find('    function postInterrogationCleanUp(',first,true))
local source=impacts:sub(first,last-1)
local function fixture(ap,dp)
 local frame,nextTick,callback,pack=0
 local units={[10]={team=0,def=5},[11]={team=2,def=4},[20]={team=1,def=6},[21]={team=1,def=7}}
 local exposure,charged,revealed,stopped=false,0,0,0
 local distances,playerRules,gameRules={},{},{}
 local players={[8]={team=1},[9]={team=2},[10]={team=3},[11]={team=1,spec=true}}
 local GG={HouseRaidIconMap={},houseHasSafeHouseTable={[10]=11},InterrogationTable={},DisguiseCivilianFor={[21]=20},OperativesDiscovered={}}
 local cfg={espionage={raids={range=250,maxRoundDurationMs=300},sniping={aggressorStartPoints=ap,defenderStartPoints=dp},
  interrogation={propagandaPriceMoney=100}},military={satellites={uploadTimeMs=100}}}
 local S={ValidUnitID=function(id)return units[id]~=nil end,GetUnitIsDead=function(id)return not units[id]end,
  GetUnitTeam=function(id)return units[id] and units[id].team end,GetUnitDefID=function(id)return units[id] and units[id].def end,
  GetUnitPosition=function(id)if units[id]then return 50,0,70 end end,GetGameFrame=function()return frame end,
  GetGaiaTeamID=function()return 0 end,GetTeamInfo=function(id)return id,nil,false,false end,
  GetTeamList=function()return {0,1,2}end,GetPlayerList=function()return {8,9,10,11}end,
  GetPlayerInfo=function(id)local p=players[id];if p then return 'player',true,p.spec or false,p.team end end,
  SetPlayerRulesParam=function(id,key,v,access)assert(access.private);playerRules[id]=playerRules[id] or {};playerRules[id][key]=v end,
  SetGameRulesParam=function(key,v,access)assert(access.public);gameRules[key]=v end,
  CreateUnit=function()error('raid created a board/figure unit')end,
  UnitScript=setmetatable({},{__index=function()error('raid accessed a unit script')end}),
  SetUnitHealth=function()end,SetUnitNoSelect=function()end,Echo=function()end,
 }
 local env=setmetatable({Spring=S,GG=GG,gadget={},UnitDefs={[4]={humanName='Launcher'}},
  gadgetHandler={IsSyncedCode=function()return true end},
  getGameConfig=function()return cfg end,getUnitSideString=function()return 'antagon'end,
  getRaidStates=function()return {Aborted=0,OnGoing=1,WaitingForUplink=2,VictoryStateSet=4}end,
  getRaidResultStates=function()return {Unknown=10,DefenderWins=11,AggressorWins=12,HouseEmpty=13}end,
  distanceUnitToUnit=function(id)return distances[id] or 10 end,
 },{__index=_G})
 env.VFS={Include=function(path)if path:sub(1,8)=='scripts/' then return end;return assert(loadfile(path,'t',env))()end}
 assert(loadfile('luarules/gadgets/game_snipe_minigame.lua','t',env))();local gadget=env.gadget;gadget:Initialize()
 S.DestroyUnit=function(id)units[id]=nil;gadget:UnitDestroyed(id)end
 GG.EventStream={CreateEvent=function(_,fn,p,due)callback,pack,nextTick=fn,p,due end}
 GG.Bank={TransferToTeam=function(_,amount)charged=charged+amount end}
 env.raidStates=env.getRaidStates();env.raidResultStates=env.getRaidResultStates();env.GameConfig=cfg
 env.raidExposure={Begin=function()exposure=true end,End=function()exposure=false end}
 env.doesUnitExistAlive=function(id)return units[id]~=nil end
 env.isEngagedInAnotherRaidAlready=function()return false end
 env.conditionalEcho=function()end;env.echo=function()end;env.makeHouseVisible=function()end
 env.Command=function()stopped=stopped+1 end;env.spGetUnitTeam=S.GetUnitTeam;env.spGetTeamList=S.GetTeamList
 env.spGiveOrderToUnit=function()end;env.spSetUnitAlwaysVisible=function()end
 env.getChildrenOfUnit=function()return {}end;env.getParentOfUnit=function()return nil end
 env.registerRevealedUnitLocation=function()revealed=revealed+1 end
 assert(load(source,'raid impact integration','t',env))()
 env.raidEventStreamFunction(11,4,2,0,false,1,20,6,1,'icon_raid',10)
 assert(exposure,'raid failed to expose operative immediately')
 local function step(to)
  for f=frame+1,to do
   frame=f;gadget:GameFrame(frame)
   if nextTick and frame>=nextTick then nextTick=callback(1,frame,pack)end
  end
 end
 step(1);local r=assert(GG.RaidGame.Get(pack.RaidID));assert(GG.HouseRaidGameMap[10]==r.id)
 return {step=step,game=GG.RaidGame,r=r,GG=GG,gadget=gadget,units=units,S=S,distances=distances,
  players=players,private=playerRules,public=gameRules,
  result=function()return exposure,charged,revealed,stopped end}
end
local wire=dofile('luarules/gadgets/include/raid_wire.lua')
local w=fixture(4,1)
w.gadget:RecvLuaMsg('RAIDUI|place|1|1|1|-40|-50|0|0',8)
assert(#wire.Decode(w.private[8].raid_panel_private)[1].figures==1)
assert(#wire.Decode(w.private[9].raid_panel_private)[1].figures==0)
assert(#wire.Decode(w.public.raid_panel_public)[1].figures==0)
w.gadget:RecvLuaMsg('RAIDUI|place|1|1|2|0|0|0|0',11)
w.gadget:RecvLuaMsg('RAIDUI|place|1|1|2|0|0|0|0',10)
assert(w.r.points[1]==3,'spectator/outsider command changed the board')
w.step(200)
local exposed,charged,revealed,stopped=w.result()
assert(not exposed and charged==100 and revealed==1 and not w.units[11] and stopped==1)
assert(w.r.result==12 and w.r.phase=='result' and w.r.closed,'success destruction changed the result to abort')
assert(not w.GG.HouseRaidGameMap[10] and next(w.GG.HouseRaidIconMap)==nil)
-- No UI is loaded in these simulations. Passing, upload and cleanup still complete.
w=fixture(1,4);w.step(200);exposed,charged,revealed=w.result()
assert(w.r.result==11 and w.units[11] and not exposed and charged==0 and revealed==0)
w=fixture(4,4);w.distances[21]=300;w.step(33)
assert(w.r.phase=='aborted' and w.r.closed and not w.GG.HouseRaidGameMap[10])
w=fixture(4,4);w.S.DestroyUnit(11);w.step(33);assert(w.r.closed and w.r.state==0)
w=fixture(4,4);w.units[20].team=2;w.step(33);assert(w.r.closed and w.r.state==0)
w=fixture(4,4);w.units[11].team=3;w.step(33);assert(w.r.closed and w.r.state==0)
w=fixture(4,4);w.gadget:Shutdown();w.step(33)
assert(not w.GG.RaidGame and not w.GG.HouseRaidGameMap[10] and not w.result(),'controller shutdown stranded a raid or exposure')
print('PASS: real impact-to-panel lifecycle, private publication, participant checks, victory economy/destruction, defence, world cancellation and UI-independent completion; zero board units or unit-script access')
