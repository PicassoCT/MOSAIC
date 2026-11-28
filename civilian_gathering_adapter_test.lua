local function fixture()
    local f={cheats=false,frame=0,rain=false,kind='clear',strength=0,messages={},calls={},weapons={},explosions={}}
    local env=setmetatable({gadget={},GG={},Game={mapChecksum=7},UnitDefs={
        [1]={name='civilian_arab0',customParams={baseclass='Civilian'}},
        [2]={name='truck_arab0',customParams={baseclass='Truck'}}},UnitDefNames={},
        WeaponDefNames={civilianstone1={id=31},civilianstone2={id=32}}},{__index=_G})
    local controller={}
    for _,name in ipairs({'Recover','Frame','UnitDamaged','UnitDestroyed','Stop','ReleaseStone'}) do
        controller[name]=function(_,...) f.calls[#f.calls+1]={name,...} end
    end
    function controller:Status() return 'ready' end
    function controller:Start(kind,preview) f.start={kind,preview};return true,1 end
    function controller:Escalate() f.escalated=true;return true end
    local stones={Recover=function() end,Frame=function() end,Destroyed=function() end,
        Explosion=function(_,id) f.exploded=id;return true end,Hit=function(_,id,kind) f.hit=id;f.hitKind=kind end}
    env.Spring={GetMapOptions=function() return {dhubai_weather='automatic'} end,
        Echo=function(s) f.messages[#f.messages+1]=s end,IsCheatingEnabled=function() return f.cheats end,
        GetGameFrame=function() return f.frame end}
    env.Script={SetWatchProjectile=function(id,value) f.weapons[id]=value end,
        SetWatchExplosion=function(id,value) f.explosions[id]=value end}
    env.getGameConfig=function() return {} end
    env.getCultureUnitModelTypes=function() return {} end
    env.isRaining=function() return f.rain end
    env.gadgetHandler={IsSyncedCode=function() return true end,
        AddChatAction=function(_,name,fn) f.command=fn;assert(name=='gatherings') end,
        RemoveChatAction=function() f.removed=true end}
    env.VFS={MAP=1,FileExists=function() return true end,Include=function(path)
        if path=='luarules/gadgets/include/civilian_stone_audio.lua' then return dofile(path) end
        if path=='luarules/configs/civilian_gatherings.lua' then return dofile(path) end
        if path=='luarules/gadgets/include/civilian_gatherings.lua' then
            return {New=function(c) f.context=c;return controller end}
        end
        if path=='luarules/gadgets/include/civilian_stones.lua' then return {New=function() return stones end} end
        if path=='scripts/lib_parade_clearance.lua' or path=='scripts/lib_city_parade_route.lua' then return {new=function() return {} end} end
        if path=='LuaUI/Widgets_Map/Include/dhubai_weather.lua' then return {New=function(seed)
            assert(seed==7);return {Evaluate=function(frame,wetness,mode)
                assert(mode=='automatic' and wetness==0);return f.kind,f.strength
            end}
        end} end
    end}
    local file=assert(io.open('luarules/gadgets/game_civilian_gatherings.lua'));local source=file:read('*a');file:close()
    local chunk
    if setfenv then chunk=assert(loadstring(source));setfenv(chunk,env) else chunk=assert(load(source,'gathering adapter','t',env)) end
    chunk();env.gadget:Initialize();f.env=env
    return f
end
local f=fixture();assert(f.weapons[31] and f.weapons[32] and f.explosions[31] and f.env.GG.CivilianGatherings)
f.command(nil,'status',{'status'});assert(not f.start)
f.command(nil,'start protest',{'start','protest'});assert(not f.start)
f.cheats=true;f.command(nil,'start yoga',{'start','yoga'});assert(f.start[1]=='yoga' and f.start[2])
f.command(nil,'escalate',{'escalate'});assert(f.escalated)
assert(f.context.weather(0,12));assert(not f.context.weather(0,6));assert(not f.context.weather(0,18))
f.rain=true;assert(not f.context.weather(0,12));f.rain=false
for _,kind in ipairs({'smog','sandstorm','fog'}) do
    f.kind=kind;f.strength=.8;assert(not f.context.weather(0,12))
    f.strength=.01;assert(f.context.weather(0,12))
end
f.kind='clear';f.env.GG.CivilianWeatherMasks=true;assert(not f.context.weather(0,12))
assert(f.env.gadget:Explosion(31,0,0,0,1,42) and f.exploded==42)
assert(f.env.gadget:Explosion(999,0,0,0,1,43)==nil)
local damage,impulse=f.env.gadget:UnitPreDamaged(1,1,0,4,false,31,42)
assert(damage==4 and impulse==1 and f.hit==42 and f.hitKind=='person')
f.env.gadget:UnitPreDamaged(2,2,0,4,false,31,43);assert(f.hit==43 and f.hitKind=='vehicle')
f.env.gadget:FeaturePreDamaged(1,1,0,4,32,44);assert(f.hit==44 and f.hitKind=='building_ground')
f.env.gadget:Shutdown();assert(f.removed and not f.env.GG.CivilianGatherings)
print('PASS: synced adapter, developer cheat gates, deterministic weather/daylight/rain, projectile callins and cleanup')

-- Exercise both real mask implementations: a protest adds one reason and
-- leaving it removes only that reason, independently of weather and outfit.
for _,path in ipairs({'scripts/civilianscript.lua','scripts/civilianagentscript.lua'}) do
    local file=assert(io.open(path));local source=file:read('*a');file:close()
    local code=assert(source:match('(local MilitiaMask = nil.-)local LowArm1'))
    code=code..'\nreturn function(base,event,weather) MilitiaMask=7;GG.CivilianWeatherMasks=weather;gatheringMaskVisible=event;setCivilianMask(base) end'
    local visible
    local env=setmetatable({GG={},Show=function() visible=true end,Hide=function() visible=false end},{__index=_G})
    local fn
    if setfenv then fn=assert(loadstring(code));setfenv(fn,env) else fn=assert(load(code,'mask','t',env)) end
    local update=fn()
    update(false,true,false);assert(visible)
    update(false,false,false);assert(not visible)
    update(true,false,false);assert(visible)
    update(false,false,true);assert(visible)
end
print('PASS: protest mask cleanup preserves outfit and weather mask reasons on both scripts')
