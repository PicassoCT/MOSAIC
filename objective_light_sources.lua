-- Run from the repository root with Lua 5.1/LuaJIT.
local function loadIn(path, env)
    local chunk=assert(loadfile(path)); setfenv(chunk,env); return chunk()
end
local function unit(scriptName)
    local pieces,names,shown,emitting,smoke={},{},{},{},{}
    local env=setmetatable({unitID=42,unitDefID=1,script={},x_axis=1,y_axis=2,z_axis=3,
        UnitDefs={},Game={},GG={GlobalGameState='normal'},math=math}, {__index=_G})
    env.piece=function(name)
        if not pieces[name] then local id=#names+1;pieces[name]=id;names[id]=name end
        return pieces[name]
    end
    env.Show=function(p) shown[p]=true end
    env.Hide=function(p) shown[p]=false end
    env.showT=function(t) for _,p in pairs(t or {}) do env.Show(p) end end
    env.hideT=function(t) for _,p in pairs(t or {}) do env.Hide(p) end end
    env.Sleep=coroutine.yield
    for _,name in ipairs({'StartThread','Move','Turn','WMove','WTurn','Spin','moveT','setFireState'}) do env[name]=function() end end
    env.foreach=function(t,fn) for _,v in pairs(t) do fn(v) end end
    env.getGameConfig=function() return {game={culture='international',states={normal='normal'}}} end
    env.getCultureUnitModelNames_Dict_DefIDName=function() return {} end
    env.getDayTime=function() return 0,0,0,0 end
    env.getObjectiveAboveGroundOffset=function() return 0 end
    env.getDetermenisticMapHash=function() return 1 end
    env.getDeterministicStationaryUnitHash=function() return 2 end
    env.isPieceAboveGround=function() return false end
    local groups={SigLightOn={env.piece('SigLightOn001'),env.piece('SigLightOn002')},
        SigLightOff={env.piece('SigLightOff001'),env.piece('SigLightOff002')},Container={},
        BlinkyLight={env.piece('BlinkyLight01'),env.piece('BlinkyLight002')},Plane={},Gun={}}
    env.getPieceTableByNameGroups=function() return groups end
    env.Spring={SetUnitBlocking=function() end,GetGaiaTeamID=function() return 0 end,
        GetUnitPieceList=function() return names end,GetUnitPieceMap=function() return pieces end,
        GetUnitPieceInfo=function() return {min={-100,-20,-10},max={100,20,10}} end,
        GetGameFrame=function() return 0 end,
        Echo=function(message) error(message) end}
    env.GG.SetObjectiveRadiancePieceVisible=function(_,p,visible,mode,preset)
        emitting[p]=visible and {mode=mode or 'diffuse',preset=preset} or nil
    end
    env.GG.SmokeRibbon={Set=function(_,slot,p,options) smoke[slot]={piece=p,options=options};return true end,
        Remove=function(_,slot) smoke[slot]=nil end}
    env.include=function(name)
        if name=='lib_civilian_crisis.lua' then
            local create=loadIn('scripts/'..name,env)
            return function(id)
                local api=create(id)
                -- This effect fixture yields each movement at its target.
                api.MoveWhileSafe=function(...) env.WMove(...);return api.Safe() end
                return api
            end
        end
        if name=='lib_radiance_emitters.lua' or name=='lib_objective_ribbon_flames.lua'
            or name=='lib_airport_scramjet_flames.lua' or name=='lib_airport_contrails.lua'
            or name=='lib_airport_ferry_flight.lua' then
            return loadIn('scripts/'..name,env)
        end
        if name=='lib_airport_departure_damage.lua' then return loadIn('scripts/'..name,env) end
    end
    loadIn('scripts/'..scriptName,env)
    return env,emitting,shown,groups,smoke
end
local function resume(co,...)
    local ok,delay=coroutine.resume(co,...);assert(ok,delay);return delay
end
local e,lights,shown,groups=unit('refugeecampscript.lua')
e.script.Create()
local p=groups.SigLightOn[1]
assert(not lights[p] and not shown[p])
local co=coroutine.create(e.AnimationTest)
assert(resume(co)==1000 and not lights[p])
assert(resume(co)==2000 and lights[p] and shown[p])
assert(resume(co)==1000 and not lights[p] and not shown[p])

