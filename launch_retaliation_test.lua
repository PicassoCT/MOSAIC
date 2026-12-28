local function eq(a,b) assert(a==b,tostring(a)..' ~= '..tostring(b)) end
local w={frame=0,units={[1]={x=100,z=200},[2]={x=300,z=400}},rules={},shots={},ends={}}
local e=setmetatable({},{__index=_G});e.GG={};e.gadget={};e.WeaponDefNames={godrod={id=5}};e.UnitDefNames={launcher={id=1},launcherdecoy={id=2}}
e.gadgetHandler={IsSyncedCode=function() return true end};e.Script={SetWatchWeapon=function() end}
e.Spring={GetUnitDefID=function(id) return w.units[id] and (w.units[id].def or 1) end,
 GetAllUnits=function() local ids={};for id in pairs(w.units) do ids[#ids+1]=id end;return ids end,
 GetUnitRulesParam=function(id,k) return w.units[id] and w.units[id][k] end,
 SetUnitRulesParam=function(id,k,v) if w.units[id] then w.units[id][k]=v end end,
 SetUnitTooltip=function(id,t) w.units[id].tooltip=t end,
 SetUnitCloak=function(id,v) w.units[id].cloaked=v end,
 GetGameFrame=function() return w.frame end,GetUnitPosition=function(id) local u=w.units[id];if u then return u.x,0,u.z end end,
 SetGameRulesParam=function(k,v) w.rules[k]=v end,GetGroundHeight=function() return 0 end,GetGaiaTeamID=function() return 0 end,
 ValidUnitID=function(id) return w.units[id]~=nil end,GetUnitIsDead=function(id) return w.units[id]==nil end,
 DestroyUnit=function(id) w.units[id]=nil;e.gadget:UnitDestroyed(id) end,
 SpawnProjectile=function(def,p) eq(def,5);w.shots[#w.shots+1]=p;return #w.shots end,
 GameOver=function(win) w.ends[#w.ends+1]=win end}
setfenv(assert(loadfile('luarules/gadgets/game_launch_retaliation.lua')),e)();e.gadget:Initialize()
local api=e.GG.LaunchRetaliation
local notified={}
e.GG.PoliceEmergency={Site=function(id)
    assert(w.units[id].launcher_fired==1 and not w.units[id].cloaked)
    notified[id]=true
end}
assert(not api.Register(1,nil,0),'failed launches must not retaliate')
assert(not next(notified));assert(api.Register(1,10,0));assert(notified[1]);assert(not api.Register(1,10,0),'duplicate register')
assert(api.Register(2,11,30));eq(w.rules.launch_retaliation_count,2)
e.Spring.DestroyUnit(1);e.gadget:UnitDestroyed(10)
w.units[1]={x=3500,z=3500} -- reused ID must not be condemned
assert(api.HoldGameOver({7}));assert(api.HoldGameOver({99}))
e.gadget:GameFrame(599);eq(#w.shots,0);eq(#w.ends,0)
e.gadget:GameFrame(600);eq(#w.shots,1);eq(w.shots[1].pos[1],100);eq(w.shots[1].pos[3],200)
e.gadget:ProjectileDestroyed(1);e.gadget:GameFrame(601);eq(#w.ends,0);assert(w.units[1])
e.gadget:Shutdown();e.gadget={};setfenv(assert(loadfile('luarules/gadgets/game_launch_retaliation.lua')),e)();e.gadget:Initialize()
e.gadget:GameFrame(630);eq(#w.shots,2)
e.gadget:ProjectileDestroyed(2);e.gadget:GameFrame(631);eq(#w.ends,1);eq(w.ends[1][1],7)
assert(not w.units[2]);eq(w.rules.launch_retaliation_count,0)
e.gadget:GameFrame(9999);eq(#w.shots,2);eq(#w.ends,1)
print('PASS unconditional launch replies: 20s, duplicates, interception, dead/reused launcher, multiple launches, reload, frozen victory')

w.units[3]={x=100,z=200,def=1};w.units[4]={x=100,z=200,def=2}
e.gadget:UnitCreated(4,2,1,3)
assert(e.gadget:AllowUnitCloak(3),'unfired launcher lost cloak')
assert(not notified[3] and e.GG.LaunchRetaliation.DecoyLaunched(4))
assert(notified[3] and not notified[4])
assert(not e.gadget:AllowUnitCloak(3) and not w.units[3].cloaked)
eq(w.rules.launch_retaliation_count,0) -- decoy reveals but never invokes nuclear retaliation
w.units[3].team=2;assert(not e.gadget:AllowUnitCloak(3),'capture erased launch exposure')
e.gadget:Shutdown();e.gadget={};setfenv(assert(loadfile('luarules/gadgets/game_launch_retaliation.lua')),e)();e.gadget:Initialize()
assert(not e.gadget:AllowUnitCloak(3),'reload erased launch exposure')
w.units[5]={x=100,z=200,def=1};w.units[6]={x=100,z=200,def=2};e.gadget:UnitCreated(6,2,1,5)
e.Spring.DestroyUnit(5);w.units[5]={x=999,z=999,def=1}
assert(not e.GG.LaunchRetaliation.DecoyLaunched(6) and e.gadget:AllowUnitCloak(5),'recycled launcher was exposed')
print('PASS: decoy launch permanently uncloaks its source, survives capture/reload, and cannot expose a recycled ID')
