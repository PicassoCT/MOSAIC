local frame=0
local calls,watched={},{}
local e=setmetatable({gadget={},GG={},Game={mapSizeX=8192,mapSizeZ=8192},
 gadgetHandler={IsSyncedCode=function()return true end},VFS={Include=dofile},
 WeaponDefs={[1]={damages={[0]=100}},[2]={damages={[0]=0}},[3]={damages={[0]=3},damageAreaOfEffect=1200}},
 Script={SetWatchWeapon=function(id,v)watched[id]=v end},
 Spring={GetGameFrame=function()return frame end,GetUnitPosition=function(id)if id==10 then return 1000,0,1000 end end}}, {__index=_G})
local f
if setfenv then f=assert(loadfile('luarules/gadgets/game_damageHeatMap.lua'));setfenv(f,e)
else f=assert(loadfile('luarules/gadgets/game_damageHeatMap.lua','t',e)) end
f();e.gadget:Initialize()
assert(e.GG.CityAreaState==e.GG.DamageHeatMap,'legacy alias stores a second map')
assert(watched[1] and watched[3] and not watched[2])
local original=e.GG.CityAreaState.ReportIncident
e.GG.CityAreaState.ReportIncident=function(self,...)calls[#calls+1]={...};return original(self,...)end
e.gadget:ProjectileCreated(1,10,2);assert(#calls==0)
e.gadget:ProjectileCreated(2,10,1);e.gadget:ProjectileCreated(3,10,1);assert(#calls==1)
frame=15;e.gadget:ProjectileCreated(4,10,1);assert(#calls==2)
e.gadget:Explosion(2,1000,0,1000);assert(#calls==2)
assert(e.gadget:Explosion(3,4000,0,4000)==false)
assert(e.GG.CityAreaState:IsDangerous(5100,4000),'blast radius ignored')
e.gadget:UnitDamaged(10,1,0,0);e.gadget:UnitDamaged(11,1,0,100);assert(#calls==3)
e.gadget:UnitDamaged(10,1,0,100);assert(#calls==4)
e.gadget:UnitDestroyed(10);e.gadget:ProjectileCreated(5,10,1);assert(#calls==5)
e.GG.GlobalGameState='normal'
frame=3000;e.gadget:GameFrame(frame);assert(next(e.GG.CityAreaState.cells)==nil)
print('PASS area event adapter: damage, firing, missed impacts, blast radius, utility filtering, expiry and single storage')

local area=e.GG.CityAreaState
frame=28800
assert(area:PeacefulFor(8000,8000,28800) and not area:PeacefulFor(1000,1000,28800))
frame=28815;assert(area:PeacefulFor(1000,1000,28800))
e.GG.GlobalGameState='anarchy';e.gadget:GameFrame(frame)
e.GG.GlobalGameState='normal';frame=frame+28800;e.gadget:GameFrame(frame)
assert(not area:PeacefulFor(8000,8000,28800))
frame=frame+1;assert(area:PeacefulFor(8000,8000,28800))

-- Parade tolerance is absolute, decays, and does not weaken ordinary callers.
do
 local tick=0
 local cfg=dofile('luarules/configs/city_area.lua')
 local area=dofile('luarules/gadgets/include/city_area_state.lua')(cfg,8192,8192,function()return tick end)
 assert(not area:IsDangerous(1000,1000,300) and next(area.cells)==nil)
 area:ReportIncident(1000,1000,0)
 assert(area:IsDangerous(1000,1000) and not area:IsDangerous(1000,1000,300))
 area:ReportIncident(1000,1000,100)
 assert(not area:IsDangerous(1000,1000,300))
 area:ReportIncident(1000,1000,200)
 assert(area:IsDangerous(1000,1000,300))
 area:ReportIncident(7000,7000,20000)
 assert(area:IsDangerous(1000,1000,300),'remote battle changed local threshold')
 tick=1
 assert(not area:IsDangerous(1000,1000,300) and area:IsDangerous(1000,1000))
 tick=cfg.quietFrames
 assert(not area:IsDangerous(7000,7000,300),'expired incident still blocks parade')
 print('PASS absolute damage threshold, minor incidents, accumulation, decay and legacy quiet period')
end

do
    local now=0
    local config=dofile('luarules/configs/city_area.lua')
    local area=dofile('luarules/gadgets/include/city_area_state.lua')(config,8192,8192,function()return now end)
    local zero,key=area:GetHeatAtLocation(1000,1000)
    assert(zero==0 and key and not next(area.cells),'heat query allocated a cell')
    area:ReportIncident(1000,1000,500,0)
    local initial,sameKey=area:GetHeatAtLocation(1000,1000)
    assert(initial==500 and key==sameKey)
    now=10
    assert(area:GetHeatAtLocation(1000,1000)==math.max(0,500-10*config.heatDecayPerFrame))
    now=config.quietFrames
    local expired,expiredKey=area:GetHeatAtLocation(1000,1000)
    assert(expired==0 and expiredKey==key,'heat query retained expired risk or changed spatial key')
end
print('PASS absolute heat query, stable empty-cell keys, decay and expiry without allocation')
