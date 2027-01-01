-- Run via the external suite: run.sh -- lua tests/protagon_material_prices_test.lua
-- Use the real material gadget, factory morph spec and warhead announcement.
local function noop() end
local function empty() return {} end
VFS={Include=dofile}
gadgetHandler={IsSyncedCode=function() return true end}
UnitDefs,UnitDefNames={},{}
local function define(name,cost)
    local def={id=#UnitDefs+1,name=name,energyCost=cost or 0}
    UnitDefs[def.id],UnitDefNames[name]=def,def
    return def.id
end
for _,name in ipairs({'protagonsafehouse','antagonsafehouse','propagandaserver',
    'icon_buy_material','icon_sell_material','physicspayload','biopayload',
    'informationpayload','potemkinpayload','launcherdecoy'}) do define(name) end
local launcher=define('launcher')
local factory=define('warheadfactory')
local truck=define('ground_truck_mg',100)
local agent=define('operativeinvestigator',100)
local morph=dofile('luarules/configs/side_morph_defs/Protagon.lua').armybase[1]
local upgrade=define('protagon_morph_armybase_'..morph.into,morph.energy)
local sides={'Protagon','Antagon','Protagon','Protagon','Gaia'}
local allies={0,1,0,2,3}
local units,params,standoff,writes
local function teams(ally)
    local result={}
    for team,a in ipairs(allies) do
        if ally==nil or a==ally then result[#result+1]=team end
    end
    return result
end
Spring={
    GetTeamList=teams,GetGaiaTeamID=function() return 5 end,
    GetTeamInfo=function(t) return t,0,false,false,sides[t],allies[t] end,
    AreTeamsAllied=function(a,b) return allies[a]==allies[b] end,
    GetTeamRulesParam=function(t,k) return params[t][k] end,
    SetTeamRulesParam=function(t,k,v,access) assert(access.allied and not access.public);params[t][k]=v end,
    GetGameRulesParam=function(k) if k=='standoff_active' then return standoff end end,
    SetGameRulesParam=noop,GetGameFrame=function() return 1 end,
    GetAllUnits=function() local ids={};for id in pairs(units) do ids[#ids+1]=id end;return ids end,
    GetUnitTeam=function(id) return units[id].team end,
    GetUnitDefID=function(id) return units[id].def end,
    GetUnitIsBuilding=noop,ValidUnitID=function(id) return units[id]~=nil end,
    GetUnitIsDead=function() return false end,
    SetUnitCosts=function(id,v)
        assert(not v.metalCost and not v.buildTime)
        units[id].cost=v.energyCost;writes=writes+1
    end,
    SetUnitRulesParam=function(id,k,v) units[id][k]=v end,
    SetUnitAlwaysVisible=function(id,value) units[id].visible=value end,
}
local function loadEconomy()
    gadget={}
    dofile('luarules/gadgets/game_material_economy.lua')
    gadget:Initialize()
end
local function add(id,def,team)
    units[id]={team=team,def=def}
    gadget:UnitCreated(id,def,team)
end
local function reset()
    units,params,standoff,writes={},{ {},{},{},{},{} },0,0
    GG={GlobalGameState='normal'}
    loadEconomy()
    add(10,truck,1);add(11,truck,2);add(12,upgrade,1);add(13,agent,1)
    add(20,launcher,2)
end
local function check(id,expected)
    assert(units[id].cost==expected and units[id].material_cost==expected, 'wrong material cost for '..id)
end
reset()
check(10,140);check(11,100);check(12,4200)
assert(not units[13].cost and GG.MaterialEconomy.MaterialCost(1,agent)==100)
assert(params[1].military_material_multiplier==1.4 and params[2].military_material_multiplier==1)
-- Hidden launchers, a visible factory, and friendly/Gaia contacts must not leak intelligence.
gadget:UnitEnteredLos(20,2,1,launcher)
gadget:UnitEnteredLos(21,2,0,factory)
gadget:UnitEnteredLos(22,3,0,launcher)
gadget:UnitEnteredLos(23,5,0,launcher)
gadget:GameFrame(2)
check(10,140)
gadget:UnitEnteredLos(20,2,0,launcher)
gadget:GameFrame(3)
check(10,100);check(11,100);check(12,3000)
assert(params[1].military_material_multiplier==1 and params[3].military_material_multiplier==1)
assert(params[4].military_material_multiplier==1.4,'private discovery reached another alliance')
assert(params[1].material_income_factor==1 and params[1].material_buy_return==100)
local old=writes
gadget:UnitEnteredLos(20,2,0,launcher);gadget:GameFrame(4)
assert(writes==old,'a repeat sighting repriced units')
gadget:UnitDestroyed(20);units[20]=nil
gadget:Shutdown();loadEconomy()
check(10,100);add(14,truck,1);check(14,100)
units[14].team=4;gadget:UnitGiven(14,truck,4);check(14,140)
units[14].team=1;gadget:UnitGiven(14,truck,1);check(14,100)
GG.GlobalGameState='anarchy';gadget:GameFrame(5)
assert(params[1].material_income_factor==2 and params[1].material_buy_return==2000)
assert(params[2].material_income_factor==0.1)
GG.GlobalGameState='normal';standoff=1;gadget:GameFrame(6)
assert(params[1].material_income_factor==2 and params[2].material_income_factor==0)
standoff=0;gadget:GameFrame(7);check(10,100)

include,Hide,hideT,showTypeDependent=noop,noop,noop,noop
getDefusalCapableTypeTable,getCultureUnitModelTypes,getLoadAbleTruckTypes=empty,empty,empty
getChemTrailInfluencedTypes,getAutomationPayloadDisabledType,getAutomationPayloadDestroyedType=empty,empty,empty
isTeamAITeam, getPieceTableByNameGroups=noop,empty
function piece(name) return name end
function getGameConfig() return {game={culture='test'},military={warheads={defusalTimeMs=45000}}} end
local progress,worker,sounds
function Spring.GetUnitHealth(id)
    if units[id] then return 100,5000,0,0,progress end
end
function PlaySoundByUnitDefID(def,path)
    assert(def==unitDefID and path=='sounds/icons/warhead_created.ogg')
    sounds=sounds+1
end
Sleep=coroutine.yield
function StartThread(fn,...)
    if fn==defuseStateMachine or fn==showDefusalIcon or fn==showRepairIcon then return end
    if fn==PlaySoundByUnitDefID then return fn(...) end
    worker=coroutine.create(fn)
    assert(coroutine.resume(worker,...))
end
local function createPayload(name,initial)
    reset()
    progress,worker,sounds=initial,nil,0
    unitID,unitDefID,script=25,UnitDefNames[name].id,{}
    add(unitID,unitDefID,2)
    dofile('scripts/warheadpayloadscript.lua')
    script.Create()
end
for _,name in ipairs({'biopayload','physicspayload','potemkinpayload','informationpayload'}) do
    createPayload(name,0)
    gadget:GameFrame(2)
    assert(not units[25].visible and sounds==0)
    check(10,140)
    progress=0.7999
    for i=1,5 do assert(coroutine.resume(worker)) end
    -- Incomplete payloads must not let nearby operatives advance the
    -- defusal clock or force premature public discovery.
    function waitTillComplete(id)
        assert(id==unitID)
        while progress<1 do coroutine.yield() end
        return true
    end
    local waiting=coroutine.create(defuseStateMachine)
    local start=StartThread
    StartThread=function(fn)assert(fn==showDormantIcon)end
    assert(coroutine.resume(waiting) and coroutine.status(waiting)=='suspended')
    StartThread=start
    gadget:UnitEnteredLos(25,2,0,unitDefID)
    gadget:GameFrame(3)
    assert(not units[25].visible and sounds==0 and params[4].military_material_multiplier==1.4)
    check(10,100)
    progress=0.8
    assert(coroutine.resume(worker))
    gadget:GameFrame(4)
    assert(units[25].visible and sounds==1 and params[4].military_material_multiplier==1)
    assert(coroutine.status(worker)=='dead')
    check(10,100);check(12,3000)
end
createPayload('physicspayload',0.5)
units[25]=nil
assert(coroutine.resume(worker))
assert(coroutine.status(worker)=='dead' and sounds==0)
createPayload('physicspayload',0.5)
progress=1
assert(coroutine.resume(worker))
assert(units[25].visible and sounds==1)
createPayload('physicspayload',1)
assert(units[25].visible and sounds==1)
print('PASS Protagon military prices, launcher LOS, alliance privacy, public warheads, Helion, transfers, reload, supply and trade')
