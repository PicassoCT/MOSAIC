VFS={Include=function(p) return dofile(p) end}
local cfg=dofile('luarules/configs/helion.lua')
local names={helion={id=1},icon_helionintercept={id=2},launchedicbm={id=3},other={id=4},launcherdecoy={id=5}}
local weapons={cm_airstrike={id=1},cm_antiarmor={id=2},cm_transport={id=3},cm_airtransport={id=4},rpg7={id=5},mortar={id=6},godrod={id=7}}
local frame,u,p,shots=0,{},{},{}
local aimReady=true
local aimCalls={}
local explosions={}
local crashAvailable=true
local G={MaterialEconomy={Side=function(t) return t==1 and 'protagon' or 'antagon' end}}
local S={UnitScript={GetScriptEnv=function(id) return {AimHelion=function(x,y,z)
 aimCalls[#aimCalls+1]={x,y,z};return aimReady end,
 BeginDecoyCrash=crashAvailable and function()
   if u[id].decoy_intercepted==1 then return false end
   u[id].decoy_intercepted=1;return true
 end or nil} end,
 CallAsUnit=function(_,fn,...) return fn(...) end},GetGameFrame=function() return frame end,ValidUnitID=function(id) return u[id] and not u[id].dead end,
 GetUnitIsDead=function(id) return not u[id] or u[id].dead end,GetUnitTeam=function(id) return u[id].team end,
 GetUnitIsActive=function(id) return u[id].active end,GetUnitHealth=function(id) local q=u[id];return 100,100,q.stun or 0,0,q.built end,
 GetUnitRulesParam=function(id,k) return u[id][k] end,SetUnitRulesParam=function(id,k,v) u[id][k]=v end,
 SetUnitTooltip=function(id,t) u[id].tooltip=t end,SetUnitCloak=function(id,v) u[id].cloaked=v end,
 GetUnitPosition=function(id) return u[id].x or 50,50,u[id].z or 50 end,
 GetUnitPieceMap=function() return {Emitor=8} end,GetUnitPiecePosDir=function() return 50,45,50 end,
 AreTeamsAllied=function(a,b) return a==b end,GetProjectilePosition=function(id) if p[id] then return p[id].x or 800,100,800 end end,
 GetProjectileTeamID=function(id) return p[id].team end,
 SpawnCEG=function(...) explosions[#explosions+1]={...} end,
 DeleteProjectile=function(id) p[id]=nil end,DestroyUnit=function(id,selfd,reclaim) assert(not selfd and reclaim);u[id].dead=true end}
local function new() return dofile('luarules/gadgets/include/helion.lua').New(S,G,{mapSizeX=1000,mapSizeZ=1000},names,weapons,cfg,
 function(id,...) shots[#shots+1]=id end) end
local api=new()
local function add(id,def,team,built,builder)
 u[id]={team=team,built=built or 1,active=true};api.Track(id,def,team,builder)
end
add(90,1,1);add(91,2,1,.1,90)
assert(api.BuildStep(90,1,91,2,.1))
api.Remove(90);add(90,1,1)
assert(not api.BuildStep(90,1,91,2,.1))
api.Finish(91,2,1)
assert(u[90].helion_intercepts==0,'replacement inherited an unfinished batch')
api.Remove(90);api.Remove(91)
local nextBatch=100
local function charge(post)
 nextBatch=nextBatch+1;add(nextBatch,2,u[post].team,.1,post)
 assert(api.BuildStep(post,u[post].team,nextBatch,2,.1));u[nextBatch].built=1;api.Finish(nextBatch,2,u[post].team)
 local count=u[post].helion_intercepts;api.Finish(nextBatch,2,u[post].team);assert(u[post].helion_intercepts==count)
end
local function tick(f) frame=f;api.Frame(f) end
local function missile(id,def,team)
 p[id]={team=team or 2};api.ProjectileCreated(id,999,def)
end
assert(api.CanCreate(1,nil,1) and not api.CanCreate(1,nil,2))
add(10,1,1);assert(u[10].helion_intercepts==0 and not api.Cloak(10) and api.Cloak(999))
assert(not api.CanCreate(2,999,1))
for i=1,3 do charge(10) end
assert(u[10].helion_intercepts==3 and not api.CanCreate(2,10,1))
-- Excluded projectiles never consume charges, even if hostile.
for def=5,7 do missile(def,def) end;missile(8,1,1)
tick(20);assert(#shots==0 and u[10].helion_intercepts==3)
for def=5,8 do assert(p[def]) end
-- A cruise salvo drains three charges at one shot per second; a fourth survives.
for id=20,23 do missile(id,1) end
tick(34);assert(#shots==0);tick(35);assert(#shots==1 and not p[20]);tick(64);assert(#shots==1)
tick(65);tick(95);assert(#shots==3 and u[10].helion_intercepts==0 and p[23])
add(30,3,2);tick(111);assert(not u[30].dead,'exhausted Helion stopped ICBM')
-- Recharging recovers interception. ICBM takes precedence over a cruise missile.
charge(10);tick(125);assert(u[30].dead and p[23] and #shots==4)
charge(10);u[10].active=false;tick(160);assert(p[23]);u[10].active=true;u[10].stun=100;tick(161);assert(p[23])
u[10].stun=0;u[10].built=.5;tick(162);assert(p[23]);u[10].built=1;tick(163);assert(not p[23])
-- Friendly ICBMs, ordinary aircraft and targets outside the map survive.
charge(10);add(31,3,1);add(32,4,2);missile(33,2);p[33].x=1100;tick(200)
assert(not u[31].dead and not u[32].dead and p[33] and u[10].helion_intercepts==1)
-- Reload retains stored charges/cooldown; orphan products cannot manufacture charges.
api=new();api.Track(10,1,1);assert(u[10].helion_intercepts==1)
add(120,2,1);api.Finish(120,2,1);assert(u[10].helion_intercepts==1)
-- Two towers do not spend twice on the same target.
add(11,1,1);charge(11);missile(40,4);tick(216)
assert(not p[40] and u[10].helion_intercepts+u[11].helion_intercepts==1)
-- Capture loses stock and invalidates construction; an Antagon cannot operate it.
add(121,2,1,.5,11);u[11].team=2;api.Capture(11,1,2)
api.Finish(121,2,2);assert(u[11].helion_intercepts==0 and not api.CanCreate(2,11,2))
api.Remove(10);u[10].dead=true;missile(41,1);tick(250);assert(p[41],'destroyed defense still fired')
assert(#explosions==#shots and explosions[1][1]==cfg.interceptionEffect)
assert(not cfg.projectileTargets.rpg7 and not cfg.projectileTargets.mortar and not cfg.projectileTargets.godrod)
print('PASS: Helion faction gate, paid capped stock, saturation/recharge, ICBM priority, cruise-only targeting, shutdown/stun/build gates, allied safety, map bounds, reload, capture and coordinated batteries')
-- A completed unarmed decoy spends exactly one charge; construction is safe.
api=new();p={}
add(50,1,1);charge(50);add(60,5,2,.5)
tick(300);assert(not u[60].dead and u[50].helion_intercepts==1)
u[60].built=1;aimReady=false;local shotsBefore=#shots
tick(301);assert(not u[60].dead and u[50].helion_intercepts==1 and #shots==shotsBefore)
aimReady=true;crashAvailable=false;tick(302)
assert(not u[60].dead and u[50].helion_intercepts==1,'missing crash hook spent a charge')
crashAvailable=true;local effectsBefore=#explosions;tick(303)
assert(not u[60].dead and u[60].decoy_intercepted==1 and u[50].helion_intercepts==0 and #shots==shotsBefore+1)
assert(#explosions==effectsBefore,'unarmed decoy exploded on interception')
-- Empty batteries still drive their optical tracking without consuming anything.
local trackedBefore=#aimCalls;missile(70,1);tick(350);assert(#aimCalls>trackedBefore and p[70])
p={};charge(50);add(51,1,1);charge(51)
api=new();api.Track(50,1,1);api.Track(51,1,1);api.Track(60,5,2);api.Capture(60,5,2)
tick(400);assert(#shots==shotsBefore+1 and u[50].helion_intercepts==1 and u[51].helion_intercepts==1)
print('PASS: falling decoy ignored after capture/reload and across multiple batteries')
print('PASS: incomplete decoy excluded; closed cupola holds charge; completed decoy consumes one intercept; empty sensor tracking')
-- Execute the actual unit script against authored piece names and coroutine waits.
local f=assert(io.open('objects3d/helion.dae'));local xml=f:read('*a');f:close()
local pieces={};for node in xml:gmatch('<node%s+([^>]+)>') do
 local name=node:match('name="([^"]+)"') or node:match('id="([^"]+)"');pieces[name]=name
end
local turns,threads,signals={}, {}, {}
local scriptFrame=0
assert(pieces.Lens,'missing Helion lens')
local lensLit=0
local emitterHidden=false
local env=setmetatable({script={},unitID=10,x_axis=1,y_axis=2,z_axis=3,COB={YARD_OPEN=1,INBUILDSTANCE=2},
 piece=function(name) return assert(pieces[name],name..' missing from model') end,
 Hide=function(name)
  assert(name=='Emitor','visible Helion geometry was hidden: '..name)
  emitterHidden=true
 end,
 Turn=function(p,axis,angle,speed) turns[p..':'..axis]={angle,speed} end,
 WaitForTurn=function() coroutine.yield('turn') end,
 SetSignalMask=function(mask) signals[coroutine.running()]=mask end,
 Signal=function(mask) for i,t in ipairs(threads) do if signals[t]==mask then threads[i]=false end end end,
 SetUnitValue=function() end,Sleep=function() coroutine.yield('sleep') end,
 StartThread=function(fn) local t=coroutine.create(fn);threads[#threads+1]=t;assert(coroutine.resume(t)) end,
 Spring={UnitScript={IsInTurn=function() return false end},GetGameFrame=function() return scriptFrame end,
 GetUnitPiecePosDir=function() return 0,70,0 end,
 GetUnitVectors=function() return {0,0,1},{0,1,0},{-1,0,0} end,
 SetUnitRulesParam=function(id,key,value,access)
  assert(id==10 and key=='helion_lens_lit' and access.inlos)
  lensLit=value
 end,
 SetUnitNanoPieces=function(_,t) assert(t[1]=='BuildingBase') end}}, {__index=_G})
setfenv(assert(loadfile('scripts/helionscript.lua')),env)();env.script.Create()
assert(emitterHidden,'beam origin helper was visible after creation')
assert(#threads==0 and env.script.QueryBuildInfo()=='BuildingBase')
assert(not env.AimHelion(100,300,800),'closed cupola fired')
assert(#threads==1 and turns['CamHead1:3'] and turns['CamSwivel1:1'])
for i=1,23 do assert(coroutine.resume(threads[1])) end
assert(lensLit==0 and not env.AimHelion(100,300,800),'cupola lit or fired before final turn completed')
assert(coroutine.resume(threads[1]));assert(env.AimHelion(100,300,800) and lensLit==1)
local oldHeading=turns['CamHead1:3'][1];scriptFrame=3;env.AimHelion(-500,400,700)
assert(turns['CamHead1:3'][1]~=oldHeading and #threads==1,'tracking failed or spawned duplicate threads')
scriptFrame=100;for i=1,3 do assert(coroutine.resume(threads[1])) end;assert(lensLit==0 and turns['CupolaPetal01:1'][1]==0,'idle cupola did not go dark and close')
assert(not env.AimHelion(100,300,800));assert(#threads==2,'closing was not interrupted by new launch')
print('PASS: hidden beam origin, visible base, no idle threads, petal-before-fire gate, sensor tracking and interrupted closing')

-- Execute actual launch and crash coroutines with signal cancellation and rules
-- persistence. Game APIs are substituted; trajectory and scripts are unchanged.
local function decoyWorld(savedRules,initialFrame)
 local w={progress=.5,frame=initialFrame or 0,rules=savedRules or {},calls={},threads={},masks={},position={100,20,300},effects={}}
 local function record(name) return function(...)
  w.calls[name]=(w.calls[name] or 0)+1;w.calls[name..'Args']={...}
 end end
 local e=setmetatable({script={},unitID=99,VFS=VFS,Game={mapSizeX=2000,mapSizeZ=2000},
 GG={BuildingTable={[1]={x=1500,z=1400}},LaunchRetaliation={DecoyLaunched=record('exposure')}},
 piece=function(name) assert(name=='RearEmit1');return 1 end,
 StartThread=function(fn,...)
  local t=coroutine.create(fn);w.threads[#w.threads+1]=t;assert(coroutine.resume(t,...))
 end,
 SetSignalMask=function(mask) w.masks[coroutine.running()]=mask end,
 Signal=function(mask) for i,t in ipairs(w.threads) do if w.masks[t]==mask then w.threads[i]=false end end end,
 Sleep=function() coroutine.yield() end,EmitSfx=record('exhaust'),
 Spring={GetUnitHealth=function() return 30,30,0,0,w.progress end,GetGameFrame=function() return w.frame end,
 GetUnitRulesParam=function(_,k) return w.rules[k] end,SetUnitRulesParam=function(_,k,v) w.rules[k]=v end,
 SetUnitTooltip=record('tooltip'),ValidUnitID=function(id) return id==1 end,GetUnitIsDead=function() return false end,
 GetGroundHeight=function() return 0 end,
 SpawnCEG=function(...) w.effects[#w.effects+1]={...} end,
 MoveCtrl={Enable=record('enable'),SetPosition=function(_,x,y,z) w.position={x,y,z} end,SetRotation=record('rotation')},
 GetUnitPosition=function() return unpack(w.position) end,
 SetUnitBlocking=record('blocking'),SetUnitNoSelect=record('select'),SetUnitNoDraw=record('hidden'),
 SetUnitNoMinimap=record('minimap'),SetUnitAlwaysVisible=record('visible'),GetAllyTeamList=function() return {0,1,2} end,
 SetUnitLosState=record('los'),PlaySoundFile=record('sound'),DestroyUnit=record('destroy')}}, {__index=_G})
 setfenv(assert(loadfile('scripts/launcherdecoyscript.lua')),e)();e.script.Create();w.env=e
 function w.tick(frame)
  w.frame=frame
  for _,t in ipairs(w.threads) do if t and coroutine.status(t)~='dead' then assert(coroutine.resume(t)) end end
 end
 return w
end
local w=decoyWorld();local calls=w.calls
assert(calls.hiddenArgs[2]==true and not calls.enable and not calls.exhaust and not calls.exposure)
assert(not w.env.BeginDecoyCrash(),'unfinished decoy can crash')
w.progress=1;w.tick(0)
assert(calls.hiddenArgs[2]==false and calls.visible and calls.los==3 and calls.exhaust==1 and calls.exposure==1)
local launchHeight=w.position[2];w.tick(100);assert(w.position[2]>launchHeight)
w.tick(dofile('luarules/configs/launcher_decoy.lua').flightFrames)
assert(calls.destroyArgs[1]==99 and calls.destroyArgs[2]==false and calls.destroyArgs[3]==true and #w.effects==0)
print('PASS: decoy waits for paid completion, launches visibly, ascends and expires without payload/explosion')
w=decoyWorld();w.progress=1;w.tick(0);w.tick(50)
local altitude=w.position[2];local exhaustCount=w.calls.exhaust
assert(w.env.BeginDecoyCrash() and not w.env.BeginDecoyCrash())
assert(w.threads[1]==false and w.rules.decoy_intercepted==1,'powered ascent was not cancelled')
assert(w.calls.tooltip and w.calls.rotation)
local finish=w.rules.decoy_crash_frame+w.rules.decoy_crash_duration
w.tick(50+w.rules.decoy_crash_duration/2)
assert(w.position[1]>100 and w.position[3]>300)
assert(w.position[2]>altitude/2,'trajectory is a straight line rather than an arc')
assert(w.calls.exhaust==exhaustCount and not w.calls.destroy)
local resumed=decoyWorld(w.rules,w.frame)
assert(not resumed.calls.exposure and not resumed.calls.exhaust and resumed.calls.hiddenArgs[2]==false)
for i=1,3 do assert(math.abs(resumed.position[i]-w.position[i])<.0001) end
for _,world in ipairs({w,resumed}) do
 world.tick(finish)
 assert(world.calls.destroy==1 and world.calls.destroyArgs[3]==true)
 assert(world.position[2]==0 and world.position[1]>1400 and world.position[3]>1300)
 assert(world.effects[#world.effects][1]=='dirt')
 for _,effect in ipairs(world.effects) do assert(effect[1]=='dirt' or effect[1]=='vehsmokepillar') end
 assert(world.calls.soundArgs[1]=='sounds/tank/impact.ogg')
end
print('PASS: intercepted decoy cancels exhaust, arcs into the city, trails smoke, restores its path after reload and crashes without payload damage')

-- Exercise the client event with and without sight of the beam.
do
    local receive,heard,los,full=nil,0,false,false
    local frame,draws,vertices,colors=1,0,0,{}
    local function noop() end
    local env=setmetatable({gadget={},VFS={Include=dofile},Game={gameSpeed=30},
        gadgetHandler={IsSyncedCode=function()return false end,
            AddSyncAction=function(_,key,fn)assert(key=='helion_beam');receive=fn end},
        GL={ONE=1,TRIANGLE_STRIP=5,SRC_ALPHA=770,ONE_MINUS_SRC_ALPHA=771},
        gl={DepthTest=noop,DepthMask=noop,Blending=noop,
            BeginEnd=function(mode,fn,...)assert(mode==5); draws=draws+1;fn(...) end,
            Color=function(...) colors[#colors+1]={...} end,
            Vertex=function(x,y,z) assert(x==x and y==y and z==z);vertices=vertices+1 end},
        Spring={GetGameFrame=function()return frame end,GetSpectatingState=function()return full,full end,
            GetCameraPosition=function()return 1,100,1 end,
            GetTeamColor=function(team)assert(team==7);return .95,.23,.17 end,
            GetMyAllyTeamID=function()return 3 end,IsPosInLos=function()return los end,
            PlaySoundFile=function(path,volume,x,y,z)
                assert(path=='sounds/weapons/laser/helion.ogg' and volume>0 and x==2 and y==3 and z==4)
                local f=assert(io.open(path,'rb'));assert(f:read(4)=='OggS');f:close()
                heard=heard+1
            end}},{__index=_G})
    setfenv(assert(loadfile('luarules/gadgets/game_helion.lua')),env)()
    env.gadget:Initialize()
    local function fire() receive('helion_beam',1,2,3,4,10,20,30,7) end
    local function draw(at)
        frame,draws,vertices,colors=at,0,0,{}
        env.gadget:DrawWorld()
        return draws
    end
    fire();assert(heard==0 and draw(1)==0)
    los=true;fire();assert(heard==1)
    assert(draw(1)==1 and vertices==14 and colors[4][1]>.95)
    assert(draw(451)==1)
    local r,g,b=unpack(colors[4])
    assert(math.abs(g/r-.23/.95)<1e-6 and math.abs(b/r-.17/.95)<1e-6,'trail lost team colour')
    local halfAlpha=colors[4][4]
    assert(halfAlpha>0 and halfAlpha<1)
    assert(draw(900)==1 and colors[4][4]>0 and colors[4][4]<halfAlpha)
    assert(draw(901)==0 and draw(902)==0 and heard==1)
    print('PASS: team-coloured afterglow, fading and cleanup at 30 game seconds')
    los=false;full=true;fire();assert(heard==2)
    print('PASS: Helion positional sound is limited to visible beams or full-view spectators')
end
