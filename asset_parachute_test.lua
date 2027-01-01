-- Exercise the Asset's actual transport controller, bank, axis conversion and
-- player together. A mock PlayAnimation would miss an absent PARACHUTE_POSE.
local function read(path)
    local f = assert(io.open(path))
    local text = f:read('*a')
    f:close()
    return text
end

local source = read('scripts/operativeassetscript.lua')
local header = read('gamedata/unit_script_header.lua')
local bankPath = assert(source:match("local Animations = include%('([^']+)'%)"))
local map, names = {}, {}
for name in read('objects3d/operative_asset.dae'):gmatch('<node [^>]-name="([^"]+)"') do
    names[#names+1] = name
    map[name] = #names
end
local function run(code, env)
    if setfenv then return setfenv(assert(loadstring(code)), env)() end
    return assert(load(code, 'asset parachute', 't', env))()
end
assert((loadstring or load)(header .. source))
local controller = assert(source:match('(local function releaseParachutePose%(%).-%sfunction transportControl%(%).-\nend)'))
local player = assert(source:match('(function setupAnimation%(%).-%sfunction PlayAnimation%b().-\nend)'))
for _, exit in ipairs({'land','swim','combat','transfer','death'}) do
    local carrier, wet, elapsed, calls, catchCount = 51, false, 0, 0, 0
    local targets = {}
    local env = setmetatable({
        unitID=7, GG={}, toString=tostring, motorBikeTypeTable={}, parachuteDefId=51,
        hasHumanShield=function() return false end, releaseHumanShield=function() end,
        swimming={Active=function() return wet end}, isManualAimActive=function() return false end,
        isTransported=function() return carrier ~= nil end, waitTillComplete=function() end,
        Spring={
            GetUnitPieceMap=function() return map end,
            GetUnitTransporter=function() return carrier end,
            GetUnitDefID=function(id) return id end,
        },
        Turn=function(id,axis,target,speed)
            local name = assert(names[id], 'unknown Asset piece')
            assert(axis >= 1 and axis <= 3 and speed > 0 and math.abs(target) <= math.pi)
            calls = calls + 1
            targets[name..axis] = math.deg(target)
            if name=='UpLeg1' and axis==1 and math.deg(target)<-90 then catchCount=catchCount+1 end
        end,
        Sleep=function(ms) coroutine.yield(ms) end,
        MeleeExchanges=dofile('scripts/animations_melee_exchanges.lua'),
        constructSkeleton=function() return {} end,
    },{__index=_G})
    for name,id in pairs(map) do env[name]=id end
    for axis,value in header:gmatch('local ([xyz]_axis) = (%d)') do env[axis]=tonumber(value) end
    env.Animations=run(read('scripts/'..bankPath), env)
    env.Animations={PARACHUTE_POSE=assert(env.Animations.PARACHUTE_POSE)}
    run(controller..'\n'..player, env)
    env.setupAnimation()
    local thread=coroutine.create(env.transportControl)
    local function step()
        local ok,ms=coroutine.resume(thread)
        assert(ok,ms)
        elapsed = elapsed + ms
        return ms
    end
    while calls==0 and elapsed<1200 do step() end
    assert(calls==30 and catchCount==1)
    assert(targets.UpArm12>70 and targets.UpArm22 < -65 and targets.LowLeg11>100)
    assert(targets.UpLeg11 < targets.UpLeg21-45 and targets.Torso1<0)
    if exit=='land' then
        local left, right=false,false
        while elapsed<5500 do
            step()
            left=left or targets.Head3 < -15
            right=right or targets.Head3 > 15
        end
        assert(left and right and catchCount==1,'opening must not repeat during glide')
    end
    local before=calls
    carrier=exit=='transfer' and 52 or nil
    env.boolInClosedCombat=exit=='combat'
    env.bodyDying=exit=='death'
    wet=exit=='swim'
    while step()<1000 do assert(elapsed<7000,'stuck in descent') end
    if exit=='land' then
        for joint,angle in pairs(targets) do assert(angle==0,joint..' still posed') end
    else
        assert(calls==before,'chute overwrote '..exit)
    end
end
print('PASS Asset parachute: real rig, catch, looping banks, landing and interrupted descents')
