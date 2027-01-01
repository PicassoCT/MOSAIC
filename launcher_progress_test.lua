-- Exercise real launcher initialization, stage completion and cargo acceptance.
local function noop()end
local rules,threads,destroyed={},{},{}
local building=20
local e=setmetatable({script={},unitID=10,unitDefID=1,Spring={},GG={},UnitDefs={},
    UnitDefNames={launcherstep={id=2}},x_axis=1,y_axis=2,z_axis=3,
    piece=function()return 1 end,include=noop,Move=noop,Hide=noop,Show=noop,Spin=noop,StopSpin=noop,
    generatepiecesTableAndArrayCode=noop,hideT=noop,showT=noop,
    WaitForTurns=noop,WTurn=noop,echo=noop,
    getPieceTableByNameGroups=function()return {Step={},WIP={},Gantry={}}end,
    getGameConfig=function()return {military={launcher={readySteps=7}}}end,
    getLaunchablePayloadTypes=function()return {[3]=true}end,
    doesUnitExistAlive=function()return true end,
    StartThread=function(fn)threads[#threads+1]=fn end,
    Sleep=coroutine.yield,waitTillComplete=noop,
},{__index=_G})
e.Spring={GetUnitTeam=function(id)return id==33 and 2 or 1 end,AreTeamsAllied=function(a,b)return a==b end,GetGaiaTeamID=function()return 0 end,
    GetUnitDefID=function(id)return id==20 and 2 or 3 end,
    GetUnitIsBuilding=function()return building end,
    SetUnitBlocking=noop,SetUnitTooltip=noop,SetUnitNanoPieces=noop,
    SetUnitRulesParam=function(id,k,v,access)assert(access.allied and not access.public);rules[k]=v end,
    GetUnitRulesParam=function(id,k)return id==30 and k=='standoff_mounted' and 1 or 0 end,
    DestroyUnit=function(id)destroyed[id]=true end,
}
setfenv(assert(loadfile('scripts/launcherscript.lua')),e)()
e.script.Create()
assert(rules.launcher_steps==0 and rules.launcher_steps_required==7 and rules.launcher_payload_loaded==0)
local stage=coroutine.create(e.accountForBuiltLauncherSteps)
assert(coroutine.resume(stage));assert(rules.launcher_steps==1 and destroyed[20])
e.GG.WarHeadState={[30]='dormant',[31]='dormant',[32]='damaged'}
assert(not e.payloadCheck(30),'mounted standoff must not feed launcher')
assert(not e.payloadCheck(32),'damaged warhead must not arm launcher')
for _,mode in ipairs({'kaputt','repair_in_progress','defuse_in_progress','contested','defused'}) do
    e.GG.WarHeadState[32]=mode
    assert(not e.payloadCheck(32) and not destroyed[32],mode)
end
e.GG.WarHeadState[33]='dormant'
assert(not e.payloadCheck(33),'enemy warhead must not load automatically')
assert(e.payloadCheck(31));assert(rules.launcher_payload_loaded==1 and destroyed[31])
print('PASS launcher progress: allied readiness, completed stages, intact cargo acceptance, standoff exclusion')

e.UnitDefs[3]={name='physicspayload'}
e.WeaponDefNames={godrod={id=9}}
e.randSign=function()return 1 end
e.doesUnitExistAlive=function()return false end
e.Spring.GetUnitPosition=function()return 100,10,200 end
local projectiles,visible=0,0
e.Spring.SpawnProjectile=function(def,p)
    assert(def==9 and p.owner==10 and p.team==1 and p.pos[2]==10 and p.pos[1]>=100 and p.pos[3]>=200)
    projectiles=projectiles+1
    return 17
end
e.Spring.SetProjectileAlwaysVisible=function(id,value)assert(id==17 and value);visible=visible+1 end
e.script.Killed()
e.script.Killed()
assert(projectiles==1 and visible==1 and not e.GG.Launchers[1][10])
print('PASS: loaded launcher destruction releases its payload exactly once')
