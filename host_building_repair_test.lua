-- Exercise real command/lifecycle callbacks, spending and concurrent actors.
UnitDefs = {[1]={name='protagonsafehouse'}, [2]={name='operativeasset'},
    [3]={name='house_arab0'}, [4]={name='warheadfactory'}, [5]={name='ground_walker_mg'}}
Game={gameSpeed=30}
CMD={STOP=0,MOVE=10}
CMDTYPE={ICON_MODE=5,ICON_UNIT=12}
local units, supplies, events = {}, {[0]=1000,[1]=1000}, {}
local function add(id, def, team, hp, maximum, x)
    units[id]={def=def,team=team,hp=hp or 100,max=maximum or 100,build=1,x=x or 0,
        rules={},command=CMD.MOVE,tag=7}
    return units[id]
end
add(10,1,0); add(11,2,0); add(12,2,0); add(20,3,2,500,1000)
add(21,3,2,500,1000); add(30,1,1); add(31,2,1); add(40,5,0)
GG={houseHasSafeHouseTable={[20]=10,[21]=30},
    SafehouseTrace={Event=function(id,event,fields) events[#events+1]={id,event,fields} end},
    Counterintelligence={IsProductionDisabled=function(id) return units[id] and units[id].burned end}}
Spring={
    ValidUnitID=function(id) return units[id]~=nil end,
    GetUnitIsDead=function(id) return not units[id] or units[id].dead end,
    GetUnitDefID=function(id) return units[id] and units[id].def end,
    GetUnitTeam=function(id) return units[id] and units[id].team end,
    GetUnitHealth=function(id) local u=units[id];if u then return u.hp,u.max,0,0,u.build end end,
    GetUnitPosition=function(id) local u=units[id];if u then return u.x,0,0 end end,
    GetUnitRadius=function() return 20 end,
    GetUnitIsStunned=function(id) return units[id].stunned end,
    GetUnitTransporter=function(id) return units[id].transport end,
    GetUnitCurrentCommand=function(id) local u=units[id];if u then return u.command,0,u.tag end end,
    GetTeamResources=function(team) return supplies[team] end,
    UseTeamResource=function(team,resource,amount)
        assert(resource=='energy' and amount>0 and amount<=supplies[team])
        supplies[team]=supplies[team]-amount;return true
    end,
    SetUnitHealth=function(id,value) assert(value.health<=units[id].max);units[id].hp=value.health end,
    SetUnitMoveGoal=function(id,x,y,z,range) units[id].goal={x,y,z,range} end,
    ClearUnitGoal=function(id) units[id].goal=nil end,
    SetUnitRulesParam=function(id,key,value,access) assert(access.private);units[id].rules[key]=value end,
    FindUnitCmdDesc=function(id) return units[id].desc and 1 end,
    InsertUnitCmdDesc=function(id,desc) units[id].desc=desc end,
    EditUnitCmdDesc=function(id,index,update) for k,v in pairs(update) do units[id].desc[k]=v end end,
    GetAllUnits=function() return {40,31,30,21,20,12,11,10} end,
}
VFS={Include=function(path) return dofile(path) end}
gadget={};gadgetHandler={IsSyncedCode=function() return true end,RegisterCMDID=function() end}
dofile('luarules/gadgets/game_host_building_repair.lua')
gadget:Initialize()
local REPAIR=CMD_REPAIR_HOST
local frame=0
local function tick() frame=frame+30;gadget:GameFrame(frame) end
local function toggle(id,on)
    assert(gadget:AllowCommand(id,units[id].def,units[id].team,REPAIR,{on and 1 or 0})==false)
end
local function order(id,target)
    assert(gadget:AllowCommand(id,units[id].def,units[id].team,REPAIR,{target}))
    units[id].command=REPAIR;units[id].tag=units[id].tag+1
    return gadget:CommandFallback(id,units[id].def,units[id].team,REPAIR,{target},{},units[id].tag)
end
assert(units[10].desc.type==CMDTYPE.ICON_MODE and units[11].desc.type==CMDTYPE.ICON_UNIT)
assert(not units[20].desc and not units[40].desc)
assert(not gadget:AllowCommand(11,2,0,REPAIR,{21}),'enemy occupancy disclosed/accepted')
assert(not gadget:AllowCommand(40,5,0,REPAIR,{20}),'non-operative repair accepted')
toggle(10,true);tick()
assert(units[20].hp==525 and supplies[0]==975 and units[10].hp==100)
assert(units[10].command==CMD.MOVE,'safehouse production/order queue changed')
supplies[0]=0;tick();assert(units[20].hp==525 and units[10].rules.host_repair_status==2)
supplies[0]=7;tick();assert(units[20].hp==532 and supplies[0]==0,'partial supplies not used exactly')
supplies[0]=1000;units[10].stunned=true;tick();assert(units[20].hp==532)
units[10].stunned=false;units[20].hp=990;tick()
assert(units[20].hp==1000 and supplies[0]==990 and units[10].desc.params[1]=='0')
units[20].hp=900;tick();assert(units[20].hp==900,'completed repair became automatic healing')
units[11].x=500;order(11,20);tick()
assert(units[20].hp==900 and units[11].goal,'operative repaired remotely')
units[11].x=0;order(11,10);tick();assert(units[20].hp==925,'own icon target failed')
order(12,20);toggle(10,true);tick()
assert(units[20].hp==950,'repair workers stacked host repair rate')
toggle(10,false);units[11].command=CMD.MOVE;units[12].command=CMD.MOVE;tick()
assert(units[20].hp==950,'replacement order did not cancel operative repair')
order(11,20);units[11].transport=50;tick();assert(units[20].hp==950)
units[11].transport=nil;units[10].burned=true;tick();assert(units[20].hp==950)
assert(not gadget:AllowCommand(11,2,0,REPAIR,{20}),'burned host can be repaired')
units[10].burned=false;toggle(10,true)
gadget:AllowCommand(10,1,0,CMD.STOP,{});tick();assert(units[20].hp==950)
toggle(10,true);gadget:UnitTaken(10);units[10].team=1;tick()
assert(units[20].hp==950 and units[10].desc.params[1]=='0','capture continued previous spending')
units[10].team=0;toggle(10,true);gadget:UnitDestroyed(20);units[20].dead=true;tick()
assert(units[10].desc.params[1]=='0','host loss did not cancel')
units[20].dead=false;GG.CityConstructionSites={[20]={}}
toggle(10,true);tick();assert(units[20].hp==950,'rubble/construction repaired')
GG.CityConstructionSites=nil;units[10].build=.5;toggle(10,true);tick()
assert(units[20].hp==950,'incomplete safehouse repaired host')
units[10].build=1
-- The operative may protect an upgraded installation too, using the same link.
add(50,4,0);GG.houseHasSafeHouseTable[20]=50;order(11,50);tick()
assert(units[20].hp==975)
units[11].team=1;gadget:UnitGiven(11);tick();assert(units[20].hp==975)
GG.houseHasSafeHouseTable[20]=10;toggle(10,true)
gadget:Shutdown();assert(units[10].desc.params[1]=='0','shutdown left repair button enabled')
units[10].desc.params[1]='1';gadget:Initialize()
assert(units[10].desc.params[1]=='0','reload retained a stale repair mode')
assert(events[1][2]=='host_repair_started' and #events>4,'repair lifecycle not logged')
print('PASS: host repair ownership, range, supplies, queue preservation, concurrency, completion, capture, death and construction guards')
