local function read(path)
    local f=assert(io.open(path));local s=f:read('*a'):gsub('\r\n','\n');f:close();return s
end
local frame,starts,checked=0,0,nil
local teams={[10]=0,[20]=2,[30]=1}
local noop=function()end
local e=setmetatable({Spring={GetGameFrame=function()return frame end,
    GetUnitLastAttacker=function()return 20 end,AreTeamsAllied=function(a,b)return a==b or a==3 end},
    GG={houseHasSafeHouseTable={[10]=30}},UnitDefs={[5]={name='house'},[6]={name='assembly'}},
    UnitDamageFuncT={},raidWeaponDefID=7,houseTypeTable={[5]=true},RaidAbleType={[6]=true},
    echo=noop,conditionalEcho=noop,stunUnit=noop,doesUnitExistAlive=function()return true end,
    spGetUnitTeam=function(id)return teams[id]end,spGetUnitDefID=function()return 6 end,
    currentlyInterrogationRunning=function(target,attacker)checked={target,attacker};return false end,
    raidEventStreamFunction=function()starts=starts+1 end}, {__index=_G})
local filter=assert(read('scripts/lib_UnitScript.lua'):match('(function filterEventsUniqueByTime%b().-\nend)'))
assert(load(filter,'real cooldown','t',e))()
local impacts=read('luarules/gadgets/game_ProjectileImpacts.lua')
local first=assert(impacts:find('    filterUnitDamageEvents = {}',1,true))
local last=assert(impacts:find('    function makeDisguiseUnitTransparent',first,true))
assert(load(impacts:sub(first,last-1),'real raid entry','t',e))()
local function hit()return e.UnitDamageFuncT[7](10,5,0,1,false,7,20,8,2)end
for _,team in ipairs({2,3})do
    teams[30]=team;hit()
    assert(starts==0 and next(e.filterUnitDamageEvents)==nil,'friendly hosts must neither raid nor consume cooldown')
end
teams[30]=1
e.GG.CloseCombatInvolved={[20]=40}
hit()
assert(starts==0 and next(e.filterUnitDamageEvents)==nil,'a delayed hit cannot start a raid during melee')
e.GG.CloseCombatInvolved={}
hit()
assert(starts==1 and checked[1]==30 and checked[2]==20,'raid must check the actual attacker and occupant')
frame=1;hit();assert(starts==1,'repeated impact must be filtered')
frame=3000;hit();assert(starts==2,'expired cooldown must permit another attempt')
frame=3001;hit();assert(starts==2,'accepted attempt must reset cooldown')

local thread,visible,selectable,moved
local b={script={},unitID=45,include=noop,Spring={GetUnitTeam=function()return 2 end,
    SetUnitAlwaysVisible=function(_,value)visible=value end,
    SetUnitNoSelect=function(_,value)selectable=value end,
    MoveCtrl={Enable=function()moved=true end}},StartThread=function(fn)thread=fn end}
assert(load(read('scripts/raidicon_baseplatescript.lua'),'baseplate','t',b))()
assert(b.script.Create,'native Create callin is required')
b.script.Create()
assert(visible and selectable and moved and thread==b.delayedMortallyDependent,'baseplate initialization must start its parent lifecycle')
print('PASS: raid entry ownership, attacker identity, repeated cooldown and native baseplate initialization')

-- Reproduce the surviving houses and destroyed occupants from the Dhubai match.
local shared=e.GG.houseHasSafeHouseTable
e.houseOccupantDefs={[6]=true,[7]=true};e.gadget={};e.raidExposure={End=noop};e.shotBirdSwarms={}
assert(load(read('scripts/lib_mosaic.lua'):match('(function getInternalModulesHouse%b().-\nend)'),'lookup','t',e))()
e.RaidExternalAbort={[60]=true};e.GG.CloseCombatInvolved={[60]=80,[61]=80}
e.fightersByArena={[80]={[60]=true,[61]=true}}
assert(load(impacts:match('(function gadget:UnitDestroyed%b().-\n    end)'),'cleanup','t',e))()
e.filterUnitDamageEvents[60]=5
e.gadget:UnitDestroyed(60,1)
assert(not e.RaidExternalAbort[60] and not e.filterUnitDamageEvents[60])
assert(not e.GG.CloseCombatInvolved[60] and not e.fightersByArena[80][60])
e.GG.CloseCombatInvolved[60]=81
e.gadget:UnitDestroyed(80,1)
assert(e.GG.CloseCombatInvolved[60]==81 and not e.GG.CloseCombatInvolved[61] and not e.fightersByArena[80])
for _,pair in ipairs({{6998,26620,6},{12481,21205,7},{23428,28104,7}}) do
    local house,unit,def=pair[1],pair[2],pair[3]
    shared[house]=unit
    e.gadget:UnitDestroyed(unit,def)
    assert(shared[house]==nil)
    shared[house]=99
    e.gadget:UnitDestroyed(unit,def)
    assert(shared[house]==99)
end
frame=6500
local stuns=0;e.stunUnit=function()stuns=stuns+1 end
e.doesUnitExistAlive=function()return false end
hit();assert(not shared[10] and starts==2 and stuns==0)
shared[10]=30;e.doesUnitExistAlive=function()return true end
hit();assert(starts==3 and stuns>0)
shared[10]=nil;e.RaidAbleType[5]=true;frame=10000;hit()
assert(starts==4 and checked[1]==10)
print('PASS: dead occupants cleared, replacements retained, stale hits consume no stun/cooldown, ordinary house raids still work')