e,lights,shown=unit('objectiveArtificalGlacierScript.lua')
p=e.piece('Logo');co=coroutine.create(e.flickerScript)
assert(resume(co,{p},function() return true end,0,30,2)==500 and not lights[p])
assert(resume(co)==40 and lights[p] and shown[p])
for i=1,76 do resume(co);assert((lights[p]~=nil)==(shown[p]==true),'logo visibility/emission diverged') end

local smoke
e,lights,shown,groups,smoke=unit('objectiveGeoEngineeringScript.lua')
e.script.Create()
local plume=assert(smoke['objective-sulfur']).options
assert(plume.length/plume.width>100 and plume.colorStart[1]>plume.colorStart[3]*2)
assert(plume.colorEnd[4]==0 and plume.emission[1]==0 and plume.windAffected)
assert(plume.directionSpace=='piece' and plume.rootOffset[1]>100,'outlet remained inside blimp')
co=coroutine.create(e.blinkLights);resume(co)
assert(not lights[groups.BlinkyLight[1]] and lights[groups.BlinkyLight[2]])
resume(co);assert(lights[groups.BlinkyLight[1]] and not lights[groups.BlinkyLight[2]])
assert(next(shown)==nil,'rotation-based blinking hid the mesh')
e.script.Killed();assert(next(smoke)==nil,'dead station retained plume')

e,lights=unit('objective_oilrigscript.lua');e.script.Create()
assert(lights[e.center].mode=='material','oil rig did not use its illumination mask')
e,lights=unit('objectivecombatoutpostscript.lua');e.script.Create()
assert(lights[e.piece('CombatOutPost')].preset=='outpost_searchlight')
e,lights=unit('objectivetransrapidscript.lua')
e.isStationVisible=function() return true,0 end
p=e.piece('EndPoint1');e.deployTrack(0,0,e.rail1,{},e.sub1,p)
assert(lights[p].mode=='material','visible station has no masked emission')
e.isStationVisible=function() return false,0 end
e.deployTrack(0,0,e.rail1,{},e.sub1,p);assert(not lights[p],'hidden station still emitted')

local root,child,trash=e.piece('Placeable003'),e.piece('Placeable003Sub1'),e.piece('SimCan1')
e.SetRadiancePlaceables({root,child,trash},true)
assert(lights[root].preset=='placeable:'..root and lights[child].preset==lights[root].preset)
assert(not lights[trash],'unselected simulation debris was registered')
e.SetRadiancePlaceables({root,child},false);assert(not lights[root] and not lights[child])
print('PASS: production objective blink/flicker events, masked oil/station light, roof lamp, sulfur outlet/death and placeable visibility')

-- Airport aircraft remain animated, but only ground lights enter radiance.
e,lights,shown,groups,smoke=unit('objectiveAirportscript.lua')
groups.Shuttle={};groups.Gateway={};groups.AirCar={};groups.SwingCenter={1,2}
groups.SwitchLight={e.piece('SwitchLight1')}
groups.SignalLightOn={e.piece('SignalLightOn1'),e.piece('SignalLightOn2')}
groups.SignalLightOff={e.piece('SignalLightOff1'),e.piece('SignalLightOff2')}
groups.ScramJet={e.piece('ScramJet001'),e.piece('ScramJet002')}
groups.ScramJetGear={e.piece('ScramJetGear001'),e.piece('ScramJetGear002')}
groups.ScramJetRotator={e.piece('ScramJetRotator001'),e.piece('ScramJetRotator002')}
e.Spring.GetUnitPieceMatrix=function(_,id)
    local scale=id==groups.ScramJet[1] and 0.491558072 or 0.0254
    return scale,0,0
end
e.hideAll=function() end;e.StopSpin=function() end
e.script.Create()
co=coroutine.create(e.blink);resume(co)
local runway=groups.SwitchLight[1];assert(lights[runway],'runway light lost its radiance')
e.boolCircling=true;co=coroutine.create(e.PlaneLights)
resume(co);assert(shown[groups.SignalLightOn[1]] and not lights[groups.SignalLightOn[1]])
resume(co);assert(shown[groups.SignalLightOn[2]] and not lights[groups.SignalLightOn[2]])
e.boolCircling=false;resume(co)
assert(not shown[groups.SignalLightOn[2]],'plane light failed to switch off')
co=coroutine.create(e.showThruster);resume(co,1,500,false);resume(co)
for id in pairs(lights) do assert(id==runway,'airborne airport emitter illuminated the ground') end
assert(lights[runway],'aircraft cleanup removed runway emission')
print('PASS: airport runway still emits; giant-plane navigation and scramjet effects never enter ground radiance')

