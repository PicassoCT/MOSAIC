-- Real militia cloak loop with an independently simulated civilian left on land.
local function source(path)
    local f=assert(io.open(path));local s=f:read('*a');f:close();return s
end
local function run(code,env)
    setmetatable(env,{__index=_G})
    if setfenv then return setfenv(assert(loadstring(code)),env)() end
    return assert(load(code,'militia','t',env))()
end
local script=source('scripts/civilianagentscript.lua')
local lib=source('scripts/lib_mosaic.lua')
local function scenario(wet)
    local f,depth,carrier,cloaked,body,report=0,wet and 30 or -5,nil,true,false,0
    local hp,params={[1]=500,[2]=500},{}
    local env={VFS={Include=dofile},unitID=1,unitDefID=5,UnitDefs={[5]={name='civilianagent'}},
        CMD={FIRE_STATE=45},COB={WANT_CLOAK=1,CLOAKED=2},GG={DisguiseCivilianFor={},DiedPeacefully={}},
        Sleep=function()coroutine.yield()end,Show=function()end,waitTillComplete=function()end,
        randT=function()return 'civilian' end,randSign=function()return 1 end,
        doesUnitExistAlive=function(id)return id==2 and body end,
        SetUnitValue=function()end}
    env.GG.ReportSwimming=function(id)assert(id==1);report=report+1;return true end
    env.StartThread=function(fn)fn()end
    env.initializeCivilianDisguise=function(id,b)assert(id==1 and b==2);env.GG.DisguiseCivilianFor[b]=id end
    env.Spring={
        GetGameFrame=function()return f end,GetUnitTransporter=function()return carrier end,
        GetUnitPosition=function(id)return id==1 and 200 or 220,0,20 end,
        GetGroundHeight=function(x)return x==200 and -depth or 3 end,
        GetUnitHealth=function(id)return hp[id],500,0,0,1 end,
        SetUnitHealth=function(id,s)hp[id]=s.health end,
        GetUnitExperience=function()return 0 end,SetUnitExperience=function()end,
        GetUnitRulesParam=function(id,k)return params[k]end,
        SetUnitRulesParam=function(id,k,v)params[k]=v end,
        GetUnitIsCloaked=function()return cloaked end,
        SetUnitCloak=function(id,v)assert(id==1);cloaked=v end,
        CreateUnit=function()assert(not body);body=true;return 2 end,
        DestroyUnit=function(id)assert(id==2 and body and env.GG.DiedPeacefully[2]);body=false end,
        GetGaiaTeamID=function()return 0 end,SetUnitTooltip=function()end,GiveOrderToUnit=function()end,
        AddUnitDamage=function(id,d)assert(id==1 and d==100);hp[id]=hp[id]-d;env.boolDying=hp[id]<=0 end,
        GetUnitIsDead=function(id)return hp[id]<=0 end}
    env.include=function(name)return run(source('scripts/'..name),env)end
    run(assert(lib:match('(function ownsCivilianDisguise%b().-\n            end)')),env)
    run(assert(source('scripts/lib_UnitScript.lua'):match('(function transferUnitStatusToUnit%b().-\nend)')),env)
    run(assert(script:match('(local waterPolicy = .-function cloakLoop%b().-\nend)')),env)
    local t=coroutine.create(env.cloakLoop)
    local function step(frame)
        f=frame;local ok,err=coroutine.resume(t);assert(ok,err)
    end
    step(0);step(0);step(0)
    if not wet then
        step(0);assert(body and cloaked)
        hp[1]=350;env.transferUnitStatusToUnit(2,1,true,true)
        assert(hp[1]==350,'healthy decoy restored direct damage')
        hp[2]=250;env.transferUnitStatusToUnit(2,1,true,true)
        assert(hp[1]==250,'damage to cover body stopped propagating')
        hp[1],hp[2]=500,500
        carrier=88;depth=30;step(100);step(501)
        assert(body and cloaked and hp[1]==500 and report==0,'transport crossing')
        carrier=nil;depth=5;step(510);step(825)
        assert(not body and not cloaked and report==0 and hp[1]==500,'wading breaks cover without damage')
        depth=30
    end
    local entry=wet and 0 or 830
    step(entry)
    assert(not body and not cloaked and env.boolDeCloaked and report==1)
    step(entry+299);assert(hp[1]==500)
    for i=1,5 do step(entry+i*300);assert(hp[1]==500-i*100) end
    assert(coroutine.status(t)=='dead' and report==1)
end
scenario(false);scenario(true)
print('PASS: militia shore decoy, direct hits, transport, shallows, deep-water spawn and lethal exposure')
