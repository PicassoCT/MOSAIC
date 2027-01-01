local units={[1]={team=0,def=1},[2]={team=1,def=2},[3]={team=2,def=2},[4]={team=2,def=3},
    [5]={team=2,def=4},[6]={team=2,def=2},[7]={team=2,def=2}}
local order,flags,guardX,guardZ,scans=nil,64,nil,nil,0
local S={
    GetGaiaTeamID=function()return 0 end,GetTeamAllyTeamID=function()return 0 end,
    GetUnitWeaponState=function()return flags end,
    SetUnitWeaponState=function(_,_,state)flags=state.avoidFlags end,
    ValidUnitID=function(id)return units[id]~=nil end,GetUnitIsDead=function(id)return units[id].dead end,
    GetUnitDefID=function(id)return units[id].def end,GetUnitTeam=function(id)return units[id].team end,
    GetUnitIsCloaked=function(id)return units[id].cloak end,
    GetUnitLosState=function(id)return {los=not units[id].fog} end,
    GetUnitTransporter=function(id)return units[id].carrier end,
    GetGroundHeight=function()return 10 end,TestMoveOrder=function()return true end,
    CreateUnit=function(_,x,_,z)guardX,guardZ=x,z;return 1 end,
    DestroyUnit=function()end,GiveOrderToUnit=function()end,SetUnitAlwaysVisible=function()end,
    SetUnitTarget=function(_,target)order=target end,
    GetUnitsInCylinder=function(x,z,r)
        scans=scans+1;assert(x==guardX and z==guardZ and r<=650)
        return {1,2,4,5,7,6,3}
    end,
    GetUnitPosition=function(id)
        assert(not units[id].fog and not units[id].cloak,'read hidden position')
        return guardX+(units[id].offset or 0),10,guardZ
    end}
local guards=dofile('luarules/gadgets/include/refugee_exit_guards.lua').New(S,
    {mapSizeX=4000,mapSizeZ=4000},{[1]={maxWeaponRange=650}},
    {ground_tank_day={id=1},ground_truck_mg={id=2},armsdealersmuggleroutpost={id=3},civilianagent={id=4}},
    {MOVE=10,MOVE_STATE=50,FIRE_STATE=45},function()return 25,1000 end,
    nil,nil,nil,nil,nil,function(team)return team==2 and 'antagon' or 'protagon' end)
units[3].offset=100;units[6].offset=150;units[7].cloak=true
guards.Step(false,1,15)
assert(order==3 and guards.CanEngage(3,1) and flags==64)
for _,id in ipairs({1,2,4,5,6,7})do assert(not guards.CanEngage(id,1))end
units[3].team=1
assert(not guards.CanEngage(3,1),'captured target must be protected at impact')
guards.Step(false,1,30);assert(order==6)
units[6].fog=true;guards.Step(false,1,45);assert(not order and flags==74)
units[6].fog=false;units[6].carrier=2;guards.Step(false,1,60);assert(not order)
units[6].carrier=nil;units[6].dead=true;guards.Step(false,1,75);assert(not order)
guards.Step(true,1,90);assert(scans==5 and not guards.IsBorderGuarded())
print('PASS local Antagon targets, cannon safety, enemy capture, exclusions and stand-down')