-- Drive actual departures through the lift/forward/hide events.
e.reset=function() end;e.PlaySoundAtUnitPieceLocatioin=function() end
e.WMove=function(p,axis,target) return coroutine.yield(target) end
e.WTurn=function() return coroutine.yield('turn') end
e.Spring.GetUnitPieceMatrix=function() return 2,0,0,0, 0,2,0,0, 0,0,2,0, 0,0,0,1 end
e.ShowScramJet(1)
assert(shown[groups.ScramJet[1]] and shown[groups.ScramJetGear[1]],'ShowScramJet hid the aircraft')
assert(next(smoke)==nil,'parked scramjet burns')
-- Land two aircraft concurrently: cruise stays clear; vertical descent curls
-- against each stationary parking pad and touchdown extinguishes only its jet.
local arrivals={}
for nr=1,2 do
    arrivals[nr]=coroutine.create(e.ScramJetArrival)
    for _,target in ipairs({-7000,-6000,-5000,-3000,0}) do
        assert(resume(arrivals[nr],nr)==target)
        assert(not smoke['airport-scramjet-'..nr],'landing plume ignited in cruise')
    end
    assert(resume(arrivals[nr])==3000)
    local flame=assert(smoke['airport-scramjet-'..nr])
    local o=flame.options
    assert(flame.piece==e.piece('ScramJet'..nr..'Thrust'))
    assert(o.mode=='landing' and o.padPiece==groups.ScramJetRotator[nr])
    assert(o.padLocal[3]<0 and o.padLocal[4]>0,'parking helper used as physical deck')
    assert(o.length==480 and o.width==60,'landing flame lost its world-space VTOL size')
    assert(o.strands==4 and o.directionSpace=='world' and o.direction[2]==-1)
    assert(resume(arrivals[nr])=='turn')
    assert(resume(arrivals[nr])==0 and smoke['airport-scramjet-'..nr])
end
for nr=1,2 do
    resume(arrivals[nr])
    assert(e.scramJetsPresent[nr] and shown[groups.ScramJet[nr]])
    assert(not smoke['airport-scramjet-'..nr],'parked arrival retained landing flame')
    if nr==1 then assert(smoke['airport-scramjet-2'],'touchdown extinguished another arrival') end
end
co=coroutine.create(e.ScramJetArrival)
for i=1,6 do resume(co,1) end
assert(smoke['airport-scramjet-1'],'repeat landing failed to ignite')
e.HideScramJet(1);assert(not smoke['airport-scramjet-1'],'hidden arrival retained flame')
while coroutine.status(co)~='dead' do resume(co) end
print('PASS: independent airport landing plumes, deck anchors, model scale, touchdown, repeat and hide cleanup')
e.GG.GlobalGameState='war'
co=coroutine.create(e.ScramJetArrival);resume(co,1)
assert(coroutine.status(co)=='dead' and next(smoke)==nil,'new scramjet arrived during crisis')
e.GG.GlobalGameState='normal'
co=coroutine.create(e.ScramJetArrival);assert(resume(co,1)==-7000)
e.GG.GlobalGameState='war'
assert(resume(co)==150000,'incoming scramjet did not go around')
assert(smoke['airport-scramjet-1'].options.directionSpace=='piece')
resume(co)
assert(not shown[groups.ScramJet[1]] and not e.scramJetsPresent[1] and next(smoke)==nil)
co=coroutine.create(e.ScramJetDeparture);resume(co,1)
assert(smoke['airport-scramjet-1'],'crisis blocked evacuation takeoff')
while coroutine.status(co)~='dead' do resume(co) end
e.GG.GlobalGameState='normal'
print('PASS: airport rejects crisis arrivals, diverts an approach, and permits evacuation departures')
local departures={}
for nr=1,2 do
    departures[nr]=coroutine.create(e.ScramJetDeparture)
    resume(departures[nr],nr)
    local flame=assert(smoke['airport-scramjet-'..nr])
    local o=flame.options
    assert(flame.piece==e.piece('ScramJet'..nr..'Thrust'),'wrong scramjet nozzle')
    assert(o.directionSpace=='world' and o.direction[2]==-1 and o.length==480 and o.width==60,'missing downward liftoff flame')
    assert(o.colorStart[3]==1 and o.colorStart[2]>o.colorStart[1] and o.colorEnd[3]>o.colorEnd[1],'scramjet lost blue-white/violet palette')
    assert(o.colorEnd[4]==0 and o.distanceCulling==false and o.drawInIcon,'flight fade/culling wrong')
    resume(departures[nr]);assert(smoke['airport-scramjet-'..nr].options.directionSpace=='world','lift flame ended too early')
    assert(resume(departures[nr])=='turn')
    assert(resume(departures[nr])==1000)
    o=smoke['airport-scramjet-'..nr].options
    assert(o.directionSpace=='piece' and o.directionPiece==groups.ScramJet[nr] and o.length==900,'forward flame did not follow hull')
    assert(not shown[groups.ScramJetGear[nr]],'departure did not retract gear')
