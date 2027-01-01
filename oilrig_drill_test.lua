-- Exercise two complete insertion/retraction cycles with interpolated motion.
local model = assert(io.open('objects3d/objective_oilrig.DAE', 'rb'))
local pieces, groups = {}, {}
for name in model:read('*a'):gmatch('<node name="([^"]+)"') do
    pieces[name] = name
    local prefix, index = name:match('^(.-)(%d+)$')
    if prefix then
        groups[prefix] = groups[prefix] or {}
        groups[prefix][tonumber(index)] = name
    end
end
model:close()
assert(#groups.Pipe == 6)
local now, phases, transfers, compensationChecks = 0, 0, 0, 0
local motions, visible, spinning = {}, {}, {}
local env, drillThread
local function value(piece)
    local m = motions[piece]
    if not m then return 0 end
    if now >= m.finish then return m.to end
    return m.from + (m.to-m.from)*(now-m.start)/(m.finish-m.start)
end
local function move(piece, axis, target, speed)
    assert(pieces[piece])
    if axis ~= 3 then return end
    local from = value(piece)
    if piece == 'Drill' then
        assert(target >= -96 and target <= 0, 'carriage exceeds one pipe length')
        assert(math.abs(target-from) <= 96, 'carriage traverses several segments')
    end
    if piece == 'Pipe1' and phases > 0 then
        assert(speed > 0, 'visible pipe string snaps during handover')
    end
    motions[piece] = {from=from, to=target, start=now,
        finish=now+(speed > 0 and math.abs(target-from)/speed*1000 or 0)}
end
local function wait(piece, axis)
    local m = axis == 3 and motions[piece]
    if m and m.finish > now then coroutine.yield(m.finish-now) end
end
local function noop() end
env = setmetatable({
    script={}, unitID=1, x_axis=1, y_axis=3, z_axis=2,
    include=noop, piece=function(name) return assert(pieces[name], name) end,
    getPieceTableByNameGroups=function() return groups end,
    isPieceAboveGround=function() return false end, SetRadiancePiece=noop,
    StartThread=function(fn)
        if fn == env.drillAnimation then drillThread=coroutine.create(fn) end
    end,
    Move=move, WaitForMove=wait,
    WMove=function(p,a,t,s) move(p,a,t,s);wait(p,a) end,
    Turn=noop, WTurn=function() coroutine.yield(1000) end,
    Spin=function(p) spinning[p]=true end,
    StopSpin=function(p) spinning[p]=nil end,
    Show=function(p)
        assert(pieces[p]);visible[p]=true
    end,
    Hide=function(p)
        assert(pieces[p])
        if p:match('^Pipe') and visible[p] then
            assert(not env.boolDrillDown, 'installed segment vanished')
            assert(math.abs(value('Drill')) < 1e-6 and not spinning.Drill,
                'pipe removed before lift completed')
            transfers=transfers+1
        end
        visible[p]=nil
    end,
    Sleep=function(ms)
        if ms == 25000 then
            phases=phases+1
            assert(math.abs(value('Drill')) < 1e-6 and not spinning.Drill)
            for _,p in ipairs(groups.Pipe) do
                assert((visible[p] == true) == env.boolDrillDown, 'wrong pipe inventory')
            end
            local depth = env.boolDrillDown and -6*95.82 or 0
            assert(math.abs(value('Pipe1')-depth) < .001, 'string depth drift across cycle')
            assert(not visible.TransportedPipe, 'transfer pipe left in gripper')
        end
        coroutine.yield(ms)
    end,
}, {__index=_G})
env.hideT=function(t) for _,p in ipairs(t) do env.Hide(p) end end
env.showT=function(t) for _,p in ipairs(t) do env.Show(p) end end
setfenv(assert(loadfile('scripts/objective_oilrigscript.lua')), env)()
env.script.Create()
while phases < 4 do
    local ok, delay = coroutine.resume(drillThread)
    assert(ok, delay)
    assert(delay and delay > 0, 'drill loop ended or stopped yielding')
    local finish=now+delay
    local drill, head = motions.Drill, motions.Pipe1
    local compensating = drill and head and drill.finish > now and head.finish > now
    local heldDepth=value('Drill')+value('Pipe1')
    while now < finish do
        now=math.min(finish, now+33)
        assert(value('Drill') >= -96 and value('Drill') <= .001)
        if compensating then
            assert(math.abs(value('Drill')+value('Pipe1')-heldDepth) < .001,
                'empty carriage drags installed pipes during its return')
            compensationChecks=compensationChecks+1
        end
    end
end
assert(transfers == 12 and compensationChecks > 1000)
print('PASS: two oilrig cycles, one-segment strokes, stationary string during handover, 12 pipes removed without drift')
