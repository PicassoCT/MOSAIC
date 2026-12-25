local create=dofile('luarules/gadgets/include/refugee_evacuation.lua').New
local units,orders,income,rules={}, {}, {}, {}
local teams={[0]='gaia',[1]='protagon',[2]='antagon',[3]='Protagon',[4]='random'}
local frame=0
local function unit(id,def,team,x,z,extra)
    local u={def=def,team=team,x=x,z=z,built=1,active=true,cargo={}}
    for k,v in pairs(extra or {}) do u[k]=v end
    units[id]=u;return u
end
local S={GetGaiaTeamID=function() return 0 end,ValidUnitID=function(id) return units[id]~=nil end,
    GetUnitIsDead=function(id) return not units[id] or units[id].dead end,
    GetUnitTeam=function(id) return units[id].team end,GetUnitDefID=function(id) return units[id].def end,
    GetUnitHealth=function(id) return 100,100,0,0,units[id].built end,
    GetUnitIsActive=function(id) return units[id].active end,
    GetUnitPosition=function(id) local u=units[id];return u.x,0,u.z end,
    GetUnitTransporter=function(id) return units[id].parent end,
    GetUnitIsTransporting=function(id) return units[id].cargo end,
    GetTeamInfo=function(id) return id,0,false,false,teams[id] end,
    GetTeamUnitsByDefs=function() return {} end,
    GetTeamRulesParam=function(id,key) if id==4 and key=='startUnit' then return 7 end;return (rules[id] or {})[key] end,
    SetTeamRulesParam=function(id,key,value) rules[id]=rules[id] or {};rules[id][key]=value end,
    SetUnitRulesParam=function(id,key,value) units[id][key]=value end,
    GetUnitTooltip=function(id) return units[id].tooltip or 'Checkpoint' end,
    SetUnitTooltip=function(id,value) units[id].tooltip=value end,
    AddTeamResource=function(id,res,amount) assert(res=='metal');income[id]=(income[id] or 0)+amount end,
    GiveOrderToUnit=function(id,cmd,p) orders[id]={cmd=cmd,p=p} end,
    DestroyUnit=function(id,selfd,reclaimed) assert(not selfd and reclaimed);units[id].dead=true end}
local G={GlobalGameState='normal',DisguiseCivilianFor={}}
local sourceFile=assert(io.open('scripts/lib_mosaic.lua'));local configSource=sourceFile:read('*a');sourceFile:close()
local configEnv=setmetatable({MOSAIC_CONFIG_ONLY=true,GG={unitFactor=1},GameVersion='test',
    getInstanceCultureOrDefaultToo=function() return 'international' end},{__index=_G})
local helper=assert(loadstring(configSource));setfenv(helper,configEnv)
configEnv.getCityRuinConfig=helper().getCityRuinConfig
local first=assert(configSource:find('function getGameConfig()',1,true))
local last=assert(configSource:find('   function getAllCultures',first,true))
local config=assert(loadstring(configSource:sub(first,last-1)));setfenv(config,configEnv);config()
local policy=configEnv.getGameConfig().civilians.anarchy.evacuation
local names={checkpoint={id=1},truckpayloadrefugee={id=4},civilianloot={id=5},operativeinvestigator={id=7}}
local api=create(S,G,{mapSizeX=4000,mapSizeZ=4000},{},names,{MOVE=10},policy,{[2]=true},{[3]=true})
unit(10,1,1,120,1000);api.Track(10,1)
unit(20,2,0,140,1000)
assert(not api.IsExit(10) and not api.Route(20,0) and not api.TryEscape(20))
for _,phase in ipairs({'launchleak','postlaunch'}) do
    G.GlobalGameState=phase
    assert(api.InExitLane(20) and not api.IsExit(10) and not api.TryEscape(20))
    units[10].active=false
    assert(not api.InExitLane(20))
    units[10].active=true
end
G.GlobalGameState='anarchy'
assert(api.IsExit(10));api.Frame(30);assert(units[10].evacuation_exit_active==1)
assert(units[10].tooltip:find('Evacuation exit',1,true))
assert(api.Route(20,30) and units[20].dead and income[1]==25)
assert(not api.TryEscape(20) and not api.Route(20,60) and income[1]==25,'duplicate payout')
assert(rules[1].evacuated_civilians==1)
-- Protection is a small zone, never granted by a route assignment.
unit(21,2,0,1000,1000);assert(api.Route(21,60));assert(orders[21].p[1]==120)
assert(not api.IsProtected(21));units[21].x=240;assert(api.IsProtected(21))
assert(not api.TryEscape(21),'protected approach radius was treated as arrival')
units[21].x=210;assert(api.TryEscape(21) and income[1]==50)
-- Completion, toggle, border distance, ownership and fallback faction rules.
for _,change in ipairs({{built=.9},{active=false},{team=2},{x=500},{x=-10}}) do
    local old={}
    for k,v in pairs(change) do old[k]=units[10][k];units[10][k]=v end
    assert(not api.IsExit(10))
    for k,v in pairs(old) do units[10][k]=v end
