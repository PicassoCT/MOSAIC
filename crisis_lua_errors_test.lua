-- Lua 5.1. Exercise the exact script entry points from the crisis infolog.
local function read(path)
    local f=assert(io.open('scripts/'..path..'.lua'))
    local src=f:read('*a'); f:close(); return src
end
local function run(src,e)
    setmetatable(e,{__index=_G})
    return setfenv(assert(loadstring(src)),e)()
end
local function fn(src,name)
    return (assert(src:match('(function '..name..'%b().-\nend)'),name))
end
local function resume(co)
    local ok,result=coroutine.resume(co)
    assert(ok,result);return result
end
local function noop() end
local animation,units,mosaic=read('lib_Animation'),read('lib_UnitScript'),read('lib_mosaic')
local glyphs=assert(animation:match('(local function clearSignGlyphs.-)\n%-%- >Reset a Table'))
local pair=assert(mosaic:match('(function spawnCivilianPairAtBuilding.-)\n        function setCivilianUnitInternalStateMode'))
for _,name in ipairs({'civilianscript','civilianagentscript'}) do
    local source=read(name)
    local groups={A={[1]=75,[4]=103}}
    local reset,hidden={},{}
    local e={ProtestSign=8,TablesOfPiecesGroups=groups,
        reset=function(id,speed)assert(speed==0); reset[id]=true end,
        Hide=function(id)hidden[id]=true end}
    run(glyphs..'\n'..fn(source,'hideProtestSign'),e)
    e.hideProtestSign()
    assert(hidden[8] and hidden[103] and reset[75] and reset[103] and not reset[1])
    groups.Quest={84};groups.Exclam={[1]=93,[4]=109}
    e.hideProtestSign()
    assert(reset[84] and reset[93] and reset[109] and hidden[109] and not reset[4])
    local orders,removed,ended,fail,dist={},false,false,false,400
    local g={BuildingTable={[33]={x=320,z=450}}}
    e={unitID=98,gaiaTeamID=0,UnitDefs={[1]={name=name}},CMD={MOVE=10},GG=g,
        GameConfig={civilians={activityStates={ended='ENDED'}}},Sleep=coroutine.yield,
        doesUnitExistAlive=function(id)return id==33 or (id==98 and not removed)end,
        distanceUnitToUnit=function()return dist end,randDict=function(t)return next(t)end,
        setCivilianUnitInternalStateMode=function(id,state,activity)
            assert(id==98 and state=='ENDED' and activity=='anarchy');ended=true
        end,
        Spring={GetUnitDefID=function()return 1 end,GetGameFrame=function()return 42 end,
            GetUnitPosition=function()return 320,5,450 end,
            CreateUnit=function(def,x,y,z,facing,team)
                assert(team==0 and def=='civilian_orgy_pair')
                if not fail then return 19 end
            end,
            DestroyUnit=function(id)assert(id==98);removed=true end,
            GiveOrderToUnit=function(id,cmd,p,opts)
                assert(id==98 and cmd==10 and p[1]==320 and p[3]==450 and type(opts)=='table')
                orders[#orders+1]=opts
            end}}
    run(table.concat({fn(units,'Command'),fn(units,'createUnitAtUnit'),pair,
        fn(source,'haveSexTimeDelayed')},'\n'),e)
    local co=coroutine.create(e.haveSexTimeDelayed)
    assert(resume(co)==500 and #orders==2 and #orders[1]==0 and orders[2][1]=='shift')
    g.BuildingTable[33]={x=300,z=350};resume(co)
    assert(ended and not removed and #orders==2)
    dist=50;ended=false;fail=true;e.haveSexTimeDelayed()
    assert(ended and not removed)
    ended=false;fail=false;e.haveSexTimeDelayed();assert(removed and not ended)
end
print('PASS: optional and sparse sign glyphs, queued movement, lost building and safe replacement')
local x,y,z=20,200,40
local display,alive,moves,deleted=nil,{},0,{}
local e={unitID=7,script={},GG={},UnitDefs={},Game={mapSizeX=1000,mapSizeZ=1000},
    getGameConfig=function()return {game={culture='arab'}} end,
    getCultureUnitModelTypes=function()return {}end, piece=function()return 1 end,
    include=function(name)if name=='lib_civilian_crisis.lua' then
        return function()return {Safe=function()return true end,Shutdown=noop} end
    end end,
    Sleep=coroutine.yield,doesUnitExistAlive=function(id)return alive[id] end,
    moveCtrlHologramToUnitPiece=function()return display end,
    Spring={GetUnitTeam=function()return 0 end,GetGaiaTeamID=function()return 0 end,
        GetUnitPosition=function()return x,y,z end,SetUnitBlocking=noop,
        SetUnitRulesParam=function(id,key,value,access)
            assert(id==7 and key=='blimp_display' and (value==-1 or value==display) and access.inlos)
        end,
        PlaySoundFile=noop,AddUnitImpulse=noop,SetUnitMoveGoal=noop,
        DestroyUnit=function(id)assert(alive[id]);deleted[id]=true;alive[id]=nil end,
        MoveCtrl={Enable=noop,Disable=noop,SetPosition=function(id,a,b,c)
            assert((id==7 and a==1 and b==200 and c==999) or
                (alive[id] and id==display and a==21 and b==199 and c==41))
            moves=moves+1
        end}}}
run(fn(units,'clamp')..'\n'..read('advertisingblimpscript'),e)
local co=coroutine.create(e.attachHologram);resume(co)
assert(coroutine.status(co)=='dead' and moves==0)
display=11;alive[11]=true
co=coroutine.create(e.attachHologram);assert(resume(co)==45);resume(co);assert(moves==1)
alive[11]=nil;resume(co);assert(coroutine.status(co)=='dead' and moves==1)
display=12;alive[12]=true
co=coroutine.create(e.attachHologram);resume(co);e.script.Killed()
alive[12]=true;resume(co);assert(deleted[12] and moves==1 and coroutine.status(co)=='dead')
co=coroutine.create(e.limitToMapLimits);resume(co);resume(co);resume(co);assert(moves==1)
x,z=-3,1100;resume(co);assert(moves==2)
x=nil;resume(co);assert(coroutine.status(co)=='dead')
print('PASS: missing, lost and removed blimp display, and four-argument map correction')

for _,name in ipairs({'civilianscript','civilianagentscript'}) do
    local source=read(name)
    local handler=assert(source:match('%[GameConfig%.game%.states%.postLaunch%] = (function%b().-\n    end),'))
    for _,wander in ipairs({true,false}) do
        local orders=0
        local function count() orders=orders+1 end
        local react=run('return '..handler,{
            GG={},unitID=5,gaiaTeamID=1,spGetUnitTeam=function()return 1 end,
            Game={mapSizeX=2048,mapSizeZ=2048},maRa=function()return wander end,
            Spring={SetUnitNeutral=noop,TransferUnit=function()error('redundant Gaia transfer')end},
            setOverrideAnimationState=noop,eAnimState={},spGetUnitPosition=function()return 2,0,2040 end,
            Command=function(_,_,p) assert(p.x>=32 and p.z<=2016);count() end,
            runAwayFromPlace=function(_,x,_,z,d) assert(x==1024 and z==1024 and d==4096);count() end,
        })
        react('anarchy','postlaunch')
        for i=1,100 do react('postlaunch','postlaunch') end
        assert(orders==1,'one post-launch escape goal per civilian')
    end
end
print('PASS: no repeated escape orders or redundant transfers in postlaunch')
