-- Exercise the production lifecycle observer, dependency cleanup and ownership
-- replacement with native callback ordering. No engine mutation from logging.
unpack = unpack or table.unpack
local frame, nextID, denySpawn = 30, 100, false
local units, logs = {}, {}
GG = {houseHasSafeHouseTable = {}}
CMD = {RECLAIM = 90, SELFD = 65}
UnitDefs = {[1]={name='antagonsafehouse'},[2]={name='antagonassembly'},
    [3]={name='house_asian0'},[4]={name='operativeasset'},[5]={name='launcher'}}
UnitDefNames={launcher={id=5}}
WeaponDefs={[12]={name="test_damage"}}
function getSafeHouseTypeTable() return {[1]=true} end
function getAllSafeHouseUpgradeTypeTable() return {[2]=true,[5]=true} end
VFS = {Include=function() end}
gadgetHandler = {IsSyncedCode=function() return true end}
local traceGadget, dependencies
local function add(id,def,team)
    units[id]={def=def,team=team,hp=750,build=1,x=602,y=7,z=1645}
    if traceGadget then traceGadget:UnitCreated(id,def,team,99) end
end
local function kill(id,attacker)
    local u=assert(units[id]); local a=units[attacker]
    traceGadget:UnitDestroyed(id,u.def,u.team,attacker,a and a.def,a and a.team)
    if dependencies then dependencies:UnitDestroyed(id,u.def) end
    units[id]=nil