end
units[10].team=4;assert(api.IsExit(10));units[10].team=1
unit(22,2,0,120,1000);G.DisguiseCivilianFor[22]=999
assert(not api.Route(22,60) and not api.IsProtected(22) and not units[22].dead)
unit(23,2,2,120,1000);assert(not api.Route(23,60))
-- Driver + five represented refugees + two real passengers; cargo/people
-- disappear once as one convoy and cannot be scored again independently.
unit(30,3,0,120,1000,{cargo={31}})
unit(31,4,0,120,1000,{parent=30,cargo={32,33,34}})
unit(32,2,0,120,1000,{parent=31});unit(33,2,0,120,1000,{parent=31})
unit(34,5,0,120,1000,{parent=31})
assert(api.Route(30,90) and income[1]==250 and rules[1].evacuated_civilians==10)
for id=30,34 do assert(units[id].dead and not api.TryEscape(id)) end
unit(40,3,0,120,1000,{cargo={41}});unit(41,99,0,120,1000,{parent=40})
assert(api.Register(40) and not api.TryEscape(40) and not units[40].dead and not units[41].dead,
    'military cargo was erased for evacuation income')
assert(not api.IsProtected(40) and not api.Route(40,100),'military cargo gained protected evacuation status')
-- Captured/lost exits retarget arrivals and pay only the current Protagon owner.
unit(11,1,3,200,1300);api.Track(11,1)
unit(50,2,0,400,1200);assert(api.Route(50,120))
units[11].team=2;units[10].dead=true
assert(not api.Route(50,240) and not units[50].dead,'civilian vanished without an exit')
units[11].team=3;units[50].x=200;units[50].z=1300
assert(api.Route(50,360) and income[3]==25)
G.GlobalGameState='pacification';api.Frame(390)
assert(not api.IsExit(11) and units[11].evacuation_exit_active==0)
print('PASS: anarchy-only exits, spatial protection, checkpoint eligibility, ownership, conserved passenger payouts, disguise/cargo exclusion, closures and retargeting')

-- Real adapter: only the exit guards lose the ability to hurt the protected
-- zone; player attacks and military fire elsewhere retain normal damage.
local adapter={}
local env=setmetatable({gadget=adapter,gadgetHandler={IsSyncedCode=function() return true end},
    GG=G,Game={mapSizeX=4000,mapSizeZ=4000},Spring=S,UnitDefs={},UnitDefNames=names,CMD={MOVE=10},
    getGameConfig=function() return {civilians={anarchy={evacuation=policy}}} end,
    getCultureUnitModelTypes=function(_,kind) return kind=='civilian' and {[2]=true} or {[3]=true} end,
    VFS={Include=function(path) if path:find('include/refugee_evacuation',1,true) then return {New=create} end end}},{__index=_G})
S.GetAllUnits=function() return {11,50,51} end
unit(51,2,0,210,1300)
local f=assert(loadfile('luarules/gadgets/game_refugee_evacuation.lua'));setfenv(f,env);f();adapter:Initialize()
G.GlobalGameState='anarchy';G.RefugeeExitGuards={IsGuard=function(id) return id==90 end}
assert(adapter:UnitPreDamaged(51,2,0,100,false,1,1,90)==0)
assert(adapter:UnitPreDamaged(11,1,3,100,false,1,1,90)==0)
assert(adapter:UnitPreDamaged(51,2,0,100,false,1,1,91)==100)
units[51].x=600;assert(adapter:UnitPreDamaged(51,2,0,100,false,1,1,90)==100)
adapter:Shutdown();assert(not G.RefugeeEvacuation)
print('PASS: protected checkpoint and civilians resist guard fire only; other attackers and unsafe exits remain dangerous')

-- Real civilian anarchy dispatch retains armed/protesting variation while
-- allowing peaceful bystanders to choose evacuation over marching in riots.
local f=assert(io.open('scripts/civilianscript.lua'));local scriptSource=f:read('*a');f:close()
local branch=assert(scriptSource:match('(%[GameConfig%.game%.states%.anarchy%] = function.-)%s*%[GameConfig%.game%.states%.postLaunch%]'))
local routes,tactics=0,0
local body={boolArmed=false,boolProtest=false}
local env=setmetatable({unitID=51,GameConfig={game={states={anarchy='anarchy'}}},bodyConfig=body,
    Spring={GetGameFrame=function() return 100 end},Sleep=function() end,
    tacticalAnarchy=function() tactics=tactics+1 end,
    GG={RefugeeEvacuation={Route=function() routes=routes+1;return true end}}},{__index=_G})
