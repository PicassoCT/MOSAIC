local withApiCaches = dofile("tests/fixtures/gadget_api_caches.lua")
local controller = dofile('luarules/gadgets/include/refugee_exit_guards.lua')
local units, created, nextID, blocked = {}, {}, 100, false
local exits = {{25,1000},{4000,1000},{1000,25},{1000,4000}}
local CMD = {MOVE=10,STOP=0,MOVE_STATE=50,FIRE_STATE=45}
local function civilian(id,x,z)
    units[id]={x=x,z=z,team=0,visible=true,flags=64}
end
local Spring = {
    GetGaiaTeamID=function() return 0 end,
    GetTeamAllyTeamID=function() return 0 end,
    ValidUnitID=function(id) return units[id] ~= nil end,
    GetUnitIsDead=function(id) return units[id].dead end,
    GetUnitTeam=function(id) return units[id].team end,
    GetGroundHeight=function() return 10 end,
    TestMoveOrder=function(_,x,_,z)
        assert(x>=96 and z>=96 and x<=3904 and z<=3904)
        return not blocked
    end,
    CreateUnit=function(name,x,y,z,heading,team)
        assert(name=='ground_tank_day' and team==0)
        nextID=nextID+1; civilian(nextID,x,z)
        created[#created+1]=nextID
        return nextID
    end,
    DestroyUnit=function(id,explosion,reclaimed)
        assert(not explosion and reclaimed); units[id].dead=true
    end,
    SetUnitAlwaysVisible=function() end,
    GetUnitWeaponState=function(id,weapon,key)
        assert(weapon==1 and key=='avoidFlags'); return units[id].flags
    end,
    SetUnitWeaponState=function(id,weapon,state) units[id].flags=state.avoidFlags end,
    GiveOrderToUnit=function(id,cmd,params)
        local u=units[id]
        if cmd==CMD.MOVE then u.move=params
        elseif cmd==CMD.STOP then u.move=nil
        elseif cmd==CMD.MOVE_STATE then u.moveState=params[1]
        elseif cmd==CMD.FIRE_STATE then u.fireState=params[1]
        else error('unexpected order') end
    end,
    GetUnitPosition=function(id) local u=units[id];return u.x,10,u.z end,
    GetUnitIsCloaked=function(id) return units[id].cloaked end,
    GetUnitTransporter=function(id) return units[id] and units[id].carrier end,
    GetUnitIsTransporting=function()return {}end,
    GetUnitVelocity=function(id)return units[id].vx or 0,0,units[id].vz or 0 end,
    GetUnitLosState=function(id) return {los=units[id].visible} end,
    SetUnitTarget=function(id,target,manual,user)
        if target then assert(manual==false and user==true,'Gaia targeting must be explicit') end
        units[id].target=target
    end,
}
local protected,disguise,calls={},{},{}
local api=controller.New(Spring,{mapSizeX=4000,mapSizeZ=4000},
    {[1]={maxWeaponRange=650}},{ground_tank_day={id=1}},CMD,
    function(index) return exits[index][1],exits[index][2] end,
    function(id) return protected[id] end,
    function(guard,id,line,clip) assert(line and clip);calls[#calls+1]=clip end,
    function(id)return disguise[id]end)

local function tick(frame)
    api.Step(false,1,frame)
    for _,id in ipairs(created) do
        local u=units[id]
        if not u.dead and u.move then u.x,u.z=u.move[1],u.move[3] end
    end
end
api.Step(true,1,0);assert(#created==0 and not api.IsBorderGuarded())
civilian(1,150,1000);civilian(2,150,1000);civilian(3,150,1400)
api.Register(2,1);api.Register(1,1)
tick(0);tick(180)
local first=created[1]
assert(api.IsGuard(first) and api.IsBorderGuarded() and not api.IsGuard(1))
assert(not units[first].target and #calls==0,'designated exit must stay safe')
assert(units[first].flags==74 and units[first].moveState==0 and units[first].fireState==0)
units[1].z,units[2].z=1390,1390
tick(193);assert(#calls==0,"warn only once the patrol is in place");tick(195);assert(#calls==1 and not units[first].target)
tick(315);assert(#calls==2 and not units[first].target)
tick(434);assert(not units[first].target)
tick(435);assert(units[first].target==1 and api.CanEngage(1) and not api.CanEngage(3))
assert(table.concat(calls,",")=="closed,final,fire")
units[1].vx=1;assert(not api.CanEngage(1));tick(450)
assert(units[first].target==2 and api.TurningBack(1),'turning back cancels fire')
protected[2]=true;tick(465);assert(not units[first].target and not api.CanEngage(2))
protected[2]=nil;units[1].cloaked=true;units[2].visible=false;tick(480);tick(620)
assert(not units[first].target,'hidden traffic must not be targeted')
units[1].cloaked=false;units[1].x=2000;units[2].visible=true;units[2].team=1;tick(630)
assert(not units[first].target,'captured or distant refugee still targeted')
civilian(8,160,1480);api.RegisterWalker(8);tick(640);tick(645);tick(900)
assert(units[first].target==8,'walker ignoring the warning was not challenged')
units[first].dead=true;api.UnitDestroyed(first);assert(not api.IsBorderGuarded());tick(915)
local replacement=created[2]
assert(replacement and not units[replacement].target,'replacement must issue a new warning')
tick(1170);assert(units[replacement].target==8)
units[8].z=1000;tick(1185);assert(not units[replacement].target,'return to exit must cancel target')
civilian(5,160,1390);api.RegisterWalker(5);tick(1195);tick(1200)
assert(units[5].move[1]>256 and api.TurningBack(5),'no cityward order')
units[5].x=420;tick(1215);assert(not api.TurningBack(5))
civilian(4,3850,1500);api.Register(4,2);tick(1230);tick(1485)
local second=created[3];assert(second and units[second].target==4)
units[second].team=1;tick(1500)
assert(not units[second].dead and units[second].flags==64 and #created==4)
api.UnitDestroyed(4);units[4].dead=true;tick(1515);assert(units[created[4]].dead)
for i,p in ipairs({{40,40},{40,3960},{3960,40},{3960,3960}}) do
    civilian(i+10,p[1],p[2]);api.RegisterWalker(i+10)
end
civilian(15,50,50);disguise[15]=true;api.RegisterWalker(15)
civilian(16,50,50);units[16].carrier=15;api.RegisterWalker(16)
civilian(17,50,50);api.Register(17,1)
tick(1530)
for i=11,14 do assert(units[i].dead,'corner escape failed') end
assert(not units[15].dead and not units[16].dead and not units[17].dead,'disguise, passenger or truck erased')
api.Step(true,1,1580);assert(units[replacement].dead and not units[replacement].target)
local count=#created
blocked=true;tick(1590);assert(#created==count)
blocked=false;tick(1605);assert(#created==count+1 and not units[created[#created]].target)
api.StandDown()
print('PASS: exits, staged warnings, retreat, closed edges, protected traffic, replacement and corner escapes')

-- Real half-second controller cadence. Frame zero and the IDs choose the
-- deterministic one-in-five outcome without replacing the random stream.
do
    local function stage(startID)
        units,created,calls,nextID={},{},{},100
        local first=startID or 3
        Spring.GetUnitDefID=function() return 2 end
        Spring.TestMoveOrder=function() return true end
        Spring.GetUnitCurrentCommand=function(id) return CMD.MOVE,0,1,100,10,1600 end
        api=controller.New(Spring,{mapSizeX=4000,mapSizeZ=4000,gameSpeed=30},
            {[1]={maxWeaponRange=650}},{ground_tank_day={id=1}},CMD,
            function(index) return exits[index][1],exits[index][2] end,
            function(id) return protected[id] end,
            function(guard,id,line,clip) calls[#calls+1]=clip end,
            function(id) return disguise[id] end,
            function(id,running) units[id].running=running end)
        for id=first,first+4 do civilian(id,160+id-first,1400+id*4);api.RegisterWalker(id) end
        tick(0)
        return created[1]
    end
    local function run()
        local guard=stage()
        for id=3,7 do assert(api.ControlsMovement(id) and not units[id].move) end
        tick(120);tick(210)
        assert(units[3].running and units[3].move[1]<48 and not units[guard].target)
        for id=4,7 do assert(not units[id].move and not api.CanEngage(id)) end
        units[3].x=116;tick(240)
        assert(table.concat(calls,",")=="closed,final,fire")
        assert(units[guard].target==3 and api.CanEngage(3,guard) and not api.CanEngage(3,guard+1))
        return guard
    end
    stage(4);assert(not api.ControlsMovement(4),'failed roll staged anyway')
    local guard=run()
    api.GuardHit(3,999);tick(255);assert(not units[4].move)
    api.GuardHit(3,guard);api.UnitDestroyed(3);units[3].dead=true
    tick(270)
    for id=4,7 do
        assert(units[id].move[1]>256 and api.TurningBack(id) and not api.CanEngage(id))
        units[id].x=380
    end
    assert(not units[guard].target)
    tick(510);assert(api.ControlsMovement(4))
    tick(735);assert(not api.ControlsMovement(4))
    guard=run()
    units[3].x=35;assert(not api.CanEngage(3,guard));tick(255)
    assert(units[3].dead and not units[guard].target)
    for id=4,7 do assert(units[id].move[1]<48 and units[id].running) end
    units[4].x=32;units[5].x=110;tick(285)
    assert(units[4].dead and units[guard].target==5 and api.CanEngage(5,guard))
    assert(not api.CanEngage(6,guard))
    api.GuardHit(5,guard);tick(300)
    assert(units[6].move[1]>256 and not units[6].running and not units[7].dead)
    guard=run()
    protected[3]=true;tick(255);protected[3]=nil
    assert(not units[3].dead and not units[guard].target and not api.ControlsMovement(4))
    assert(units[4].move[1]==100 and not units[4].running,'safe exit provoked rush')
    guard=run()
    units[3].vx=1;tick(255)
    assert(not units[guard].target and not api.ControlsMovement(4))
    guard=run();api.StandDown()
    assert(not units[3].running and not api.ControlsMovement(3) and not api.ControlsMovement(4))
    print("PASS: solo attempt, real guard hit, retreat, safe passage, breach, rush, second hit, cleanup")
end

-- Exercise the existing civilian evacuation callback with an already-converted
-- refugee; peacetime trauma still uses this callback but must not register.
local f=assert(io.open('luarules/gadgets/game_civilians.lua'))
local source=f:read('*a'); f:close()
local travel=assert(source:match('(function travelInWarTimes%([^\n]*\n.-\nend)'))
local registrations=0
local env={
    GG={GlobalGameState='war',RefugeeExitGuards={Register=function(id,index)
        assert(id==7 and index==2); registrations=registrations+1
    end}},
    GameConfig={game={states={normal='normal'}}}, maRa=function() return false end,
    getEscapePoint=function() return 4000,1000 end,
    spGetGroundHeight=function() return 10 end,
    distanceUnitToPoint=function() return 500 end,
    Command=function() end,
}
setmetatable(env,{__index=_G})
travel=withApiCaches(source,travel)
if setfenv then setfenv(assert(loadstring(travel)),env)()
else assert(load(travel,'travel','t',env))() end
local pack={boolRefugee=true,CivilianEscapeIndex=2}
env.travelInWarTimes(1,60,pack,0,7); assert(registrations==1)
env.GG.GlobalGameState='normal'
env.travelInWarTimes(1,120,pack,0,7); assert(registrations==1)
print('PASS: city traffic joins wartime checkpoints without changing peacetime trauma travel')

-- Load the whole refugee gadget and drive its real frame callback. The first
-- truck enters in peace; the second originates in the city after war starts.
local streamUnits, streamID, peaceTruck, cityTruck = {}, 200
local militaryBlocked, failCreation = false, false
local game={mapSizeX=4000,mapSizeZ=4000}
local state={GlobalGameState='normal',Objectives={},BuildingTable={[9]={x=3600,z=2000}}}
local S={}
for k,v in pairs(Spring) do S[k]=v end
S.ValidUnitID=function(id) return streamUnits[id]~=nil end
S.GetUnitIsDead=function(id) return streamUnits[id].dead end
S.GetUnitTeam=function() return 0 end
S.GetUnitDefID=function() return 2 end
S.GetUnitPosition=function(id) local u=streamUnits[id];return u.x,10,u.z end
S.GetUnitIsCloaked=function() return false end
S.GetUnitLosState=function() return {los=true} end
S.GetUnitWeaponState=function() return 0 end
S.SetUnitWeaponState=function() end
S.GiveOrderToUnit=function() end
S.SetUnitTarget=function(id,target,manual,user)
    if target then assert(manual==false and user==true) end
    streamUnits[id].target=target
end
S.DestroyUnit=function(id) streamUnits[id].dead=true end
S.SetUnitTooltip=function() end
S.SetUnitMoveGoal=function() end
S.GetUnitEstimatedPath=function() return {} end
S.TestMoveOrder=function(_,x,_,z)
    assert(x>=0 and z>=0 and x<=4000 and z<=4000,'spawn left the map')
    return not militaryBlocked
end
S.GetUnitsInCylinder=function(x,z,radius)
    local result={}
    for id,u in pairs(streamUnits) do
        if not u.dead and (u.x-x)^2+(u.z-z)^2<=radius^2 then result[#result+1]=id end
    end
    return result
end
S.CreateUnit=function(name,x,y,z)
    if failCreation then return nil end
    streamID=streamID+1;streamUnits[streamID]={name=name,x=x,z=z}
    if name~='ground_tank_day' then
        if not peaceTruck then peaceTruck=streamID else cityTruck=streamID end
    end
    return streamID
end
local function noTypes() return {} end
local E={gadget={},gadgetHandler={IsSyncedCode=function() return true end},Spring=S,
    Game=game,GG=state,CMD=CMD,UnitDefs={[1]={maxWeaponRange=650}},
    getGameConfig=function() return {game={culture='arabic',states={normal='normal'}}} end,
    getUnitDefNames=function() return {ground_tank_day={id=1}} end,
    getCultureUnitModelTypes=noTypes,getLoadAbleTruckTypes=noTypes,getRefugeeAbleTruckTypes=noTypes,
    getMilitarySpawnExitTypes=noTypes,getRefugeeSpawnExitTypes=noTypes,
    getSpawnedMilitaryUnitTypeTable=function() return {'ground_tank_day'} end,
    getDetermenisticMapHash=function() return 0 end,
    randDict=function(t) return next(t) end, maRa=function() return false end,
    getCountryByCulture=function() return 'test' end,randSign=function() return 1 end,
    Command=function() end,distance=function() return 100 end,
    distanceUnitToPoint=function() return 1000 end,
    count=function(t) local n=0;for _ in pairs(t) do n=n+1 end;return n end,
    foreach=function(t,...)
        local callbacks={...}
        for _,id in pairs(t) do
            for _,fn in ipairs(callbacks) do id=fn(id);if not id then break end end
        end
    end,
    -- Stable RNG: initialization creates exits at the middle of each edge.
    math=setmetatable({random=function(a,b) if b==1000 then return 500 end;return a end},{__index=math}),
}
E.getRefugeePoint=function(index)
    if index==1 then return 25,2000 end
    if index==2 then return 4000,2000 end
    if index==3 then return 2000,25 end
    return 2000,4000
end
E.VFS={Include=function(path)
    if path=='luarules/gadgets/include/refugee_exit_guards.lua' then return controller end
end}
setmetatable(E,{__index=_G})
f=assert(io.open('luarules/gadgets/game_refugees.lua'));source=f:read('*a');f:close()
if setfenv then setfenv(assert(loadstring(source)),E)()
else assert(load(source,'refugees','t',E))() end
E.gadget:Initialize();E.gadget:GameFrame(60)
assert(streamID==201 and peaceTruck and not cityTruck,'peacetime must only spawn its ordinary refugee truck')
-- Put that incoming truck alongside the next city refugee to prove that only
-- the latter is selected, even though the peacetime truck has the lower ID.
streamUnits[peaceTruck].x=3600;streamUnits[peaceTruck].z=2000
state.GlobalGameState='war';E.gadget:GameFrame(120)
assert(cityTruck and streamID==203 and not streamUnits[203].target,
    'no immediate fire on the open exit lane or incoming traffic')
state.GlobalGameState='normal';E.gadget:GameFrame(180)
assert(streamUnits[203].dead and not streamUnits[203].target,'real frame callback must stand down in peace')
-- A patrol must fan out at a crowded map-edge entrance without altering the
-- ordinary refugee stream or assuming every CreateUnit succeeds.
E.getMilitarySpawnPoint=function() return 25,2000 end
E.getMilitaryExitPoint=function() return 3900,2000 end
streamUnits[5000]={x=96,z=2000,name='obstacle'}
local firstMilitary=streamID+1
E.militaryStream(600)
assert(streamID==firstMilitary+2,'spacing reduced the requested patrol size on an open map')
for id=firstMilitary,streamID do
    local u=streamUnits[id]
    assert(u.x>=16 and u.z>=16 and u.x<=3984 and u.z<=3984)
    for other,v in pairs(streamUnits) do
        if id~=other and not v.dead then
            assert((u.x-v.x)^2+(u.z-v.z)^2>=96^2,'patrol spawned bunched up or on an occupied entrance')
        end
    end
    u.dead=true
end
local before=streamID
militaryBlocked=true;E.militaryStream(1200)
assert(streamID==before,'blocked terrain still spawned a patrol')
militaryBlocked=false;failCreation=true;E.militaryStream(1800)
assert(streamID==before,'failed creation was counted as a patrol')
failCreation=false;E.militaryStream(2400)
assert(streamID==before+3,'patrol did not recover when the entrance cleared')
print('PASS: patrol spacing, crowded map edge, blocked terrain, failed creation and retry preserve patrol size')
local routed=0
state.GlobalGameState='anarchy'
state.RefugeeEvacuation={Active=function() return true end,Route=function() routed=routed+1;return false end,
    IsProtected=function() return false end}
E.distanceUnitToPoint=function() return 0 end
E.distance=function() return 0 end
local stranded=peaceTruck
for i=1,8 do E.refugeeStream(2500+i*60) end
assert(routed>0 and not streamUnits[stranded].dead,
    'legacy border arrival/stuck cleanup bypassed the sole evacuation exit')
print('PASS: anarchy refugees remain exposed at unsafe exits instead of silently despawning')
E.gadget:Shutdown();assert(not state.RefugeeExitGuards)
print('PASS: full refugee gadget preserves peace stream, selects city-origin war refugees and stands down')