end
Spring = {
    Echo=function(line) logs[#logs+1]=line end,
    GetGameFrame=function() return frame end,
    GetAllUnits=function() local ids={};for id in pairs(units) do ids[#ids+1]=id end;table.sort(ids);return ids end,
    GetUnitDefID=function(id) return units[id] and units[id].def end,
    GetUnitTeam=function(id) return units[id] and units[id].team end,
    GetUnitPosition=function(id) local u=units[id];if u then return u.x,u.y,u.z end end,
    GetUnitHealth=function(id) local u=units[id];if u then return u.hp,750,0,0,u.build end end,
    GetUnitTooltip=function(id) if id==50 then return 'Housing Block - Al Mina Road 2 [A2]' end end,
    GetUnitExperience=function() return 2 end, GetUnitRotation=function() return 0,0,0 end,
    GetUnitBuildFacing=function() return 0 end,
    ValidUnitID=function(id) return units[id]~=nil end,GetUnitIsDead=function() return false end,
    CreateUnit=function(def,x,y,z,facing,team)
        if denySpawn then return end
        nextID=nextID+1;add(nextID,def,team);return nextID
    end,
    SetUnitHealth=function(id,data) units[id].hp=data.health;units[id].build=data.build end,
    SetUnitExperience=function() end,SetUnitRotation=function() end,
    DestroyUnit=kill,
}
local function logged(...)
    local needles={...}
    for _,line in ipairs(logs) do
        local matches=true
        for _,needle in ipairs(needles) do if not line:find(needle,1,true) then matches=false end end
        if matches then return line end
    end
    error('missing log: '..table.concat(needles,' / ')..'\n'..table.concat(logs,'\n'))
end
add(10,1,1);add(50,3,0);add(60,4,2)
GG.houseHasSafeHouseTable[50]=10
gadget={};dofile('luarules/gadgets/game_safehouse_trace.lua');traceGadget=gadget;traceGadget:Initialize()
gadget={};dofile('luarules/gadgets/game_mortallyDependant.lua');dependencies=gadget
assert(traceGadget:GetInfo().layer<dependencies:GetInfo().layer,'trace must run before destructive callbacks')
logged('event=existing','unit=10','host=50','Al Mina Road 2')
local count=#logs
traceGadget:UnitCommand(60,4,2,20,{50})
assert(#logs==count,'unrelated units must not generate logs')
traceGadget:UnitFinished(10,1,1)
traceGadget:UnitCloaked(10,1,1);traceGadget:UnitDecloaked(10,1,1)
logged('event=cloaked','unit=10');logged('event=decloaked','unit=10')
traceGadget:UnitCommand(10,1,1,CMD.SELFD,{})
traceGadget:UnitCommand(60,4,2,CMD.RECLAIM,{10})
logged('event=finished','unit=10');logged('event=command','command="65"')
logged('event=reclaim_order','unit=10','builder="60"')
traceGadget:UnitTaken(10,1,1,2);units[10].team=2;traceGadget:UnitGiven(10,1,2,1)
logged('event=ownership_taken','old_team="1"','new_team="2"')
logged('event=ownership_given','team=2','old_team="1"')
traceGadget:UnitDamaged(10,1,2,75,false,12,nil,60,4,2)
frame=60;kill(50,60)
logged('event=removal_requested','unit=10','reason="host_destroyed"','host_attacker="60"')
logged('event=destroyed','unit=10','reason="host_destroyed"','last_damage_frame="30"','last_weapon="12"','Al Mina Road 2')
assert(not units[10],'normal dependency cleanup must still destroy the occupant')

-- Recycled IDs must not inherit the previous death reason or lose old/new types.
add(10,1,1)
local context=GG.SafehouseTrace.BeginTransform(10,2,1,'morph')
GG.SafehouseTrace.Removal(10,'morph',{new_type='antagonassembly'})
kill(10);add(10,2,1);GG.SafehouseTrace.EndTransform(context,10)
logged('event=transform_complete','type=antagonsafehouse','new_type="antagonassembly"','new_unit="10"')
kill(10)
logged('event=destroyed','type=antagonassembly','reason="unattributed_engine_destruction"')

-- Real replacement helper links identities, migrates the host and reports
-- failed spawns without claiming the original unit was removed.
add(20,1,1);add(50,3,0);GG.houseHasSafeHouseTable[50]=20
local replace=dofile('scripts/lib_unit_replacement.lua')
local newID=assert(replace(20,2,{reason='sleeper_activation'}))
assert(not units[20] and units[newID].team==2 and GG.houseHasSafeHouseTable[50]==newID)
logged('event=destroyed','unit=20','reason="sleeper_activation"')
logged('event=transform_complete','unit=20','new_unit="'..newID..'"','new_team="2"')
denySpawn=true;count=#logs
assert(replace(newID,1,{reason='counterintelligence_restoration'})==nil)
assert(units[newID] and units[newID].team==2 and GG.houseHasSafeHouseTable[50]==newID)
logged('event=transform_failed','reason="counterintelligence_restoration"')
assert(#logs==count+2,'failed replacement should only log begin/failure')
GG.SafehouseTrace.Removal(newID,'raid_lost',{raider=60,raider_team=2})
kill(newID)
logged('event=removal_requested','reason="raid_lost"','raider="60"')
logged('event=destroyed','reason="raid_lost"')
-- The final attacker can differ from the last recorded hit.
add(70,5,1);add(71,4,0)
traceGadget:UnitDamaged(70,5,1,80,false,12,123,60,4,2)
frame=65;kill(70,71)
logged('event=destroyed','type=launcher','reason="combat"',' attacker="71"',' attacker_team="0"',
    'last_attacker="60"','last_hit_age_frames="5"','last_projectile="123"','last_weapon_name="test_damage"')
add(70,5,1)
assert(traceGadget:AllowUnitBuildStep(60,2,70,5,-0.01))
frame=90;kill(70)
local unknown=logged('event=destroyed','type=launcher','frame=90','reason="unattributed_engine_destruction"')
assert(not unknown:find('reclaim_builder') and not unknown:find('last_weapon'))
add(70,5,1);GG.houseHasSafeHouseTable[50]=70
GG.SafehouseTrace.Removal(70,'launch_consumed',{missile=75})
kill(50,60)
logged('event=destroyed','type=launcher','reason="launch_consumed"','missile="75"',
    'host_destroyed="true"','host_attacker="60"')
add(70,5,1)
assert(traceGadget:AllowUnitBuildStep(60,2,70,5,-0.1))
kill(70)
logged('event=destroyed','type=launcher','reclaim_builder="60"','reclaim_team="2"')
-- A safehouse destroyed before the upgrade completes still has its original type.
add(72,1,1)
_G.upgradeUnits = {[72]={def={into=5},progress=0.5}}
traceGadget:UnitDamaged(72,1,1,1600,false,12,124)
kill(72)
logged('event=destroyed','unit=72','type=antagonsafehouse','upgrade_target="launcher"',
    'upgrade_progress="0.5"','last_weapon_name="test_damage"','last_hit_age_frames="0"',
    'reason="unattributed_engine_destruction"')
_G.upgradeUnits = nil
print('PASS: launcher attacker, previous hit, ID reuse, launch cleanup and same-frame reclaim evidence')
traceGadget:Shutdown();assert(GG.SafehouseTrace==nil)
print('PASS: safehouse lifecycle, transfers, host death, damage context, ID reuse, replacement success/failure and removal reasons')
