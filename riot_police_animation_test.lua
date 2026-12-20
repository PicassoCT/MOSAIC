-- Run the real unit script and animation data with Spring's 33 ms sleep rounding.
local function read(path)
    local f = assert(io.open(path))
    local text = f:read('*a')
    f:close()
    return text
end

local header = read('gamedata/unit_script_header.lua') .. '\n'
local names, pieces = {}, {}
for name in read('objects3d/riotPolice.dae'):gmatch('<node%s+[^>]-name="([^"]+)"') do
    names[#names + 1] = name
    pieces[name] = #names
end
local function noop() end
local function one() return 1 end
local gg = {GameConfig={police={riot={lifetimeSeconds=35}}}}
local loads, maps = 0, 0
local function spawn(id)
    local state = {turns={}, moves={}, threads={}, ticks=0, waits=0}
    local us = {
        Signal=noop, SetSignalMask=noop, Show=noop, Hide=noop,
        Turn=function(p,a,t,s)
            state.turns[#state.turns+1] = {p,a,t,s,state.ticks}
        end,
        Move=function(p,a,t)
            assert(p == pieces.Shield)
            state.moves[#state.moves+1] = {a,t}
        end,
        WaitForTurn=function() state.waits = state.waits+1 end,
        Sleep=function(ms)
            state.ticks = state.ticks + math.max(1, math.floor(ms/33))
            if state.loop and ms == 250 then coroutine.yield() end
        end,
        StartThread=function(fn) state.threads[#state.threads+1] = fn end,
    }
    local env = setmetatable({
        GG=gg, unitID=id, unitDefID=1, script={}, UnitDefs={{name='riotpolice'}},
        VFS={}, Game={}, CMD={}, COB={},
        Spring={
            UnitScript=us, GetUnitDefID=one, GetUnitTeam=one, Echo=noop,
            SetUnitTooltip=noop, GetGameFrame=function() return state.ticks end,
            GetUnitPieceMap=function() maps=maps+1 return pieces end,
            GetUnitPieceList=function() return names end,
        },
        piece=function(...)
            local ids = {}
            for i,k in ipairs({...}) do ids[i]=assert(pieces[k],k) end
            return unpack(ids)
        end,
    }, {__index=_G})
    env._G = env
    local function run(file, prefix)
        return setfenv(assert(loadstring(prefix .. read(file), '@'..file)),env)()
    end
    env.VFS.Include = function(file) return run(file,'') end
    env.include = function(file)
        if file == 'animations_police.lua' then loads=loads+1 end
        return run('scripts/'..file,header)
    end
    env.include('policescript.lua')
    env.script.Create()
    return env, state
end

local env, state = spawn(42)
local preparedMaps = maps
local _, second = spawn(43)
assert(loads == 1 and maps == preparedMaps, 'Expected one shared model preparation')
for _,s in ipairs({state,second}) do
    local mount, angles = {}, {}
    for _,m in ipairs(s.moves) do mount[m[1]]=m[2] end
    for _,t in ipairs(s.turns) do
        if t[1]==pieces.Shield then angles[t[2]]=math.deg(t[3]) end
    end
    assert(mount[1]==-0.447 and mount[2]==-4.036 and mount[3]==-9.054)
    assert(math.abs(angles[1]+53.75)<0.001 and math.abs(angles[2]-148.38)<0.001
        and math.abs(angles[3]+130.87)<0.001, 'Shield must start upright in the grip')
end

-- Compare the compiled clips to independent playback without merging holds.
local clips = env.include('animations_police.lua')
local function check(name, speed)
    local clip = clips[name]
    state.turns, state.ticks = {}, 0
    local elapsed = env.PlayAnimation(name,nil,speed)
    local ticks, n = 0, 0
    for i,frame in ipairs(clip) do
        for _,cmd in ipairs(frame.commands) do
            n=n+1
            local t=state.turns[n]
            assert(t[1]==pieces[cmd.p] and t[2]==cmd.a and t[3]==cmd.t
                and t[4]==cmd.s*speed and t[5]==ticks, name..' frame '..i)
        end
        if clip[i+1] then
            local delay = (clip[i+1].time-frame.time)*33*(1/speed)
            ticks=ticks+math.max(1,math.floor(delay/33))
        end
    end
    assert(ticks==elapsed and #state.turns==n,name)
end
for n=75,100 do check('FULLBODY_STANDING_IDLE',n/100) end
for n=80,150 do check('FULLBODY_BEATDOWN',n/50) end
check('FULLBODY_DEATH',1)
check('FULLBODY_WALKING',1)

env.script.StartMoving()
env.script.StartMoving()
assert(#state.threads==3, 'Repeated movement started a duplicate timer')
state.threads[3]()
local gait = coroutine.create(state.threads[2])
state.loop=true
assert(coroutine.resume(gait))
state.turns, state.waits = {}, 0
assert(coroutine.resume(gait))
assert(state.waits==8 and #state.turns==18, 'Unexpected steady stride cost')
for _,t in ipairs(state.turns) do
    if t[1]==pieces.UpArm1 and t[2]==3 then
        assert(math.abs(math.deg(t[3])+67)<2.01, 'Shield arm swung out of guard')
    end
end
state.loop=false
assert(env.script.FireWeapon1())
assert(env.script.Killed()==1)
assert(#state.moves==3, 'Shield should only be mounted once')
print('Riot police animation tests passed')
