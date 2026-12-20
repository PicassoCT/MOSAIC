local visible={}
local function noop() end
local function check(id) assert(type(id)=="number","piece ID expected") end
local function show(id) check(id);visible[id]=true end
local function hide(id) check(id);visible[id]=false end
local function foreach(items,fn) for _,v in pairs(items) do fn(v) end end
local function zero() return 0 end
local env=setmetatable({
    GG={GlobalGameState="normal"}, include=noop,script={},getDetermenisticMapHash=zero,
    getDeterministicStationaryUnitHash=zero,piece=function(name) return ({Wire=11,Gate=12})[name] or 0 end,
    Show=show,Hide=hide,showT=function(t) foreach(t,show) end,hideT=function(t) foreach(t,hide) end,
    reset=noop,foreach=foreach,Spin=check,Sleep=coroutine.yield,randSign=function() return 1 end,
},{__index=_G})
setfenv(assert(loadfile("scripts/objective_presidentialpalacescript.lua")),env)()
env.TablesOfPiecesGroups={BodyGuard={1,2,3},Limo={4,5}}
env.addToShowTable(4)
local step=coroutine.wrap(env.crisisModeWatcher)
for _,phase in ipairs({"anarchy","postlaunch","launchleak","pacification"}) do
    assert(step()==1000)
    env.GG.GlobalGameState=phase
    assert(step()==3000)
    assert(visible[1] and visible[2] and visible[3] and visible[11] and visible[12] and not visible[4])
    env.GG.GlobalGameState="normal"
    assert(step()==5000)
    assert(visible[4] and not visible[5] and not visible[11] and not visible[12])
    assert(not visible[1] and not visible[2] and not visible[3] and #env.toShowTable==1)
end
print("PASS: palace guards, gate, wire and limo restoration over four crises")