local f=assert(loadstring('return {'..branch..'}'));setfenv(f,env);local act=f().anarchy
act('anarchy','anarchy');assert(routes==1 and tactics==0)
body.boolArmed=true;act('anarchy','anarchy');assert(routes==1 and tactics==1)
body.boolArmed=false;body.boolProtest=true;act('anarchy','anarchy');assert(routes==1 and tactics==2)
body.boolProtest=false;env.GG.RefugeeEvacuation.Route=function() return false end
act('anarchy','anarchy');assert(tactics==3,'absent exits erased ordinary anarchy behavior')
print('PASS: peaceful civilian evacuation coexists with armed/protesting anarchy and missing exits')

-- Change phase while the warning callback is asleep. Entry must still run once.
do
    local states={normal='normal',launchLeak='launchleak',anarchy='anarchy',pacification='pacification'}
    local calls,ends={},0
    local world={GlobalGameState=states.launchLeak}
    local e=setmetatable({unitID=51,GG=world,SetSignalMask=function()end,
        Spring={GetGameFrame=function()return 100 end},Sleep=coroutine.yield,
        GameConfig={game={states=states},civilians={anarchy={coupleSpawnIntervalSeconds=30},
            demonstrations={marchRadius=30},activityStates={ended='ENDED'}}},
        setCivilianUnitInternalStateMode=function()ends=ends+1 end,
        normalBehavourStateMachine={}},{__index=_G})
    for _,phase in pairs(states) do
        e.normalBehavourStateMachine[phase]=function(old,current)
            assert(phase==current)
            calls[#calls+1]=old..'>'..current
            if phase==states.launchLeak then coroutine.yield() end
        end
    end
    local function run(name)
        local fn=assert(loadstring(assert(scriptSource:match('(function '..name..'%(%).-\nend)'))))
        setfenv(fn,e);fn()
    end
    run('anarchyBehaviour')
    local job=coroutine.create(e.anarchyBehaviour)
    local function step(phase)
        world.GlobalGameState=phase
        local ok,err=coroutine.resume(job);assert(ok,err)
    end
    step('launchleak');step('anarchy');step('anarchy');step('anarchy');step('pacification');step('normal')
    assert(table.concat(calls,',')=='normal>launchleak,launchleak>anarchy,anarchy>anarchy,anarchy>pacification')
    assert(ends==1 and e.oldBehaviourState=='normal')
    run('tacticalAnarchy')
    local dest={x=5,y=0,z=100}
    e.Game={mapSizeX=100,mapSizeZ=100};e.bodyConfig={};e.Sleep=function()end
    e.sharedComputationResult=function()return {dest} end
    e.spGetUnitPosition=function()return 10,0,20 end
    e.distance=function()return 1 end
    local moves=0
    e.Command=function(id,cmd,p)
        assert(id==51 and cmd=='go' and p~=dest and p.x>=0 and p.x<=100 and p.z>=0 and p.z<=100)
        moves=moves+1
    end
    e.tacticalAnarchy()
    e.sharedComputationResult=function()return {}end
    e.tacticalAnarchy()
    assert(moves==2 and dest.x==5 and dest.z==100)
    print('PASS: live crisis phase changes, shared destinations and empty cluster recovery')
end

-- Protected arrivals must not also trigger the checkpoint's ordinary fee.
local protected,funding,fees=true,0,0
VFS={Include=dofile}
S.GetGameFrame=function() return 100 end
local env=setmetatable({unitID=11,script={},Spring=S,UnitDefs={},UnitDefNames=names,
    VFS={Include=dofile},Cultures={international='international'},
    getCultureUnitModelTypes=function() return {[3]=true} end,
    GG={DisguiseCivilianFor={},RefugeeEvacuation={IsExit=function() return protected end,
        IsProtected=function() return protected end}},include=function() end,
    getGameConfig=configEnv.getGameConfig,getCivilianTypeTable=function() return {[2]=true} end,
    getHouseTypeTable=function() return {} end,getCultureName=function() return 'international' end,
    getAllNearUnit=function() return {51} end,waitTillComplete=function() end,
    StartThread=function() end,Sleep=coroutine.yield,
    hasFunding=function() funding=funding+1;return true end,
    transferFromTeamToAllTeamsExceptAtUnit=function() fees=fees+1 end,
    foreach=function(t,...)
        local callbacks={...}
        for _,id in ipairs(t) do for _,fn in ipairs(callbacks) do id=fn(id);if not id then break end end end
    end},{__index=_G})
local f=assert(loadfile('scripts/checkpointscript.lua'));setfenv(f,env);f()
local function scan()
    local co=coroutine.create(env.revelioThread)
    for i=1,2 do local ok,err=coroutine.resume(co);assert(ok,err) end
end
scan();assert(funding==0 and fees==0,'rescue income was cancelled by ordinary checkpoint fees')
protected=false;scan();assert(funding==1 and fees==1,'ordinary checkpoint interaction was removed')
print('PASS: protected evacuation skips fees while ordinary checkpoint behavior remains')
