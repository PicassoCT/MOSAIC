-- Exercise the shared helper and interleaved cranes through zero and both
-- directions. A single zero must not poison the rest of the animation.
local function noop() end
local env=setmetatable({script={},GG={},unitID=100,Spring={},Game={gameSpeed=30,mapSizeX=8192,mapSizeZ=8192},
    VFS={Include=noop},include=function() return function()return {Start=noop} end end,
    piece=function(name)return name end},{__index=_G})
local function run(path)
    if setfenv then setfenv(assert(loadfile(path)),env)() else assert(loadfile(path,'t',env))() end
end
run('scripts/lib_UnitScript.lua')
assert(env.Signum(0)==0 and env.Signum(-0.0)==0)
assert(env.Signum(-360)==-1 and env.Signum(360)==1 and env.Signum(.01)==1)
run('scripts/objective_IndustrialComplexscript.lua')
local heads={0,-120,0,180}
local groups={Pot={},Crane={},Turret={},CoolDown={11}}
local index,round
env.TablesOfPiecesGroups=groups
env.showOnePiece=function()return 11 end
env.reset,env.showT,env.HideRadiancePiece,env.Move=noop,noop,noop,noop
env.math=setmetatable({random=function()return assert(heads[round]) end},{__index=math})
local pulls={}
env.Turn=function(p,axis,value)
    assert(math.abs(value)<math.huge,'invalid crane turn')
    if p==groups.Pot[index] then pulls[index][#pulls[index]+1]=value end
end
env.WTurn=function(p,axis,value)
    env.Turn(p,axis,value)
    coroutine.yield(p==groups.Turret[index])
end
local cranes={}
for i=2,3 do
    groups.Pot[i],groups.Crane[i],groups.Turret[i]=i,i+3,i+6
    cranes[i]=coroutine.wrap(function()env.Cranes(i)end)
end
for n=1,#heads do
    round=n
    pulls[2],pulls[3]={},{}
    for step=1,150 do
        index=2
        local done=cranes[2]()
        index=3
        assert(cranes[3]()==done,'cranes shared a swing clock')
        if done then break end
        assert(step<150,'swing never completed')
    end
    for i=2,3 do
        assert(#pulls[i]==100 and math.abs(pulls[i][2])>.001,'swing stopped after a zero heading')
    end
end
print('PASS: Signum and two interleaved crane swings through zero and signed angles')
