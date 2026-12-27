-- Lua 5.1. Both locks share the original ponytail loop and its resource limit.
local function read(path)
    local f=assert(io.open(path))
    local src=f:read('*a')
    f:close()
    return src
end
local dae=read('objects3d/operative_investigator_v2.dae')
local script=read('scripts/operativeInvestigatorScript.lua')
local groups={LockLeft={21,22,23},LockRight={24,25,26},Tail={1,2,3,4,5,6,7}}
for _,prefix in ipairs({'LockLeft','LockRight'}) do
    for i=1,3 do assert(dae:find('node name="'..prefix..i..'"',1,true)) end
end
local env=setmetatable({unitID=8,center=15,Torso=16,Head=17,x_axis=1,y_axis=3,z_axis=2,
    TablesOfPiecesGroups=groups,upperBodyPieces={},lowerBodyPieces={},shownPieces={},
    cigaretteSmoke={Show=function()end}, Show=function()end}, {__index=_G})
local frame,wind,dir,heading,headYaw,started,slots=0,0,0,0,0,0,0
local shown,angles,commands={},{},0
env.showT=function(t) for _,v in ipairs(t) do shown[v]=true end end
env.Spring={
    GetUnitPieceMap=function()return {TailRotator=8} end,
    GetWind=function()return 0,0,0,wind,math.sin(dir),0,math.cos(dir)end,
    GetUnitDirection=function()return math.sin(heading),0,math.cos(heading)end,
    GetGameFrame=function()return frame end,
    UnitScript={GetPieceRotation=function(n)return 0,0,n==17 and headYaw or 0 end},
}
env.getGlobalLimitedRessource=function()slots=slots+1;return true end
env.StartThread=function()started=started+1 end
env.Turn=function(p,a,t,s)
    assert(t==t and s>=0)
    if p>=21 then
        assert(p<=26 and (a==1 or a==2) and math.abs(math.deg(t))<=15.001)
        commands=commands+1
    end
    angles[p*3+a]=math.deg(t)
end
env.Sleep=function(n)assert(n==100);coroutine.yield()end
local code=assert(script:match('(function showBody%(%)%s*.-)\nboolHasPonyTail = false'))..' '..
    assert(script:match('(function localclamp.-)\nfunction PlayAnimation'))
setfenv(assert(loadstring(code)),env)()
env.showBody();shown={};env.showBody()
assert(slots==1 and started==1)
for p=21,26 do assert(shown[p]) end
local function start()return coroutine.create(function()env.tailWind(groups.Tail)end)end
local co=start()
local function sample()
    commands=0
    local ok,err=coroutine.resume(co)
    assert(ok,err)
    assert(commands<=12)
    frame=frame+3
end
sample();assert(commands==12)
sample();assert(commands==0,'still air should settle')
wind,dir=20,math.pi/2
for i=1,20 do sample() end
assert(angles[26*3+2]<angles[23*3+2],'right wind')
heading=math.pi
for i=1,20 do sample() end
assert(angles[23*3+2]>0 and angles[26*3+2]>0,'turned away from wind')
wind=0;env.boolWalking=true
for i=1,20 do sample() end
assert(angles[23*3+1]>angles[21*3+1],'tips should trail')
env.boolWalking=false
for i=1,60 do sample() end
sample();assert(commands==0,'repeated idle turns')
env.bodyDying=true;sample();assert(coroutine.status(co)=='dead' and commands==0)
print('PASS: V2 locks, one thread, rest, run, change of heading, reveal and death')
