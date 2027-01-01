-- Real raid event, damage dispatcher, arena entry, LOS service and weapon callbacks.
local function read(path)
    local f=assert(io.open(path)); local s=f:read('*a'):gsub('\r\n','\n'); f:close(); return s
end
local impact=read('luarules/gadgets/game_ProjectileImpacts.lua')
local function part(a,b)
    local first=assert(impact:find(a,1,true))
    return impact:sub(first,assert(impact:find(b,first,true))-1)..'\n'
end
local source=part('    function currentlyInterrogationRunning','    local civilianWalkingTypeTable = getCultureUnitModelTypes')
    ..part('   raidEventStreamFunction = function(','    function postInterrogationCleanUp(')
    ..part('    UnitDamageFuncT[closeCombatWeaponDefID]','    UnitDamageFuncT[nimrodRailungDefID]')
    ..part('    function gadget:UnitDamaged(','    -- ===========Projectile Persistence Functions')
source=dofile('tests/fixtures/gadget_api_caches.lua')(impact,source)
local function noop() end
local function run(action,scriptName)
    local event,pack,cancelled,lastLog,removed
    local reports,nextID,allowArena=0,100,false
    local alive={[10]=true,[11]=true,[20]=true,[30]=true}
    local GG={InterrogationTable={},HouseRaidIconMap={},raidStatus={},myParent={},DisguiseCivilianFor={}}
    GG.ReportCloseCombat=function(x,y,z)
        assert(x==80 and y==5 and z==100)
        reports=reports+1
    end
    GG.EventStream={
        CreateEvent=function(_,fn,p) event,pack=fn,p;return 42 end,
        DeactivateEvent=function(_,id) assert(id==42 and not cancelled);cancelled=true end}
    local S={GetGameFrame=function()return 1 end,GetUnitTeam=function(id)return id==10 and 1 or 2 end,
        GetUnitPosition=function()return 80,5,100 end,GetUnitRotation=function()return 0,0,0 end,
        SetUnitRotation=noop,CreateUnit=function()if allowArena then return 55 end end,
        GetUnitCurrentCommand=function()return 20,0,64,action=='defend' and 11 or 30 end,
        GiveOrderToUnit=function(id,cmd,params)
            assert(id==20 and cmd==2 and params[1]==64);removed=true
        end,
        ValidUnitID=function(id)return alive[id] end,GetUnitIsDead=function(id)return not alive[id] end,
        GetAllyTeamList=function()return {} end,GetUnitRulesParam=noop,SetUnitRulesParam=noop,
        SetUnitCloak=noop,SetUnitHealth=noop,SetUnitNoSelect=noop,UnitScript={GetScriptEnv=noop},
        Echo=function(s)lastLog=s end,DestroyUnit=function(id)alive[id]=nil end}
    local env=setmetatable({GG=GG,Spring=S,CMD={ATTACK=20,REMOVE=2},gadget={},unitID=20,
        raidExposure=dofile('luarules/gadgets/include/raid_exposure.lua')(S,GG),
        raidStates={Aborted='aborted'},raidResultStates={},GameConfig={espionage={raids={range=100}}},
        humanShieldProtects=function()return false end,FireWeapons={},RaidExternalAbort={},
        UnitDamageFuncT={},closeCombatWeaponDefID=3,isCloseCombatCapabaleType={[1]=true},
        makeDisguiseUnitTransparent=function(id,def)return id,def end,
        doesUnitExistAlive=S.ValidUnitID,distanceUnitToUnit=function()return 5 end,
        conditionalEcho=noop,echo=noop,makeHouseVisible=noop,StartThread=noop,
        createUnitAtUnit=function()nextID=nextID+1;alive[nextID]=true;return nextID end,
        Command=function()error('must not STOP a new combat order')end},{__index=_G})
    assert(load(source,'raid combat','t',env))()
    env.raidEventStreamFunction(10,1,1,0,false,1,20,1,2,'icon_raid',11)
    assert(event(42,2,pack)==33)
    local icon,plate=pack.IconID,pack.basePlateID
    local status=GG.raidStatus[icon]
    local function hit(id,other,weapon)
        env.gadget:UnitDamaged(id,1,1,30,false,weapon,77,other,1,2)
    end
    hit(20,30,7)
    assert(not env.RaidExternalAbort[20] and not cancelled and event(42,33,pack)==64)
    assert(GG.RaidersActive[20] and alive[icon] and alive[plate])
    local expected='close_combat'
    if action=='fire' then
        local script=read('scripts/'..scriptName)
        for _,name in ipairs({'raidFireFunction','pistolFireFunction'}) do
            assert(load(assert(script:match('(function '..name..'%b().-\nend)')),name,'t',env))()
        end
        env.raidFireFunction(1)
        assert(not cancelled,'raid tool interrupted itself')
        env.pistolFireFunction(2) -- no hit, even a missed shot abandons the raid
        assert(reports==0)
        expected='fired_back'
    else
        local victim=action=='defend' and 20 or 30
        local attacker=50-victim
        hit(victim,attacker,3)
        assert(not cancelled and reports==0,'failed arena creation interrupted or reported')
        allowArena=true
        hit(victim,attacker,3)
        hit(attacker,victim,3)
        assert(reports==1 and GG.CloseCombatInvolved[20]==55 and GG.CloseCombatInvolved[30]==55)
    end
    assert(cancelled and pack.boolRaidHasEnded and status.state=='aborted')
    assert(lastLog:find('reason='..expected,1,true))
    assert(not GG.RaidersActive[20] and not GG.HouseRaidIconMap[11] and not GG.InterrogationTable[10])
    assert(alive[10] and alive[11] and not alive[icon] and not alive[plate] and not GG.raidStatus[icon])
    assert((not not removed)==(action=='defend'))
    GG.InterrogationTable[30]={[20]=true}
    hit(20,11,7)
    assert(env.RaidExternalAbort[20],'ordinary interrogation must still abort on damage')
end
run('defend')
run('attack')
run('fire','operativePropagatorScript.lua')
run('fire','operativeInvestigatorScript.lua')
print('PASS raid interruption on outgoing shots and either side of melee, persistence under damage, scanner once per arena')
