local withApiCaches = dofile("tests/fixtures/gadget_api_caches.lua")
-- Execute the actual dispatcher and social-engineering scan, including their
-- integration: tagging a reserved civilian alone is not a successful takeover.
local function read(path) local f=assert(io.open(path));local s=f:read('*a');f:close();return s end
local function run(source,env)
    setmetatable(env,{__index=_G})
    if setfenv then local fn=assert(loadstring(source));setfenv(fn,env);return fn() end
    return assert(load(source,'civilian intercepts','t',env))()
end
local source=read('luarules/gadgets/game_civilians.lua')
local first=assert(source:find('local function isCivilianPassenger(',1,true))
local last=assert(source:find('function callInternalFunction(',first,true))
local function fixture()
    local f={units={},calls={},interrupts={},cancelled={},frame=0}
    local G={CivilianTable={},CivilianUnitInternalLogicActive={},DisguiseCivilianFor={},GlobalGameState='peace'}
    local config={game={states={normal='peace'}},civilians={activityStates={started=1,ended=2}},
        espionage={socialEngineering={range=400,lifetimeMs=60000}}}
    local function add(id,behaviour)
        f.units[id]={team=0};G.CivilianTable[id]={}
        if behaviour then G.CivilianUnitInternalLogicActive[id]={state=1,behaviour=behaviour} end
    end
    add(11,'gathering');add(12,'parade');add(13);add(14,'gathering');add(15,'gathering');add(16,'fleeing')
    f.units[14].transporter=777;G.DisguiseCivilianFor[15]=888
    f.units[900]={team=1};f.units[901]={team=2}
    local script={}
    for _,name in ipairs({'startPeacefullProtest','startFleeing','startAnarchyBehaviour','startChatting','startPraying'}) do
        script[name]=function(id,arg)
            f.calls[#f.calls+1]={id=id,name=name,arg=arg}
            G.CivilianUnitInternalLogicActive[id]={state=1,behaviour=name=='startPeacefullProtest' and 'protest' or name}
            return true
        end
    end
    local env={GG=G,GameConfig=config,gaiaTeamID=0,unitID=900,civilianWalkingTypeTable={[1]=true},
        VFS={Include=dofile},TablesOfPiecesGroups={Percentages={}},script={},center=1,Rotor=2,SFX={SHATTER=1},
        waitTillComplete=function() end,StartThread=function() end,Explode=function() end,
        spGetUnitPosition=function() return 0,0,0 end,spGetUnitDefID=function() return 1 end,
        spGetUnitTeam=function(id) return f.units[id].team end,
        getAllInCircle=function() return {11,12,13,14,15,16} end,
        foreach=function(ids,fn) for _,id in ipairs(ids) do fn(id) end end,
        Sleep=function() return coroutine.yield() end,
        trafficActivities={Cancel=function(_,id) f.cancelled[id]=true end},
        civilianLife={Interrupt=function(_,id) f.interrupts[id]=(f.interrupts[id] or 0)+1 end}}
    env.Spring={ValidUnitID=function(id) return f.units[id]~=nil end,
        GetUnitIsDead=function(id) return f.units[id].dead==true end,
        GetUnitTransporter=function(id) return f.units[id].transporter end,
        GetUnitIsStunned=function(id) return f.units[id].stunned==true end,
        UnitScript={GetScriptEnv=function() return script end,CallAsUnit=function(id,fn,...) return fn(id,...) end}}
    G.HumanShield={IsHostage=function(id) return f.units[id].held==true end}
    G.CivilianGatherings={OwnsUnit=function(_,id) return id==11 or id==14 or id==16 end}
    G.CityParade={OwnsUnit=function(_,id) return id==12 end}
    run(withApiCaches(source, source:sub(first,last-1)),env)
    G.StartCivilianBehaviour=env.startInternalBehaviourOfState
    local icon=read('scripts/socialEngineeringScript.lua')
    run(icon:sub((assert(icon:find('function socialEngineeringPosWriteUp()',1,true)))),env)
    f.env,f.G,f.script=env,G,script
    function f:scan()
        local co=coroutine.create(env.socialEngineeringPosWriteUp)
        local ok,err=coroutine.resume(co);assert(ok,err)
    end
    return f
end
local f=fixture();f:scan()
assert(#f.calls==2 and f.calls[1].id==11 and f.calls[2].id==12)
for _,call in ipairs(f.calls) do assert(call.name=='startPeacefullProtest' and call.arg==900) end
assert(f.interrupts[11]==1 and f.interrupts[12]==1 and f.cancelled[11] and f.cancelled[12])
assert(f.G.SocialEngineeredPeople[13]==900 and not f.G.SocialEngineeredPeople[15])
assert(not f.interrupts[14] and not f.interrupts[16], 'passengers and newer fleeing activity stay protected')
print('PASS: real social-engineering scan immediately takes over gathering/parade crowds; ordinary deferred selection and disguise exclusions remain')

for _,behaviour in ipairs({'aerosol','fleeing','pray','filming','protest','phone'}) do
    f=fixture();local original={state=1,behaviour=behaviour};f.G.CivilianUnitInternalLogicActive[11]=original
    assert(not f.env.startInternalBehaviourOfState(11,'startPeacefullProtest',900))
    assert(f.G.CivilianUnitInternalLogicActive[11]==original and not f.interrupts[11])
end
for _,kind in ipairs({'stunned','detained','combat','aerosol','held','transport'}) do
    f=fixture()
    if kind=='stunned' then f.units[11].stunned=true
    elseif kind=='detained' then f.G.InterrogationTable={[11]={[200]=true}}
    elseif kind=='combat' then f.G.CloseCombatInvolved={[11]=200}
    elseif kind=='aerosol' then f.G.AerosolAffectedCivilians={[11]='wanderlost'}
    elseif kind=='held' then f.units[11].held=true
    else f.units[11].transporter=200 end
    assert(not f.env.startInternalBehaviourOfState(11,'startPeacefullProtest',900),kind)
    assert(not f.interrupts[11],kind..' must not be cleared before rejection')
end
f=fixture();f.G.InterrogationTable={[11]={[200]=false}}
assert(f.env.startInternalBehaviourOfState(11,'startPeacefullProtest',900))
print('PASS: takeover respects existing active player/urgent activities, detention, close combat, stun, aerosol and transport')

for _,name in ipairs({'startFleeing','startAnarchyBehaviour'}) do
    f=fixture();assert(f.env.startInternalBehaviourOfState(11,name,900))
    assert(f.interrupts[11]==1)
end
f=fixture();assert(not f.env.startInternalBehaviourOfState(11,'startChatting',1000))
assert(not f.env.startInternalBehaviourOfState(11,'startPraying',1))
f.G.GlobalGameState='war';f:scan();assert(#f.calls==0)
print('PASS: panic/anarchy still preempt crowds; ambient chatting/prayer cannot steal them; takeover scan remains peace-only')

f=fixture();f:scan();f.G.SocialEngineers[901]=true;f.G.SocialEngineeredPeople[13]=901
f.env.script.Killed(0)
assert(not f.G.SocialEngineers[900] and not f.G.SocialEngineeredPeople[11])
assert(f.G.SocialEngineers[901] and f.G.SocialEngineeredPeople[13]==901)
f=fixture();f.env.script.Killed(0) -- death before Create/first scan
print('PASS: engineer death safely removes only its own claims, including uninitialized death')

local policy=dofile('scripts/lib_civilian_intercepts.lua')
f=fixture();f.G.SocialEngineers={[900]=true};f.G.SocialEngineeredPeople={[11]=900}
assert(policy.SocialEngineer(f.G,f.env.Spring,11)==900)
f.units[900].dead=true;assert(not policy.SocialEngineer(f.G,f.env.Spring,11))
f.G.SocialEngineeredPeople[11]='900';assert(not policy.SocialEngineer(f.G,f.env.Spring,11))
print('PASS: recruitment claim checks reject dead or malformed engineer references')
