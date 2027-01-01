-- Executes real main.lua -> team.lua -> strategy managers -> packet serializer
-- -> authenticated synced receiver -> Spring.GiveOrderToUnit boundary. Only the
-- engine API is substituted. Unit costs/menus and morph specs come from game files.
local function eq(a,b,msg) assert(a==b,(msg or 'mismatch')..': '..tostring(a)..' ~= '..tostring(b)) end
local function loadIn(path,e) return setfenv(assert(loadfile(path)),e)() end
local function definitions()
    local e=setmetatable({}, {__index=_G});e._G=e
    local function lower(t)
        local result={}
        for k,v in pairs(t) do result[type(k)=='string' and k:lower() or k]=type(v)=='table' and lower(v) or v end
        return result
    end
    e.VFS={Include=function(path) return loadIn(path,e) end}
    e.lowerkeys=lower
    local function merge(a,b)
        for k,v in pairs(b) do
            if type(v)=='table' then a[k]=a[k] or {};merge(a[k],v)
            elseif a[k]==nil then a[k]=v end
        end
    end
    e.Unit={}
    function e.Unit:New(t)
        local result=lower(t or {});merge(result,self);result.New=self.New;return result
    end
    for _,p in ipairs({'Human','Buildings','GroundDrones','AirDrones','Abstract','Vehicles'}) do
        for name,def in pairs(loadIn('baseclasses/units/'..p..'.lua',e)) do e[name]=def end
    end
    local paths={
        'units/protagon/helion.lua','units/protagon/helionintercept.lua','units/protagon/armybase.lua',
        'units/shared/resourceexchange.lua','units/antagon/armsdealersmuggleroutpost.lua','units/antagon/smuggledmaterial.lua',
        'units/antagon/OperativePropagator.lua','units/protagon/operativeInvestigator.lua',
        'units/antagon/antagonSafehouse.lua','units/protagon/protagonSafehouse.lua',
        'units/shared/house_expansions/propagandaserver.lua','units/shared/house_expansions/Assembly.lua',
        'units/shared/house_expansions/hivemind.lua','units/neutral/house_vtol.lua','units/neutral/spycam.lua',
        'units/shared/human/OperativeAsset.lua','units/shared/human/CivilianAgent.lua',
        'units/shared/chasis/air/copter/air_copter_scoutlett.lua','units/shared/chasis/air/copter/air_parachut.lua',
        'units/shared/chasis/ground/walker/ground_walker_mg.lua',
        'units/shared/chasis/ground/walker/ground_walker_grenade.lua',
        'units/shared/chasis/ground/walker/ground_walker_flame.lua',
        'units/shared/chasis/air/copter/air_copter_antiarmor.lua',
        'units/shared/chasis/air/copter/air_copter_mg.lua',
        'units/shared/chasis/ground/turret/groundturret.lua',
        'units/shared/chasis/ground/wheels/Truck.lua','units/shared/abstracts/Icons.lua',
        'units/shared/CheckPoint.lua','units/shared/Brehmerwall.lua',
        'units/antagon/WarHeadFactory.lua','units/antagon/launcher.lua',
        'units/antagon/launcherstep.lua','units/antagon/physicspayload.lua',
        'units/neutral/truck_western.lua',
    }
    local raw={}
    for _,path in ipairs(paths) do for name,def in pairs(loadIn(path,e)) do raw[name]=def end end
    for _,sensor in ipairs({'sightdistance','airsightdistance','radardistance','sonardistance','seismicdistance'}) do
        eq(raw.doubleagent[sensor],0,'double-agent definition must not reveal its host before UnitCreated')
    end
    -- Engine-normalized subset; IDs are test-local. No strategic manager mocks.
    local names={};for name in pairs(raw) do names[#names+1]=name end;table.sort(names)
    local defs,byName={},{}
    for _,name in ipairs(names) do
        local r=raw[name];local id=#defs+1
        local d={id=id,name=name,metalCost=r.buildcostmetal or 0,energyCost=r.buildcostenergy or 0,
            losRadius=r.sightdistance,onOffable=r.onoffable,
            speed=(r.maxvelocity or 0)*30,isFactory=r.yardmap~=nil and (r.maxvelocity or 0)==0 and (r.workertime or 0)>0,
            canFly=r.canfly,canCloak=r.cancloak,customParams=r.customparams or {},weapons=r.weapons or {},buildOptions={},
            category=r.category,buildTime=r.buildtime,buildDistance=r.builddistance,
            xsize=(r.footprintx or 1)*2,zsize=(r.footprintz or 1)*2}
        defs[id]=d;byName[name]=d
    end
    local function stub(name,speed,weapons)
        if byName[name] then return end
        local d={id=#defs+1,name=name,speed=speed or 0,metalCost=0,energyCost=0,customParams={},weapons=weapons or {},buildOptions={},fixtureStub=true}
        defs[d.id]=d;byName[name]=d
    end
    for _,name in ipairs(names) do
        for _,opt in ipairs(raw[name].buildoptions or {}) do stub(opt) end
    end
    -- Actual UnitMorph factory upgrade IDs generated from the actual specs.
    for _,side in ipairs({'Antagon','Protagon'}) do
        local specs=loadIn('luarules/configs/side_morph_defs/'..side..'.lua',e)
        for source, options in pairs(specs) do
            for _,spec in ipairs(options) do
                stub(spec.into)
                local fake=side:lower()..'_morph_'..source..'_'..spec.into
                stub(fake,0.3);byName[fake].customParams.isupgrade=true
                raw[source].buildoptions[#raw[source].buildoptions+1]=fake
            end
        end
    end
    for _,name in ipairs(names) do
        for _,opt in ipairs(raw[name].buildoptions or {}) do
            byName[name].buildOptions[#byName[name].buildOptions+1]=byName[opt].id
        end
    end
    stub('house_asian1');stub('objective_powerplant');stub('security_truck',60,{{}})
    return defs,byName
end
local configEnv=setmetatable({}, {__index=_G})
configEnv.VFS={Include=function(path) return loadIn(path,configEnv) end}
local defs,names=definitions()
eq(names.icon_buy_material.metalCost,1000);eq(names.icon_buy_material.energyCost,0)
eq(names.icon_sell_material.energyCost,1000);eq(names.icon_sell_material.buildTime,30)
eq(names.icon_smuggledmaterial.metalCost,500);eq(names.icon_smuggledmaterial.energyCost,0)
eq(names.icon_smuggledmaterial.buildTime,30);eq(names.armsdealersmuggleroutpost.energyCost,0)
eq(names.armsdealersmuggleroutpost.xsize,20)
eq(names.armsdealersmuggleroutpost.zsize,20)
local outpostReach=90+dofile('objects3d/armsdealersmuggleroutpost.dae.lua').radius
for _,house in ipairs({'protagonsafehouse','antagonsafehouse'}) do
    local options={};for _,id in ipairs(names[house].buildOptions) do options[id]=true end
    assert(options[names.icon_buy_material.id] and options[names.icon_sell_material.id], 'exchange must be in both build menus')
end
local function world(side)
    local w={frame=0,units={},orders={},logs={},packets={},metal=30000,energy=30000,rules={},fail=false,menus=true,buildable=true}
    local function add(id,name,t,x,z,built)
        local def=assert(names[name],name)
        w.units[id]={def=def.id,team=t,x=x or 500,z=z or 500,hp=100,maxHP=100,built=built or 1,queue={},rules={},los=true}
    end
    w.add=add;w.side=side
    local spring={GetModOptions=function() return {craig_difficulty='3'} end,
        GetGameRulesParam=function(key) if key=='GlobalGameState:' then return w.phase end end,
        GetMyPlayerID=function() return 7 end,GetGaiaTeamID=function() return 0 end,
        GetTeamList=function() return {0,1,2} end,
        GetTeamInfo=function(t) return t,t==1 and 7 or 8,false,true,t==1 and side or '',t end,
        GetTeamLuaAI=function(t) return t==1 and 'Prometheus' or '' end,
        GetTeamRulesParam=function(t,key) return t==1 and w.rules[key] or nil end,
        SetTeamRulesParam=function(t,k,v) w.rules[k]=v end,
        GetTeamUnits=function(t) local r={};for id,u in pairs(w.units) do if u.team==t then r[#r+1]=id end end;return r end,
        GetAllUnits=function() local r={};for id in pairs(w.units) do r[#r+1]=id end;return r end,
        GetUnitDefID=function(id) return w.units[id] and w.units[id].def end,
        GetUnitIsDead=function(id) return not w.units[id] end,
        ValidUnitID=function(id) return w.units[id]~=nil end,
        GetUnitTeam=function(id) return w.units[id] and w.units[id].team end,
        GetUnitIsBuilding=function(id) return w.units[id] and w.units[id].product end,
        GetUnitHealth=function(id) local u=w.units[id];if u then return u.hp,u.maxHP,0,0,u.built end end,
        GetUnitPosition=function(id) local u=w.units[id];if u then return u.x,0,u.z end end,
        GetUnitRulesParam=function(id,k) return w.units[id] and w.units[id].rules[k] end,
        GetUnitIsCloaked=function(id) return w.units[id] and w.units[id].cloaked or false end,
        GetUnitIsStunned=function(id) return w.units[id] and w.units[id].stunned or false end,
        GetUnitIsActive=function(id) return w.units[id].active~=false end,
        GetUnitLosState=function(id) return {los=w.units[id] and w.units[id].los} end,
        GetUnitTransporter=function(id) return w.units[id] and w.units[id].carrier end,
        GetUnitIsTransporting=function(id) if w.units[id] and w.units[id].cargo then return w.units[id].cargo end;local r={};for u,v in pairs(w.units) do if v.carrier==id then r[#r+1]=u end end;return r end,
        GetUnitNeutral=function(id) return w.units[id].team==0 and not w.units[id].hostile end,
        GetUnitVelocity=function(id)
            local u=w.units[id];assert(u.los,'read hidden flight')
            return u.vx or 0,0,u.vz or 0
        end,
        GetTeamStartPosition=function() return 500,0,500 end,
        GetGroundHeight=function(x,z) return w.height and w.height(x,z) or 0 end,
        GetUnitBlocking=function(id) return w.units[id]~=nil end,
        Pos2BuildPos=function(_,x,_,z) return math.floor(x/16+.5)*16,0,math.floor(z/16+.5)*16 end,
        GetTeamResources=function(t,r) return r=='metal' and w.metal or w.energy,40000,0,20 end,
        AreTeamsAllied=function(a,b) return a==b end,
        TestBuildOrder=function() return w.buildable and 2 or 0 end,
        TestMoveOrder=function() return true end,
        GetUnitCommands=function(id,n) local q=w.units[id] and w.units[id].queue or {};return n==0 and #q or q end,
        GetFactoryCommands=function(id,n) local q=w.units[id] and w.units[id].queue or {};return n==0 and #q or q end,
        GetUnitCmdDescs=function(id)
            local r={}
            if w.menus then
                local sideFile=side=='protagon' and 'Protagon' or 'Antagon'
                local specs=loadIn('luarules/configs/side_morph_defs/'..sideFile..'.lua',configEnv)
                for _,spec in ipairs(specs[defs[w.units[id].def].name] or {}) do
                    local target=spec.into
                    r[#r+1]={id=1000+names[target].id,texture='#'..names[target].id}
                end
            end
            return r
        end,
        Echo=function(...) w.logs[#w.logs+1]=table.concat({...},' ') end,
        Log=function(_,_,msg) w.logs[#w.logs+1]=msg end,
    }
    local cmd={MANUALFIRE=105,STOP=0,MOVE=10,ATTACK=20,FIGHT=16,LOAD_UNITS=75,UNLOAD_UNITS=81,FIRE_STATE=45,MOVE_STATE=50,CLOAK=95,OPT_ALT=128,OPT_CTRL=64,OPT_SHIFT=32,OPT_RIGHT=16}
    local client,server
    local function realm(synced)
        local e=setmetatable({}, {__index=_G});e._G=e;e.gadget={};e.CMD=cmd;e.Spring={};e.GG={}
        for k,v in pairs(spring) do e.Spring[k]=v end
        e.UnitDefs=defs;e.UnitDefNames=names;e.Game={gameSpeed=30,mapSizeX=8192,mapSizeZ=8192}
        e.gadgetHandler={IsSyncedCode=function() return synced end,UpdateCallIn=function() end,
            AddChatAction=function() end,AddSyncAction=function(self,k,fn) w[k]=fn end,
            RemoveSyncAction=function() end,RemoveChatAction=function() end}
        e.SendToUnsynced=function(k,...) if w[k] then w[k](k,...) end end
        local function include(p)
            p=p:gsub('LuaRules','luarules'):gsub('Gadgets','gadgets')
            return loadIn(p,e)
        end
        e.include=include;e.VFS={Include=include,ZIP=1}
        return e
    end
    client=realm(false);server=realm(true)
    client.Spring.SendLuaRulesMsg=function(packet) w.packets[#w.packets+1]=packet;server.gadget:RecvLuaMsg(packet,7) end
    server.Spring.GiveOrderToUnit=function(id,c,p,o)
        if w.fail then return false end
        local u=assert(w.units[id]);local def=defs[u.def]
        if c<0 then
            local legal=false
            for _,opt in ipairs(def.buildOptions) do if opt==-c then legal=true end end
            assert(legal,'illegal build command from real manager')
            assert(not defs[-c].fixtureStub,'selected production must use real UnitDef costs/menu')
            if not def.isFactory then assert(#p==4,'mobile builder must supply a site') end
        elseif c==20 then assert(w.units[p[1]],'attack target exists') end
        w.orders[#w.orders+1]={id=id,cmd=c,params=p,options=o,frame=w.frame}
        if c==95 then u.cloaked=p[1]==1
        elseif c==0 then u.queue={}
        elseif c~=45 and c~=50 then u.queue={{id=c,params=p}} end
        return true
    end
    loadIn('luarules/gadgets/prometheus/main.lua',client)
    loadIn('luarules/gadgets/prometheus/main.lua',server)
    client.gadget:Initialize();server.gadget:Initialize()
    function w.tick(f) w.frame=f;client.gadget:GameFrame(f);server.gadget:GameFrame(f) end
    function w.created(id,name,builder,x,z)
        add(id,name,1,x,z);server.gadget:UnitCreated(id,names[name].id,1,builder);server.gadget:UnitFinished(id,names[name].id,1)
        if builder then w.units[builder].queue={} end
    end
    w.client=client;w.server=server;w.cmd=cmd
    function w.has(c,id)
        for _,o in ipairs(w.orders) do if o.cmd==c and (not id or o.id==id) then return o end end
    end
    return w
end
if ...=="fixture" then return world,names end
for _,side in ipairs({'antagon','protagon'}) do
    local op=side=='antagon' and 'operativepropagator' or 'operativeinvestigator'
    local w=world(side);w.add(10,op,1,500,500)
    for id=100,107 do w.add(id,'house_asian1',0,600+(id-100)*500,500) end
    w.tick(2)
    local build=assert(w.has(-names[side..'safehouse'].id,10),
        'real startup must build; side='..side..' orders='..#w.orders
        ..' packets='..#w.packets..' warnings='..table.concat(w.logs,' / '))
    eq(#build.params,4);eq(build.params[1],600)
    w.created(20,side..'safehouse',10,600,500);w.tick(92)
    assert(w.has(-names[op].id,20),'real recruitment order must reach engine')
    assert(w.has(-names[side..'safehouse'].id,10),'expansion starts')
    w.created(21,side..'safehouse',10,1100,500);w.tick(182)
    -- First safehouse is busy recruiting; the second can convert via the
    -- actual morph descriptor, while the first remains a recruitment hub.
    assert(w.has(1000+names.propagandaserver.id,21),'custom upgrade must reach engine')
    w.created(30,op,20,600,500);w.tick(272)
    assert(w.server.gadget.commandAudit[1].dispatched>0)
    eq(w.server.gadget.commandAudit[1].rejected,0)
end
-- Scouting, fog-of-war, raids, split target caps and retreat through real bridge.
do
    local w=world('protagon')
    w.add(10,'operativeinvestigator',1,500,500)
    w.add(20,'protagonsafehouse',1,200,500);w.add(21,'propagandaserver',1,1100,500)
    for i=1,5 do w.add(100+i,'house_asian1',0,1000+i*500,2000) end
    w.add(30,'air_copter_scoutlett',1,500,500)
    w.add(40,'antagonsafehouse',2,600,500)
    w.add(99,'house_asian1',0,600,500)
    w.add(41,'propagandaserver',2,700,800);w.units[41].los=false
    -- Raids now target the civilian host inferred from an observed producer.
    w.add(140,'house_asian1',0,700,500);w.add(141,'house_asian1',0,700,800)
    w.tick(2)
    assert(w.has(10,30),'scout moves')
    eq(assert(w.has(20,10),'operative starts exposed-network raid').params[1],99,'raid must hit civilian host, not hidden occupant')
    for _,o in ipairs(w.orders) do assert(o.cmd~=20 or o.params[1]~=41,'no hidden target') end
    w.units[10].hp=20;w.tick(92)
    assert(w.has(10,10),'wounded operative retreats')
    eq(w.units[10].cloaked,true,'retreat cloaks')
end
-- The AI observed a producer inside a civilian house. Only its pending
-- attack on that same house may be cancelled when the producer dies.
for _,state in ipairs({'pending','active','redirected'}) do
    local w=world('protagon')
    w.metal=0;w.energy=0
    w.add(10,'operativeinvestigator',1,500,500)
    w.add(20,'protagonsafehouse',1,200,500);w.add(21,'propagandaserver',1,1100,500)
    w.add(26620,'antagonsafehouse',2,600,500);w.add(6998,'house_asian1',0,600,500)
    w.tick(2)
    assert(w.has(20,10).params[1]==6998)
    w.orders={}
    if state=='active' then w.units[10].rules.raid_active=1 end
    if state=='redirected' then w.units[10].queue={{id=20,params={5555}}} end
    w.client.gadget:UnitDestroyed(26620,w.units[26620].def,2)
    w.units[26620]=nil
    w.tick(92)
    assert((w.has(0,10)~=nil)==(state=='pending'),state)
    w.orders={};w.tick(3692)
    assert(not w.has(20,10),'attacked dead occupant again')
    if state=='active' then assert(not w.has(0,10),'stopped active raid') end
end
print('PASS: observed producer destroyed, pending order retired, active and redirected orders protected, no retry after 120s')

-- No economy orders without money; diagnostics distinguish legitimate waiting.
do
    local w=world('protagon')
    w.add(10,'operativeinvestigator',1,500,500)
    w.add(20,'protagonsafehouse',1,200,500);w.add(21,'propagandaserver',1,1100,500)
    w.add(40,'antagonsafehouse',2,600,500);w.add(99,'house_asian1',0,600,500)
    w.tick(2)
    assert(w.has(20,10),'operative starts raid')
    w.units[10].rules.raid_active=1
    w.units[10].queue={};w.orders={}
    w.units[21]=nil;w.add(100,'house_asian1',0,1200,500)
    w.tick(3692)
    for _,order in ipairs(w.orders) do assert(order.id~=10,'active raid must survive its original investigation timeout') end
    w.units[10].hp=20;w.tick(3782)
    assert(w.has(10,10),'active raid must still permit emergency retreat')
end
do
    local w=world('antagon');w.metal=0;w.energy=0
    w.add(10,'operativepropagator',1);w.add(100,'house_asian1',0,600,500)
    w.add(50,'icon_cybercrime',1,600,500) -- active finite recovery job, no duplicate
    for f=2,10000,90 do w.tick(f) end
    assert(not w.has(-names.antagonsafehouse.id),'no unfunded construction')
    local joined=table.concat(w.logs,'\n')
    assert(joined:find('waiting: resources'),'resource waiting diagnosed')
    local reports=0
    for _,message in ipairs(w.logs) do
        if message:find('Prometheus team 1:',1,true) then
            reports=reports+1
            assert(message:find('ticks=',1,true) and message:find('units=',1,true)
                and message:find('ready=',1,true) and message:find('queued_total=',1,true),
                'summary counters must be unambiguous')
        end
    end
    eq(reports,12,'summaries continue beyond startup, at most once per 900 frames')
    local before=#w.logs
    w.tick(174762)
    assert(#w.logs==before+1,'long-running match still emits a strategy summary')
end
-- Bridge counters remain observable after its old five-report startup limit.
do
    local w=world('antagon')
    w.add(10,'operativepropagator',1);w.add(100,'house_asian1',0,600,500)
    w.tick(2)
    for f=900,6300,900 do w.server.gadget:GameFrame(f) end
    local reports=0
    for _,message in ipairs(w.logs) do
        if message:find('Prometheus bridge team 1:',1,true) then
            reports=reports+1
            assert(message:find('dispatched_total=',1,true) and message:find('rejected_total=0',1,true))
        end
    end
    eq(reports,7,'bridge reports continue beyond startup')
    local before=#w.logs
    w.server.gadget:GameFrame(6301)
    eq(#w.logs,before,'bridge remains rate limited')
    w.server.gadget:GameFrame(175500)
    eq(#w.logs,before+1,'bridge still reports near the end of a long match')
end
-- Damage/destruction callbacks pass through both actual framework realms.
do
    local w=world('protagon')
    w.add(10,'operativeinvestigator',1);w.add(30,'ground_walker_mg',1)
    w.add(40,'ground_walker_mg',2,600,600)
    w.tick(2)
    w.server.gadget:UnitDamaged(30,names.ground_walker_mg.id,1,100,false,1,1,40,names.ground_walker_mg.id,2)
    w.server.gadget:UnitDestroyed(30,names.ground_walker_mg.id,1,40,names.ground_walker_mg.id,2)
    w.units[30]=nil
    w.tick(902)
    local logs=table.concat(w.logs,'\n')
    assert(logs:find('opponent victory',1,true) and logs:find('response_tier=1',1,true),
        'real damage/destruction forwarding must raise the next engagement response')
end
-- Seen air forces change actual factory orders; hidden aircraft do not.
for _,visible in ipairs({true,false}) do
    local w=world('protagon')
    w.add(10,'operativeinvestigator',1);w.add(20,'protagonsafehouse',1)
    w.add(21,'propagandaserver',1);w.add(22,'protagonassembly',1)
    w.add(30,'air_copter_scoutlett',1)
    w.add(40,'air_copter_antiarmor',2,3000,3000);w.units[40].los=visible
    w.tick(2)
    if visible then assert(w.has(-names.ground_truck_rocket.id,22),'visible air must produce a legal anti-air counter')
    else assert(not w.has(-names.ground_truck_rocket.id,22),'hidden air must not influence production') end
end
-- Optional replacements must not consume the next economic expansion.
do
    local w=world('protagon');w.metal=1999;w.energy=1999
    w.add(10,'operativeinvestigator',1);w.add(11,'operativeinvestigator',1)
    w.add(20,'protagonsafehouse',1);w.add(21,'propagandaserver',1)
    w.add(30,'air_copter_scoutlett',1);w.add(31,'civilianagent',1)
    w.add(100,'house_asian1',0,1200,800)
    w.tick(6002)
    assert(not w.has(-names.ground_walker_mg.id),'optional combat must not starve safehouse savings')
    assert(not w.has(-names.operativeinvestigator.id),'optional third builder must respect savings')
    w.metal=6000;w.energy=6000;w.tick(6092)
    assert(w.has(-names.protagonsafehouse.id),'saved funds must unlock expansion')
end
-- Antagon lacks the mobile AA truck; use its actual legal AA turret menu.
do
    local w=world('antagon')
    w.add(10,'operativepropagator',1);w.add(20,'antagonsafehouse',1)
    w.add(21,'propagandaserver',1);w.add(22,'antagonassembly',1)
    w.add(30,'air_copter_scoutlett',1);w.add(40,'air_copter_mg',2,3000,3000)
    w.tick(2)
    assert(w.has(-names.ground_turret_rocket.id,22),'Antagon must choose buildable anti-air')
end
-- Scouts spread out and do not loop over adjacent buildings indefinitely.
do
    local w=world('protagon');w.metal=0;w.energy=0
    w.add(10,'air_copter_scoutlett',1,500,500);w.add(11,'civilianagent',1,500,500)
    w.add(100,'house_asian1',0,600,600);w.add(101,'house_asian1',0,900,900)
    w.add(102,'house_asian1',0,3000,3000);w.add(103,'house_asian1',0,5500,5500)
    w.tick(2)
    local first=assert(w.has(10,10));local second=assert(w.has(10,11))
    assert(first.params[1]==600 and second.params[1]==3000,'scouts must reserve distinct city sectors')
    w.units[10].x=600;w.units[10].z=600;w.units[10].queue={}
    w.tick(92)
    local last
    for _,o in ipairs(w.orders) do if o.id==10 and o.cmd==10 then last=o end end
    assert(last.params[1]==5500,'new sectors must outrank another nearby house')
end
-- Split combat assignments never converge more than three units on one target.
do
    local w=world('antagon');w.metal=0;w.energy=0
    w.add(20,'antagonsafehouse',1,500,500);w.add(21,'propagandaserver',1,1100,500)
    w.add(80,'propagandaserver',2,2500,2500);w.add(81,'propagandaserver',2,4000,4000)
    for id=30,41 do w.add(id,'ground_walker_mg',1,600,700) end
    w.tick(2)
    -- Walkers now flank with MOVE, then attack a specific target in range.
    -- Advancing each mover tests actual attack assignments, excluding reserves.
    for _,o in ipairs(w.orders) do
        assert(o.cmd~=w.cmd.FIGHT,'walkers must not use attack-move through civilians')
        if o.cmd==w.cmd.MOVE then
            local u=w.units[o.id]
            u.x,u.z,u.queue=o.params[1],o.params[3],{}
        end
    end
    w.tick(92)
    local attacks=0;local targetCounts={}
    for _,o in ipairs(w.orders) do
        if o.cmd==w.cmd.ATTACK then
            eq(o.frame,92,'attack only after flanking')
            attacks=attacks+1
            local key=o.params[1];targetCounts[key]=(targetCounts[key] or 0)+1
        end
    end
    eq(attacks,6,'two separate three-unit operations');eq(targetCounts[80],3);eq(targetCounts[81],3)
end
-- Engine rejection counted separately from successful serialization and enqueue.
do
    local w=world('antagon');w.add(10,'operativepropagator',1);w.add(100,'house_asian1',0,600,500)
    w.fail=true;w.tick(2);w.server.gadget:GameFrame(900)
    assert(w.server.gadget.commandAudit[1].rejected>0);eq(w.rules.prometheus_orders_dispatched,0)
end
-- Large maps, high target IDs and custom IDs survive the real codec.
do
    local w=world('protagon');w.add(70000,'ground_walker_mg',1)
    assert(w.client.GiveOrderToUnit(70000,50000,{70001,50000,-40000},{'shift'}))
    w.tick(2)
    local o=assert(w.has(50000,70000));eq(o.params[1],70001);eq(o.params[3],-40000);eq(o.options,32)
end
-- Stalled production frees the operative and quarantines its failed building.
do
    local w=world('antagon');w.add(10,'operativepropagator',1)
    w.add(100,'house_asian1',0,600,500);w.add(101,'house_asian1',0,1200,500)
    w.tick(2);w.tick(1892)
    assert(w.has(0,10),'stalled production cancelled')
    w.tick(1982) -- cancellation reaches the engine before selecting another site
    local last
    for _,o in ipairs(w.orders) do if o.cmd==-names.antagonsafehouse.id then last=o end end
    eq(last.params[1],1200,'retry uses another city building')
end
-- Replay regression: two nearest sites timed out in turn for 28 attempts.
-- Expiry must not make a known failure outrank a safe, untested third site.
do
    local w=world('protagon');w.add(10,'operativeinvestigator',1)
    for id=100,102 do w.add(id,'house_asian1',0,600+(id-100)*600,500) end
    for f=2,4052,90 do w.tick(f) end
    local sites={}
    for _,o in ipairs(w.orders) do
        if o.cmd==-names.protagonsafehouse.id then sites[#sites+1]=o.params[1] end
    end
    eq(#sites,3);eq(sites[1],600);eq(sites[2],1200);eq(sites[3],1800,
        'third attempt must leave the two-site retry loop')
end
-- With only one available site, retries remain possible, but repeated failures
-- extend the quarantine instead of issuing an order every timeout forever.
do
    local w=world('antagon');w.add(10,'operativepropagator',1)
    w.add(100,'house_asian1',0,600,500)
    w.tick(2);w.tick(1892);w.tick(3692);w.tick(5582);w.tick(7382)
    local builds=0
    for _,o in ipairs(w.orders) do if o.cmd==-names.antagonsafehouse.id then builds=builds+1 end end
    eq(builds,2,'second failure must wait longer than the original cooldown')
    w.tick(9182)
    builds=0
    for _,o in ipairs(w.orders) do if o.cmd==-names.antagonsafehouse.id then builds=builds+1 end end
    eq(builds,3,'failed sites can recover after their cooldown')
end
-- An unavailable morph menu waits explicitly rather than issuing -destination.
do
    local w=world('protagon');w.metal=2000;w.energy=2000;w.menus=false
    w.add(20,'protagonsafehouse',1,500,500);w.add(21,'protagonsafehouse',1,1100,500)
    w.tick(2)
    assert(table.concat(w.logs,'\n'):find('waiting: morph menu'),'missing morph diagnosed')
    assert(not w.has(-names.propagandaserver.id),'cannot build an upgrade as an ordinary unit')
end
-- Paid fines still trigger caution, with a longer pause after a repeat.
do
    local w=world('antagon')
    w.add(20,'antagonsafehouse',1,500,500)
    w.add(30,'ground_walker_mg',1,700,500)
    w.add(41,'truck_western0',0,710,500)
    w.add(100,'objective_powerplant',0,900,500)
    w.units[100].rules={objective_protagon=1,objective_destroyed=0}
    w.tick(2)
    eq(assert(w.has(45,30)).params[1],0,'no automatic fire')
    eq(assert(w.has(20,30)).params[1],100,'only the public objective')
    w.orders={};w.units[30].rules.collateral_fines=26;w.tick(92)
    assert(w.has(0,30) and w.has(10,30) and not w.has(20,30),'withdraw when fined')
    w.orders={};w.tick(452);assert(not w.has(20,30))
    w.tick(542);assert(w.has(20,30),'recover after pause')
    w.orders={};w.units[30].rules.collateral_fines=52;w.tick(632);w.tick(1172)
    assert(not w.has(20,30),'repeat incident extends pause')
    assert(table.concat(w.logs,' '):find('walker_fines=52 last_offender=30 last_fine=26 withdrawals=2 resting=1',1,true))
    w.server.gadget:UnitDestroyed(30,names.ground_walker_mg.id,1)
    w.add(30,'ground_walker_mg',1,700,500);w.orders={};w.tick(1262)
    assert(w.has(20,30),'new unit ID must not inherit pause')
end
do
    local w=world('antagon')
    w.add(20,'antagonsafehouse',1,500,500)
    w.add(30,'ground_walker_mg',1,700,500)
    w.add(100,'objective_powerplant',0,900,500)
    w.units[100].rules={objective_protagon=1,objective_destroyed=0}
    for frame=2,1802,90 do
        if frame==812 then w.units[100].hp=70 end
        if frame==1712 then w.add(31,'ground_walker_drone',1,701,500) end
        w.orders={};w.tick(frame)
        if frame<1712 then assert(not w.has(0,30),'recent progress must renew window') end
        if frame==1712 then assert(w.has(0,30),'break off a stalled job') end
        if frame>=1712 then assert(not w.has(20),'the next walker respects the cooldown') end
    end
    w.units[100].rules.objective_destroyed=1;w.tick(1892)
    assert(w.has(10,30) and not w.has(20),'restoration is independent')
end
for _,side in ipairs({'protagon','antagon'}) do
    local w=world(side);w.metal=359;w.energy=18500;w.rules.collateral_debt=6559
    for id=10,12 do w.add(id,side..'safehouse',1,500+(id-10)*3500,500) end
    w.add(20,'propagandaserver',1)
    if side=='antagon' then w.add(21,'propagandaserver',1) end
    w.add(22,side..'assembly',1);w.tick(6002);w.tick(6092)
    local trades=0
    for _,order in ipairs(w.orders) do
        if order.cmd==-names.icon_sell_material.id then trades=trades+1
        else assert(order.cmd>=0 and order.cmd<1000,'no discretionary build or morph in debt') end
    end
    eq(trades,1,'one normal safehouse sale at a time')
    assert(table.concat(w.logs,' '):find('debt=6559 sales_ordered=1',1,true))
    w.metal=20000;w.orders={};w.tick(6182)
    for _,order in ipairs(w.orders) do assert(order.cmd<1000,'outstanding debt blocks morph') end
    w.rules.collateral_debt=0;w.tick(6272)
    local resumed=false
    for _,order in ipairs(w.orders) do if order.cmd>=1000 then resumed=true end end
    assert(resumed,'production resumes after settlement')
    local poor=world(side);poor.metal=359;poor.energy=1000
    poor.add(10,side..'safehouse',1);poor.tick(2)
    assert(not poor.has(-names.icon_sell_material.id),'preserve rebuilding material')
end
do
    local w=world('antagon')
    w.add(20,'warheadfactory',1,2048,2048)
    w.add(30,'ground_walker_mg',1,2048,2048)
    w.add(41,'security_truck',0,2100,2048)
    w.units[41].rules.objective_security_site=100
    w.tick(2)
    assert(not w.has(20,30),'guard must not attack passing Gaia units')
    for _,order in ipairs(w.orders) do
        if order.id==30 and order.cmd==45 then assert(order.params[1]==0,'guard must preserve hold fire') end
    end
    w.units[41].team=2;w.tick(92)
    assert(w.has(20,30),'a visible opposing unit is a separate case')
    for f=182,1082,90 do
        w.orders={};w.tick(f)
        if f==992 then assert(w.has(0,30),'guard must stop a stalled job') end
        if f>=992 then assert(not w.has(20,30),'guard must respect the shared pause') end
    end
end
print('PASS: walker restraint, per-unit penalties, objective cooldown, emergency sales and debt recovery')
-- Public objective semantics: ownership flips on destruction; attack opposing
-- beneficiaries in both live and destroyed states. No parsing localized tooltips.
do
    local w=world('protagon');w.metal=0;w.energy=0
    w.add(20,'protagonsafehouse',1,500,500);w.add(30,'ground_walker_mg',1,700,500)
    w.add(100,'objective_powerplant',0,900,500)
    w.units[100].rules={objective_protagon=1,objective_destroyed=0,objective_income=5}
    w.tick(2);assert(not w.has(20),'friendly objective untouched')
    w.units[100].rules.objective_destroyed=1;w.tick(92)
    assert(not w.has(20),'own-beneficiary marker must not be restored for the opponent')
    w.units[100].rules.objective_protagon=0;w.orders={};w.tick(182)
    assert(not w.has(20,30),'restoration must never use attack orders')
    local movement=assert(w.has(10,30),'unit must approach restoration marker')
    assert((movement.params[1]-900)^2+(movement.params[3]-500)^2<220^2,'restore destination outside payment radius')
    w.units[30].x=900;w.units[30].z=500;w.tick(272)
    assert(w.has(0,30),'unit must hold within payment range')
    w.units[100]=nil;w.orders={};w.tick(362)
    assert(w.has(10,30),'completed restoration must release its workers')
    assert(table.concat(w.logs,' '):find('objective restoration funds',1,true)==nil or w.metal==0)
    assert(names.destroyedobjectiveicon.category:find('NOTARGET'),'marker remains a noncombat object')
    w.add(100,'objective_powerplant',0,900,500);w.units[100].rules={objective_protagon=0,objective_income=5}
    w.orders={};w.tick(452)
    eq(assert(w.has(20,30),'restored enemy objective can be attacked').params[1],100)
end
-- Role caps count queued and unfinished work. A full roster stops recruiting
-- instead of filling every safehouse with an endless death-ball queue.
do
    local w=world('antagon');w.add(20,'antagonsafehouse',1,500,500)
    for id=21,24 do w.add(id,'propagandaserver',1,1000+(id-21)*500,500) end
    w.add(25,'antagonassembly',1,4000,500)
    for id=30,33 do w.add(id,'operativepropagator',1,600,700) end
    for id=34,36 do w.add(id,'operativeasset',1,600,700) end
    for id=37,38 do w.add(id,'air_copter_scoutlett',1,600,700) end
    for id=39,40 do w.add(id,'civilianagent',1,600,700) end
    for id=41,52 do w.add(id,'ground_walker_mg',1,600,700) end
    w.tick(2);w.tick(92)
    for _,o in ipairs(w.orders) do assert(o.cmd>=0,'full roster must not queue production') end
end
-- The receiver checks current ownership after enqueue and counts failures.
do
    local w=world('protagon');w.add(30,'ground_walker_mg',1)
    assert(w.client.GiveOrderToUnit(30,10,{1000,0,1000},{}))
    w.client.gadget:GameFrame(2);w.units[30].team=2;w.server.gadget:GameFrame(2)
    assert(not w.has(10,30));assert(w.server.gadget.commandAudit[2].rejected>=1)
end
-- Assassin roles target exposed operatives rather than attempting building raids.
do
    local w=world('antagon');w.metal=0;w.energy=0
    w.add(30,'operativeasset',1,500,500);w.add(80,'operativeinvestigator',2,650,500)
    w.add(81,'protagonsafehouse',2,700,500);w.tick(2)
    local attack=assert(w.has(20,30));eq(attack.params[1],80,'assassination target')
end
-- The first tactical update has no finished terrain survey. An inlet
-- should still receive a dry waypoint followed by the real mission target.
do
    local w=world('antagon');w.metal=0;w.energy=0
    w.height=function(x,z) return x>950 and x<1250 and z<800 and -30 or 10 end
    w.add(30,'operativeasset',1,500,500);w.add(80,'operativeinvestigator',2,1700,500)
    w.tick(2)
    local moves={}
    for _,o in ipairs(w.orders) do if o.id==30 and o.cmd==10 then moves[#moves+1]=o end end
    assert(#moves==2 and moves[1].params[3]>800,'No landward approach to exposed operative')
    eq(moves[1].options,0);eq(moves[2].options,w.cmd.OPT_SHIFT)
    eq(moves[2].params[1],1700);eq(moves[2].params[3],500)
    local count=#w.orders
    w.tick(92)
    for i=count+1,#w.orders do
        assert(w.orders[i].id~=30 or w.orders[i].cmd~=10,'Repeated tactics cleared coastal route')
    end
end
-- Air-defence vehicles never receive ineffective ground attack orders.
do
    local w=world('protagon');w.metal=0;w.energy=0
    w.add(30,'ground_truck_rocket',1,500,500);w.add(80,'propagandaserver',2,650,500)
    w.tick(2);assert(not w.has(20,30),'AA truck cannot attack ground')
    w.add(81,'air_copter_mg',2,650,500);w.tick(92)
    local attack=assert(w.has(20,30));eq(attack.params[1],81)
end
-- Protagon boundary construction uses the authenticated order bridge and the
-- actual investigator menu; tactics must not replace its guard's FIGHT order.
do
    local w=world('protagon')
    w.client.Game.mapSizeX=2048;w.client.Game.mapSizeZ=2048
    w.server.Game.mapSizeX=2048;w.server.Game.mapSizeZ=2048
    names.house_asian1.xsize=16;names.house_asian1.zsize=16
    w.height=function(x,z)
        if x>=960 and x<1088 and not (z>=384 and z<768 or z>=1280 and z<1664) then return -20 end
        return 10
    end
    w.add(10,'operativeinvestigator',1,512,512)
    w.add(11,'operativeinvestigator',1,640,512)
    for i,name in ipairs({'protagonsafehouse','protagonsafehouse','propagandaserver','propagandaserver','protagonassembly'}) do
        w.add(19+i,name,1,256,256+i*128)
        w.units[19+i].queue={{id=999}} -- Existing production remains reserved.
    end
    w.add(30,'ground_truck_mg',1,512,800);w.add(31,'ground_walker_mg',1,400,1300)
    for i,x in ipairs({256,512,768,896,1152,1280,1536,1792}) do w.add(100+i,'house_asian1',0,x,128) end
    local frame,index,walls,gates=6002,0,0,0
    for i=1,100 do
        w.tick(frame)
        for j=index+1,#w.orders do
            local o=w.orders[j]
            local isGate=o.cmd==-names.checkpoint.id
            if isGate or o.cmd==-names.brehmerwall.id then
                assert(o.id==10 or o.id==11)
                assert(o.params[4]==0,'lost bridge axis')
                if isGate then
                    gates=gates+1;assert(walls>=3*gates,'gate without finished approach walls')
                else walls=walls+1 end
                w.created(200+walls+gates,isGate and 'checkpoint' or 'brehmerwall',o.id,o.params[1],o.params[3])
            end
        end
        index=#w.orders
        if gates==2 then break end
        frame=frame+90
    end
    assert(gates==2,'missing guarded bridge')
    w.tick(frame+90)
    local last={}
    for _,o in ipairs(w.orders) do last[o.id]=o end
    assert(last[30] and last[30].cmd==16 or last[31] and last[31].cmd==16,
        'normal tactics overwrote the checkpoint guard')
    assert(w.server.gadget.commandAudit[1].rejected==0,'fortification orders rejected by authenticated bridge')
end
-- A developed Antagon commits to the endgame even with a full skirmish roster.
do
    local w=world('antagon')
    w.add(10,'operativepropagator',1)
    w.add(20,'antagonsafehouse',1,600,500);w.add(21,'antagonsafehouse',1,1400,500)
    w.add(22,'propagandaserver',1,2400,500);w.add(23,'propagandaserver',1,3400,500)
    w.add(24,'antagonassembly',1,4400,500)
    w.add(151,'house_asian1',0,6800,500) -- legal future launcher host
    for id=40,55 do w.add(id,'ground_walker_mg',1,600,700) end
    w.tick(6002)
    local factory=assert(w.has(1000+names.warheadfactory.id),'warhead factory must outrank optional economy/roster growth')
    -- Complete the actual morph, preserving its unit ID.
    w.created(factory.id,'warheadfactory',nil,600,500)
    w.created(25,'antagonsafehouse',nil,6800,500)
    w.units[21].queue={};w.tick(6092)
    assert(w.has(-names.physicspayload.id,factory.id),'warhead production missing')
    assert(w.has(1000+names.launcher.id),'launcher upgrade missing')
    w.units[25]=nil;w.created(26,'launcher',nil,6800,500)
    w.units[26].rules={launcher_steps=0,launcher_steps_required=7,launcher_payload_loaded=0}
    w.created(27,'physicspayload',factory.id,600,500)
    w.created(28,'truck_western0',nil,800,500)
    w.tick(6182)
    eq(assert(w.has(75,28),'truck must collect warhead').params[1],27)
    assert(w.has(-names.launcherstep.id,26),'launcher must build stages')
    w.units[27].carrier=28;w.units[28].queue={}
    -- Once committed, losing income must not abandon a loaded delivery.
    w.units[22]=nil;w.units[23]=nil;w.tick(6272)
    local destination=assert(w.has(10,28),'loaded truck must deliver')
    assert((destination.params[1]-6800)^2+(destination.params[3]-500)^2<100^2,'delivery must reach launcher detection radius')
    for _,o in ipairs(w.orders) do assert(o.id~=28 or o.cmd~=20,'delivery truck must not be diverted into skirmishes') end
    w.units[27]=nil;w.units[26].rules.launcher_payload_loaded=1
    w.units[26].rules.launcher_steps=7;w.units[26].queue={};w.units[factory.id].queue={}
    w.orders={};w.tick(6362)
    assert(not w.has(-names.physicspayload.id),'loaded launcher must not trigger duplicate warhead production')
    assert(not w.has(-names.launcherstep.id),'completed launcher must stop buying stages')
end
-- Plan a viable pair before committing the first facility: the central hub
-- cannot reach the separation distance, but the two outer hosts can.
do
    local w=world('antagon')
    w.add(10,'operativepropagator',1,4096,4096)
    w.add(20,'antagonsafehouse',1,4096,4096);w.add(21,'antagonsafehouse',1,4300,4096)
    w.add(22,'propagandaserver',1,4096,3000);w.add(23,'propagandaserver',1,4096,2000)
    w.add(24,'antagonassembly',1,4096,1000)
    -- Remove the default test world's public houses, then expose a narrow city.
    for id,u in pairs(w.units) do if u.def==names.house_asian1.id then w.units[id]=nil end end
    w.add(50,'house_asian1',0,1500,4096);w.add(51,'house_asian1',0,6700,4096)
    w.tick(6002)
    assert(not w.has(1000+names.warheadfactory.id),'central morph would strand the launch program')
    local expansion=assert(w.has(-names.antagonsafehouse.id),'AI must choose an outer host for the first facility')
    assert(expansion.params[1]==1500 or expansion.params[1]==6700)
end
-- Two nearby recruitment hubs must not strand strategic expansion. Choose a
-- distant public house, keep recruitment alive, and wait for that one outpost.
do
    local w=world('antagon')
    w.add(10,'operativepropagator',1,600,500)
    w.add(20,'antagonsafehouse',1,600,500);w.add(21,'antagonsafehouse',1,1400,500)
    w.add(22,'propagandaserver',1,2400,500);w.add(23,'propagandaserver',1,3400,500)
    w.add(24,'antagonassembly',1,4400,500)
    w.add(25,'warheadfactory',1,800,800)
    w.add(50,'house_asian1',0,2000,1200);w.add(51,'house_asian1',0,6500,1200)
    w.tick(6002)
    assert(not w.has(1000+names.launcher.id),'nearby safehouses must not attempt a launcher morph')
    local expansion=assert(w.has(-names.antagonsafehouse.id),'AI must establish a distant outpost')
    eq(expansion.params[1],6500,'AI must choose a legal distant host')
    w.orders={};w.tick(6092)
    assert(not w.has(-names.antagonsafehouse.id),'do not duplicate the pending distant outpost')
    w.units[10].x=2400;w.tick(7802)
    w.units[10].x=4000;w.tick(8702)
    assert(not w.has(0,10),'a moving distant builder must not hit the old one-minute timeout')
    w.created(26,'antagonsafehouse',10,6500,1200)
    w.units[26].queue={};w.tick(8792)
    assert(w.has(1000+names.launcher.id,26),'new distant outpost must convert to the launcher')
end
-- The reverse rebuild also expands away from a surviving launcher.
do
    local w=world('antagon')
    w.add(10,'operativepropagator',1,600,500)
    w.add(20,'antagonsafehouse',1,600,500);w.add(21,'antagonsafehouse',1,1400,500)
    w.add(22,'propagandaserver',1,2400,500);w.add(23,'propagandaserver',1,3400,500)
    w.add(24,'antagonassembly',1,4400,500);w.add(25,'launcher',1,800,800)
    w.add(51,'house_asian1',0,6500,1200)
    w.tick(6002)
    assert(not w.has(1000+names.warheadfactory.id),'nearby factory reconstruction must be refused')
    eq(assert(w.has(-names.antagonsafehouse.id)).params[1],6500)
end
-- Resource reservation survives combat losses while the warhead saves up.
do
    local w=world('antagon');w.metal=8500;w.energy=8500
    for id,name in ipairs({'antagonsafehouse','antagonsafehouse','propagandaserver','propagandaserver','antagonassembly','warheadfactory','launcher'}) do
        w.add(id+10,name,1,1000+id*300,500)
    end
    for id=30,33 do w.add(id,'operativepropagator',1) end
    w.add(34,'air_copter_scoutlett',1);w.add(35,'civilianagent',1)
    w.tick(6002)
    assert(not w.has(-names.ground_walker_mg.id),'combat replacements must not consume warhead savings')
    w.metal=20000;w.energy=20000;w.tick(6092)
    assert(w.has(-names.physicspayload.id),'saved resources must unlock the warhead')
end
-- Multiple public production clues justify raiding a house without exposing
-- its hidden occupant. Hidden enemy units do not create clues.
for _,visible in ipairs({true,false}) do
    local w=world('protagon');w.metal=0;w.energy=0
    w.add(10,'operativeinvestigator',1,500,500)
    w.add(20,'protagonsafehouse',1,2000,2000);w.add(21,'propagandaserver',1,3000,3000)
    w.add(100,'house_asian1',0,600,500)
    w.add(40,'ground_walker_mg',2,600,500);w.units[40].los=visible
    w.add(41,'ground_walker_mg',2,610,500);w.units[41].los=visible
    w.tick(2)
    local raid=w.has(20,10)
    if visible then eq(assert(raid,'visible production must prompt investigation: '..table.concat(w.logs,' / ')).params[1],100)
    else assert(not raid,'hidden roster must never reveal production') end
end
-- A production site remains investigable after cloaking; the AI uses only
-- the previously observed host position, never a hidden factory position.
do
    local w=world('protagon');w.metal=0;w.energy=0
    w.add(10,'operativeinvestigator',1,2000,500)
    w.add(20,'protagonsafehouse',1,4000,4000);w.add(21,'propagandaserver',1,5000,5000)
    w.add(100,'house_asian1',0,600,500);w.add(40,'antagonassembly',2,600,500)
    w.tick(2);assert(w.has(10,10),'approach known production')
    w.units[40].los=false;w.units[40].cloaked=true
    local original=w.client.Spring.GetUnitPosition
    w.client.Spring.GetUnitPosition=function(id)assert(id~=40,'hidden production position queried');return original(id)end
    w.units[10].x=500;w.units[10].queue={};w.orders={};w.tick(92)
    eq(assert(w.has(20,10),'remembered production should be raided').params[1],100)
end
-- Dead transport/cargo must trigger replacement, and an unfinished warhead
-- must never be picked up prematurely.
do
    local w=world('antagon')
    for id,name in ipairs({'antagonsafehouse','propagandaserver','propagandaserver','antagonassembly','warheadfactory','launcher'}) do
        w.add(id+10,name,1,1000+id*300,500)
    end
    w.add(30,'truck_western0',1,600,500);w.add(31,'physicspayload',1,700,500)
    w.units[31].built=.5;w.tick(6002);assert(not w.has(75,30),'unfinished cargo loaded')
    w.units[31].built=1;w.tick(6092);assert(w.has(75,30),'finished warhead was not collected')
    w.created(35,'operativepropagator',11) -- finish the hub's earlier recruitment
    w.units[30]=nil;w.units[31]=nil;w.orders={};w.units[15].queue={};w.tick(6182)
    assert(w.has(-names.physicspayload.id),'destroyed warhead not replaced')
    assert(w.has(-names.truck_western0.id),'destroyed delivery truck not replaced')
end
-- Real bridge: security construction is legal and does not lose its builder
-- to economy or its guards to ordinary skirmish/objective targeting.
do
    local w=world('antagon')
    for id,name in ipairs({'antagonsafehouse','antagonsafehouse','propagandaserver','propagandaserver','antagonassembly'}) do
        w.add(id+10,name,1,512,512+id*160)
    end
    w.add(20,'warheadfactory',1,2048,2048);w.add(21,'launcher',1,4096,2048)
    w.add(30,'operativepropagator',1,2048,1900);w.add(31,'operativepropagator',1,4000,1900)
    w.add(32,'truck_western0',1,3000,2048);w.add(33,'physicspayload',1,3000,2048);w.units[33].carrier=32
    for id=40,45 do w.add(id,'ground_walker_mg',1,2048,2048) end
    w.add(90,'security_truck',2,7000,7000)
    w.tick(6002)
    local construction=assert(w.has(-names.brehmerwall.id),'factory wall order reaches engine')
    assert(not w.has(-names.checkpoint.id),'factory enclosure must not start with a checkpoint')
    assert(construction.id==30 or construction.id==31)
    eq(w.units[construction.id].queue[1].id,-names.brehmerwall.id,'economy/tactics must not hijack perimeter builder')
    local holds=0
    for id=40,45 do
        local hold=w.has(50,id)
        assert(hold and hold.params[1]==0,'dedicated sentry/escort hold state')
        holds=holds+1
        for _,o in ipairs(w.orders) do assert(o.id~=id or o.cmd~=20 or o.params[1]~=90,'guards diverted to distant skirmish') end
    end
    eq(holds,6)
    assert(w.has(10,32),'warhead truck still receives delivery orders')
    eq(w.server.gadget.commandAudit[1].rejected,0)
    local p=construction.params
    w.created(100,'brehmerwall',construction.id,p[1],p[3]);w.orders={};w.tick(6092)
    assert(w.has(-names.brehmerwall.id),'Antagon must issue legal Brehmer wall construction')
    -- Loss of both strategic sites and cargo releases the dedicated force.
    w.units[20]=nil;w.units[21]=nil;w.units[33]=nil;w.orders={};w.tick(6182)
    for id=40,45 do
        local released=w.has(50,id)
        assert(released and released.params[1]==1,'guard released after site/cargo loss')
    end
end
-- Actual attacks on cargo/carriers permit a focused response to neutral police,
-- through the real damage callback, LOS snapshot and walker command veto.
do
    local w=world('antagon')
    w.add(32,'truck_western0',1,3000,2048)
    w.add(33,'physicspayload',1,3000,2048);w.units[33].carrier=32
    w.add(34,'truck_western0',1,3000,2048)
    w.add(40,'ground_walker_mg',1,2888,2048)
    w.add(41,'ground_walker_mg',1,3112,2048)
    w.add(90,'security_truck',0,3100,2048)
    w.add(91,'security_truck',0,3150,2048)
    local function hit(victim,attacker,damage)
        local v,a=w.units[victim],w.units[attacker]
        w.server.gadget:UnitDamaged(victim,v.def,v.team,damage,false,1,1,attacker,a.def,a.team)
    end
    local function attacked(id)
        for _,o in ipairs(w.orders) do
            if o.cmd==20 and o.params[1]==id then return true end
        end
        return false
    end
    w.tick(2);assert(not attacked(90),'nearby neutral police are not automatically enemies')
    w.orders={};hit(34,90,10);hit(33,91,0);w.tick(92)
    assert(not attacked(90) and not attacked(91),'empty trucks and zero damage do not authorize convoy retaliation')
    w.orders={};hit(32,90,10);w.tick(182)
    assert(attacked(90),'walkers must defend their loaded carrier against neutral police')
    assert(not attacked(91),'uninvolved police remain neutral')
    w.units[40].x=2400;w.units[41].x=2400
    w.orders={};w.units[90].los=false;w.tick(272)
    assert(not attacked(90),'damage callback does not grant hidden attacker targeting')
    assert(not w.has(0,32),'recent hostile fire must prevent a regrouping stop even after shooter leaves LOS')
    w.orders={};w.units[90].los=true;w.units[90].cloaked=true;w.tick(362)
    assert(not attacked(90),'cloaked attackers cannot be targeted')
    w.orders={};w.units[90].cloaked=false;w.tick(1082)
    assert(not attacked(90),'old incident must not create permanent hostility to police')
    w.units[40].x=2888;w.units[41].x=3112
    w.orders={};hit(33,40,10);w.tick(1172)
    assert(not attacked(40),'friendly splash must not turn escorts against each other')
    w.orders={};hit(33,90,10);w.tick(1262)
    assert(attacked(90),'direct warhead damage also authorizes defence')
    w.server.gadget:UnitDestroyed(90,w.units[90].def,0);w.units[90]=nil
    w.add(90,'security_truck',0,3100,2048);w.orders={};w.tick(1352)
    assert(not attacked(90),'destroyed attackers cannot leave hostility on reused IDs')
    eq(w.server.gadget.commandAudit[1].rejected,0)
end
-- ECMs use explicit attacks against exposed launch production and do not pile
-- multiple sacrifices onto one target, chase fog or charge through Honeypots.
do
    local w=world('protagon')
    w.add(10,'protagonsafehouse',1,500,500)
    w.add(11,'propagandaserver',1,500,600);w.add(12,'propagandaserver',1,500,700)
    w.add(13,'protagonassembly',1,500,800)
    w.add(14,'icon_emc',1,500,500);w.add(15,'icon_emc',1,500,550)
    w.add(20,'launcher',2,800,500)
    w.tick(6002)
    local attacks=0
    for _,o in ipairs(w.orders) do
        if o.cmd==20 and o.params[1]==20 and (o.id==14 or o.id==15) then attacks=attacks+1 end
    end
    eq(attacks,1,'one ECM assigned to exposed launcher')
    w.orders={};w.units[20].los=false;w.tick(6092)
    assert(w.has(0,14),'lost sight cancels the shutdown approach')
    w.orders={};w.units[20].los=true;w.units[20].stunned=true;w.tick(6182)
    assert(not w.has(20,14) and not w.has(20,15),'do not spend ECM on an already stunned factory')
    w.orders={};w.units[20].stunned=false;w.add(21,'icon_honeypot',2,700,500);w.tick(6272)
    assert(not w.has(20,14) and not w.has(20,15),'respect visible Honeypot interception')
end
-- Dedicated guards are recruited even if the existing air roster fills the
-- skirmish cap; the security complement remains finite and uses real menus.
do
    local w=world('antagon')
    w.add(20,'warheadfactory',1,2048,2048);w.units[20].queue={{id=-names.physicspayload.id}}
    w.add(21,'launcher',1,4096,2048);w.units[21].rules.launcher_payload_loaded=1
    w.units[21].rules.launcher_steps=7
    w.add(22,'antagonassembly',1,1000,1000)
    w.add(23,'propagandaserver',1);w.add(24,'propagandaserver',1)
    w.add(25,'operativepropagator',1);w.add(26,'operativepropagator',1)
    w.add(27,'air_copter_scoutlett',1);w.add(28,'civilianagent',1)
    for id=40,55 do w.add(id,'air_copter_antiarmor',1,1000,1000) end
    w.tick(6002)
    assert(w.has(-names.ground_walker_mg.id,22),'security recruitment starved by full skirmish roster')
end
-- Public graph links justify a raid even when the occupant has never been
-- visible. Parent links win equal-distance choices; expired/allied links do not.
for _,side in ipairs({'protagon','antagon'}) do
    for _,state in ipairs({'active','expired','allied','missing'}) do
        local w=world(side);w.metal=0;w.energy=0
        local op=side=='protagon' and 'operativeinvestigator' or 'operativepropagator'
        local enemy=side=='protagon' and 'antagonassembly' or 'protagonassembly'
        w.add(10,op,1,500,500)
        w.add(20,side..'safehouse',1,2000,2000);w.add(21,'propagandaserver',1,3000,3000)
        w.add(100,'house_asian1',0,600,500);w.add(101,'house_asian1',0,400,500)
        w.add(40,enemy,2,600,500);w.units[40].los=false;w.units[40].cloaked=true
        w.add(41,enemy,2,400,500);w.units[41].los=false;w.units[41].cloaked=true
        local original=w.client.Spring.GetUnitPosition
        w.client.Spring.GetUnitPosition=function(id)assert(id~=40 and id~=41,'graph must not query hidden occupants');return original(id)end
        w.client.GG.RevealedGraphSnapshot=state~='missing' and {{teamID=2,endFrame=state=='expired' and 1 or 9000,
            revealedUnits={
                [40]={defID=names[enemy].id,teamID=state=='allied' and 1 or 2,boolIsParent=true,pos={x=600,y=0,z=500}},
                [41]={defID=names[enemy].id,teamID=state=='allied' and 1 or 2,boolIsParent=false,pos={x=400,y=0,z=500}},
            }}} or {}
        w.tick(2)
        if state=='active' then
            eq(assert(w.has(20,10),'graph must trigger a raid').params[1],100,'prefer the revealed parent host')
            w.orders={};w.units[10].queue={};w.tick(92)
            assert(not w.has(20,10),'graph must respect the existing investigation reservation')
        else assert(not w.has(20,10),'unavailable graph must not disclose a hidden production site: '..state) end
    end
end
-- A graph-only building approach loses its raid priority at expiry; there is
-- no visual production evidence to extend it for another evidence lifetime.
do
    local w=world('protagon');w.metal=0;w.energy=0
    w.add(10,'operativeinvestigator',1,500,500)
    w.add(20,'protagonsafehouse',1,2000,2000);w.add(21,'propagandaserver',1,3000,3000)
    w.add(100,'house_asian1',0,900,500)
    w.client.GG.RevealedGraphSnapshot={{teamID=2,endFrame=90,revealedUnits={
        [40]={defID=names.antagonassembly.id,teamID=2,pos={x=900,y=0,z=500}}}}}
    w.tick(2);eq(assert(w.has(10,10),'approach graph-only building').params[1],900)
    w.units[10].x=800;w.orders={};w.tick(92)
    assert(not w.has(20,10),'expired graph must not leave persistent hidden production evidence')
end
-- A mobile graph contact is approached by position until actual LOS allows a
-- unit-targeted attack. Deleting the graph removes its interception priority.
do
    local w=world('protagon');w.metal=0;w.energy=0
    w.add(10,'operativeasset',1,500,500)
    w.add(20,'protagonsafehouse',1,2000,2000);w.add(21,'propagandaserver',1,3000,3000)
    w.add(40,'operativepropagator',2,900,500);w.units[40].los=false;w.units[40].cloaked=true
    w.client.GG.RevealedGraphSnapshot={{teamID=2,endFrame=9000,revealedUnits={
        [40]={defID=names.operativepropagator.id,teamID=2,pos={x=900,y=0,z=500}}}}}
    w.tick(2)
    eq(assert(w.has(10,10),'assassin must intercept a graph contact').params[1],900)
    assert(not w.has(20,10),'graph alone must not issue an attack on a hidden unit')
    w.units[10].x=800;w.units[40].los=true;w.units[40].cloaked=false;w.orders={};w.tick(92)
    eq(assert(w.has(20,10),'LOS must permit direct attack').params[1],40)
    w.units[40].los=false;w.units[40].cloaked=true;w.client.GG.RevealedGraphSnapshot={}
    w.orders={};w.units[10].queue={};w.tick(182)
    assert(not w.has(20,10),'removed contact must not remain a hidden attack target')
    for _,order in ipairs(w.orders) do
        assert(order.cmd~=10 or order.params[1]~=900,'removed graph must not keep issuing interception orders')
    end
end
-- A blockaded Antagon can recover from zero material through a money-only
-- border factory, then submit actual material batches through its build queue.
do
    local w=world('antagon');w.energy=0;w.metal=5000;w.rules.material_income_factor=0
    w.add(10,'operativepropagator',1,500,500)
    w.add(20,'antagonsafehouse',1,800,800)
    w.tick(2)
    local order=assert(w.has(-names.armsdealersmuggleroutpost.id,10),'AI must establish border supply at zero material')
    assert(math.min(order.params[1],order.params[3],8192-order.params[1],8192-order.params[3])<=384)
    local range=math.sqrt((order.params[1]-500)^2+(order.params[3]-500)^2)
    assert(range>=136 and range<=outpostReach,'border builder should stand clear and start without more walking')
    w.created(30,'armsdealersmuggleroutpost',10,order.params[1],order.params[3])
    w.orders={};w.tick(92)
    assert(w.has(-names.icon_smuggledmaterial.id,30),'AI must queue paid smuggler production')
end
-- An inaccessible border lane and a stalled builder must not lock supply.
do
    local w=world('antagon');w.energy=0;w.metal=5000;w.rules.material_income_factor=0.1
    w.height=function(x,z) return math.min(x,z,8192-x,8192-z)==192 and -20 or 10 end
    w.add(10,'operativepropagator',1,700,700)
    w.add(20,'antagonsafehouse',1,800,800)
    w.tick(2)
    local cmd=-names.armsdealersmuggleroutpost.id
    local first=assert(w.has(cmd,10)).params
    eq(math.min(first[1],first[3],8192-first[1],8192-first[3]),320)
    assert(table.concat(w.logs,' '):find('smuggling=ordered border',1,true))
    w.orders={};w.tick(1892);w.tick(1982)
    local retry=assert(w.has(cmd,10)).params
    assert(first[1]~=retry[1] or first[3]~=retry[3],'stalled site selected twice')
end
-- Long journeys remain valid. Oscillation near a site must time out even
-- when the builder moves more than 64 map units between every AI tick.
do
    local w=world('antagon');w.energy=0;w.metal=5000;w.rules.material_income_factor=0
    w.add(10,'operativepropagator',1,4096,4096)
    w.add(20,'antagonsafehouse',1,800,800)
    local cmd=-names.armsdealersmuggleroutpost.id
    w.tick(2)
    local first=assert(w.has(cmd,10)).params
    local dx,dz=(4096-first[1])/3904,(4096-first[3])/3904
    local function step(i,distance)
        w.units[10].x=first[1]+dx*distance
        w.units[10].z=first[3]+dz*distance
        w.tick(2+90*i)
    end
    w.orders={}
    for i=1,29 do step(i,3904-i*128) end
    assert(not w.has(0,10) and not w.has(cmd,10),'steady approach must keep original order beyond one minute')
    for i=30,36 do step(i,i%2==0 and 264 or 192) end
    assert(w.has(0,10),'pacing must not renew the arrival deadline')
    assert(table.concat(w.logs,' '):find('builder=10 distance=',1,true))
    local retry=assert(w.has(cmd,10),'retry from where the operative stopped').params
    assert(first[1]~=retry[1] or first[3]~=retry[3])
    assert((retry[1]-w.units[10].x)^2+(retry[3]-w.units[10].z)^2<=outpostReach^2)
end
-- Pacing far from the site also needs a deadline, independent of the
-- shorter arrival grace period. A later approach must still be possible.
do
    local w=world('antagon')
    w.add(10,'operativepropagator',1,500,500)
    w.add(100,'house_asian1',0,3000,500)
    w.add(101,'house_asian1',0,4000,500)
    w.tick(2)
    eq(assert(w.has(-names.antagonsafehouse.id,10)).params[1],3000)
    w.orders={}
    for i=1,23 do
        w.units[10].x=i%2==0 and 500 or 600
        w.tick(2+90*i)
    end
    assert(w.has(0,10),'walking away and back must not renew an old best distance')
    eq(assert(w.has(-names.antagonsafehouse.id,10)).params[1],4000)
end
print('PASS Prometheus real orders: both factions, construction/recruitment/morph, scouting/raids/retreat, fog, bounded logs, split pressure, rejection audit, wide codec, containment, launch security and revealed networks')

do
 for _,returnAmount in ipairs({100,2000}) do
  local w=world('protagon');w.energy=0;w.metal=5000;w.rules.material_buy_return=returnAmount
  w.add(10,'operativeinvestigator',1);w.add(20,'protagonsafehouse',1)
  w.tick(2)
  assert((w.has(-names.icon_buy_material.id,20)~=nil)==(returnAmount==2000),'AI must use favorable purchases only during mobilization')
 end
end
print('PASS: Protagon AI uses emergency material exchange without spending the infrastructure reserve')

do
 for _,id in ipairs(names.operativeinvestigator.buildOptions) do assert(id~=names.helion.id,'direct Helion construction still available') end
 local cfg=loadIn('luarules/configs/helion.lua',configEnv)
 local specs=loadIn('luarules/configs/side_morph_defs/Protagon.lua',configEnv)
 eq(specs.armybase[1].into,'helion');eq(specs.armybase[1].energy,3000)
 eq(cfg.chargeTime,90);eq(loadIn('luarules/configs/launcher_decoy.lua',configEnv).buildTime,60)
 local w=world('protagon');w.rules.material_income_factor=2
 w.add(10,'operativeinvestigator',1,500,500);w.add(20,'protagonsafehouse',1,800,800)
 w.add(22,'protagonsafehouse',1,1200,800)
 w.add(21,'propagandaserver',1,900,900);w.add(23,'propagandaserver',1,1400,900)
 w.add(24,'protagonassembly',1,1500,900)
 w.tick(2)
 local order=assert(w.has(1000+names.armybase.id),'AI should invest in the military-base prerequisite')
 assert(not w.has(-names.helion.id),'AI bypassed military-base morph')
 local base=order.id;w.created(base,'armybase',nil,800,800);w.orders={};w.tick(92)
 assert(w.has(1000+names.helion.id,base),'AI should morph its military base into Helion')
 w.created(base,'helion',nil,800,800);w.orders={};w.tick(182)
 assert(w.has(-names.icon_helionintercept.id,base),'AI should manufacture intercepts after morph')
 w.units[base].rules.helion_intercepts=3;w.units[base].queue={};w.orders={};w.tick(272)
 assert(not w.has(-names.icon_helionintercept.id,base),'full Helion must stop charging')
end
print('PASS: Protagon AI follows safehouse -> military base -> Helion, then stocks capped ninety-second intercepts')
-- No mobilization bonus or fog access. Two servers and one assembly can
-- support a first battery before the enemy publicly reveals its launcher.
local function airspaceWorld()
    local w=world('protagon')
    w.rules.material_income_factor=1
    w.add(10,'protagonsafehouse',1,512,512)
    w.add(11,'protagonsafehouse',1,3072,3072)
    w.add(12,'propagandaserver',1,2304,2560)
    w.add(13,'propagandaserver',1,2304,2048)
    w.add(14,'protagonassembly',1,2304,3072)
    w.add(30,'operativeinvestigator',1,3072,3000)
    w.add(31,'operativeinvestigator',1,2400,3072)
    w.add(40,'ground_walker_mg',1,3000,3072)
    w.add(41,'ground_truck_mg',1,3200,3072)
    w.add(90,'security_truck',2,640,512)
    return w
end
do
    local w=airspaceWorld()
    w.tick(7202)
    local base=1000+names.armybase.id
    assert(w.has(base,11) and not w.has(base,10),'use protected site over exposed hub during peace')
    w.orders={};w.tick(7292)
    assert(not w.has(base),'duplicate military base during long morph')
    local wall=assert(w.has(-names.brehmerwall.id),'begin perimeter during conversion')
    assert(wall.id==30 or wall.id==31)
    assert(not w.has(-names.checkpoint.id),'wait for real walls at Helion')
    for _,id in ipairs({40,41}) do
        assert(w.has(50,id) and w.has(50,id).params[1]==0,'missing dedicated Helion guard')
        assert(w.has(10,id) or w.has(0,id),'guard sent away on a raid')
    end
    w.created(11,'armybase',nil,3072,3072);w.orders={};w.tick(7382)
    assert(w.has(1000+names.helion.id,11),'upgrade before mobilization')
    w.created(11,'helion',nil,3072,3072);w.orders={};w.tick(7472)
    assert(w.has(-names.icon_helionintercept.id,11),'stock intercepts in peace')
    w.units[90].x=3130;w.units[90].z=3120;w.orders={};w.tick(7562)
    for _,id in ipairs({40,41}) do eq(assert(w.has(20,id),'guard must engage visible intruder').params[1],90) end
    w.server.gadget:UnitDestroyed(11,names.helion.id,1);w.units[11]=nil;w.orders={};w.tick(7652)
    for _,id in ipairs({40,41}) do eq(assert(w.has(50,id),'lost site must release guards').params[1],1) end
    eq(w.server.gadget.commandAudit[1].rejected,0)
end
do
    local w=airspaceWorld()
    w.units[11]=nil
    w.tick(7202)
    assert(not w.has(1000+names.armybase.id),'retain the final recruitment safehouse')
    local poor=airspaceWorld()
    poor.metal=9999;poor.tick(7202)
    assert(not poor.has(1000+names.armybase.id),'respect the real upgrade price')
    local lead=airspaceWorld()
    lead.add(81,'house_asian1',0,6000,6000);lead.add(82,'warheadfactory',2,6000,6000)
    lead.tick(3602)
    assert(lead.has(1000+names.armybase.id,11),'act early on a visible production lead')
end
print('PASS: proactive protected Helion, one morph, guard duty, first shot, site loss, early intel and economic gates')


print('PASS Prometheus real orders: both factions, construction/recruitment/morph, scouting/raids/retreat, fog, bounded logs, split pressure, rejection audit, wide codec')

-- Exercise the optional manager through the same authenticated packet bridge.
local function established(side)
    local w=world(side)
    w.add(10,side..'safehouse',1)
    w.add(11,'propagandaserver',1,1100,500)
    w.add(12,'propagandaserver',1,1600,500)
    w.add(13,side..'assembly',1,2100,500)
    w.units[10].queue={{id=-1}} -- ordinary recruiting has the first hub
    w.units[13].queue={{id=-1}}
    if side=='antagon' then
        w.add(14,'warheadfactory',1,2000,3000)
        w.add(15,'launcher',1,4000,3000)
        w.units[15].rules.launcher_payload_loaded=1
    end
    return w
end
local function opportunity(w)
    w.add(50,'house_vtol',0,600,500)
    w.add(81,'propagandaserver',2,1800,1200)
end
local function noOrder(w,id)
    for _,o in ipairs(w.orders) do
        assert(o.id~=id,'unexpected order '..o.cmd..' for '..id..' at '..o.frame)
    end
end
for _,side in ipairs({'protagon','antagon'}) do
    local factory=side=='protagon' and 'aicore' or 'hivemind'
    local w=established(side)
    opportunity(w)
    w.add(20,side..'safehouse',1,2600,500)
    local op=side=='protagon' and 'operativeinvestigator' or 'operativepropagator'
    for i=30,33 do w.add(i,op,1) end
    for i=34,36 do w.add(i,'operativeasset',1) end
    for i=37,38 do w.add(i,'air_copter_scoutlett',1) end
    for i=39,40 do w.add(i,'civilianagent',1) end
    for i=101,112 do w.add(i,'ground_walker_mg',1) end
    w.tick(5400)
    assert(w.has(1000+names[factory].id,20),'spare safehouse conversion '..side..' '..table.concat(w.logs,'/'))
    assert(not w.has(1000+names[factory].id,10),'keep recruiting hub')
    local r=established(side)
    opportunity(r)
    r.add(20,factory,1)
    r.tick(5400)
    assert(r.has(-names.icon_emc.id,20),'queue ECM '..side)
    r.created(21,'icon_emc',20)
    r.tick(5490)
    eq(assert(r.has(r.cmd.MANUALFIRE,21),'manual fire '..side).params[1],50)
    assert(not r.has(r.cmd.ATTACK,21),'marker is not an ordinary attacker')
    -- Simulate only the engine transfer, then check the AI issues an Impact.
    r.units[21]=nil
    r.units[50].team=1
    r.units[50].rules.vtol_hijacked=1
    r.add(51,'house_vtol',0,650,500)
    r.orders={}
    r.tick(5580)
    eq(assert(r.has(r.cmd.ATTACK,50),'control captured taxi').params[1],81)
    noOrder(r,20)
    r.units[50].rules.aircraft_crash_deadline=6000
    r.orders={}
    r.tick(5670)
    noOrder(r,50)
    r.units[50]=nil
    r.tick(5760)
    noOrder(r,20) -- don't buy another icon inside the cooldown
end
-- High starting funds or projects still under construction must not activate
-- even software received from an ally.
for _,case in ipairs({'early','debt','server','assembly','hub','money','material'}) do
    local w=established('protagon')
    opportunity(w)
    w.add(20,'aicore',1)
    w.add(21,'icon_emc',1)
    w.add(22,'icon_honeypot',1)
    w.add(90,'icon_emc',2,1200,500)
    if case=='debt' then w.rules.collateral_debt=100
    elseif case=='server' then w.units[12].built=.95
    elseif case=='assembly' then w.units[13].built=.95
    elseif case=='hub' then w.units[10].built=.95
    elseif case=='money' then w.metal=1999
    elseif case=='material' then w.energy=1999 end
    w.tick(case=='early' and 5399 or 5400)
    noOrder(w,20);noOrder(w,21);noOrder(w,22)
end
do
    local w=established('protagon')
    opportunity(w)
    w.add(20,'aicore',1)
    w.metal=3499;w.energy=3000
    w.tick(5400);noOrder(w,20)
    w.metal=3500;w.energy=2999
    w.tick(5490);noOrder(w,20)
    w.energy=3000
    w.tick(5580);assert(w.has(-names.icon_emc.id,20),'exact rebuild reserve is sufficient')
end
-- A visible Honeypot blocks the entire path, not only its destination.
do
    local w=established('protagon')
    opportunity(w)
    w.units[50].x=2400
    w.add(20,'aicore',1)
    w.add(21,'icon_emc',1)
    w.add(90,'icon_honeypot',2,1400,500)
    w.tick(5400)
    noOrder(w,21);assert(w.has(-names.icon_honeypot.id,20),'produce counter')
    w.created(22,'icon_honeypot',20)
    w.tick(5490)
    eq(assert(w.has(w.cmd.MOVE,22)).params[1],1400,'trade with the opposing trap')
    w.add(91,'icon_emc',2,1000,500)
    w.orders={}
    w.tick(5580)
    eq(assert(w.has(w.cmd.MOVE,22)).params[1],1000,'defend against incoming ECM first')
    w.units[90].los=false
    w.client.Spring.TestMoveOrder=function() return false end -- blocked rooftop below taxi
    w.units[50].vx=1
    w.tick(5670)
    local meet=assert(w.has(w.cmd.MOVE,21))
    assert(meet.params[1]>2400,'lead moving taxi using observed velocity')
    w.units[90].los=true
    w.tick(5760);assert(w.has(w.cmd.STOP,21),'break unsafe route')
    w.units[12]=nil;w.units[90]=nil;w.units[91].x=2100
    w.orders={}
    w.tick(5850);noOrder(w,21);noOrder(w,22)
end
for _,case in ipairs({'fog','cargo','nonneutral','stunned','crash','allied','hiddenTarget','transportedTarget'}) do
    local w=established('protagon')
    opportunity(w);w.add(21,'icon_emc',1)
    local u=w.units[50]
    if case=='fog' then
        u.los=false
        local get=w.client.Spring.GetUnitPosition
        w.client.Spring.GetUnitPosition=function(id)
            assert(id~=50,'no hidden taxi position reads')
            return get(id)
        end
    elseif case=='cargo' then u.cargo={99}
    elseif case=='nonneutral' then u.hostile=true
    elseif case=='stunned' then u.stunned=true
    elseif case=='crash' then u.rules.aircraft_crash_deadline=6000
    elseif case=='allied' then u.team=1
    elseif case=='hiddenTarget' then w.units[81].los=false
    elseif case=='transportedTarget' then w.units[81].carrier=5 end
    w.tick(5400);noOrder(w,21)
end
do
    local w=established('protagon')
    w.add(30,'ground_truck_rocket',1)
    w.add(31,'ground_walker_mg',1)
    w.add(90,'icon_honeypot',2,550,500)
    w.add(91,'house_vtol',2,750,500)
    w.units[91].rules.vtol_hijacked=1
    w.tick(5400)
    eq(assert(w.has(w.cmd.ATTACK,30)).params[1],91,'intercept a hostile captured taxi')
    for _,o in ipairs(w.orders) do
        assert(o.cmd~=w.cmd.ATTACK or o.params[1]~=90,'do not shoot the immune trap')
    end
end
-- Expansion must preserve the current hub, its replacement and the morph cost.
do
    local w=established('protagon')
    w.add(20,'operativeinvestigator',1)
    w.add(100,'house_asian1',0,800,500)
    w.add(90,'icon_emc',2,1300,500)
    w.metal=8999;w.energy=6500
    w.tick(5400)
    assert(not w.has(-names.protagonsafehouse.id),'do not commit to unaffordable technology')
    w.metal=9000;w.tick(5490)
    assert(w.has(-names.protagonsafehouse.id,20),'create spare hub')
    assert(not w.has(1000+names.aicore.id,10),'never convert last hub')
    w.orders={};w.tick(5580)
    assert(not w.has(-names.protagonsafehouse.id),'no duplicate hub')
end
-- Wait for economic and defensive priorities, including an actual nearby raid.
for _,case in ipairs({'higherUpgrade','raid','noOpportunity','neutralGuard'}) do
    local w=established('protagon')
    w.add(20,'aicore',1)
    w.add(90,'icon_emc',2,1300,500)
    if case=='raid' then w.add(91,'air_copter_mg',2,650,500)
    elseif case=='noOpportunity' then w.units[90].los=false
    elseif case=='neutralGuard' then
        w.add(91,'security_truck',0,650,500)
        w.units[91].rules.objective_security_site=1
    end
    w.tick(case=='higherUpgrade' and 10800 or 5400)
    if case=='neutralGuard' then
        assert(w.has(-names.icon_honeypot.id,20),'objective guards are not a raid')
    else noOrder(w,20) end
end
do
    local w=established('protagon')
    w.add(21,'icon_honeypot',1)
    w.add(90,'icon_emc',2,1300,500)
    w.client.Spring.TestMoveOrder=function(_,x,_,z) return x~=1300 or z~=500 end
    w.tick(5400)
    local p=assert(w.has(w.cmd.MOVE,21)).params
    local d=(p[1]-1300)^2+(p[3]-500)^2
    assert(d>0 and d<160^2,'walk to reachable point within contact range')
end
-- Keep a chosen target while it is visible. A new, closer contact does
-- not turn the taxi around, but losing the current contact can redirect it.
do
    local w=established('protagon')
    w.add(50,'house_vtol',1)
    w.units[50].rules.vtol_hijacked=1
    w.add(81,'propagandaserver',2,1800,1200)
    w.tick(5400)
    eq(assert(w.has(w.cmd.ATTACK,50)).params[1],81)
    w.add(82,'protagonassembly',2,800,500)
    w.units[50].queue={}
    w.orders={};w.tick(5760)
    eq(assert(w.has(w.cmd.ATTACK,50)).params[1],81,'stable approach')
    w.units[81].los=false
    w.orders={};w.tick(5850)
    eq(assert(w.has(w.cmd.ATTACK,50)).params[1],82,'retarget after LOS loss')
end
print('PASS Prometheus EW: established economy, reserves, both factions, Manual Fire and impact, loss of a server, LOS, interception and counterplay')

-- Real terrain -> expansion choice -> authenticated construction order, both
-- factions. Mature geography is injected, not a mocked placement decision.
for _,side in ipairs({'protagon','antagon'}) do
    for _,scenario in ipairs({'fresh','concentrated','enemyStart','parallel'}) do
        local w=world(side)
        w.client.Game.mapSizeX=3072;w.client.Game.mapSizeZ=2560
        w.height=function(x,z)
            local c,r=math.floor(x/64)+1,math.floor(z/64)+1
            local land=(c>=2 and c<=18 and r>=2 and r<=31)
                or (c>=26 and c<=45 and r>=2 and r<=31)
                or (c>=19 and c<=25 and ((r>=10 and r<=11) or (r>=23 and r<=24)))
            return land and 10 or -10
        end
        w.client.Spring.GetTeamStartPosition=function(t)
            if t==1 then return 1120,0,672 end
            if t==2 and scenario=='enemyStart' then return 1696,0,672 end
            return -1,0,-1
        end
        local policy=w.client.VFS.Include('luarules/configs/prometheus/expansion.lua')
        local terrain=w.client.VFS.Include('luarules/gadgets/prometheus/expansion_terrain.lua')(policy)
        for _=1,1000 do if terrain.ready then break end;terrain.Update() end
        assert(terrain.ready)
        w.client.gadget.expansionTerrain=terrain
        w.add(10,side=='protagon' and 'operativeinvestigator' or 'operativepropagator',1,1120,672)
        if scenario=='parallel' then
            w.add(11,side=='protagon' and 'operativeinvestigator' or 'operativepropagator',1,1120,672)
        end
        w.add(100,'house_asian1',0,1056,672)
        w.add(101,'house_asian1',0,1696,672)
        w.add(102,'house_asian1',0,1824,672)
        w.add(103,'house_asian1',0,1824,800)
        w.add(104,'house_asian1',0,1952,800)
        if scenario=='concentrated' then
            w.add(20,'propagandaserver',1,2100,1100)
            w.add(21,'propagandaserver',1,2400,1100)
        end
        w.tick(2)
        local order=assert(w.has(-names[side..'safehouse'].id,10),'geographic placement must dispatch construction')
        eq(order.params[1],(scenario=='fresh' or scenario=='parallel') and 1696 or 1056,side..' expansion '..scenario)
        if scenario=='parallel' then
            w.tick(92) -- one construction dispatch per economy pass
            eq(assert(w.has(-names[side..'safehouse'].id,11)).params[1],1056,
                'parallel builders must account for the first reserved island investment')
        end
        eq(w.server.gadget.commandAudit[1].rejected,0,'accepted expansion order')
    end
end
print('PASS Prometheus geographic construction orders: both factions prefer usable islands, diversify investment and avoid enemy starts')

-- A wealthy undefeated team must actually request a second assembly through
-- the real bridge, ahead of another income building once capacity grows.
for _,scenario in ipairs({'wealthy','debt','lowMaterials'}) do
    local w=established('protagon')
    w.metal=39500;w.energy=18500
    w.add(14,'propagandaserver',1,2600,500)
    w.add(20,'protagonsafehouse',1,3100,500)
    w.units[20].queue={{id=-1}}
    if scenario=='debt' then w.rules.collateral_debt=10000 end
    if scenario=='lowMaterials' then w.energy=7000 end
    w.tick(5402)
    assert(not w.has(1000+names.protagonassembly.id),'do not expand on a one-tick stockpile')
    w.tick(6302)
    w.units[20].queue={};w.orders={};w.tick(6392)
    local order=w.has(1000+names.protagonassembly.id,20)
    assert((order~=nil)==(scenario=='wealthy'),'second assembly eligibility: '..scenario)
    if scenario=='wealthy' then
        local report=table.concat(w.logs,'\n')
        assert(report:find('production_tier=3',1,true) and report:find('assembly_limit=2',1,true))
        assert(report:find('response_tier=0 opponent_victories=0',1,true),'growth must not require defeats')
        assert(not w.has(1000+names.propagandaserver.id,20),'production bottleneck takes priority over another income server')
    end
    eq(w.server.gadget.commandAudit[1].rejected,0,'growth orders must pass the real command bridge')
end
print('PASS: funded undefeated AI expands real assembly production; debt and low materials block growth; diagnostic ceilings and income priority verified')

do
 local function offers(builder,product)
    for _,id in ipairs(names[builder].buildOptions) do if id==names[product].id then return true end end
 end
 assert(offers('operativeinvestigator','spycam') and offers('operativepropagator','spycam'))
 assert(offers('operativepropagator','icon_field_material') and not offers('operativeinvestigator','icon_field_material'))
 local w=world('antagon');w.energy=3000;w.metal=73000;w.rules.material_income_factor=.1
 w.add(10,'operativepropagator',1,2200,2100)
 w.add(11,'house_asian1',0,2300,2100)
 w.add(12,'armsdealersmuggleroutpost',1,100,500)
 w.add(13,'warheadfactory',1,1000,1000)
 w.add(14,'launcher',1,6800,3000)
 w.add(15,'propagandaserver',1);w.add(16,'propagandaserver',1)
 w.add(17,'antagonsafehouse',1);w.add(18,'antagonsafehouse',1)
 w.tick(6002)
 assert(w.has(-names.icon_field_material.id,10),'Propagator should supplement blocked supply')
 assert(not w.has(-names.truck_western0.id),'do not buy a second truck while waiting for an unfunded payload')
 w.orders={};w.tick(6092)
 assert(w.has(-names.icon_smuggledmaterial.id,12),'outpost stopped below the warhead budget')
 assert(not w.has(-names.icon_field_material.id,10),'do not duplicate active purchase')
 print('PASS: Argus menus, field delivery and continued outpost funding')
end

do
 local w=world('protagon')
 w.add(20,'armybase',1,800,800);w.tick(2)
 assert(w.has(1000+names.helion.id,20))
 w.add(21,'protagon_morph_armybase_helion',1,800,800,.45)
 w.units[20].product=21
 w.orders={};w.tick(4502);w.tick(4592)
 assert(not w.has(0,20),'do not cancel a progressing Helion when resources run low')
 w.tick(6392)
 assert(w.has(0,20),'a truly stalled upgrade must still time out')
end
do
 local w=world('antagon')
 w.add(20,'launcher',1,4096,2048)
 w.add(32,'truck_western0',1,3000,2048)
 w.add(33,'physicspayload',1,3000,2048);w.units[33].carrier=32
 -- The first candidate is blocked. A retry should skip the approach
 -- actually attempted, not repeat it after skipping the blocked one.
 w.client.Spring.TestMoveOrder=function(_,x,_,z) return z~=2048 end
 w.tick(6002)
 local first=assert(w.has(10,32))
 w.orders={}
 for i=1,11 do
    w.units[32].z=2048+(i%2)*100
    w.tick(6002+i*90)
 end
 assert(w.has(0,32),'sideways movement must not reset a stalled delivery')
 local new=assert(w.has(10,32))
 assert(new.params[1]~=first.params[1] or new.params[3]~=first.params[3],'try a different approach')
 print('PASS: upgrade deadlines and stalled courier recovery')
end

do
 local w=world('antagon')
 w.add(20,'launcher',1,4096,2048)
 w.add(32,'truck_western0',1,3000,2048)
 w.add(33,'physicspayload',1,3000,2048)
 w.add(34,'truck_western0',2,3000,2048)
 w.units[33].carrier=34
 w.tick(6002);w.tick(6992)
 assert(not w.has(0,32) and not w.has(75,32) and not w.has(10,32),'leave idle truck alone while payload is on a foreign carrier')
 assert(not w.has(10,34),'never command a foreign carrier')
end
