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
    e.lowerkeys=lower
    e.VFS={Include=function(path) return loadIn(path,e) end}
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
        'units/antagon/OperativePropagator.lua','units/protagon/operativeInvestigator.lua',
        'units/antagon/antagonSafehouse.lua','units/protagon/protagonSafehouse.lua',
        'units/shared/house_expansions/propagandaserver.lua','units/shared/house_expansions/Assembly.lua',
        'units/shared/house_expansions/hivemind.lua','units/neutral/house_vtol.lua',
        'units/shared/human/OperativeAsset.lua','units/shared/human/CivilianAgent.lua',
        'units/shared/chasis/air/copter/air_copter_scoutlett.lua',
        'units/shared/chasis/ground/walker/ground_walker_mg.lua',
        'units/shared/chasis/ground/walker/ground_walker_grenade.lua',
        'units/shared/chasis/ground/walker/ground_walker_flame.lua',
        'units/shared/chasis/air/copter/air_copter_antiarmor.lua',
        'units/shared/chasis/air/copter/air_copter_mg.lua',
        'units/shared/chasis/ground/turret/groundturret.lua',
        'units/shared/chasis/ground/wheels/Truck.lua','units/shared/abstracts/Icons.lua',
    }
    local raw={}
    for _,path in ipairs(paths) do for name,def in pairs(loadIn(path,e)) do raw[name]=def end end
    -- Engine-normalized subset; IDs are test-local. No strategic manager mocks.
    local names={};for name in pairs(raw) do names[#names+1]=name end;table.sort(names)
    local defs,byName={},{}
    for _,name in ipairs(names) do
        local r=raw[name];local id=#defs+1
        local d={id=id,name=name,metalCost=r.buildcostmetal or 0,energyCost=r.buildcostenergy or 0,
            speed=(r.maxvelocity or 0)*30,isFactory=r.yardmap~=nil and (r.maxvelocity or 0)==0 and (r.workertime or 0)>0,
            canFly=r.canfly,canCloak=r.cancloak,customParams=r.customparams or {},weapons=r.weapons or {},buildOptions={}}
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
        local safe=side:lower()..'safehouse'
        for _,spec in ipairs(specs[safe]) do
            stub(spec.into)
            local fake=side:lower()..'_morph_'..safe..'_'..spec.into
            stub(fake,0.3);byName[fake].customParams.isupgrade=true
            raw[safe].buildoptions[#raw[safe].buildoptions+1]=fake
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
local defs,names=definitions()
local function world(side)
    local w={frame=0,units={},orders={},logs={},packets={},metal=30000,energy=30000,rules={},fail=false,menus=true,buildable=true}
    local function add(id,name,t,x,z,built)
        local def=assert(names[name],name)
        w.units[id]={def=def.id,team=t,x=x or 500,z=z or 500,hp=100,maxHP=100,built=built or 1,queue={},rules={},los=true}
    end
    w.add=add;w.side=side
    local spring={GetModOptions=function() return {craig_difficulty='3'} end,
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
        GetUnitHealth=function(id) local u=w.units[id];if u then return u.hp,u.maxHP,0,0,u.built end end,
        GetUnitPosition=function(id) local u=w.units[id];if u then return u.x,0,u.z end end,
        GetUnitRulesParam=function(id,k) return w.units[id] and w.units[id].rules[k] end,
        GetUnitIsCloaked=function(id) return w.units[id] and w.units[id].cloaked or false end,
        GetUnitLosState=function(id) return {los=w.units[id] and w.units[id].los} end,
        GetUnitTransporter=function(id) return w.units[id].carrier end,
        GetUnitIsTransporting=function(id) return w.units[id].cargo end,
        GetUnitNeutral=function(id) return w.units[id].team==0 and not w.units[id].hostile end,
        GetUnitIsStunned=function(id) return w.units[id].stunned end,
        GetUnitVelocity=function(id)
            local u=w.units[id];assert(u.los,'read hidden flight')
            return u.vx or 0,0,u.vz or 0
        end,
        GetTeamStartPosition=function() return 500,0,500 end,
        GetGroundHeight=function() return 0 end,
        GetTeamResources=function(t,r) return r=='metal' and w.metal or w.energy,40000,0,20 end,
        AreTeamsAllied=function(a,b) return a==b end,
        TestBuildOrder=function() return w.buildable and 2 or 0 end,
        TestMoveOrder=function() return true end,
        GetUnitCommands=function(id,n) local q=w.units[id] and w.units[id].queue or {};return n==0 and #q or q end,
        GetFactoryCommands=function(id,n) local q=w.units[id] and w.units[id].queue or {};return n==0 and #q or q end,
        GetUnitCmdDescs=function(id)
            local r={}
            if w.menus and defs[w.units[id].def].name==side..'safehouse' then
                for _,target in ipairs({'propagandaserver',side..'assembly',side=='antagon' and 'hivemind' or 'aicore'}) do
                    r[#r+1]={id=1000+names[target].id,texture='#'..names[target].id}
                end
            end
            return r
        end,
        Echo=function(...) w.logs[#w.logs+1]=table.concat({...},' ') end,
        Log=function(_,_,msg) w.logs[#w.logs+1]=msg end,
    }
    local cmd={MANUALFIRE=105,STOP=0,MOVE=10,ATTACK=20,FIGHT=16,FIRE_STATE=45,CLOAK=95,OPT_ALT=128,OPT_CTRL=64,OPT_SHIFT=32,OPT_RIGHT=16}
    local client,server
    local function realm(synced)
        local e=setmetatable({}, {__index=_G});e._G=e;e.gadget={};e.CMD=cmd;e.Spring={}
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
        elseif c~=45 then u.queue={{id=c,params=p}} end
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
    w.add(10,'operativeinvestigator',1,600,500)
    w.add(20,'protagonsafehouse',1,350,500);w.add(21,'propagandaserver',1,1100,500)
    for i=1,5 do w.add(100+i,'house_asian1',0,1000+i*500,2000) end
    w.add(30,'air_copter_scoutlett',1,500,500)
    w.add(40,'antagonsafehouse',2,700,500)
    w.add(41,'propagandaserver',2,700,800);w.units[41].los=false
    -- Raids now target the civilian host inferred from an observed producer.
    w.add(140,'house_asian1',0,700,500);w.add(141,'house_asian1',0,700,800)
    w.tick(2)
    assert(w.has(10,30),'scout moves')
    local raid=assert(w.has(20,10),'operative starts exposed-network raid')
    eq(raid.params[1],140,'raid must target the exposed civilian host')
    for _,o in ipairs(w.orders) do assert(o.cmd~=20 or (o.params[1]~=41 and o.params[1]~=141),'no hidden target') end
    w.units[10].hp=20;w.tick(92)
    assert(w.has(10,10),'wounded operative retreats')
    eq(w.units[10].cloaked,true,'retreat cloaks')
end
-- No economy orders without money; diagnostics distinguish legitimate waiting.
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
-- An unavailable morph menu waits explicitly rather than issuing -destination.
do
    local w=world('protagon');w.metal=2000;w.energy=2000;w.menus=false
    w.add(20,'protagonsafehouse',1,500,500);w.add(21,'protagonsafehouse',1,1100,500)
    w.tick(2)
    assert(table.concat(w.logs,'\n'):find('waiting: morph menu'),'missing morph diagnosed')
    assert(not w.has(-names.propagandaserver.id),'cannot build an upgrade as an ordinary unit')
end
-- Public objective semantics: attack hostile live sites / restore own destroyed
-- sites, and protect friendly live objectives. No parsing localized tooltips.
do
    local w=world('protagon');w.metal=0;w.energy=0
    w.add(20,'protagonsafehouse',1,500,500);w.add(30,'ground_walker_mg',1,700,500)
    w.add(100,'objective_powerplant',0,900,500)
    w.units[100].rules={objective_protagon=1,objective_destroyed=0,objective_income=5}
    w.tick(2);assert(not w.has(20),'friendly objective untouched')
    -- The public beneficiary flips on destruction. Restore by proximity.
    w.units[100].rules={objective_protagon=0,objective_destroyed=1,objective_restore_radius=220}
    w.tick(92)
    local approach=w.orders[#w.orders]
    eq(approach.cmd,w.cmd.MOVE,'approach destroyed objective')
    assert((approach.params[1]-900)^2+(approach.params[3]-500)^2<220^2,'restore inside radius')
    w.units[30].x,w.units[30].z,w.units[30].queue=approach.params[1],approach.params[3],{}
    w.tick(182);assert(w.has(w.cmd.STOP,30),'hold for restoration')
    assert(not w.has(w.cmd.ATTACK),'never fire on a destroyed marker')
    w.units[100].rules={objective_protagon=0,objective_destroyed=0,objective_income=5}
    w.tick(272)
    local attack=assert(w.has(20,30));eq(attack.params[1],100)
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
-- Air-defence vehicles never receive ineffective ground attack orders.
do
    local w=world('protagon');w.metal=0;w.energy=0
    w.add(30,'ground_truck_rocket',1,500,500);w.add(80,'propagandaserver',2,650,500)
    w.tick(2);assert(not w.has(20,30),'AA truck cannot attack ground')
    w.add(81,'air_copter_mg',2,650,500);w.tick(92)
    local attack=assert(w.has(20,30));eq(attack.params[1],81)
end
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
