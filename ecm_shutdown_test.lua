local function loadIn(path,e) return setfenv(assert(loadfile(path)),e)() end
local function noop() end
local function fixture(name)
    local w={source={x=0,z=0,team=1},target={x=100,z=0,team=2,hp=500,paralysis=0,los=true},destroyed=0}
    local defs={[1]={name='icon_emc'},[2]={name=name or 'launcher'}}
    local s={
        GetUnitDefID=function(id) return id==10 and 1 or id==20 and 2 end,
        GetUnitTeam=function(id) return id==10 and w.source.team or w.target.team end,
        AreTeamsAllied=function(a,b) return a==b end,
        GetUnitAllyTeam=function() return 1 end,
        GetUnitLosState=function() return {los=w.target.los} end,
        GetUnitIsCloaked=function() return w.target.cloaked end,
        GetUnitIsStunned=function() return w.source.stunned end,
        GetUnitTransporter=function() return w.source.carrier end,
        GetUnitPosition=function(id) local u=id==10 and w.source or w.target;return u.x,0,u.z end,
        GetUnitHealth=function(id) assert(id==20);return w.target.hp,500,w.target.paralysis end,
        SetUnitHealth=function(id,p) assert(id==20 and not p.health);w.target.paralysis=p.paralyze end,
        SpawnCEG=function(name) assert(name=='electric_arc');w.effect=true end,
        DestroyUnit=function(id,selfd,reclaimed) assert(id==10 and not selfd and reclaimed);w.destroyed=w.destroyed+1 end,
    }
    local e=setmetatable({Spring=s,Game={mapSizeX=1000,mapSizeZ=1000,gameSpeed=30,
        paralyzeOnMaxHealth=true,paralyzeDeclineRate=40},VFS={Include=noop}}, {__index=_G})
    e._G=e
    loadIn('scripts/lib_UnitScript.lua',e)
    local rules=loadIn('luarules/configs/electronic_warfare.lua',e)
    w.attack=loadIn('scripts/lib_ecm_shutdown.lua',e)(s,defs,rules,e.stunUnit)
    w.env,w.defs,w.rules=e,defs,rules
    return w
end
for _,name in ipairs({'launcher','warheadfactory','protagonassembly','antagonassembly'}) do
    local w=fixture(name)
    assert(w.attack(10,20) and w.destroyed==1 and w.effect)
    assert(w.target.hp==500 and w.target.paralysis==875,'30 second native stun, without HP damage')
    assert(not w.attack(10,20) and w.destroyed==1,'one ECM cannot apply two shutdowns')
end
for _,case in ipairs({'range','ally','fog','cloak','stunned','transported','dead','wrong_type'}) do
    local w=fixture(case=='wrong_type' and 'house_arab0' or nil)
    if case=='range' then w.target.x=101
    elseif case=='ally' then w.target.team=1
    elseif case=='fog' then w.target.los=false
    elseif case=='cloak' then w.target.cloaked=true
    elseif case=='stunned' then w.source.stunned=true
    elseif case=='transported' then w.source.carrier=99
    elseif case=='dead' then w.target.hp=0 end
    assert(not w.attack(10,20) and w.destroyed==0 and w.target.paralysis==0,case)
end
do
    local w=fixture();w.target.paralysis=1000
    assert(w.attack(10,20) and w.target.paralysis==1000,'longer paralysis must not be shortened')
end
-- Run the real MoveCtrl script: proximity on a Stop order does not sacrifice
-- the ECM; switching to an explicit unit Attack does, through the same helper.
do
    local w=fixture();local e=w.env;local s=e.Spring
    e.script={};e.unitID=10;e.UnitDefs=w.defs;e.UnitDefNames={nimrod={id=4}}
    e.UnitDefs[3]={name='ground_walker_mg'}
    e.CMD={ATTACK=20,STOP=0,MANUALFIRE=105};e.piece=function()return 1 end;e.include=noop
    e.getECMIconTypes=function()return {}end;e.getECMSpecialSFXIconTypes=e.getECMIconTypes
    e.getStunnedInBlackOutUnitTypes=function()return {[3]=true}end;e.getGameConfig=function()return {}end
    e.VFS.Include=function(path)return loadIn(path,e)end
    e.GG={};e.GetCommandPos=noop;e.Sleep=coroutine.yield
    s.MoveCtrl={Enable=noop,SetVelocity=noop,SetRotation=noop,SetPosition=noop}
    s.GetUnitRotation=function()return 0,0,0 end;s.GetGroundHeight=function()return 0 end
    local command={id=0,params={}}
    s.GetUnitCommands=function()return {command}end
    loadIn('scripts/ecmscript.lua',e)
    local thread=coroutine.create(function()e.hoverAboveGrounds(20)end)
    assert(coroutine.resume(thread));assert(w.destroyed==0)
    command={id=20,params={20}}
    assert(coroutine.resume(thread));assert(w.destroyed==1 and coroutine.status(thread)=='dead')
    -- The nearby counter-drone effect must hit the hostile drone, never the
    -- ECM itself (which would prevent its explicit shutdown attack).
    local originalDef=s.GetUnitDefID
    s.GetUnitDefID=function(id)return id==30 and 3 or originalDef(id)end
    e.getAllNearUnit=function()return {30}end
    e.foreach=function(list,fn)for _,id in ipairs(list)do fn(id)end end
    local hits=0
    e.stunUnit=function(id,seconds)assert(id==30 and seconds==0.5);hits=hits+1 end
    local proximity=coroutine.create(e.eatECMcon)
    assert(coroutine.resume(proximity));assert(hits==1)
    w.target.team=1
    assert(coroutine.resume(proximity));assert(hits==1,'allied drones must not be stunned')
end
print('PASS ECM shutdown: explicit attack, one-use consumption, four production targets, native duration, LOS, range, allies and overlapping stuns')
