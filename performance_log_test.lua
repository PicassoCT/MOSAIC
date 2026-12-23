local now, drawFrame, gameFrame = 0, 100, 300
local paused, calls, records = false, 0, {}
local function query(value)
    calls = calls + 1
    return value
end
widget = {}
Spring = {
    GetTimer = function() return query(now) end,
    DiffTimers = function(a,b) return a-b end,
    GetFPS = function() return query(45) end,
    GetDrawFrame = function() return query(drawFrame) end,
    GetGameFrame = function() return query(gameFrame) end,
    GetCameraState = function(asTable) assert(asTable == false); return query('ta') end,
    GetCameraPosition = function() return 100, 500, 300 end,
    GetCameraDirection = function() return 0,-1,0 end,
    GetCameraFOV = function() return 45,75 end,
    GetViewGeometry = function() return 1920,1080 end,
    GetVisibleUnits = function(team,radius,icons)
        assert(team == -1 and radius == nil and icons == true)
        return query({12,18,42})
    end,
    GetGameSpeed = function() return 1,1,paused end,
    IsGUIHidden = function() return false end,
    Echo = function(line) records[#records+1] = line end,
}
dofile('luaui/widgets_mosaic/dbg_performance_log.lua')
local function samples()
    local result = {}
    for _,line in ipairs(records) do
        if line:find(' fps=',1,true) then result[#result+1] = line end
    end
    return result
end
widget:Update()
assert(calls == 0 and #records == 0, 'disabled must do no work')
assert(not widget:TextCommand('perflog_other on'))
assert(widget:TextCommand('perflog status'))
assert(records[#records]:find('logging=false',1,true))
widget:TextCommand('perflog nonsense')
widget:Update()
assert(calls == 0, 'invalid command must not enable logging')
widget:TextCommand('perflog on')
now = 6.99
widget:Update()
assert(#samples() == 0)
widget:TextCommand('perflog on') -- repeated on must not postpone next sample
now,drawFrame,gameFrame = 7,415,510
widget:Update()
local first = samples()[1]
assert(first and first:find('window_fps=45.0',1,true))
assert(first:find('sim_fps=30.0 visible_units=3 camera=ta',1,true))
assert(first:find('pos=(100.0,500.0,300.0)',1,true))
assert(first:find('viewport=1920x1080 paused=false',1,true))
paused = true
now,drawFrame = 14,730
widget:Update()
assert(samples()[2]:find('sim_fps=0.0',1,true))
assert(samples()[2]:find('paused=true',1,true))
now = 44 -- long stall: one record with the actual elapsed time
widget:Update()
assert(#samples() == 3 and samples()[3]:find('sample_seconds=30.00',1,true))
widget:Update()
assert(#samples() == 3)
widget:TextCommand('perflog off')
local stoppedCalls = calls
now = 100
widget:Update()
assert(calls == stoppedCalls and #samples() == 3)
widget:TextCommand('perflog on')
now = 106.99
widget:Update()
assert(#samples() == 3, 're-enable must start a fresh interval')
now = 107
widget:Update()
assert(#samples() == 4)
print('PASS: opt-in commands, zero disabled queries, seven-second wall cadence, pause, stalled client, camera/count output and restart')
