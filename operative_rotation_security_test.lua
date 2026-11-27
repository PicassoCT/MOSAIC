-- External runner: ./run.sh -- lua tests/operative_rotation_security_test.lua
-- Exercises the production receiver, including immediate aim and bounded work.
local path = 'luarules/gadgets/game_operative_rotation.lua'
local function noop() end
local function loadEnv(file, env)
    setmetatable(env, {__index = _G}); env._G = env
    if setfenv then return setfenv(assert(loadfile(file)), env)() end
    return assert(loadfile(file, 't', env))()
end
local function world(source)
    local w = {frame=100, aims={}, rotations={}, orders={}, scans=0, emergencies=0,
        queries=0, playerQueries=0, unitPositions=0, fleeing=0, units={},
        players={[1]={active=true,team=1},[2]={active=true,team=2},
                 [3]={active=true,team=1},[4]={active=true,team=1,spec=true},
                 [5]={active=false,team=1}}}
    for id=101,120 do w.units[id]={team=1,def=(id-101)%3+1,x=1000,y=0,z=1000,pitch=0,queue={}} end
    w.units[201]={team=2,def=1,x=1000,y=0,z=1000,queue={}}
    w.units[202]={team=1,def=4,x=1000,y=0,z=1000,queue={}}
    w.units[203]={team=0,def=1,x=1000,y=0,z=1000,queue={}}
    w.units[204]={team=1,def=5,x=1000,y=0,z=1000,queue={}}
    w.units[205]={team=1,def=1,x=1000,y=0,z=1000,dead=true,queue={}}
    w.units[301]={team=0,def=6,x=1000,y=0,z=1000,queue={}}
    local function unit(id) w.queries=w.queries+1;return w.units[id] end
    local e={gadget={},GG={AerosolAffectedCivilians={}},Game={mapSizeX=4096,mapSizeZ=4096},
        UnitDefs={[1]={name='operativeasset'},[2]={name='operativepropagator'},
            [3]={name='operativeinvestigator'},[4]={name='tank'},[5]={name='civilianagent'},[6]={name='civilian'}},
        CMD={MOVE=10,PATROL=15,FIGHT=16,REMOVE=2,INSERT=1,OPT_ALT=128,OPT_CTRL=64,OPT_META=4,OPT_SHIFT=32,OPT_RIGHT=16},
        VFS={Include=noop},gadgetHandler={IsSyncedCode=function() return true end},
        getGameConfig=function() return {game={culture='arabic'}} end,
        getCultureUnitModelTypes=function() return {[6]=true} end,
        getAllOfTypeNearUnit=function() w.scans=w.scans+1;return {301} end,
        foreach=function(t,f) for _,v in ipairs(t) do f(v) end end,
        registerEmergency=function() w.emergencies=w.emergencies+1 end,
        -- Compatibility for benchmarking the unmodified receiver.
        distance=function(x,y,z,a,b,c) return math.sqrt((x-a)^2+(y-b)^2+(z-c)^2) end,
        split=function(s) local t={};for v in (s..'|'):gmatch('(.-)|') do t[#t+1]=v end;return t end,
    }
    local script={setOverrideAnimationState=noop,externalAimFunction=function(pos,pitch,moving)
        assert(pitch==pitch and math.abs(pitch)<math.huge,'nonfinite torso rotation')
        w.aims[#w.aims+1]={id=w.calledID,x=pos.x,y=pos.y,z=pos.z,pitch=pitch,moving=moving,frame=w.frame}
        if w.onAim then w.onAim(w.calledID) end
    end,startFleeing=function() w.fleeing=w.fleeing+1 end}
    e.Spring={
        GetPlayerInfo=function(id)
            w.playerQueries=w.playerQueries+1; local p=w.players[id]
            if p then return 'player'..id,p.active,p.spec or false,p.team end
        end,
        GetGameFrame=function() return w.frame end,GetGaiaTeamID=function() return 0 end,
        ValidUnitID=function(id) return unit(id)~=nil end,
        GetUnitIsDead=function(id) local u=unit(id);return not u or u.dead or false end,
        GetUnitTeam=function(id) local u=unit(id);return u and u.team end,
        GetUnitDefID=function(id) local u=unit(id);return u and u.def end,
        GetUnitPosition=function(id)
            w.unitPositions=w.unitPositions+1;local u=unit(id)
            if u and not u.missingPosition then return u.x,u.y,u.z end
        end,
        GetUnitRotation=function(id) local u=unit(id);if not u.missingRotation then return 0,u.pitch or 0,0 end end,
        GetCommandQueue=function(id) return unit(id).queue end,
        SetUnitRotation=function(id,x,y,z) w.rotations[#w.rotations+1]={id,x,y,z} end,
        SetUnitMoveGoal=function(id,x,y,z) w.orders[#w.orders+1]={id,'goal',x,y,z} end,
        GiveOrderToUnit=function(id,cmd,p) w.orders[#w.orders+1]={id,cmd,p} end,
        GetAllUnits=function() error('receiver must not scan all units') end,
        UnitScript={GetScriptEnv=function(id) local u=unit(id);if not u.noScript then return u.noHook and {} or script end end,
            CallAsUnit=function(id,fn,...) w.calledID=id;return fn(...) end},
    }
    loadEnv(source or path,e); e.gadget:Initialize();w.env=e;w.g=e.gadget
    function w:send(msg,player) self.g:RecvLuaMsg(msg,player or 1) end
    return w
end
local function message(id,x,y,z)
    return 'OPROTPOS|'..(x or 1100)..'|'..(y or 0)..'|'..(z or 1100)..'|'..(id or 101)..'||||'
end
local checks=0
local function test(name,fn) fn();checks=checks+1;print('PASS '..name) end
local function unchanged(w)
    assert(#w.aims==0 and #w.rotations==0 and #w.orders==0 and w.scans==0,'rejected packet mutated gameplay')
end

test('active owner and all three operative scripts update immediately with legacy delimiters',function()
    local w=world()
    for id=101,103 do
        local n=#w.aims;w:send(message(id));assert(#w.aims==n+1 and w.aims[#w.aims].id==id)
    end
    assert(w.playerQueries==3)
    assert(w.env.T==nil and w.env.position==nil and w.env.env==nil,'receiver leaked parser globals')
end)
test('unchanged production widget serialization reaches the receiver immediately',function()
    for id=101,103 do
        local w=world();local def=w.units[id].def
        local env={widget={},UnitDefs=w.env.UnitDefs,CMD={ATTACK=20,FIGHT=16},Spring={
            GetSelectedUnitsSorted=function() return {[def]={id}} end,
            GetSelectedUnitsCount=function() return 1 end,GetActiveCommand=function() return 1,20 end,
            GetMouseState=function() return 50,50 end,IsAboveMiniMap=function() return false end,
            TraceScreenRay=function() return 'ground',{1100,0,1100} end,
            SendLuaRulesMsg=function(msg) w:send(msg) end,
        }}
        loadEnv('luaui/widgets_mosaic/cmd_operatorRotate.lua',env)
        env.widget:Initialize();env.widget:Update(1/240)
        assert(#w.aims==1 and w.aims[1].id==id)
    end
end)
test('inactive, spectator, unknown and foreign senders cannot rotate even allied units',function()
    for _,player in ipairs({2,4,5,999}) do local w=world();w:send(message(),player);unchanged(w) end
    local w=world();w.players[1].team=nil;w:send(message());unchanged(w)
end)
test('enemy, Gaia, dead, invalid, non-operative and civilian-agent IDs have no effects',function()
    for _,id in ipairs({201,202,203,204,205,999,-1,101.5,'2147483648','99999999999','1e2','NaN'}) do
        local w=world();w:send(message(id));unchanged(w)
    end
end)
test('strict prefix, bounded framing and finite/map-bounded coordinates reject malformed packets',function()
    local bad={false,42,'','x'..message(),message()..'junk','OPROTPOS','OPROTPOS|1|2|3|',
        'OPROTPOS|1|2|3||||','OPROTPOS||0|1100|101',message('101|oops'),
        message('101|201'),message('101|101.1'),message('101|')..string.rep('|',600),
        message('101|102|103|104|105|106|107|108|109')}
    for _,v in ipairs({'nan','inf','-inf','1e309','-1e309','garbage'}) do
        bad[#bad+1]=message(101,v);bad[#bad+1]=message(101,1100,v);bad[#bad+1]=message(101,1100,0,v)
    end
    for _,msg in ipairs({message(101,-1),message(101,4097),message(101,1100,0,-1),
        message(101,1100,0,4097),message(101,1100,1000001),message(101,1100,-1000001)}) do bad[#bad+1]=msg end
    for _,msg in ipairs(bad) do local w=world();w:send(msg);unchanged(w) end
    local w=world();w:send(nil);unchanged(w)
end)
test('valid coordinates retain range boundaries, negative terrain and aligned finite aiming',function()
    local w=world();w:send(message(101,1001,0,1001));unchanged(w)
    w:send(message(101,3000,0,3000));unchanged(w)
    w:send(message(101,1100,-50,1100));assert(#w.aims==1)
    w.frame=w.frame+1;w.units[101].pitch=math.pi-math.atan2(-100,-100)
    w:send(message());assert(w.aims[#w.aims].pitch==0)
    w.frame=w.frame+1;w:send(message(101,1015,0,1000));assert(#w.aims==3)
    w.frame=w.frame+1;w:send(message(101,1964,0,1000));assert(#w.aims==4)
end)
test('duplicates are deduplicated and missing engine/script state is harmless',function()
    local w=world();w:send(message('101|101|101'));assert(#w.aims==1 and w.scans==1)
    for _,field in ipairs({'noScript','noHook','missingPosition','missingRotation'}) do
        w=world();w.units[101][field]=true;w:send(message());unchanged(w)
    end
end)
test('ownership and eligibility are live across messages and transfers',function()
    local w=world();w:send(message());local n=#w.aims
    w.units[101].team=2;w:send(message());assert(#w.aims==n)
    w.g:UnitTaken(101);w.g:UnitGiven(101)
    assert(w.env.GG.OperativeTurnTable[101]==nil)
    w:send(message(),2);assert(#w.aims==n+1)
    w.units[101].def=4;w:send(message(),2);assert(#w.aims==n+1)
    w.g:UnitDestroyed(101);w.units[101].def=1;w.units[101].team=1
    w:send(message());assert(#w.aims==n+2 and w.scans==3)
end)
test('ownership changes during an earlier unit callback cannot authorize a later unit',function()
    local w=world()
    w.onAim=function(id) if id==101 then w.units[102].team=2 end end
    w:send(message('101|102'))
    assert(#w.aims==1 and w.aims[1].id==101)
end)
test('no debounce: eight changing targets per frame stay immediate at 240 render FPS',function()
    local w=world()
    for frame=100,129 do
        w.frame=frame
        for i=1,8 do
            local before=#w.aims;w:send(message(101,1100+i,0,1100))
            assert(#w.aims==before+1 and w.aims[#w.aims].x==1100+i and w.aims[#w.aims].frame==frame)
        end
    end
    assert(#w.aims==240 and w.scans==30 and w.emergencies==29 and w.fleeing==30)
end)
test('480 Hz aim at 0.4x slow motion retains every sample including the last',function()
    local w=world()
    -- 480 renders / (30 simulation frames * 0.4 speed) = 40 messages/frame.
    for frame=100,111 do
        w.frame=frame
        for i=1,40 do
            local before=#w.aims;w:send(message(101,1100+i))
            assert(#w.aims==before+1 and w.aims[#w.aims].x==1100+i)
        end
    end
    assert(#w.aims==480 and w.scans==12)
end)
test('flood work is bounded per player and unit, resets next frame without a backlog',function()
    local w=world()
    for i=1,10000 do w:send(message()) end
    assert(#w.aims==64 and w.scans==1 and w.unitPositions==64)
    for i=1,64 do w:send(message(),3) end -- another player controlling same team
    assert(#w.aims==64,'shared unit budget bypassed')
    w.frame=w.frame+1;w:send(message(101,1150));assert(#w.aims==65 and w.aims[65].x==1150)
    w.frame=w.frame+1;w.g:GameFrame(w.frame);assert(#w.aims==65,'dropped flood was replayed')
    w=world();local list='101|102|103|104|105|106|107|108'
    for i=1,32 do w:send(message(list)) end
    assert(#w.aims==128 and w.scans==8,'per-player unit work not bounded')
end)
test('malformed messages consume burst allowance; oversized messages skip engine calls',function()
    local w=world();w:send(message()..string.rep('|',512));assert(w.playerQueries==0)
    for i=1,64 do w:send('OPROTPOS|invalid') end
    w:send(message());unchanged(w)
    w.frame=w.frame+1;w:send(message());assert(#w.aims==1)
end)
test('own movement branch remains immediate and rejected packets never delete orders',function()
    local w=world();w.units[101].queue={{id=10,tag=40,params={1200,0,1200},options={}}}
    w:send(message(),2);unchanged(w)
    w:send(message());assert(#w.orders==1 and w.orders[1][2]==2 and w.aims[1].moving)
    w.frame=w.frame+6;w:send(message(101,1200));assert(w.orders[#w.orders][2]=='goal')
end)
print('PASS '..checks..' operative rotation security/responsiveness scenarios')

-- Optional same-process mock benchmark; excludes network/render/real crowd costs.
-- Supply the unmodified source as arg[1], exported outside the game checkout.
if arg and arg[1] then
    local function measure(source)
        local w=world(source)
        collectgarbage('collect')
        local started=os.clock()
        for frame=1,5000 do
            w.frame=frame
            for i=1,8 do w:send(message(101,1100+i,0,1100)) end
        end
        return (os.clock()-started)*1000,#w.aims,w.scans
    end
    for _,source in ipairs({arg[1],path}) do
        local samples={};local aims,scans
        for i=1,5 do samples[i],aims,scans=measure(source) end
        table.sort(samples)
        print(string.format('BENCH %s median=%.3f ms / 40000 packets (%.3f us/packet), aims=%d scans=%d',
            source,samples[3],samples[3]*1000/40000,aims,scans))
    end
end
