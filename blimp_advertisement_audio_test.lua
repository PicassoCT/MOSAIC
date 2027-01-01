local cfg, heard, actions = {}, {}, {}
local spring = {
    GetConfigInt=function(key, default)
        assert(key=='MosaicBlimpAdvertisements' and default==1)
        if cfg[key]==nil then return default end
        return cfg[key]
    end,
    SetConfigInt=function(key,value) cfg[key]=value end,
    PlaySoundFile=function(file,volume) heard[#heard+1]={file,volume} end,
}
local env=setmetatable({gadget={},Spring=spring,gadgetHandler={
    IsSyncedCode=function() return false end,
    AddSyncAction=function(_,key,fn) actions[key]=fn end,
    RemoveSyncAction=function(_,key) actions[key]=nil end,
}}, {__index=_G})
setfenv(assert(loadfile('luarules/gadgets/snd_blimp_advertisements.lua')),env)()
env.gadget:Initialize()
local receive=assert(actions.blimp_advertisement_audio)
local function send(file,volume) receive(nil,file,volume) end
send('recorded.ogg',.7);assert(#heard==1 and heard[1][2]==.7,'default must be on')

-- Exercise the real options entry and persistence callback.
local f=assert(io.open('luaui/widgets_mosaic/gui_options.lua'));local source=f:read('*a');f:close()
local entry=assert(source:match('({id="blimpadvertisements".-\n\t\t},)')):sub(1,-2)
local function option()
    return setfenv(assert(loadstring('return '..entry)),{Spring=spring})()
end
local toggle=option();assert(toggle.value and toggle.basic and toggle.group=='snd')
toggle.onchange(1,false);assert(not option().value,'off preference lost when settings reopen')
send('muted.ogg',1);assert(#heard==1,'off did not suppress the next clip')
toggle.onchange(1,true);assert(option().value)
send('restored.ogg',1);assert(#heard==2)

GG={InstanceCulture='asian'}
UnitDefNames=setmetatable({}, {__index=function() return {id=1} end})
UnitDefs={{id=1,buildOptions={}}}
Spring=spring
dofile('scripts/lib_mosaic.lua')
Game={gameSpeed=30}
local time,events=0,{}
local function record(file,volume) events[#events+1]=file..':'..volume..':'..time end
Spring={PlaySoundFile=record,GetGameFrame=function() return math.floor(time*.03) end}
Sleep=function(ms) time=time+ms end
isNight=function() return true end
waitTillDay=function() end
waitTillNight=function() end
getDetermenisticHash=function() return 7 end
getDeterministicRandom=function() return 1 end
getSafeRandom=function(list) return list[math.random(1,#list)] end
maRa=function() return math.random(0,1)==1 end
count=function(t) local n=0;for _ in pairs(t) do n=n+1 end;return n end
buildSoundFilePath=function(root,name,n) return string.format('%s/%s-%02d.ogg',root,name,n) end
getFileNameFromPath=function(path) return path:match('[^/]+$') end
echo=function() end
VFS={FileExists=function() return true end,
    DirList=function(dir,pattern)
        local extension=pattern:sub(2)
        return {dir..'/1'..extension,dir..'/2'..extension}
    end,
    Include=function() return setmetatable({}, {__index=function() return 1000 end}) end,
}
local builders={buildRunDeterministicAdvertisement,buildRunProGenicsSpot,buildRunCandleSpot,
    buildRunWeaterForeCast,buildRunLostAndFound,buildRunMostWanted}
local function run(builder,custom,muted)
    GG={};time=0;events={};heard={};math.randomseed(91)
    cfg.MosaicBlimpAdvertisements=muted and 0 or 1
    local function route(file,volume) record(file,volume);send(file,volume) end
    builder(1,custom and route or nil)
    return table.concat(events,'|'),time,math.random(),#events,#heard
end
for i,builder in ipairs(builders) do
    local original,elapsed,nextRandom,total=run(builder,false,false)
    assert(total>0,'empty fixture '..i)
    local routed,routeTime,routeRandom,routeTotal,audible=run(builder,true,false)
    assert(routed==original and routeTime==elapsed and routeRandom==nextRandom and audible==total,
        'custom playback changed announcement content, timing or random sequence '..i)
    local muted,muteTime,muteRandom,muteTotal,silent=run(builder,true,true)
    assert(muted==original and muteTime==elapsed and muteRandom==nextRandom and muteTotal==total and silent==0,
        'muting changed simulation or leaked a clip '..i)
end

-- The shared sound lock and ordinary non-blimp playback must retain behavior.
VFS.Include=function() end
dofile('scripts/lib_UnitScript.lua')
events={};heard={};GG={};time=0;cfg.MosaicBlimpAdvertisements=0
assert(PlaySoundByUnitDefID(1,'recorded.ogg',.7,30000,1,0,send))
assert(#heard==0 and #events==0 and time==30000 and GG.UnitDefSoundLock[1]==0)
assert(PlaySoundByUnitDefID(1,'ordinary.ogg',.8,1000,1))
assert(#events==1 and time==31000 and GG.UnitDefSoundLock[1]==0)

-- Run the real advertising coroutine through a recorded ad and a special.
local routed=0
local blimp=setmetatable({unitID=10,unitDefID=1,script={},GG={},
    Spring={GetUnitTeam=function() return 0 end,GetGaiaTeamID=function() return 0 end},
    include=function(name)
        if name=='lib_civilian_crisis.lua' then return function() return {Safe=function() return true end} end end
    end,
    getGameConfig=function() return {game={culture='asian'}} end,
    getCultureUnitModelTypes=function() return {} end,
    piece=function() return 1 end,
    getDayTime=function() return 12,0,0,0 end,
    randChance=function() return true end,
    Sleep=coroutine.yield,
    SendToUnsynced=function(action,file,volume)
        assert(action=='blimp_advertisement_audio' and type(file)=='string' and type(volume)=='number')
        routed=routed+1
    end,
}, {__index=_G})
local function special(id,play) assert(id==10);play('assembled.ogg',1) end
for _,name in ipairs({'buildRunDeterministicAdvertisement','buildRunProGenicsSpot','buildRunCandleSpot',
    'buildRunWeaterForeCast','buildRunLostAndFound','buildRunMostWanted'}) do blimp[name]=special end
blimp.StartThread=function(fn,...)
    if fn==PlaySoundByUnitDefID then return fn(...) end
end
setfenv(assert(loadfile('scripts/advertisingblimpscript.lua')),blimp)()
local loop=coroutine.create(blimp.advertisingLoop)
assert(coroutine.resume(loop));assert(coroutine.resume(loop));assert(routed==1)
assert(coroutine.resume(loop));assert(routed==2,'assembled spot bypassed per-listener playback')
env.gadget:Shutdown();assert(actions.blimp_advertisement_audio==nil)
print('PASS: default on, persisted UI toggle, mute/unmute, all six broadcasts, identical timing/RNG, ordinary sounds and sound locks')
