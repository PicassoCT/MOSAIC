local function loadIn(path,e)
    local f=assert(loadfile(path));setfenv(f,e);return f()
end
local frame,moving=0,false
local e=setmetatable({unitID=42,Game={gameSpeed=30,mapSizeX=8000,mapSizeZ=6000},
    GG={GlobalGameState='normal'},getGameConfig=function() return {game={culture='international',states={normal='normal'}}} end,
    Spring={GetGameFrame=function() return frame end,GetGroundHeight=function() return 0 end,
        UnitScript={IsInMove=function() return moving end}},
    Sleep=coroutine.yield,Move=function() moving=true end},{__index=_G})
local safety=loadIn('scripts/lib_civilian_crisis.lua',e)(42)
assert(safety.Safe())
assert(safety.Hit(1,100)==100 and not safety.Safe())
assert(safety.Safe(99),'local attack closed unrelated terminals')
frame=899;assert(not safety.Safe());frame=900;assert(safety.Safe())
e.GG.GlobalGameState='war';assert(not safety.Safe(99));e.GG.GlobalGameState='normal'
local function resume(co,...)
    local ok,a=coroutine.resume(co,...);assert(ok,a);return a
end
local result
local co=coroutine.create(function() result=safety.MoveWhileSafe(1,2,100,10) end)
assert(resume(co)==100);e.GG.GlobalGameState='war';resume(co)
assert(result==false and coroutine.status(co)=='dead','unsafe approach waited until touchdown')
e.GG.GlobalGameState='normal'
co=coroutine.create(function() result=safety.Delay(180000) end)
assert(resume(co)==250);safety.Hit(2,10);resume(co);assert(result==false,'long dwell ignored attack')
local x,y,z=safety.Exit(7000,50,1000);assert(x==7968 and y==150 and z==1000)
frame=2000;safety.Shutdown();assert(not safety.Safe(),'dead terminal reopened')
print('PASS: shared crisis closure, local damage grace, live arrival/dwell aborts and map-edge withdrawal')

-- Run the real blimp behavior without requesting or inventing emergency audio.
e.unitID=7;e.script={};e.UnitDefs={};e.CMD={MOVE=10};e.GG={GlobalGameState='war'}
local position={1000,200,2000};local orders,removed,sounds={},false,0
e.piece=function() return 1 end
e.Spring.GetUnitTeam=function() return 0 end;e.Spring.GetGaiaTeamID=function() return 0 end
e.Spring.GetUnitPosition=function() return unpack(position) end
e.Spring.GiveOrderToUnit=function(_,cmd,p) orders[#orders+1]={cmd=cmd,p=p} end
e.Spring.DestroyUnit=function(_,selfd,reclaimed) assert(not selfd and reclaimed);removed=true end
e.Spring.GetTeamUnits=function() error('withdrawing blimp sought new advertising customers') end
e.getCultureUnitModelTypes=function() return {} end
e.include=function(name) if name=='lib_civilian_crisis.lua' then return loadIn('scripts/'..name,e) end end
e.StartThread=function() end;e.PlaySoundByUnitDefID=function() sounds=sounds+1 end
loadIn('scripts/advertisingblimpscript.lua',e)
co=coroutine.create(e.flyTowardsPerson);assert(resume(co)==10);assert(resume(co)==1000)
assert(#orders==1 and orders[1].cmd==10 and orders[1].p[1]==32)
local ads=coroutine.create(e.advertisingLoop);resume(ads);assert(resume(ads)==1000 and sounds==0)
position=orders[1].p;resume(co);assert(removed and coroutine.status(co)=='dead')
print('PASS: blimp exits under crisis, stops new advertisements and uses no emergency broadcast')

-- Real train loop: an attack during approach must cause a nonstop pass-through.
e.unitID=42;e.script={};e.GG={GlobalGameState='normal'}
local pieces,groups,targets,shown={}, {Train={},Train1Sub={},Train2Sub={},Train3Sub={},Train4Sub={}}, {},{}
e.piece=function(name) if not pieces[name] then pieces[name]=#pieces+1;pieces[#pieces+1]=name end;return pieces[name] end
for i=1,4 do groups.Train[i]=e.piece('Train'..i) end
e.getPieceTableByNameGroups=function() return groups end;e.hideAll=function() end
e.Show=function(p) shown[p]=true end;e.Hide=function(p) shown[p]=false end
e.showT=function() end;e.hideT=function() end;e.reset=function() end
e.Move=function(p,axis,target) targets[#targets+1]={p=p,target=target};moving=true end
e.WMove=function(p,axis,target) e.Move(p,axis,target);coroutine.yield(target);moving=false end
e.x_axis=1
loadIn('scripts/objectivetransrapidscript.lua',e);e.script.Create()
co=coroutine.create(e.forth);assert(resume(co,1)==120000);assert(resume(co)==100)
assert(e.script.HitByWeapon(0,0,1,100)==100)
assert(resume(co)==-120000,'attacked station still stopped incoming train')
assert(shown[groups.Train[3]] and not shown[groups.Train[1]],'pass-through replaced the train at the platform')
assert(resume(co)==1000 and not shown[groups.Train[3]],'attacked station started new boarding')
print('PASS: train passes attacked station without boarding and suspends new services there')
