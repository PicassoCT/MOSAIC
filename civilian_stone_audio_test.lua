local Audio=dofile('luarules/gadgets/include/civilian_stone_audio.lua')
local function check(name,fn) fn();print('PASS: '..name) end
local function fixture()
    local f={fps=60,dt=1/60,frame=0,cx=0,cy=100,cz=0,los=true,view=true,
        camera='ta',wanted=1,actual=1,played={}}
    local S={GetFPS=function() return f.fps end,GetLastUpdateSeconds=function() return f.dt end,
        GetGameSpeed=function() return f.wanted,f.actual,f.paused end,
        GetCameraState=function() return {name=f.camera} end,
        GetCameraPosition=function() return f.cx,f.cy,f.cz end,
        GetSpectatingState=function() return false,f.fullView end,
        GetMyAllyTeamID=function() return 4 end,
        IsPosInLos=function(_,_,_,ally) assert(ally==4);return f.los end,
        IsSphereInView=function() return f.view end,
        GetGameFrame=function() return f.frame end,
        PlaySoundFile=function(...) f.played[#f.played+1]={...} end}
    f.S=S;f.player=Audio.NewPlayer(S,{gameSpeed=30})
    function f:hit(kind,id,bounce) return self.player:Receive(kind or 'vehicle',0,0,0,id or 42,bounce) end
    return f
end
check('actual people, vehicles and structures classify without treating Human icons as people',function()
    local result=Audio.UnitKinds({
        [1]={name='civilian_arab0',customParams={baseclass='Civilian'}},
        [2]={name='truck_arab0',customParams={baseclass='Truck'}},
        [3]={name='ground_tank_day',customParams={baseclass='Tank'}},
        [4]={name='operativeasset',customParams={baseclass='Human'}},
        [5]={name='software_icon',customParams={baseclass='Human'}},
        [6]={name='house',isBuilding=true,customParams={baseclass='Building'}},
        [7]={name='unknown'},[8]={name='civilianagent'},
    })
    assert(result[1]=='person' and result[4]=='person' and result[8]=='person')
    assert(result[2]=='vehicle' and result[3]=='vehicle')
    assert(result[5]=='building_ground' and result[6]=='building_ground' and result[7]=='building_ground')
end)
check('close healthy playback uses spatial sound and all three installed variants of every surface',function()
    for kind,profile in pairs(Audio.profiles) do
        local f=fixture();local seen={}
        for i=0,2 do
            f.frame=i*3;assert(f:hit(kind,i));local played=f.played[#f.played]
            assert(played[3]==0 and played[4]==0 and played[5]==0 and played[2]>0)
            assert(played[1]=='sounds/physics/stone_impacts/'..profile.files[i+1]);seen[played[1]]=true
            local file=assert(io.open(played[1],'rb'));local header=file:read(128);file:close()
            assert(header:sub(1,4)=='OggS')
            local vorbis=assert(header:find('\1vorbis',1,true))
            assert(header:byte(vorbis+11)==1,'positional stone sound must be mono')
        end
        local n=0;for _ in pairs(seen) do n=n+1 end;assert(n==3)
    end
end)
check('zoom distance, overview, LOS and frustum suppress sound including nearby hidden events',function()
    for _,mutate in ipairs({
        function(f) f.cy=500 end,function(f) f.cx=501 end,
        function(f) f.camera='ov' end,function(f) f.los=false end,
        function(f) f.view=false end,function(f) f.cy=0/0 end,
    }) do local f=fixture();mutate(f);assert(not f:hit() and #f.played==0) end
    local f=fixture();f.los=false;f.fullView=true;assert(f:hit())
    f=fixture();f.cy=450;assert(f:hit());assert(f.played[1][2]<Audio.profiles.vehicle.volume)
    f=fixture();assert(f:hit('building_ground',1,true));assert(f.played[1][2]==Audio.profiles.building_ground.volume*.45)
end)
check('low FPS, frame stalls, simulation lag and pause suppress even point-blank impacts',function()
    for _,mutate in ipairs({
        function(f) f.fps=29 end,function(f) f.fps=nil end,
        function(f) f.dt=.08 end,function(f) f.actual=.85 end,
        function(f) f.paused=true end,
    }) do local f=fixture();f.cy=1;mutate(f);assert(not f:hit() and #f.played==0) end
    local f=fixture();f.wanted=.4;f.actual=.4;assert(f:hit(),'intentional slow motion is not simulation stress')
end)
check('suppressed events are dropped; local burst budgets, variation and rewind recovery stay bounded',function()
    local f=fixture();f.cy=5000
    for i=1,100 do assert(not f:hit()) end
    f.cy=100;assert(#f.played==0 and f:hit())
    local first=f.played[1][1];assert(not f:hit())
    f.frame=3;assert(f:hit() and f.played[2][1]~=first)
    f.frame=6;assert(f:hit());f.frame=9;assert(f:hit());f.frame=12;assert(not f:hit())
    f.frame=30;assert(f:hit());f.frame=0;assert(f:hit())
    assert(not f.player:Receive('bad',0,0,0,1))
    assert(not f.player:Receive('person',0/0,0,0,1))
end)
check('synced notifications are bounded, contain no camera decisions and feed the actual unsynced adapter',function()
    local f=fixture();local callbacks={};local env=setmetatable({gadget={},Spring=f.S,Game={gameSpeed=30},
        VFS={Include=function(path) return dofile(path) end},
        gadgetHandler={IsSyncedCode=function() return false end,
            AddSyncAction=function(_,name,fn) callbacks[name]=fn end,
            RemoveSyncAction=function(_,name) callbacks[name]=nil end}}, {__index=_G})
    local chunk
    if setfenv then chunk=assert(loadfile('luarules/gadgets/game_civilian_gatherings.lua'));setfenv(chunk,env)
    else chunk=assert(loadfile('luarules/gadgets/game_civilian_gatherings.lua','t',env)) end
    chunk();env.gadget:Initialize();assert(callbacks[Audio.event])
    local sent=0
    local emit=Audio.NewEmitter(f.S,function(name,...) sent=sent+1;callbacks[name](name,...) end)
    for i=1,30 do emit('person',0,0,0,i,false) end
    assert(sent==8 and #f.played==1)
    f.frame=3;assert(emit('vehicle',0,0,0,31,false));assert(#f.played==2)
    f.cy=5000;f.frame=6;assert(emit('building_ground',0,0,0,32,false));assert(#f.played==2)
    assert(not emit('bad',0,0,0,0,false));assert(not emit('person',math.huge,0,0,0,false))
    env.gadget:Shutdown();assert(not callbacks[Audio.event])
end)
