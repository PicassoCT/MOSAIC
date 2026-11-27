-- Run from the game root: lua tests/civilian_parade_test.lua
-- Real script entry points and queue helper under a deterministic coroutine
-- scheduler exercise cancellation, ownership and moving prayer participation.
local function read(path)
    local file = assert(io.open(path)); local source = file:read("*a"); file:close()
    return source
end
local function run(source, env)
    setmetatable(env, {__index = _G})
    if setfenv then return setfenv(assert(loadstring(source)), env)() end
    return assert(load(source, "parade test", "t", env))()
end
local function overlaps(a, b)
    while a > 0 and b > 0 do
        if a % 2 == 1 and b % 2 == 1 then return true end
        a, b = math.floor(a / 2), math.floor(b / 2)
    end
    return false
end
local function runtime(env)
    local now, current, threads = 0, nil, {}
    local function resume(thread, ...)
        local previous = current; current = thread
        local ok, wait = coroutine.resume(thread.co, ...)
        current = previous
        assert(ok, wait)
        if coroutine.status(thread.co) == "dead" then thread.dead = true
        else thread.wake = now + math.max(1, wait or 1) end
    end
    env.StartThread = function(action, ...)
        local thread = {mask = current and current.mask or 0, co = coroutine.create(action)}
        threads[#threads + 1] = thread
        resume(thread, ...)
    end
    env.Sleep = function(ms) return coroutine.yield(ms) end
    env.SetSignalMask = function(mask) assert(current); current.mask = mask end
    env.Signal = function(mask)
        for _, thread in ipairs(threads) do
            if overlaps(thread.mask, mask) then thread.dead = true end
        end
    end
    return function(milliseconds)
        for _ = 1, milliseconds do
            now = now + 1
            local count = #threads
            for index = 1, count do
                local thread = threads[index]
                if not thread.dead and thread.wake <= now then resume(thread) end
            end
        end
    end
end

for _,path in ipairs({"scripts/civilianscript.lua","scripts/civilianagentscript.lua"}) do
    local source=read(path)
    local f={shown={},plays={},releases=0,restores=0}
    local env={civilianIntercepts=dofile("scripts/lib_civilian_intercepts.lua"),unitID=2,gaiaTeamID=0,SIG_GATHERING=8192,GameConfig={game={states={normal="peace"}},
        civilians={activityStates={started=1,ended=2}}},
        GG={GlobalGameState="peace",CivilianUnitInternalLogicActive={}},
        bodyConfig={},damagedCoolDown=0,eAnimState={standing="standing",walking="walking"},
        upperBodyPieces={},lowerBodyPieces={},GatheringAnimations={releaseKey=4},
        signMessages={"hello"},cellphone1=7,
        carriesShoppingBag=function() return false end,
        spGetUnitTeam=function() return 0 end,
        getWalkingState=function() return "walking" end,
        updateWeatherMask=function() end,
        resetUpperBodyNoTPose=function() end,
        setOverrideAnimationState=function() f.restores=f.restores+1 end,
        hideProtestSign=function() f.sign=false end,
        makeProtestSign=function() f.sign=true end,
        Show=function(id) f.shown[id]=true end,Hide=function(id) f.shown[id]=nil end,
        Spring={GetUnitPieceMap=function() return f.noStones and {} or {stone1=4,stone2=5} end,
            GetUnitTransporter=function() return f.transporter end}}
    local advance=runtime(env)
    env.PlayAnimation=function(name,filter,speed,onFrame)
        f.plays[#f.plays+1]=name
        for i=1,5 do if onFrame then onFrame(i) end;env.Sleep(100) end
    end
    env.GG.CivilianGatherings={ReleaseStone=function(_,id,token,target,variant)
        assert(f.shown[4] or f.shown[5]);assert(id==2 and token==22 and target==900)
        f.releases=f.releases+1;f.variant=variant
    end}
    env.queueEventThread=run(read("scripts/lib_event_threads.lua"),env)
    env.newGatheringParticipation=run(read("scripts/lib_civilian_gathering.lua"),env)
    local code=assert(source:match("(local gatheringStonePieces = .-)local prayerAnimationName"))
    -- Make the otherwise local participation available to these boundary tests.
    run(code,env)
    assert(env.startGathering(21,"protest","chanter"))
    env.stopGathering(21);advance(1000);assert(#f.plays==0 and not f.shown[4] and not f.shown[5])
    env.bodyConfig.boolLoaded=true
    assert(env.startGathering(21,"protest","chanter")=="onlooker")
    env.arriveGathering(21);advance(800);assert(#f.plays==0 and not env.throwGatheringStone(21,900))
    env.stopGathering(21);env.bodyConfig.boolLoaded=false
    assert(env.startGathering(22,"protest","chanter"))
    assert(not env.throwGatheringStone(22,900),"no throw while approaching")
    env.arriveGathering(22);assert(env.throwGatheringStone(22,900));advance(400)
    assert(f.releases==0 and (f.shown[4] or f.shown[5]),"hold throughout preparation")
    advance(150);assert(f.releases==1 and not f.shown[4] and not f.shown[5])
    advance(1000);assert(f.releases==1,"one release only")
    assert(not env.stopGathering(999) and env.isGatheringActive(22))
    env.stopGathering(22)
    env.startGathering(22,"protest","chanter");env.arriveGathering(22);env.throwGatheringStone(22,900)
    advance(300);env.GG.GlobalGameState="war";advance(1000)
    assert(f.releases==1 and not f.shown[4] and not f.shown[5],"war before release cancels throw")
    env.GG.GlobalGameState="peace";env.startGathering(23,"wedding","guest");env.arriveGathering(23)
    local newer={state=1,behaviour="fleeing"};env.GG.CivilianUnitInternalLogicActive[2]=newer
    local restores=f.restores;env.stopGathering(23)
    assert(env.GG.CivilianUnitInternalLogicActive[2]==newer and f.restores==restores)
    -- Use the actual ability entry points against the live gathering helper.
    env.paradeParticipation={Stop=function() end}
    env.threadStateStarter=function() end
    run(assert(source:match("(function setCivilianUnitInternalStateMode%(.-\nend)")),env)
    run(assert(source:match("(function startPeacefullProtest%(.-\nend)")),env)
    run(assert(source:match("(function startFleeing%(.-\nend)")),env)
    run(assert(source:match("(function startAerosolBehaviour%(.-\nend)")),env)
    for _,effect in ipairs({"social","panic","aerosol"}) do
        env.GG.CivilianUnitInternalLogicActive[2]=nil
        env.boolStartAerosolBehaviour=false
        assert(env.startGathering(22,"protest","chanter"))
        env.arriveGathering(22);env.throwGatheringStone(22,900);advance(300)
        local before=f.releases
        if effect=="social" then assert(env.startPeacefullProtest(900))
        elseif effect=="panic" then assert(env.startFleeing(900))
        else env.startAerosolBehaviour("wanderlost") end
        assert(not env.isGatheringActive(22) and not f.shown[4] and not f.shown[5])
        local active=env.GG.CivilianUnitInternalLogicActive[2]
        advance(1000)
        assert(f.releases==before and env.GG.CivilianUnitInternalLogicActive[2]==active)
    end
    env.GG.CivilianUnitInternalLogicActive[2]=nil;env.boolStartAerosolBehaviour=false
    for _,flag in ipairs({"boolWounded","boolCoverWalk","boolInfluenced"}) do
        env.bodyConfig[flag]=true;assert(not env.startPeacefullProtest(900));env.bodyConfig[flag]=false
    end
    env.boolStunImpact=true;assert(not env.startPeacefullProtest(900));env.boolStunImpact=false
    env.GG.CivilianUnitInternalLogicActive[2]=nil;f.transporter=123
    assert(not env.startGathering(24,"yoga","yoga"))
end
print('PASS: both script APIs, queue cancellation, free hands, release beat, variants, peace/transport interruption and newer activity ownership')
x_axis,y_axis,z_axis=1,2,3
local bank={};local Animations=dofile('scripts/animations_civilian_gatherings.lua')
Animations.register(bank,{UpArm1={0,0,-33},UpArm2={0,0,33}})
for name,clip in pairs(bank) do
    for i=2,#clip-1 do
        local dt=(clip[i+1].time-clip[i].time)/30
        for j,cmd in ipairs(clip[i].commands) do
            assert(cmd.p~='center' and not cmd.p:find('Leg') and cmd.c=='turn')
            local previous=clip[i-1].commands[j]
            assert(math.abs(cmd.t-previous.t)/cmd.s<=dt+.000001,name..': unfinished motion at next beat')
        end
    end
end
assert(bank.UPBODY_EVENT_THROW[Animations.releaseKey].time==36)
print('PASS: standing upper-body clips preserve leg locomotion and complete the throw stroke before release')
