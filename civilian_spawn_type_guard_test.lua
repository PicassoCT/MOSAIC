-- Lua 5.1+: run from the repository root. Load the actual gadget, cultural
-- property sets and civilian life module; only engine services are fixtures.
local function loadEnv(path, env)
    if setfenv then
        local chunk = assert(loadfile(path)); setfenv(chunk, env); return chunk()
    end
    return assert(loadfile(path, 't', env))()
end
local function noop() end

local function fixture(culture)
    local defs, names, mobileNames = {}, {}, {}
    local function add(name, params)
        local id = #defs + 1
        defs[id] = {id=id, name=name, customParams=params or {}, buildOptions={},
            moveDef={id=1, name='civilian'}}
        names[name] = defs[id]
        return id
    end
    local function family(name, last, mobile)
        for i=0,last do
            local unitName = name .. i
            add(unitName)
            if mobile then mobileNames[unitName] = true end
        end
    end
    family('house_arab',0); family('house_western',0); family('house_asian',4)
    family('truck_arab',9,true); family('truck_western',4,true)
    family('civilian_arab',5,true); family('civilian_western',4,true)
    add('house_asian_split_1_3', {house_asian_base='house_asian0'})
    for _, name in ipairs({'house_ruin','gcscrapheap','vehiclecorpse','tankcorpse',
        'closecombatarena','civilianagent','protagonsafehouse','antagonsafehouse',
        'nimrod','propagandaserver','protagonassembly','antagonassembly','launcher',
        'hivemind','warheadfactory','truckpayload','truckpayloadparade'}) do add(name) end
    local venueDef = add('shopping_market', {civilian_venue='shopping'})
    local live = {
        [100]={def=names.house_arab0.id,x=200,z=220,team=0},
        [101]={def=names.house_western0.id,x=700,z=720,team=0},
        [102]={def=venueDef,x=210,z=220,team=0},
        [103]={def=names.house_ruin.id,x=1200,z=720,team=0},
        [104]={def=names.vehiclecorpse.id,x=1200,z=900,team=0},
    }
    local created, visible, neutral, nextID, frame, pools = {}, {}, {}, 1000, 1, {}
    local env = setmetatable({arg=false, gadget={}, UnitDefs=defs, UnitDefNames=names,
        Game={mapName='civilian_spawn_guard_test',mapSizeX=8192,mapSizeZ=8192},
        GG={InstanceCulture=culture,AllCultures={international='international'},
            BuildingTable={[100]={x=200,z=220},[101]={x=700,z=720}}},
        CMD={MOVE=10,STOP=0,GUARD=25}, SendToUnsynced=noop,
        gadgetHandler={IsSyncedCode=function() return true end}}, {__index=_G})
    env._G=env
    env._setFrame=function(value) frame=value end
    env._orders={}
    env._destroyed={}
    local function position(id)
        assert(type(id)=='number', 'engine requires a numeric unit ID')
        local u=live[id]; if u then return u.x,0,u.z end
    end
    env.Spring={
        GetGaiaTeamID=function() return 0 end,
        GetModOptions=function() return {} end, Echo=noop,
        GetGameFrame=function() return frame end,
        GetUnitPosition=position,
        GetUnitIsTransporting=function(id) return live[id].cargo end,
        GetTeamInfo=function() return 0,0,false,false,'gaia',0 end,
        GetAllyTeamList=function() return {0,1} end,
        IsPosInLos=function(x,y,z,ally) assert(ally==1);return env._inSight end,
        GetUnitDefID=function(id) return live[id] and live[id].def end,
        GetUnitTeam=function(id) return live[id] and live[id].team end,
        ValidUnitID=function(id) return live[id]~=nil end,
        GetUnitIsDead=function(id) return live[id]==nil end,
        GetAllUnits=function()
            local ids={}; for id in pairs(live) do ids[#ids+1]=id end; return ids
        end,
        GetGroundHeight=function() return 12 end,
        GetUnitRadius=function() return 90 end,
        TestMoveOrder=function() return true end,
        GetUnitsInCylinder=function(x,z,radius,team)
            local ids={}
            for id,u in pairs(live) do
                if (not team or u.team==team) and (u.x-x)^2+(u.z-z)^2<=radius^2 then ids[#ids+1]=id end
            end
            table.sort(ids)
            return ids
        end,
        SetUnitPosition=function(id,x,y,z)
            live[id].x,live[id].z=x,z
        end,
        GetUnitTransporter=function(id) return live[id] and live[id].transporter end,
        GetUnitPieceMap=function() return {attachPoint=4} end,
        UnitAttach=function(carrier,payload,piece)
            assert(live[carrier] and live[payload] and piece==4)
            live[payload].transporter=carrier
        end,
        GetUnitHealth=function(id)
            local u=live[id] or {}
            return u.hp or 100,u.maxHP or 100,0,0,u.built or 1
        end,
        SetUnitHealth=function(id,value) live[id].hp=value.health end,
        GiveOrderToUnit=function(id,command,params,options)
            env._orders[#env._orders+1]={id,command,params,options}
        end,
        SetUnitAlwaysVisible=function(id) visible[id]=true end,
        SetUnitNeutral=function(id,value) neutral[id]=value end,
        SetUnitNoSelect=noop, SetGameRulesParam=noop,
        DestroyUnit=function(id) env._destroyed[id]=true; live[id]=nil end,
        RequestPath=function() return {} end,
        GetUnitRulesParam=function(id,key)
            if key=='vehicle_profile' and live[id] then return live[id].profile end
            if key=='raid_interior_hidden' and live[id] then return live[id].hidden end
            if id==102 and key=='city_street_name' then return 'Market Street' end
        end,
        UnitScript={GetScriptEnv=function() end},
        CreateUnit=function(defID,x,y,z,dir,team)
            if type(defID)=='string' then defID=assert(names[defID]).id end
            nextID=nextID+1
            live[nextID]={def=defID,x=x,z=z,team=team}
            created[#created+1]={id=nextID,defID=defID,x=x,y=y,z=z,dir=dir,team=team}
            return nextID
        end,
    }
    env.VFS={Include=function(path)
        local result=loadEnv(path,env)
        if path=='scripts/lib_mosaic.lua' then
            local getMobileTypes=env.getMobileCivilianDefIDTypeTable
            env.getMobileCivilianDefIDTypeTable=function(unitDefs)
                local types=getMobileTypes(unitDefs)
                if not pools.mobile then pools.mobile=types end
                return types
            end
            local getTypes=env.getCultureUnitModelTypes
            env.getCultureUnitModelTypes=function(c,kind,unitDefs)
                local types=getTypes(c,kind,unitDefs)
                pools[kind]=types
                return types
            end
            local getConfig=env.getGameConfig
            env.getGameConfig=function()
                local config=getConfig()
                config.city.population.persons=1
                config.city.population.vehicles=1
                config.performance.civilianBatchSize=1
                return config
            end
        end
        return result
    end}
    loadEnv((arg and arg[1]) or 'luarules/gadgets/game_civilians.lua',env)
    env.gadget:Initialize()
    return env, names, mobileNames, live, created, visible, pools, neutral
end

-- Use the real activity classifier and travel-arrival path, including
-- profile overrides, destination identity, local quiet time and daily cap.
do
    local e,names,_,live=fixture('arabic')
    local g=e.GG
    local day=e.getGameConfig().game.dayLengthFrames
    g.GlobalGameState='normal'
    g.CityAreaState=dofile('luarules/gadgets/include/city_area_state.lua')(
        dofile('luarules/configs/city_area.lua'),8192,8192,e.Spring.GetGameFrame)
    local h=live[100]
    h.hp,h.maxHP=3240,3500
    local calls=0
    e.Spring.UnitScript.GetScriptEnv=function(id)
        if id==100 then return {BuildingBlockRepaired=function(old,new,maximum)
            assert(old==h.hp and new==math.min(3500,old+100) and maximum==3500)
            calls=calls+1
            return true
        end} end
    end
    e.Spring.UnitScript.CallAsUnit=function(_,fn,...) return fn(...) end
    for id=10,11 do
        live[id]={def=names.truck_arab6.id,x=210,z=220,team=0,profile='rigid'}
        e.gadget:UnitCreated(id,live[id].def,0)
    end
    local function arrive(frame,id,dest,refugee)
        e._setFrame(frame)
        e.travelInPeaceTimes(1,frame,{unitID=id,isTruck=true,goalIndex=1,boolRefugee=refugee,
            goalList={{x=210,y=0,z=220,trafficDestination=dest}}},0,id)
    end
    arrive(day-1,10,100)
    live[10].profile='bus';arrive(day,10,100);live[10].profile='heavy'
    arrive(day,10,nil);arrive(day,10,100,true)
    g.DisguiseCivilianFor={[10]=99};arrive(day,10,100);g.DisguiseCivilianFor=nil
    g.GlobalGameState='anarchy';arrive(day,10,100);g.GlobalGameState='normal'
    h.built=0.5;arrive(day,10,100);h.built=1
    h.hidden=1;arrive(day,10,100);h.hidden=0
    h.team=1;arrive(day,10,100);h.team=0
    assert(calls==0 and h.hp==3240)
    arrive(day,10,100);arrive(day,11,100);arrive(2*day-1,11,100)
    assert(h.hp==3340 and calls==1)
    arrive(2*day,11,100);assert(h.hp==3440 and calls==2)
    e._setFrame(3*day-1);g.CityAreaState:ReportIncident(h.x,h.z,0)
    e._setFrame(3*day+3000);g.CityAreaState:Update()
    arrive(4*day-2,10,100);assert(h.hp==3440)
    arrive(4*day-1,10,100);arrive(6*day,10,100)
    assert(h.hp==3500 and calls==3)

    -- Even an uninterrupted stream of freight takes 35 days from 1 HP.
    h.hp=1; calls=0
    g.CityAreaState:ReportIncident(h.x,h.z,40)
    for halfDay=1,70 do
        arrive(6*day+halfDay*day/2,10,100)
        assert(calls==math.floor(halfDay/2))
        assert(h.hp==math.min(3500,1+calls*100))
    end
    assert(calls==35 and h.hp==3500)
end

local checked=0
for _, culture in ipairs({'arabic','western','asian','international'}) do
    local env,names,mobileNames,live,created,visible,pools,neutral=fixture(culture)
    assert(not neutral[100] and not neutral[101], 'civilian houses were made neutral')
    assert(next(env.GG.CivilianTable)==nil, 'map structures registered as population')
    assert(next(env.GG.CivilianLife.people)==nil, 'map structures registered as people')
    local rejected={'house_ruin','gcscrapheap','vehiclecorpse','tankcorpse',
        'house_arab0','house_western0','house_asian0','house_asian_split_1_3',
        'protagonsafehouse','shopping_market'}
    for _, name in ipairs(rejected) do
        local count=#created
        assert(env.spawnUnit(names[name].id,200,220)==nil, name .. ' accepted by raw spawn')
        assert(env.spawnAMobileCivilianUnit(names[name].id,200,220,100,101)==nil,
            name .. ' accepted by mobile spawn')
        assert(#created==count, name .. ' reached Spring.CreateUnit')
    end
    assert(next(env.GG.CivilianTable)==nil and next(env.GG.UnitArrivedAtTarget)==nil,
        'rejected structures added population/arrival state')

    -- Every permitted culture variant, including bus-bearing truck variants,
    -- still emerges at its home node and receives its original route identity.
    local allowed=env.getMobileCivilianDefIDTypeTable(env.UnitDefs)
    local onePedestrian
    for defID in pairs(allowed) do
        assert(mobileNames[env.UnitDefs[defID].name], 'unexpected test mobile definition')
        local count=#created
        local id=assert(env.spawnAMobileCivilianUnit(defID,200,220,100,101))
        local record=created[#created]
        assert(#created==count+1 and record.id==id and record.defID==defID)
        assert(record.x==200 and record.y==12 and record.z==220 and record.team==0,
            'mobile no longer spawns at its home coordinates')
        assert(visible[id] and env.GG.UnitArrivedAtTarget[id])
        local person=assert(env.GG.CivilianTable[id])
        assert(person.defID==defID and person.startID==100 and person.goalID==101)
        if pools.civilian[defID] then
            assert(env.GG.CivilianLife.people[id].home==100)
            onePedestrian=id
        end
        checked=checked+1
    end
    -- The initialization callback must continue to see non-mobile venues.
    env.GG.CivilianLife:Remember(assert(onePedestrian),'shopping',210,220)
    local memories=env.GG.CivilianLife.people[onePedestrian].memories
    assert(memories[#memories].place=='on Market Street', 'initial venue registration was lost')

    -- Float carriers are explicitly admitted in every culture, while ordinary
    -- traffic and its service-payload quota keep their original membership.
    local traffic=assert(env.GG.CivilianTraffic)
    local beforePool={}
    for defID,value in pairs(pools.truck) do beforePool[defID]=value end
    local quota=env.GG.CivilianServicePayloadSelection.eligibleSpawns
    for _,name in ipairs({'truck_arab6','truck_arab7','truck_arab8'}) do
        local defID=names[name].id
        local carrier=assert(traffic.SpawnParade(defID,400,420,100,101))
        assert(env.GG.CivilianTable[carrier].defID==defID)
        local payload=assert(traffic.Load(carrier,'truckpayloadparade'))
        assert(live[payload].def==names.truckpayloadparade.id)
        assert(live[payload].transporter==carrier, 'float not attached to its carrier')
        local route=assert(env.buildRouteSquareFromTwoUnits(100,101,defID))
        assert((route[1].x-200)^2+(route[1].z-220)^2>90^2,
            'cross-culture float carrier starts inside a building')
        env.gadget:UnitDestroyed(carrier,defID,0)
        live[carrier]=nil
        assert(not env.GG.CivilianTable[carrier] and not env.GG.UnitArrivedAtTarget[carrier],
            'dead cross-culture parade carrier leaked a population or arrival record')
    end
    assert(env.GG.CivilianServicePayloadSelection.eligibleSpawns==quota,
        'explicit parade loads consumed the service-payload quota')
    for id,value in pairs(pools.truck) do assert(beforePool[id]==value) end
    for id,value in pairs(beforePool) do assert(pools.truck[id]==value) end
    assert(traffic.SpawnParade(names.house_ruin.id,400,420,100,101)==nil)
    assert(traffic.SpawnParade(names.truck_western0.id,400,420,100,101)==nil)

    env.GG.CivilianTable={}; env.GG.UnitArrivedAtTarget={}
    env.regenerateRoutesTable()
    -- Inject the historical failure into both local pools after their shared
    -- classification was built, then execute the real population batch paths.
    pools.civilian[names.house_ruin.id]=names.house_ruin.id
    pools.truck[names.house_ruin.id]=names.house_ruin.id
    -- A second defence is necessary if the shared classification helper itself
    -- regresses, as it did historically: positive mobile membership can lie.
    pools.mobile[names.house_ruin.id]=true
    pools.mobile[names.gcscrapheap.id]=true
    local intactHouse
    for defID in pairs(pools.house) do
        if defID~=names.house_ruin.id then intactHouse=defID; break end
    end
    pools.mobile[assert(intactHouse)]=true
    local beforeInvalid=#created
    assert(env.spawnAMobileCivilianUnit(intactHouse,200,220,100,101)==nil)
    assert(env.spawnAMobileCivilianUnit(names.gcscrapheap.id,200,220,100,101)==nil)
    assert(#created==beforeInvalid, 'independent house/scrapheap veto was bypassed')
    env.randDict=function(t)
        if t[100] and type(t[100])=='table' then return 100,t[100] end
        return names.house_ruin.id
    end
    env.getDayTime=function() return 0,0,0,0 end
    local count=#created
    env.checkReSpawnPopulation()
    env.checkReSpawnTraffic()
    assert(#created==count, 'contaminated batch spawned a ruin over a home')
    assert(next(env.GG.CivilianTable)==nil and next(env.GG.UnitArrivedAtTarget)==nil)
    -- Removing the bad selection still lets these same batch entrypoints work.
    local walker=next(pools.civilian)
    if walker==names.house_ruin.id then walker=next(pools.civilian,walker) end
    local truck=next(pools.truck)
    if truck==names.house_ruin.id then truck=next(pools.truck,truck) end
    env.randDict=function(t)
        if t==pools.civilian then return walker end
        if t==pools.truck then return truck end
        if t[100] and type(t[100])=='table' then return 100,t[100] end
        error('unexpected random selection')
    end
    -- Avoid payload creation: this check is about one selected population unit.
    env.loadTruck=noop
    env.checkReSpawnPopulation()
    env.checkReSpawnTraffic()
    assert(#created==count+2 and created[count+1].defID==walker and created[count+2].defID==truck,
        'valid mobile selection no longer reaches the real batch spawn')
    local car=created[count+2]
    env.gadget:UnitCreated(car.id,car.defID,0)
    assert(not neutral[car.id], 'civilian traffic was made neutral')
    assert((car.x-200)^2+(car.z-220)^2>90^2,
        'traffic spawned inside its source building')
    local route=assert(env.buildRouteSquareFromTwoUnits(100,101,truck))
    assert((route[1].x-200)^2+(route[1].z-220)^2>90^2,
        'traffic route starts inside its source building')
    local nearDestination=false
    for _,point in ipairs(route) do
        local fromSource=(point.x-200)^2+(point.z-220)^2
        local fromDestination=(point.x-700)^2+(point.z-720)^2
        assert(fromSource>90^2 and fromDestination>90^2,
            'traffic route enters a building')
        if fromDestination<=130^2+1 then nearDestination=true end
    end
    assert(nearDestination,'traffic route no longer visits its destination')
    live[105]={def=names.protagonsafehouse.id,x=200,z=220,team=1}
    live[106]={def=truck,x=200,z=220,team=1}
    env.gadget:UnitFromFactory(106,truck,1,105)
    assert((live[106].x-200)^2+(live[106].z-220)^2>90^2,
        'safehouse released a truck inside its civilian building')
    live[107]={def=names.house_arab0.id,x=car.x,z=car.z,team=0}
    local rerouted=assert(env.buildRouteSquareFromTwoUnits(100,101,truck))
    assert((rerouted[1].x-car.x)^2+(rerouted[1].z-car.z)^2>90^2,
        'traffic curb was inside a neighbouring civilian building')
end

-- Reproduce the live map with building ID 1. Use the actual random helpers:
-- randT would return the route list here, which cannot be passed to Spring.
do
    local env,names,_,live,created=fixture('arabic')
    live[1]=live[100]
    env.GG.BuildingTable={[1]={x=200,z=220},[101]={x=700,z=720}}
    env.getDayTime=function() return 0,0,0,0 end
    env.loadTruck=noop
    env.Spring.ValidUnitID=function(id)
        assert(type(id)=='number','route list passed to ValidUnitID')
        return live[id]~=nil
    end
    env.regenerateRoutesTable()
    env.checkReSpawnTraffic()
    assert(#created==1,'numeric building key 1 prevented traffic spawning')
    env.GG.CivilianTable={}
    live[101]=nil
    env.checkReSpawnTraffic()
    assert(#created==1,'spawned a truck on a stale route')
    live[101]=live[100]
    env.isRouteTraversable=function() return false end
    env.regenerateRoutesTable()
    env.checkReSpawnTraffic()
    assert(#created==1,'spawned a truck on an empty destination list')
    env.GG.BuildingTable={}
    env.regenerateRoutesTable()
    env.checkReSpawnTraffic()
    assert(#created==1,'spawned a truck without route keys')
end

-- EventStream runs at gadget layer 0, before traffic (1) and parade (2).
-- ID multiples of 100 must never schedule their first trip in the past.
for _,culture in ipairs({'arabic','western','asian','international'}) do
    local env,names,_,live=fixture(culture)
    env.regenerateRoutesTable()
    local cityGadget=env.gadget
    env.gadget={}
    loadEnv('luarules/gadgets/game_eventstream.lua',env)
    local eventGadget=env.gadget
    env.gadget=cityGadget
    env._setFrame(1)
    eventGadget:GameFrame(1)
    live[50000]={def=names.truck_arab6.id,x=400,z=420,team=0}
    env.GG.CivilianTable[50000]={defID=names.truck_arab6.id,startID=100,goalID=101}
    assert(env.GG.CivilianTraffic.BeginTravel(50000))
    local event=assert(env.GG.EventStream[0])
    assert(event.startFrame==2, 'new trip was scheduled on the already dispatched frame')
    env.GG.CityParade={OwnsUnit=function(_,id) return id==50000 end}
    env._setFrame(2); eventGadget:GameFrame(2)
    assert(env.GG.EventStream[0] and #env._orders==0,
        'ordinary traffic interfered with parade ownership')
    live[50000].team=1
    env._setFrame(17); eventGadget:GameFrame(17)
    assert(env.GG.EventStream[0]==nil and env.GG.CivilianTable[50000]==nil,
        'captured parade traffic retained its civilian event')
    assert(#env._orders==0 and not env._destroyed[50000] and live[50000],
        'captured carrier received a city command or was destroyed')
end

-- Revocation must take effect during UnitTaken, while GetUnitTeam can still
-- report Gaia. Also reject a stale event after a later Gaia re-registration.
do
    local env,names,_,live=fixture('arabic')
    env.regenerateRoutesTable()
    local id=50001
    local def=names.truck_arab6.id
    live[id]={def=def,x=400,z=420,team=0}
    env.GG.CivilianTable[id]={defID=def,startID=100,goalID=101}
    local scheduled={}
    env.GG.EventStream={CreateEvent=function(_,fn,pack,frame)
        scheduled[#scheduled+1]={fn=fn,pack=pack,frame=frame}
    end}
    assert(env.GG.CivilianTraffic.BeginTravel(id))
    local pending=scheduled[1]
    env.temporaryStoppedTilFrame[id]=100
    env.GG.UnitArrivedAtTarget[id]=true
    env.gadget:UnitTaken(id,def,0,1)
    assert(not env.GG.CivilianTable[id] and not env.GG.UnitArrivedAtTarget[id]
        and not env.temporaryStoppedTilFrame[id])
    assert(pending.fn(1,20,pending.pack,0)==nil and #env._orders==0,
        'deregistered callback executed before engine team update')
    assert(not env.giveWaypointsToUnit(id,def,100), 'deregistered vehicle was routed again')
    assert(not env.startInternalBehaviourOfState(id,'startFleeing'), 'deregistered vehicle received a flee callback')
    live[id].team=1;env.gadget:UnitGiven(id,def,1,0)
    env.GG.CivilianTable[id]={defID=def,startID=100,goalID=101}
    assert(not env.giveWaypointsToUnit(id,def,100), 'player vehicle admitted by stale registration')
    pending.pack.trafficRegistration=env.GG.CivilianTable[id]
    pending.pack.myTeam=1
    assert(pending.fn(1,30,pending.pack,0)==nil and #env._orders==0,
        'cached player team bypassed live ownership check')
    live[id].team=0;env.gadget:UnitGiven(id,def,0,1)
    env.GG.CivilianTable[id]={defID=def,startID=100,goalID=101}
    local replacement=env.GG.CivilianTable[id]
    assert(pending.fn(1,40,pending.pack,0)==nil and env.GG.CivilianTable[id]==replacement,
        'stale event resumed or deleted a new registration')
    assert(env.GG.CivilianTraffic.BeginTravel(id) and #scheduled==2,
        'explicit fresh Gaia registration could not begin a new trip')
end
print('PASS civilian spawn guard: rejected static units and contaminated pools; ' ..
    checked .. ' culture mobile variants, cross-culture parade loads, quotas, future events and capture preserved')

-- Exercise the synced recovery path with real travel registrations and geometry.
do
    local e,names,_,live=fixture('arabic')
    local g=e.GG
    local api=g.CivilianTraffic.Recovery
    local walker=names.civilian_arab0.id
    local truck=names.truck_arab8.id
    local function add(id,def,x,z)
        live[id]={x=x,z=z,def=def,team=0}
        g.CivilianTable[id]={defID=def,startID=100}
        return {}
    end
    local function step(id,owner,frame)
        e._setFrame(frame)
        return api.Step(id,owner,frame,live[id].x,live[id].z)
    end
    local p=add(10,walker,400,220)
    assert(not step(10,p,0) and not step(10,p,899))
    assert(step(10,p,900)=='retry' and not step(10,p,901))
    live[10].x=500
    assert(not step(10,p,1800) and p.stranded.since==1800)
    assert(step(10,p,2700)=='retry' and step(10,p,3600)=='reroute')
    assert(step(10,p,5400)=='leaving')
    local goal=p.stranded.shelter
    assert(goal.id==100 and math.abs((goal.x-200)^2+(goal.z-220)^2-90^2)<.01 and live[10])
    live[10].x,live[10].z=goal.x,goal.z
    assert(step(10,p,5430)=='leaving' and step(10,p,5445)=='removed')
    assert(g.DiedPeacefully[10] and not live[10])

    -- The bus is its payload's carrier, and a departing bus invalidates boarding.
    add(20,truck,450,220)
    g.CivilianLife:UnitCreated(20,truck)
    live[21]={x=450,z=220,team=0,def=names.truckpayload.id,transporter=20}
    g.BusesTable={[21]=true}
    g.CivilianLife:Frame(5490)
    g.CivilianLife:Frame(5640)
    p=add(11,walker,550,220)
    step(11,p,5700)
    assert(step(11,p,9300)=='leaving' and p.stranded.shelter.bus)
    live[11].x=480
    assert(step(11,p,9315)=='leaving')
    live[20].x=800
    assert(step(11,p,9330)=='leaving' and live[11])
    assert(step(11,p,9420)=='leaving' and p.stranded.shelter.id==100)
    live[20].x=450
    p=add(12,walker,550,220)
    step(12,p,9600)
    assert(step(12,p,13200)=='leaving' and p.stranded.shelter.id==20)
    live[12].x=480
    assert(step(12,p,13215)=='leaving' and step(12,p,13230)=='removed')
    assert(live[20] and live[21] and g.DiedPeacefully[12])

    -- Vehicles use a curb even if a stopped bus is closer. A demolished
    -- destination forces a fresh selection, never a remote door arrival.
    p=add(13,truck,550,220)
    step(13,p,0)
    assert(step(13,p,3600)=='leaving')
    goal=p.stranded.shelter
    assert(goal.id==100 and not goal.bus and goal.x==330)
    live[13].x,live[13].z=goal.x,goal.z
    assert(step(13,p,3615)=='leaving')
    local saved=live[100]; live[100]=nil
    assert(step(13,p,3630)=='leaving' and p.stranded.shelter.id==101)
    goal=p.stranded.shelter
    live[13].x,live[13].z=goal.x,goal.z
    assert(step(13,p,3645)=='leaving' and step(13,p,3660)=='removed')
    live[100]=saved

    -- A protected passenger or an unknown nested attachment vetoes the entire removal.
    p=add(30,truck,3900,3900)
    add(31,names.truckpayload.id,3900,3900)
    add(32,walker,3900,3900)
    live[30].cargo={31};live[31].cargo={32}
    step(30,p,0); assert(not step(30,p,3600) and live[30] and live[31] and live[32])
    live[32].def=names.nimrod.id
    step(30,p,3700); assert(not step(30,p,7300) and live[30] and live[31] and live[32])
    live[31].cargo=nil
    e._inSight=true
    step(30,p,7500)
    assert(step(30,p,11100)=='leaving' and live[30])
    e._inSight=false
    assert(step(30,p,11115)=='removed' and not live[31] and live[32])
    p=add(33,walker,5000,5000)
    e._inSight=true
    step(33,p,0)
    assert(step(33,p,4499)=='leaving' and step(33,p,4500)=='removed')
    p=add(34,walker,5000,5000)
    step(34,p,0)
    g.DisguiseCivilianFor={[34]=99}
    assert(not step(34,p,4500) and live[34])
    g.DisguiseCivilianFor={}
    step(34,p,4600); live[34].team=1
    assert(not step(34,p,9100) and live[34])

    -- Lost home and no replacement graph. Keep the failed arrival on the batch
    -- clock, seek the nearest surviving door and retire only on arrival.
    add(40,walker,410,220)
    live[100]=nil
    g.UnitArrivedAtTarget={[40]=true}
    local function tick(frame)
        e._setFrame(frame)
        e.issueArrivedUnitsCommands()
        return g.UnitArrivedAtTarget[40]
    end
    assert(tick(0) and tick(900) and tick(1800) and tick(3600))
    goal=g.CivilianTable[40].stranded.shelter
    assert(goal and goal.id==101 and live[40])
    live[40].x,live[40].z=goal.x,goal.z
    assert(tick(3615) and not tick(3630) and g.DiedPeacefully[40])
end
print('PASS: civilian recovery, progress, nearest door, missed and successful buses, cargo veto, visibility grace and destroyed home')

do
    local e,names,_,live=fixture('arabic')
    local g=e.GG
    g.GlobalGameState='normal'
    e.randChance=function() return false end
    e.Command=function(id,cmd,point) e._orders[#e._orders+1]={id,cmd,point} end
    local id,def=70,names.civilian_arab0.id
    live[id]={def=def,x=410,z=220,team=0}
    g.CivilianTable[id]={defID=def,startID=100}
    local pack={unitID=id,mydefID=def,myTeam=0,trafficRegistration=g.CivilianTable[id],
        goalIndex=1,goalList={{x=410,y=0,z=220},{x=1900,y=0,z=220},{x=2100,y=0,z=220,venue=101}}}
    local function tick(frame)
        e._setFrame(frame)
        return e.travellFunction(1,frame,pack,1)
    end
    assert(tick(1) and pack.goalIndex==2)
    assert(tick(901) and pack.goalIndex==3)
    assert(tick(1801) and #pack.goalList==1 and pack.goalList[1].id==100)
    assert(tick(3601) and pack.stranded.leaving and live[id])
    local goal=pack.stranded.shelter
    live[id].x,live[id].z=goal.x,goal.z
    assert(tick(3616) and tick(3631)==nil and not live[id] and g.DiedPeacefully[id])
end
print('PASS: real civilian trip retries, reroutes and retires without issuing competing travel orders')

do
    local e,names,_,live=fixture('arabic')
    local g,S=e.GG,e.Spring
    local config=e.getGameConfig().civilians
    local walker=names.civilian_arab0.id
    g.GlobalGameState='anarchy'
    S.GetTeamInfo=function(id) return id,0,false,false,id==0 and 'gaia' or 'protagon',id end
    S.GetUnitHealth=function() return 100,100,0,0,1 end
    S.GetUnitIsActive=function() return true end
    S.AddTeamResource=function() error('shelter awarded evacuation money') end
    local evac=e.VFS.Include('luarules/gadgets/include/refugee_evacuation.lua').New(
        S,g,e.Game,e.UnitDefs,{checkpoint={id=90},truckpayloadrefugee={id=91}},e.CMD,
        config.anarchy.evacuation,{[walker]=true},{})
    live[80]={x=410,z=220,team=0,def=walker}
    g.CivilianUnitInternalLogicActive[80]={state=config.activityStates.started,behaviour='anarchy'}
    live[81]={x=50,z=220,team=1,def=90}
    live[82]={x=50,z=2000,team=1,def=90}
    evac.Track(81,90); evac.Track(82,90)
    for frame=0,1800,60 do
        assert(evac.Route(80,frame))
        assert(e._orders[#e._orders][3][3]==(frame<1800 and 220 or 2000))
    end
    evac.Remove(81);evac.Remove(82)
    for frame=1860,3540,60 do assert(not evac.Route(80,frame)) end
    assert(evac.Route(80,3600) and live[80])
    local pos=e._orders[#e._orders][3]
    live[80].x,live[80].z=pos[1],pos[3]
    assert(evac.Route(80,3615) and evac.Route(80,3630) and not live[80])
    assert(g.DiedPeacefully[80])
end
print('PASS: anarchy reroutes to a second checkpoint and shelters without income if all gates close')

-- Exercise the unit script's real anarchy and pacification handlers. Recoil
-- runs both ownership callbacks even for a transfer to the current team.
local function crisisWalker(joins, dies)
    local e,names,_,live,created=fixture('arabic')
    local g,S=e.GG,e.Spring
    local config=e.getGameConfig()
    local states=config.game.states
    e.regenerateRoutesTable()
    e.getDayTime=function() return 0,0,0,0 end
    local id,def=700,names.civilian_arab0.id
    live[id]={def=def,x=310,z=220,team=0}
    local original={defID=def,startID=100,goalID=101}
    g.CivilianTable[id]=original
    local scheduled={}
    g.EventStream={CreateEvent=function(_,fn,pack,frame)
        scheduled[#scheduled+1]={fn=fn,pack=pack,frame=frame}
    end}
    assert(g.CivilianTraffic.BeginTravel(id))
    local pending=scheduled[1]
    local transfers=0
    S.TransferUnit=function(i,team)
        transfers=transfers+1
        local old=live[i].team
        e.gadget:UnitTaken(i,def,old,team)
        live[i].team=team
        e.gadget:UnitGiven(i,def,team,old)
        return true
    end
    S.GetUnitNearestEnemy=function()return 701 end
    live[701]={team=1,def=names.protagonsafehouse.id,x=100,z=100}
    S.SetUnitNeutral=noop; S.SetUnitNoSelect=noop
    local source=assert(io.open('scripts/civilianscript.lua'))
    local handlers=assert(source:read('*a'):match('(normalBehavourStateMachine = {.-\n})'))
    source:close()
    local u=setmetatable({Spring=S,GG=g,GameConfig=config,unitID=id,gaiaTeamID=0,spGetUnitTeam=S.GetUnitTeam,
        math={random=function()return 1 end},bodyConfig={},idleCalibration={centerScale=1},
        reset=noop,Move=noop,PlayAnimation=noop,setSpeedEnv=noop,bodyBuild=noop,Command=noop,
        tacticalAnarchy=noop,Sleep=noop,dropLoot=noop,Hide=noop,randChance=function()return false end,
        fairRandom=function()return joins end},{__index=_G})
    if setfenv then setfenv(assert(loadstring(handlers)),u)()
    else assert(load(handlers,'crisis','t',u))() end
    g.GlobalGameState=states.anarchy
    u.normalBehavourStateMachine[states.anarchy](states.normal,states.anarchy)
    if joins then
        assert(live[id].team==1 and not g.CivilianTable[id])
        assert(not pending.fn(1,1,pending.pack,0))
    end
    e.checkReSpawnPopulation()
    assert(#created==0,'temporary faction member was replaced during anarchy')
    if dies then
        e.gadget:UnitDestroyed(id,def,1);live[id]=nil
    else
        g.GlobalGameState=states.pacification
        u.normalBehavourStateMachine[states.pacification](states.anarchy,states.pacification)
        e.checkReSpawnPopulation()
        assert(#created==0,'pacification leaked a pedestrian and spawned a replacement')
        assert(transfers==(joins and 2 or 0),'redundant Gaia ownership transfer')
    end
    g.GlobalGameState=states.normal
    e.checkReSpawnPopulation()
    if dies then
        assert(not g.CivilianTable[id] and #created==1,'dead walker reserved a population slot')
        return
    end
    assert(live[id].team==0 and #created==0 and g.CivilianTable[id])
    if joins then
        assert(g.CivilianTable[id]~=original and not pending.fn(1,2,pending.pack,0))
        assert(g.UnitArrivedAtTarget[id] and g.CivilianTable[id].startID==100)
        e.issueArrivedUnitsCommands()
        assert(#scheduled==2 and scheduled[2].pack.trafficRegistration==g.CivilianTable[id])
    else
        assert(g.CivilianTable[id]==original and not g.UnitArrivedAtTarget[id])
    end
    e.randChance=function()return false end
    e.Command=function(i,cmd,pos) e._orders[#e._orders+1]={i,cmd,pos} end
    local active=scheduled[#scheduled]
    assert(active.fn(1,120,active.pack,90) and #e._orders>0,'returned pedestrian did not walk')
    e.checkReSpawnPopulation()
    assert(#created==0 and not g.UnitArrivedAtTarget[id],'repeated population pass duplicated a trip')
end
crisisWalker(false,false)
crisisWalker(true,false)
crisisWalker(true,true)
print('PASS: pacification keeps neutral routes and restores surviving temporary volunteers once')
