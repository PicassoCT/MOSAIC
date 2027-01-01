local units={[1]={rural=true},[2]={},[3]={}}
local queries,spawned=0,{}
gadget={};gadgetHandler={IsSyncedCode=function() return true end}
VFS={Include=function() end}
UnitDefs={[1]={name='house_western0'}}
GG={UnitsToSpawn={PushCreateUnit=function(_,name,x,y,z) spawned[#spawned+1]={name=name,x=x} end}}
getGameConfig=function() return {game={culture='international'}} end
getUnitType_BaseTypeMap=function() return {house_western0='house'} end
getDecalMap=function() return {house={rural={'farm_ground'},urban={'city_ground'}}} end
getCultureUnitModelTypes=function() return {[1]=true} end
getObjectiveTypes=function() return {} end
getAllNearUnit=function(id)
    assert(id~=1,'explicit rural plot performed an unnecessary density query')
    queries=queries+1;return {10,11,12}
end
foreach=function(t,fn) local r={};for _,id in ipairs(t) do local v=fn(id);if v then r[#r+1]=v end end;return r end
count=function(t) return #t end
getGroundHeigthGrid=function() return 20,20,20 end
Spring={GetGaiaTeamID=function() return 0 end,GetGameFrame=function() return 0 end,
    GetUnitDefID=function(id) return (id>=10 or units[id]) and 1 or nil end,
    GetUnitTeam=function() return 0 end,GetUnitIsDead=function(id) return not units[id] end,
    GetUnitRulesParam=function(id) return units[id].rural and 1 or nil end,
    GetUnitPosition=function(id) assert(units[id]);return id*100,20,100 end}
dofile('luarules/gadgets/game_decorationDecalSpawner.lua')
for id=1,3 do gadget:UnitCreated(id,1,0) end
units[3]=nil -- failed mirror rollback before the delayed decoration frame
gadget:GameFrame(1)
assert(#spawned==2 and spawned[1].name=='farm_ground' and spawned[2].name=='city_ground')
assert(queries==1)
print('PASS: farm grounds remain rural, ordinary density rules unchanged, rolled-back houses skipped')
