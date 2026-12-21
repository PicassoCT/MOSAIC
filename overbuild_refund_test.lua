-- Real safehouse attachment and material economy, with engine balances and
-- the network registration boundary observed independently of the AI.
local function noop() end
local function empty() return {} end
local units,balances,params,registrations={},{},{},{}
local host=77
local function add(id,def,team)
    units[id]={def=def,team=team,rules={},complete=true}
end
local teams={1,2,3}
for _,id in ipairs(teams) do balances[id]={metal=0,energy=0};params[id]={} end
UnitDefs,UnitDefNames={},{}
VFS={Include=dofile}
local policy=dofile('luarules/configs/material_economy.lua')
for id,name in ipairs({'protagonsafehouse','antagonsafehouse','propagandaserver','launcher',
    policy.trade.buy,policy.trade.sell,'antagonassembly','protagon_morph_armybase_helion','house'}) do
    local def={id=id,name=name,metalCost=2000,energyCost=2000,customParams={},buildOptions={}}
    UnitDefs[id],UnitDefNames[name]=def,def
end
UnitDefs[7].metalCost,UnitDefs[7].energyCost=2500,5000
UnitDefs[8].customParams.isupgrade=true
GG={houseHasSafeHouseTable={[host]=10},InstanceCulture='western',Counterintelligence={
    IsProductionDisabled=function()return false end,BeginMorph=noop,EndMorph=noop,
    BeginOverbuild=function(previous)
        assert(previous==GG.houseHasSafeHouseTable[host])
        return units[previous].loyalty
    end,
    EndOverbuild=function(previous,handler,loyalty,id)
        if not id then return end
        assert(not units[previous])
        assert(id==GG.houseHasSafeHouseTable[host])
        units[id].loyalty=loyalty or handler
        registrations[#registrations+1]={id,handler,loyalty}
    end}}
local allied,failed,interrupt=false,false,nil
Spring={SetUnitNanoPieces=noop,
    GetTeamResources=function(t,k) return balances[t][k],10000 end,
    SetTeamResource=function(t,k,v) assert(v<=10000);balances[t][k]=v end,
    GetTeamRulesParam=function(t,k) return params[t][k] end,
    SetTeamRulesParam=function(t,k,v) params[t][k]=v end,
    GetUnitRulesParam=function(id,k) return units[id].rules[k] end,
    SetUnitRulesParam=function(id,k,v) units[id].rules[k]=v end,
    GetUnitCosts=function(id)
        local d=UnitDefs[units[id].def]
        return 30,d.metalCost,units[id].energy or d.energyCost
    end,
    SetUnitCosts=function(id,c) units[id].energy=c.energyCost end,
    GetUnitTeam=function(id)return units[id].team end,
    GetUnitDefID=function(id)return units[id].def end,
    GetTeamList=function() return teams end,GetGaiaTeamID=function() return 0 end,
    GetTeamInfo=function(t) return t,nil,false,false,t==1 and 'antagon' or 'protagon' end,
    GetAllUnits=empty,GetGameFrame=function()return 1 end,GetGameRulesParam=noop,SetGameRulesParam=noop,
    ValidUnitID=function(id)return units[id]~=nil end,GetUnitIsDead=function(id)return not units[id] end,
    GetUnitHealth=function(id)return 100,100,0,0,units[id].built or 1 end,
    AreTeamsAllied=function(a,b)return allied or a==b end,
    DestroyUnit=function(id)if not failed then units[id]=nil end end,
}
gadgetHandler={IsSyncedCode=function()return true end}
local function reload()
    gadget={}
    dofile('luarules/gadgets/game_material_economy.lua')
    gadget:Initialize()
    return GG.MaterialEconomy
end
local economy=reload()
local function attach(id)
    local e=setmetatable({
        include=noop,piece=noop,script={},unitID=id,unitDefID=units[id].def,
        getGameConfig=function()return {game={},espionage={safehouses={buildRange=100}}} end,
        getCultureUnitModelTypes=function()return {[9]=true}end,
        getSafeHouseUpgradeTypeTable=empty,getSafeHouseTypeTable=empty,getOperativeTypeTable=empty,getHouseTypeTable=empty,
        getAllNearUnit=function()return {host}end,
        foreach=function(list,filter,act)for _,item in ipairs(list)do if filter(item)then act(item)end end end,
        doesUnitExistAlive=Spring.ValidUnitID,isUnitComplete=function(n)return units[n] and units[n].complete end,
        waitTillComplete=function(n)if n~=id and interrupt then interrupt() end end,
        isCityBuildingHabitable=function()return true end,
        moveUnitToUnit=noop,Sleep=noop,
    },{__index=_G})
    setfenv(assert(loadfile('scripts/safehousescript.lua')),e)()
    e.checkPreExistingKill=noop
    e.houseAttach()
end
add(host,9,0);add(10,2,1);add(11,1,2);add(12,2,3)
-- Drive the actual factory handoff and completed morph. Model recycling the
-- old hub ID, with a different sticker price on its transformed definition.
do
    local options=dofile('luarules/configs/side_morph_defs/Antagon.lua').antagonsafehouse
    local price
    for _,v in ipairs(options) do if v.into=='antagonassembly' then price=v end end
    UnitDefs[10]={name='antagon_morph_antagonsafehouse_antagonassembly',metalCost=price.metal,
        energyCost=price.energy,customParams={isupgrade=true}}
    add(21,10,1)
    local f=assert(io.open('luarules/gadgets/unit_morph.lua'))
    local source=f:read('*a');f:close()
    local e=setmetatable({
        gadget={},morphDefs={},upgradeDefs={[10]=true},morphUnits={},
        upgradeUnits={[10]={teamID=1,def={into=7,metal=price.metal,energy=price.energy}}},
        spGetUnitDefID=Spring.GetUnitDefID,spDestroyUnit=Spring.DestroyUnit,
        spGetUnitBasePosition=function()return 100,0,100 end,spGetUnitHeading=noop,spSetUnitBlocking=noop,
        spGetUnitHealthCached=Spring.GetUnitHealth,spGetUnitExperience=function()return 0 end,XpScale=1,
        spGetUnitStates=empty,spFindUnitCmdDesc=noop,spGetUnitCommands=empty,spGetUnitShieldState=noop,
        spGetUnitIsTransporting=noop,spGetUnitTransporter=noop,doesUnitExistAlive=Spring.ValidUnitID,
        CreateMorphedUnit=function(m)add(m.unitID,m.unitDefAfterMorph.id,m.unitTeam);return m.unitID end,
        spUseUnitResource=function()error('completed upgrade charged twice')end,
    },{__index=_G})
    local body=assert(source:match('(local function getContainingHouse%(.-local function UpdateMorph%(.-\nend)'))
    local factory=assert(source:match('(function gadget:UnitFromFactory%(.-\nend)'))
    local advance=setfenv(assert(loadstring(body..'\n'..factory..'\nreturn UpdateMorph')),e)()
    e.gadget:UnitFromFactory(21,10,1,10,2)
    assert(not units[21])
    advance(10,e.morphUnits[10])
    assert(units[10].def==7 and units[10].rules.safehouse_invested_money==5500)
end
allied=true;attach(11);allied=false
units[11].complete=false;attach(11);units[11].complete=true
units[10].complete=false;attach(11);units[10].complete=true
interrupt=function()GG.houseHasSafeHouseTable[host]=12 end;attach(11);interrupt=nil
GG.houseHasSafeHouseTable[host]=10
assert(#registrations==0 and balances[1].metal==0 and units[10])
balances[1].energy=9500
attach(11);attach(11)
assert(#registrations==1 and not units[10] and GG.houseHasSafeHouseTable[host]==11)
assert(balances[1].metal==5500 and balances[1].energy==10000 and params[1].overbuild_material_due==6500)
assert(balances[2].metal==0 and balances[2].energy==0)
attach(12)
assert(#registrations==2 and registrations[2][2]==2 and registrations[2][3]==1 and GG.houseHasSafeHouseTable[host]==12)
assert(balances[2].metal==2000 and balances[2].energy==2000 and balances[3].metal==0)
economy=reload()
balances[1].energy=0;economy.Frame(30);economy.Frame(60)
assert(balances[1].energy==6500 and params[1].overbuild_material_due==0)
add(13,1,2);failed=true;attach(13);failed=false
assert(#registrations==2 and balances[3].metal==0 and GG.houseHasSafeHouseTable[host]==12)
-- A live military upgrade changes from 1.4x to 1x after 25% of construction.
add(14,8,2);units[14].built=0;economy.Track(14,8,2)
assert(units[14].energy==2800)
units[14].built=.25;economy.RevealUnit(4,1);economy.Frame(90)
units[14].built=1
local money,material=economy.Investment(14)
assert(money==2000 and material==2200)
print('PASS: successive overbuilds, real costs, changing material rates, caps, reload, stale/failed and allied exclusions')
