local f=assert(io.open('scripts/closeCombatArenascript.lua'))
local source=f:read('*a');f:close()
local definition=assert(source:match('(local function environmentalImpact%(.+\nend)\n\nfunction fightAnimation'))
definition=definition:gsub('local function environmentalImpact','function environmentalImpact',1)
local function compile(text,env)
    if setfenv then local fn=assert(loadstring(text));setfenv(fn,env);return fn end
    return assert(load(text,'environment exchange','t',env))
end
for _,case in ipairs({{kind='wall',attacker=11},{kind='car',attacker=12},{kind='car',attacker=11,cancel=12}})do
    local frame,held,released,impact=100,0,0,0
    local rules,turns={},{}
    local env=setmetatable({unitID=90,fighterOne=11,fighterTwo=12,arena=1,center=2,
        move1=3,move2=4,turn1=5,turn2=6,attach1=7,attach2=8,x_axis=1,y_axis=2,z_axis=3,
        StopSpin=function()end,Move=function()end,
        Turn=function(piece,axis,target,speed)assert(target==target and speed>0);turns[piece..':'..axis]=target end,
        Sleep=function()frame=frame+1 end,
        spGetGameFrame=function()return frame end,
        spSetUnitRulesParam=function(_,key,value)rules[key]=value end,
        currentFighter=function()return true end,
        spawnCegAtPieceGround=function()
            assert(frame-rules.melee_start_frame>=math.ceil(18/1.28),'impact preceded contact')
            impact=impact+1
        end,
        environment={Valid=function()return not case.cancel or frame<100+case.cancel end,
            Hold=function()held=held+1 end,Release=function()released=released+1 end},
        Spring={GetUnitVectors=function()return {0,0,1},{0,1,0},{-1,0,0}end,
            GetUnitPieceInfo=function()return {offset={0,0,0}}end}}, {__index=_G})
    compile(definition,env)()
    assert(env.environmentalImpact({id=70,kind=case.kind,nx=-1,nz=0},case.attacker,5,1.28,24))
    assert(held==1 and released==1 and rules.melee_environment_target==-1)
    assert(rules.melee_style==(case.kind=='wall' and 22 or 23))
    assert(rules.melee_attacker==case.attacker and rules.melee_exchange==5)
    assert(impact==(case.cancel and 0 or 1),'cancelled contact still emitted an impact')
    assert(frame-100==(case.cancel or math.ceil(54/1.28)),'exchange stalled or ended before recovery')
    local expected=case.attacker==11 and math.pi or 0
    assert(math.abs(math.abs(turns['1:2'])-expected)<1e-6,'victim was not oriented toward the surface')
end
-- A player that notices the exchange late still reaches subsequent keyframes
-- on the arena clock, and a replacement exchange cancels within one frame.
local exchanges=dofile('scripts/animations_melee_exchanges.lua')
local clockFrame,clockEpoch=105,7
Spring={GetUnitRulesParam=function(_,key)
    return ({melee_style=22,melee_start_frame=100,melee_exchange=clockEpoch})[key]
end,GetGameFrame=function()return clockFrame end,
ValidUnitID=function()return true end,GetUnitIsDead=function()return false end}
Sleep=function(ms)assert(ms==33);clockFrame=clockFrame+1 end
assert(exchanges.waitKey(90,7,18,6,1.28))
assert(clockFrame==115,'late player drifted away from the contact clock')
Sleep=function()clockFrame=clockFrame+1;clockEpoch=8 end
assert(not exchanges.waitKey(90,7,30,12,1.28) and clockFrame==116)
print('PASS: live wall/car choreography, both victim slots, shared impact clock, cancellation and recovery')