end
for nr=1,2 do
    resume(departures[nr]);resume(departures[nr]);resume(departures[nr])
    assert(smoke['airport-scramjet-'..nr],'departure flame stopped while aircraft was visible')
    assert(resume(departures[nr])==5000)
    assert(not smoke['airport-scramjet-'..nr] and not shown[groups.ScramJet[nr]],'hidden aircraft retained flame')
    if nr==1 then assert(smoke['airport-scramjet-2'],'one departure extinguished another') end
    resume(departures[nr]);assert(not e.scramJetsPresent[nr])
end
-- Run the real watcher while a departure waits on its forward animation.
local watched,exploded,now={}, {}, 1000
e.Spring.GetGameFrame=function() return now end
e.SFX={FALL=0,FIRE=16,SMOKE=8,NO_HEATCLOUD=128,NO_CEG_TRAIL=64}
e.Explode=function(p) exploded[#exploded+1]=p end
e.math=setmetatable({random=function(a,b) return a end},{__index=math})
e.StartThread=function(fn,...)
    local thread=coroutine.create(fn);watched[#watched+1]=thread;resume(thread,...)
end
local function advanceWatchers()
    now=now+30
    for _,thread in ipairs(watched) do if coroutine.status(thread)~='dead' then resume(thread) end end
end
co=coroutine.create(e.ScramJetDeparture);resume(co,1)
resume(co);resume(co);resume(co) -- forward flight and old thruster animation both running
assert(e.script.HitByWeapon(0,0,1,100)==100,'airport hit was swallowed')
advanceWatchers()
assert(#exploded==1 and exploded[1]==groups.ScramJet[1],'departing scramjet did not become wreckage')
assert(not shown[groups.ScramJet[1]] and not shown[e.piece('ScramJet1Thrust')])
assert(not smoke['airport-scramjet-1'] and not e.scramJetsPresent[1],'crashed aircraft retained engine/parked state')
resume(co);assert(coroutine.status(co)=='dead','crashed departure continued flight')
advanceWatchers();assert(not shown[e.piece('ScramJet1Thrust')],'old thruster thread resurrected crash effects')
print('PASS: real scramjet departure aborts after damage, detaches wreckage and stops both ribbon and old mesh effects')
-- Ferry crashes release the berth; carrier crashes release the traffic loop.
groups.MainBirdBody={e.piece('MainBirdBody001')}
e.showOne=function(t) e.Show(t[1]);return t[1] end
e.showPlane()
groups.Shuttle={e.piece('Shuttle1')};groups.Engine={e.piece('Engine1')}
groups.Gateway={e.piece('Gateway1')}
e.randSign=function() return 1 end
e.Spring.GetUnitPieceInfo=function() return {parent='root',offset={0,0,0},min={-100,-20,-10},max={100,20,10}} end
e.piece('root')
local ferry=coroutine.create(e.ferryGoUp)
resume(ferry,1,10000);resume(ferry)
local wreckCount=#exploded
advanceWatchers()
assert(#exploded==wreckCount+2 and not shown[groups.Shuttle[1]] and not shown[groups.Engine[1]])
resume(ferry)
assert(coroutine.status(ferry)=='dead' and e.ferryFreeTable[1]==false,'crashed ferry stranded the departure berth')
e.Signal=function() end;e.SetSignalMask=function() end
e.maRa=function() return true end
e.ferryGoUp=function() end;e.ferryGoDown=function() end
e.playDepartureGong=function() end;e.playAircraftSounds=function() end
local oldWaitTurn=e.WTurn
e.WTurn=function() e.boolCircling=false end
local carrier=coroutine.create(e.turnPlaneAround)
assert(resume(carrier)==1)
assert(resume(carrier)==150000)
wreckCount=#exploded
advanceWatchers()
assert(#exploded==wreckCount+4 and not shown[groups.MainBirdBody[1]],'carrier hull/fins did not detach')
assert(not smoke['airport-contrail-left'] and not smoke['airport-contrail-right'],'crashed carrier retained contrails')
resume(carrier)
assert(coroutine.status(carrier)=='dead' and e.boolCirclingDone,'carrier crash stranded airport traffic')
e.WTurn=oldWaitTurn
print('PASS: real ferry and carrier crashes clear visibility, effects, berth locks and traffic completion')
e.StartThread=function() end
now=now+1000 -- close the prior attack's terminal safety window
co=coroutine.create(e.ScramJetDeparture);resume(co,1)
assert(smoke['airport-scramjet-1'],'repeat departure failed to ignite')
local dyingArrival=coroutine.create(e.ScramJetArrival)
for i=1,6 do resume(dyingArrival,2) end
assert(smoke['airport-scramjet-2'],'arrival did not ignite beside departure')
e.script.Killed();assert(next(smoke)==nil,'airport death retained flame')
while coroutine.status(dyingArrival)~='dead' do resume(dyingArrival) end
while coroutine.status(co)~='dead' do resume(co) end
assert(next(smoke)==nil,'forward transition restarted a dead airport flame')
for id in pairs(lights) do assert(id==runway,'scramjet flame polluted ground radiance') end
print('PASS: parked scramjets, visible liftoff, independent downward/forward flames, colour, heading, departure cleanup, repeat cycle and death')

-- The military headquarters uses its mask and follows deployed track visibility.
e,lights,shown,groups=unit('objectiveWestHemHQ.lua')
groups.HyperLoop={}
for i=1,10 do groups.HyperLoop[i]=e.piece('HyperLoop'..i) end
e.resetAll=function() end;e.randSign=function() return 1 end
e.Game.mapSizeX=1024;e.Game.mapSizeZ=1024
e.Spring.GetUnitPiecePosDir=function(_,id)
    return id==groups.HyperLoop[1] and 512 or 2048,50,512
end
e.script.Create()
local headquarters=e.piece('center')
assert(lights[headquarters].mode=='material','military headquarters lost masked emission')
co=coroutine.create(e.delayShowAllElements)
assert(resume(co)==10000)
for _,id in ipairs(groups.HyperLoop) do assert(not shown[id] and not lights[id]) end
resume(co)
for i,id in ipairs(groups.HyperLoop) do
    assert((lights[id]~=nil)==(shown[id]==true),'military track visibility/emission diverged')
    assert((lights[id]~=nil)==(i<=2),'hidden track emitted or visible boundary segment was omitted')
    if lights[id] then assert(lights[id].mode=='material') end
end
local plane,rotor1,rotor2=e.piece('Plane1'),e.piece('Plane1Sub1'),e.piece('Plane1Sub2')
e.showHidePlane(true,plane,rotor1,rotor2)
for _,id in ipairs({plane,rotor1,rotor2}) do assert(shown[id] and not lights[id]) end
e.showHidePlane(false,plane,rotor1,rotor2)
for _,id in ipairs({plane,rotor1,rotor2}) do assert(not shown[id] and not lights[id]) end
assert(lights[headquarters],'VTOL visibility removed headquarters emission')
print('PASS: military headquarters and visible boundary tracks emit through their mask; VTOLs do not')

e,lights,shown,groups=unit('objective_presidentialpalacescript.lua')
local selected=e.piece('Palast4')
groups.Palast={selected,e.piece('Palast1')}
for _,name in ipairs({'Street','Park','Post1Flag','Post2Flag','Post3Flag'}) do groups[name]={e.piece(name..'1')} end
e.showOne=function(t) return t[1] end
e.showSeveral=function() return {} end
e.isInTable=function() return false end
e.TablesOfPiecesGroups=groups
e.buildShowUnit()
assert(shown[selected] and lights[selected].preset=='palace_facade')
assert(not lights[groups.Palast[2]] and not lights[e.Base],'unselected palace or structural base emitted')
print('PASS: only the chosen palace variant owns facade floodlights')

local scale=1
local sourceEnv=setmetatable({Game={gameSpeed=30},VFS={Include=dofile},Spring={
    GetUnitDefID=function(id) return id end,
    GetUnitPieceInfo=function() return {min={-20,-10,-5},max={20,10,5}} end,
    GetUnitPieceMatrix=function() return scale,0,0,0, 0,0,scale,0, 0,scale,0,0, 0,0,0,1 end,
    GetUnitPiecePosDir=function() return 100,50,200 end,
    GetUnitVectors=function() return {0,0,1},{0,1,0},{-1,0,0} end,
    GetUnitNoDraw=function() return false end,GetUnitIsCloaked=function() return false end,
    GetSpectatingState=function() return false,false end,
    GetUnitLosState=function() return {los=true} end,
    GetGroundHeight=function() return 0 end,
    ValidUnitID=function() return true end,GetUnitIsDead=function() return false end,
    GetCameraPosition=function() return 100,50,200 end,
}}, {__index=_G})
local sources=loadIn('luaui/widgets_mosaic/include/radiance_objective_sources.lua',sourceEnv)
assert(sources.PlaceableEligible(1,1))
scale=.1;assert(not sources.PlaceableEligible(2,1),'raw DAE size bypassed world-space minimum')
scale=1
local uplights=sources.AttachedLights(1,1,'palace_facade',0)
assert(#uplights==8)
for _,l in ipairs(uplights) do
    assert(l.direction[2]>0 and l.y==50 and l.range>0,'floodlight did not point up from the base')
    assert(math.abs(l.x-100)>20 or math.abs(l.z-200)>10,'floodlight remained inside the building')
end
scale=.0254
local a=sources.AttachedLights(1,1,'outpost_searchlight',0)[1]
local b=sources.AttachedLights(1,1,'outpost_searchlight',.5)[1]
local cycle=sources.AttachedLights(1,1,'outpost_searchlight',480)[1]
assert(math.abs(a.x-(100+500*scale))<.001 and math.abs(a.y-(53+3300*scale))<.001)
assert(a.direction[2]<0 and a.outerCos>.97,'searchlight lost its narrow downward cone')
assert(math.abs(a.direction[1]-b.direction[1])>.0001,'subframe motion waited for cascade refresh')
assert(math.abs(a.direction[1]-cycle.direction[1])<.0001,'searchlight did not return smoothly after one sweep')
assert(a.x==b.x and a.y==b.y and a.z==b.z,'searchlight moved off its tower')
local records={}
for id=1,8 do records[id]={[1]={piece=1,mode='lamp',preset='palace_facade'}} end
assert(#sources.CollectDirect(records,0)==24,'direct light budget was not enforced')
scale=1
assert(sources.PlaceablesVisible(1))
sourceEnv.Spring.GetUnitLosState=function() return {los=false,radar=true} end
assert(not sources.PlaceablesVisible(1),'radar-only house leaked lighting')
assert(#sources.AttachedLights(1,1,'palace_facade',0)==0,'palace light leaked outside LOS')
sourceEnv.Spring.GetSpectatingState=function() return true,true end
assert(sources.PlaceablesVisible(1))
sourceEnv.Spring.GetUnitNoDraw=function() return true end
assert(not sources.PlaceablesVisible(1),'hidden house leaked lighting')
assert(#sources.CollectDirect(records,0)==0,'hidden objective leaked direct light')
print('PASS: imported model scale, placeable cutoff, roof placement under rotation and LOS/nodraw filtering')

-- Fixed launch-pad fixtures use the mesh pivot, not the emitter vertex, and
-- remain at the stand when the rocket/exhaust animation changes.
sourceEnv.Spring.GetUnitNoDraw=function() return false end
sourceEnv.Spring.GetUnitPieceMap=function() return {LaunchCone=7,Rocket=8} end
sourceEnv.Spring.GetUnitPosition=function() return 100,10,200 end
sourceEnv.Spring.GetUnitPieceInfo=function(_,piece)
    assert(piece==7,'launch lights followed the ship instead of its stand')
    return {min={-10,-10,-5},max={10,10,5}}
end
local heading,spin=0,0
sourceEnv.Spring.GetUnitVectors=function()
    return {math.sin(heading),0,math.cos(heading)},{0,1,0},{-math.cos(heading),0,math.sin(heading)}
end
sourceEnv.Spring.GetUnitPieceMatrix=function()
    local c,s=math.cos(spin)*scale,math.sin(spin)*scale
    return c,0,s,0,-s,0,c,0,0,scale,0,0,5,30,7,1
end
sourceEnv.Spring.GetUnitPiecePosDir=function() return 9999,9999,9999 end
scale=1
local pad=sources.AttachedLights(1,1,'spaceport_launchpad',0)
assert(#pad==4)
for _,l in ipairs(pad) do
    assert(math.abs(l.y-38)<1e-8 and l.range==80,'pad size/height ignored mesh bounds')
    assert(l.direction[2]>0 and l.color[3]>l.color[1],'pad must illuminate the hull with cool white light')
    local dx,dz=l.x-105,l.z-207
    assert(math.abs(dx*dx+dz*dz-25^2)<1e-8,'fixture used the emission vertex instead of model origin')
    assert(dx*l.direction[1]+dz*l.direction[3]<0,'fixture faces away from the ship')
end
spin=math.pi/3
local spinning=sources.AttachedLights(1,1,'spaceport_launchpad',500)
for i,l in ipairs(pad) do
    assert(math.abs(l.x-spinning[i].x)<1e-8 and math.abs(l.z-spinning[i].z)<1e-8,'exhaust rotation moved pad fixtures')
end
heading=math.pi/2
local rotated=sources.AttachedLights(1,1,'spaceport_launchpad',500)
for i,l in ipairs(pad) do
    assert(math.abs(rotated[i].x-(100+l.z-200))<1e-8)
    assert(math.abs(rotated[i].z-(200-(l.x-100)))<1e-8,'pad did not follow spaceport heading')
end
scale=2
local larger=sources.AttachedLights(1,1,'spaceport_launchpad',500)
assert(larger[1].range==160 and larger[1].radius==pad[1].radius*2,'import scale did not resize lights')
sourceEnv.Spring.GetUnitIsCloaked=function() return true end
assert(#sources.AttachedLights(1,1,'spaceport_launchpad',0)==0)
sourceEnv.Spring.GetUnitIsCloaked=function() return false end
sourceEnv.Spring.GetSpectatingState=function() return false,false end
sourceEnv.Spring.GetUnitLosState=function() return {los=false} end
assert(#sources.AttachedLights(1,1,'spaceport_launchpad',0)==0,'pad leaked through fog')
print('PASS: launch stand uplights, real pivot, upward aim, scale/heading, stationary exhaust rotation and visibility')

-- Architectural accents are night-only and do not spend geometry work/light
-- slots during daylight. Fade follows the same clock as the city's neon.
sourceEnv.Spring.GetUnitLosState=function() return {los=true} end
sourceEnv.Spring.GetUnitIsCloaked=function() return false end
scale=1;heading=0;spin=0
assert(#sources.AttachedLights(1,7,'arcology_facade',0)==0,'noon arcology stayed lit')
local midnight=sources.AttachedLights(1,7,'arcology_facade',14400)
local dusk=sources.AttachedLights(1,7,'arcology_facade',9600)
local dawn=sources.AttachedLights(1,7,'arcology_facade',19200)
assert(#midnight==4 and #dusk==4 and #dawn==4)
for i,l in ipairs(midnight) do
    assert(l.direction[2]>0 and l.range>0 and l.gain==3)
    assert(dusk[i].gain>0 and dusk[i].gain<l.gain and math.abs(dusk[i].gain-dawn[i].gain)<1e-8)
    assert(dusk[i].strength<l.strength and dusk[i].x==l.x and dusk[i].z==l.z,'night fade moved fixtures')
    assert(math.abs(l.x-105)>10 or math.abs(l.z-207)>10,'uplight was buried inside the facade')
end
assert(midnight[1].color[1]>midnight[1].color[3] and midnight[3].color[3]>midnight[3].color[1])
local nightRecords={}
for id=1,10 do nightRecords[id]={[7]={piece=7,mode='lamp',preset='arcology_facade'}} end
assert(#sources.CollectDirect(nightRecords,0)==0,'daytime arcologies consumed light slots')
assert(#sources.CollectDirect(nightRecords,14400)==24,'arcologies exceeded the existing light budget')
sourceEnv.Spring.GetUnitNoDraw=function() return true end
assert(#sources.CollectDirect(nightRecords,14400)==0,'hidden arcologies leaked nighttime illumination')
print('PASS: selected arcology night accents, dawn/dusk fade, facade placement, complementary colors and existing light budget')

sourceEnv.Spring.GetUnitNoDraw=function() return false end
sourceEnv.Spring.GetGroundHeight=function(x,z) return 50+(x>105 and 4 or 0) end
local raised=sources.AttachedLights(1,7,'arcology_facade',14400)
for _,l in ipairs(raised) do
    assert(l.y>sourceEnv.Spring.GetGroundHeight(l.x,l.z),'buried foundation put a light underground')
    assert(l.direction[2]>0 and l.range>0)
end
print('PASS: arcology fixtures stay above uneven pavement despite buried model foundations')

-- Compare world motion under the old hierarchy, the raw Max export and the
-- normalized game export. No new per-frame matrix lookups for travel.
local function airportMotion(aircraftScale, nozzleScale)
    local u,_,_,g,ribbons=unit('objectiveAirportscript.lua')
    g.Shuttle={};g.Gateway={};g.AirCar={};g.SwingCenter={u.piece('SwingCenter1'),u.piece('SwingCenter002')}
    g.ScramJet={u.piece('ScramJet001')}
    g.ScramJetGear={u.piece('ScramJetGear001')}
    g.ScramJetRotator={u.piece('ScramJetRotator001')}
    g.MainBirdBody={u.piece('MainBirdBody1')}
    local nozzle=u.piece('ScramJet1Thrust')
    local function noop() end
    u.hideAll=noop;u.reset=noop;u.resetT=noop;u.StopSpin=noop;u.PlaySoundAtUnitPieceLocatioin=noop
    u.Sleep=noop;u.showPlane=noop;u.hidePlane=noop
    u.math=setmetatable({random=function(a,b) return b or a end},{__index=math})
    u.travelAltitude=12000
    local reads=0
    u.Spring.GetUnitPieceMatrix=function(_,id)
        reads=reads+1
        local scale=id==g.ScramJet[1] and nozzleScale or aircraftScale
        return 0,-scale,0,0, scale,0,0,0, 0,0,scale,0, 0,0,0,1
    end
    u.script.Create()
    assert(reads==2)
    local results={}
    local function record(p,axis,target,speed)
        local scale=p==nozzle and nozzleScale or aircraftScale
        results[#results+1]={p,axis,target*scale,speed*scale}
    end
    u.Move=record;u.WMove=record
    assert(u.arrival())
    u.carrierDepart()
    u.ScramJetDeparture(1)
    u.showThruster(1,500,false)
    local contact
    local register=u.GG.SmokeRibbon.Set
    u.GG.SmokeRibbon.Set=function(id,slot,p,o)
        if o.padLocal then contact=o.padLocal end
        return register(id,slot,p,o)
    end
    u.ScramJetArrival(1)
    assert(u.scramJetsPresent[1])
    assert(math.abs(contact[3]*aircraftScale+6.604)<1e-6 and math.abs(contact[4]*aircraftScale-27.94)<1e-6)
    assert(reads==2,'matrix read outside the two setup measurements')
    assert(math.abs(results[1][3]+3810)<1e-6 and math.abs(results[2][4]-381)<1e-6)
    assert(math.abs(results[4][3]-11430)<1e-6)
    -- Divert on the first approach move.
    u.WMove=function(...) record(...);u.GG.GlobalGameState='crisis' end
    assert(u.ScramJetArrival(1)==false)
    return results
end
local original=airportMotion(0.0254,0.491558072)
for _,scaled in ipairs({airportMotion(1,1),airportMotion(0.0254,0.0254)}) do
    assert(#original==#scaled)
    for i,move in ipairs(original) do
        for k,value in ipairs(move) do
            assert(math.abs(value-scaled[i][k])<1e-6,'airport motion mismatch at command '..i)
        end
    end
end
print('PASS: identical airport carrier, scramjet, diversion, landing pad and thruster world motion across three exports')
