-- Lua 5.1. Compare production unit-script calls against the original world motion.
local function close(a,b)
    assert(math.abs(a-b)<0.00001, tostring(a)..' differs from '..tostring(b))
end
local function noop() end
local function loadUnit(file, env)
    env.script,env.unitID,env.include,env.piece={},1,noop,function(name) return name end
    env.x_axis,env.y_axis,env.z_axis=1,2,3
    env.GG=env.GG or {}
    env.include=function(name)
        if name=='lib_objective_ribbon_flames.lua' then
            return setfenv(assert(loadfile('scripts/'..name)),env)()
        end
    end
    setmetatable(env,{__index=_G})
    local library=setmetatable({unitID=1,Spring=env.Spring},{__index=_G})
    setfenv(assert(loadfile('scripts/lib_Animation.lua')),library)()
    env.normalizedMoveScale=library.normalizedMoveScale
    setfenv(assert(loadfile('scripts/'..file)),env)()
    return env
end
local groups=setmetatable({},{__index=function(t,name)
    local list={}
    for i=1,40 do list[i]=name..i end
    t[name]=list
    return list
end})
local moves,turns={},{}
local function record(part,axis,target,speed)
    moves[#moves+1]={part,axis,target,speed}
end
local function checkMove(n,part,axis,target,speed,scale)
    local m=assert(moves[n])
    assert(m[1]==part and m[2]==axis)
    close(m[3],target*scale)
    close(m[4],speed*math.abs(scale))
end
local u=loadUnit('assemblyscript.lua',{
    Spring={GetUnitTeam=noop,SetUnitBlocking=noop,SetUnitNanoPieces=noop,
        GetUnitPieceMatrix=function()return 1,0,0 end,
        GetUnitHealth=function()return 1,1,0,0,0.25 end,PlaySoundFile=noop},
    getGameConfig=function()return {game={culture='arab'}} end,
    getCultureUnitModelTypes=noop,getPieceTableByNameGroups=function()return groups end,
    hideT=noop,Hide=noop,Show=noop,Signal=noop,SetSignalMask=noop,reset=noop,
    WTurn=noop,Turn=function(part,axis,target,speed)turns[part]={target,speed} end,
    WaitForTurns=noop,Move=record,WMove=record,StartThread=noop,Sleep=noop,getUnitCloaked=noop,
})
u.script.Create()
u.WMoveScara(2,-25,-90,0,-7,3)
checkMove(1,'CSAxis2',2,-7,30,0.307501747)
close(turns.BSAxis2[1],math.rad(-90))
close(turns.BSAxis2[2],3)
for i,forward in ipairs({true,false}) do
    moves={}
    u.WMove=function(...)record(...);if #moves==3 then coroutine.yield() end end
    local thread=coroutine.create(u.trayAnimation)
    assert(coroutine.resume(thread,'TrayLong1',2050,0,410,forward,i,2000))
    checkMove(1,'TrayLong1',1,410,2000,0.0254)
    checkMove(2,'TrayLong1',1,2050,2000,0.0254)
    checkMove(3,'TrayLong1',1,0,2000,0.0254)
end
moves={}
u.isBuildInProgress=function()return #moves==0 end
u.buildAnimation(2)
checkMove(1,'buildspot',3,562.5,math.pi*15,0.0254)
print('PASS: normalized assembly conveyor paths, lift, robot slides and unscaled rotation')

local shared={}
local cenv=setmetatable({
    x_axis=1,y_axis=2,z_axis=3,
    GetSharedOneTimeResult=function(key)return shared[key]end,
    SetSharedOneTimeResult=function(key,value)shared[key]=value end,
},{__index=_G})
local idle=setfenv(assert(loadfile('scripts/lib_civilian_idle_pose.lua')),cenv)()
local function checkCivilian(name,length,root,center,letters)
    local reads=0
    local calibration=idle.calibrate({
        GetUnitPieceMap=function()return {UpBody=2}end,
        GetUnitPieceMatrix=function()
            reads=reads+1
            return 0,-length,0,0,length,0,0,0,0,0,length,0,0,0,0,1
        end
    },1,name)
    assert(reads==1)
    close(calibration.rootScale,root)
    close(calibration.centerScale,center)
    close(calibration.letterScale,letters)
    local shift={c='move',p='center',a=3,t=-200,s=1500}
    local rotation={c='turn',p='Head1',a=1,t=0.25,s=1}
    idle.correctAnimationAxes({prayer={{commands={shift,rotation}}}},calibration)
    close(shift.t-10*center,-210*center)
    close(shift.s,1500*center)
    close(rotation.t,0.25)
    close(rotation.s,1)
end
checkCivilian('civilian5_arab.dae',0.381,1,1,1)
checkCivilian('objects3d/Civilian5_arab.DAE',1,0.0254,0.3809999746,0.0253997547195)
checkCivilian('civilian3_western.dae',1,0.0254,0.030560645,0.0290325936416)
checkCivilian('civilian0_arab.dae',1,0.0254,0.0254,0.0254)
checkCivilian('other.dae',1,1,1,1)
print('PASS: original and normalized civilian offsets, sign layout, absolute animation targets and speeds')

local function modelEnv(length)
    local spring={
        GetUnitPieceMatrix=function()
            return 0,-length,0,0,length,0,0,0,0,0,length,0,0,0,0,1
        end,
        GetUnitPosition=function()return 100,0,100 end,
        GetGroundHeight=function()return 0 end,
        GetUnitPiecePosDir=function()return 110,0,110 end,
        SetUnitBlocking=noop,GetUnitTeam=noop,
    }
    return {
        Spring=spring,
        getPieceTableByNameGroups=function()return groups end,
        StartThread=noop,Hide=noop,Show=noop,hideT=noop,Move=record,WMove=record,Turn=noop,WTurn=noop,
        WaitForMoves=noop,Game={mapSizeX=1024,mapSizeZ=1024},SetUnitValue=noop,Spin=noop,COB={},
        math=setmetatable({random=function(a,b)return b or a end},{__index=math}),
        getGameConfig=function()return {game={culture='arab'}} end,
        getCultureUnitModelTypes=noop,randSign=function()return 1 end,
        Sleep=coroutine.yield,maRa=function()return true end,
        getObjectiveAboveGroundOffset=function()return 18 end,
    }
end
for _,normalized in ipairs({true,false}) do
    moves={}
    local scale=normalized and 0.0254 or 1
    local env=modelEnv(normalized and 1 or 0.0254)
    local power=loadUnit('objectivePowerPlantScript.lua',env)
    power.script.Create()
    checkMove(1,'PowerPlant',2,18,0,1)
    checkMove(2,'PowerPillar1',2,-18,0,scale)
    moves={}
    assert(coroutine.resume(coroutine.create(power.camAnimation)))
    checkMove(1,'Cam1',3,250,12,scale)
    checkMove(3,'Cam3',1,0,25,scale)
    moves={}
    local craneScale=normalized and 3.955580659 or 1
    local ship=loadUnit('objectiveFactoryShipScript.lua',modelEnv(normalized and 1 or 3.955580659))
    ship.script.Create()
    assert(coroutine.resume(coroutine.create(ship.pickPlaceJob),'slider','lift','cargo',6))
    checkMove(2,'slider',1,81,10,craneScale)
    checkMove(3,'lift',3,14,10,craneScale)
    checkMove(4,'lift',2,-10,10,craneScale)
    moves={}
    local icon=loadUnit('warheadfactoryscript.lua',modelEnv(normalized and 1 or 0.0254))
    icon.script.Activate()
    checkMove(1,'IconProj',1,-15,0,scale)
    checkMove(2,'IconProj',1,0,0.1,scale)
end
print('PASS: factory ship cranes, power plant startup and cameras, and icon projection at both scales')

local scriptFile=assert(io.open('scripts/operativeassetscript.lua'))
local assetSource=scriptFile:read('*a')
scriptFile:close()
for _,scale in ipairs({1,0.0254}) do
    local depth=-20
    local swimRules={}
    local env=setmetatable({
        VFS={Include=dofile}, translationScale=scale, x_axis=1,y_axis=2,z_axis=3,unitID=1,center=11,
        Spring={GetUnitPieceMap=function()return {center=11}end,
            GetUnitPosition=function()return 0,0,0 end,GetUnitTransporter=noop,
            GetUnitVelocity=function()return 0,0,0 end,GetGameFrame=function()return 0 end,
            GetGroundHeight=function()return depth end,SetUnitCloak=noop},
        constructSkeleton=function()return {[11]={0,10*scale,0}}end,
        Show=noop,Hide=noop,hideT=noop,WaitForMove=noop,Move=record,WMove=record,RopeTable={21,22,23},
    },{__index=_G})
    env.Spring.GetUnitRulesParam=function(_,key)return swimRules[key]end
    env.Spring.SetUnitRulesParam=function(_,key,value)swimRules[key]=value end
    local translation={p='center',a=2,c='move',t=-390.881045,s=420.848571}
    env.Animations={clip={{commands={translation}}}}
    for _,name in ipairs({'setupAnimation','retractGrapplingHook','rooftopGrappleAnimation'}) do
        setfenv(assert(loadstring(assert(assetSource:match('(function '..name..'%(%).-\nend)')))),env)()
    end
    env.setupAnimation()
    close(translation.t,-400.881045*scale)
    close(translation.s,420.848571*scale)
    moves={}
    env.rooftopGrappleAnimation()
    checkMove(3,23,2,-2000,0,scale)
    checkMove(6,23,2,0,1000,scale)
    local swim=setfenv(assert(loadfile('scripts/lib_operative_swimming.lua')),env)().New(1,noop,record,scale)
    swim.Update(false)
    checkMove(#moves,11,2,-3,5,scale)
    depth=10
    swim.Update(false)
    checkMove(#moves,11,2,0,8,scale)
end
print('PASS: operative center animation, rope extension and retraction, swim and shore poses')
