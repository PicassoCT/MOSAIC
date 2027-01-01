local shared={RaidersActive={},CloseCombatInvolved={},InterrogationTable={}}
local team={[1]=1,[2]=2,[3]=2,[4]=3,[5]=0}
local reports,cloak,flags=0,{},{}
local S={
    GetUnitDefID=function(id)return id==5 and 99 or 1 end,
    GetUnitTeam=function(id)return team[id] end,
    GetUnitTransporter=function(id)return id==flags.carried and 6 or nil end,
    GetUnitIsDead=function(id)return flags.dead==id end,
    GetUnitIsStunned=function(id)return flags.stunned==id end,
    AreTeamsAllied=function(a,b)return a==b or (a==1 and b==3)end,
    ValidUnitID=function(id)return team[id]~=nil end,
    GetUnitRulesParam=function()end,
    SetUnitRulesParam=function(_,key)assert(key=='defusal_active')end,
    GetAllyTeamList=function()return {2}end,GetUnitLosState=function()return 0 end,
    SetUnitLosState=function()end,SetUnitLosMask=function()end,
    SetUnitCloak=function(id,v)cloak[id]=v end}
shared.ReportDefusal=function()reports=reports+1 end
local exposure=dofile('luarules/gadgets/include/raid_exposure.lua')(S,shared,true)
local service=dofile('luarules/gadgets/include/warhead_defusal.lua')(S,shared,exposure,{[1]=true},
    {InWater=function(id)return id==flags.wet end},function(id)return flags.busy==id end)
local function step(nearby,mode,remaining,payload)
    local id=payload or 10
    local actual,ms,actor=service.Update(id,1,nearby,300)
    assert(actual==mode and ms==remaining,tostring(actual)..' '..ms..' expected '..mode..' '..remaining)
    assert(shared.WarHeadState[id]==mode)
    return actor
end
step({5},'dormant',300)
for _,k in ipairs({'carried','stunned','wet','busy','dead'})do
    flags[k]=2;step({2},'dormant',300);flags[k]=nil
end
for _,t in ipairs({shared.CloseCombatInvolved,shared.InterrogationTable,shared.RaidersActive})do
    t[2]=true;step({2},'dormant',300);t[2]=nil
end
shared.HumanShield={HasShield=function(id)return id==2 end,IsHostage=function(id)return id==3 end}
step({2,3},'dormant',300);shared.HumanShield=nil
step({2},'defuse_in_progress',300)
assert(cloak[2]==false and shared.DefusersActive[2] and not shared.RaidersActive[2])
step({2},'dormant',300,11) -- cannot work on two at once
step({2,3},'defuse_in_progress',200)
assert(reports==1 and shared.DefusersActive[3])
step({2,3,4},'contested',200)
assert(shared.DefusersActive[2])
step({2,3},'defuse_in_progress',200)
assert(reports==1)
service.Interrupt(2)
assert(not shared.DefusersActive[2] and shared.DefusersActive[3])
step({2,3},'defuse_in_progress',100)
service.Interrupt(3)
for i=1,5 do step({2,3},'kaputt',100) end
step({4},'repair_in_progress',100)
step({4},'repair_in_progress',200)
step({1,2},'contested',200)
step({},'kaputt',200)
step({1},'repair_in_progress',200)
step({1},'dormant',300)
step({2},'defuse_in_progress',300)
assert(reports==2)
step({2},'defuse_in_progress',200)
step({},'kaputt',200)
assert(not shared.DefusersActive[2])
step({2},'defuse_in_progress',200)
step({2},'defuse_in_progress',100)
assert(step({2},'defused',0)==2)
assert(not shared.DefusersActive[2] and reports==3)
service.Remove(10)
assert(not shared.WarHeadState[10])
step({2},'defuse_in_progress',300)
service.Remove(2)
assert(not shared.DefusersActive[2])
step({3},'defuse_in_progress',200)
service.Remove(10)
assert(not shared.DefusersActive[3] and not shared.WarHeadState[10])
print('PASS defusal eligibility, mutual exclusion, reveal, contest, interruption, repair, scanner and cleanup')
