-- Execute production event/transition functions with narrow engine boundaries.
local compile = loadstring or load
local function source(path)
    local f=assert(io.open(path));local s=f:read('*a');f:close();return s
end
local function run(text, env)
    setmetatable(env,{__index=_G})
    if setfenv then return setfenv(assert(compile(text)),env)() end
    return assert(load(text,'hostage decoy','t',env))()
end
local text=source('scripts/lib_mosaic.lua')
local first=assert(text:find('local function changeDisguisePace(',1,true))
local following=assert(text:find('function getRegionByCulture(',first,true))
local held, transfers, visits, goals, starts = true,0,0,0,0
local parentX, goalX, speeds = 180, nil, {}
local civilian = {unitID=10, NORMAL_WALK_SPEED=0.65625, GG={GlobalGameState='normal'},
    GameConfig={game={states={normal='normal'}}}, damagedCoolDown=0,
    setSpeedIntern=function(id,speed)assert(id==10);speeds[#speeds+1]=speed end,
    script={StartMoving=function()starts=starts+1 end}}
run(assert(source('scripts/civilianscript.lua'):match('(local disguiseWalkSpeed.-\nend)')),civilian)
local scope={GG={HumanShield={IsHostage=function(id) assert(id==10);return held end},
    CivilianLife={GuardedVisit=function()visits=visits+1 end}},
    doesUnitExistAlive=function()return true end,
    transferUnitStatusToUnit=function(from,to)assert(from==10 and to==20);transfers=transfers+1 end,
    distance=function(x,y,z,a,b,c)return math.sqrt((x-a)^2+(y-b)^2+(z-c)^2)end,
    Spring={GetUnitPosition=function(id)return id==10 and 100 or parentX,0,0 end,
        GetUnitTransporter=function()return nil end,
        SetUnitMoveGoal=function(id,x)assert(id==10);goals=goals+1;goalX=x end,
        UnitScript={GetScriptEnv=function()return civilian end,
            CallAsUnit=function(id,fn,...)assert(id==10);fn(...)end}},
}
run(text:sub(first,following-1),scope)
local pack={myID=10,syncedID=20,boolMoving=true,boolTransported=true,followGoal={}}
assert(scope.syncDecoyToAgent(1,60,pack)==65)
assert(transfers==1 and visits==0 and goals==0 and starts==0,'held decoy must only synchronize status')
assert(not pack.boolTransported and not pack.followGoal and #speeds==0,'stale following state is cleared')
held=false
assert(scope.syncDecoyToAgent(1,66,pack)==72)
assert(transfers==2 and visits==1 and goals==1 and starts==1,'normal following resumes after release')
assert(#speeds==1 and speeds[1]==0.8)
parentX=200
for frame=72,270,6 do scope.syncDecoyToAgent(1,frame,pack) end
assert(goalX==200 and #speeds==1,'no teleport or repeated speed writes after five seconds')
parentX=145;scope.syncDecoyToAgent(1,276,pack)
assert(#speeds==1,'retain brisk pace until close')
parentX=128;scope.syncDecoyToAgent(1,282,pack)
assert(#speeds==2 and speeds[2]==civilian.NORMAL_WALK_SPEED)
parentX=160;scope.syncDecoyToAgent(1,288,pack)
assert(#speeds==2,'do not speed up at 60')
civilian.damagedCoolDown=100
parentX=170;scope.syncDecoyToAgent(1,294,pack)
assert(#speeds==2,'preserve sprint')
civilian.damagedCoolDown=0;civilian.GG.GlobalGameState='war'
parentX=125;scope.syncDecoyToAgent(1,300,pack)
assert(#speeds==2,'preserve crisis pace')
print('PASS: disguise catch-up without teleporting or interrupting other movement states')

for _,path in ipairs({'scripts/operativeassetscript.lua','scripts/operativePropagatorScript.lua','scripts/operativeInvestigatorScript.lua'}) do
    text=source(path)
    local env={unitID=20,GG={HumanShield={IsHostage=function(id)assert(id==20);return true end}}}
    for _,name in ipairs({'transitionToCloaked','transitionToUncloaked'}) do
        local fn=assert(text:match('(function '..name..'%(%).-\nend)'))
        run(fn,env)
        -- No movement, mesh, cloak or destruction API is provided: reaching one
        -- would fail rather than quietly hiding a captive-cleanup regression.
        assert(env[name]()=='cloaked',path..': held disguise was changed')
    end
end

-- Militia has a separate cloak loop. Capture during its yield must prevent
-- stale decloak observations from destroying the captive body.
text=source('scripts/civilianagentscript.lua')
local loop=assert(text:match('(function cloakLoop%(%).-\nend)'))
local captured, cloaked = false,true
local env={unitID=20,boolDeCloaked=false,CMD={FIRE_STATE=45},COB={WANT_CLOAK=1,CLOAKED=2},
    GG={HumanShield={IsHostage=function()return captured end}},
    Spring={GetUnitIsCloaked=function()return cloaked end,GetUnitRulesParam=function()return 0 end,
        GiveOrderToUnit=function()end},
    waitTillComplete=function()end,SetUnitValue=function()end,StartThread=function()end,
    Sleep=function(ms)coroutine.yield(ms)end}
run(loop,env)
local thread=coroutine.create(env.cloakLoop)
local function step()local ok,err=coroutine.resume(thread);assert(ok,err)end
step();step();step() -- enters the main loop and yields after reading cloak
captured=true;cloaked=false
for _=1,5 do step()end
assert(not env.boolDeCloaked,'captured civilian agent must not destroy its disguise after a stale sleep')
print('PASS: actual decoy event pauses following during capture, resumes afterward, and all four disguise scripts preserve captivity')
