-- Run the real shared loop with deterministic cooperative script threads.
local f=assert(io.open('scripts/lib_OS.lua'));local source=f:read('*a');f:close()
source=assert(source:match('(function vtolLoop.-)\nfunction headingChangeDetector'))
local function near(a,b)assert(math.abs(a-b)<.0001,tostring(a)..' ~= '..tostring(b))end
local function world(destination)
    local w={buildings={[1]=true,[2]=true},planes={},spawned={},commands={},moves={},disabled={},destroyed={},nextID=100,
        pads={[1]={[10]={1000,200,3000},[11]={800,180,3200}},[2]={[20]={1400,350,3100}}}}
    local e=setmetatable({GG={GlobalGameState='normal',VTOLFlightPads=destination and {{unitID=2,plane=20}} or {},VTOLCounter=99},
        Game={gameSpeed=30,mapSizeX=8000,mapSizeZ=8000},
        UnitDefs={},y_axis=2,math={},Hide=function()end,Turn=function()end,reset=function()end,
        maRa=function()return false end,randSign=function()return 1 end,randDict=function()return 99 end,
        getCivilianVTOLTypes=function()return {[99]=true}end,
        getGameConfig=function()return {game={states={normal='normal'}},military={aircraft={maxVtolInAir=6}}}end,
        Sleep=coroutine.yield}, {__index=_G})
    for k,v in pairs(math)do e.math[k]=v end;e.math.random=function(a,b)return a end
    e.doesUnitExistAlive=function(id)return w.buildings[id] or w.planes[id]~=nil end
    e.Spring={
        GetGameFrame=function() return 0 end,GetGroundHeight=function() return 0 end,
        GetUnitPiecePosDir=function(id,p)
            assert(w.buildings[id],'dead building queried');local point=w.pads[id][p]
            return unpack(point)
        end,
        GetGaiaTeamID=function()return 0 end,
        GetUnitTeam=function()return 0 end,
        GetUnitRulesParam=function()return nil end,
        GetTeamUnitsByDefs=function(team,defs)
            assert(team==0 and defs[1]==99);local r={};for id in pairs(w.planes)do r[#r+1]=id end;return r
        end,
        CreateUnit=function(def,x,y,z,facing,team)
            assert(def==99 and team==0);w.nextID=w.nextID+1
            w.planes[w.nextID]={x,y,z};w.spawned[#w.spawned+1]={id=w.nextID,x=x,y=y,z=z}
            return w.nextID
        end,
        GetUnitPosition=function(id)
            assert(w.planes[id],'building center must never be used as a pad');return unpack(w.planes[id])
        end,
        SetUnitAlwaysVisible=function()end,SetUnitNeutral=function()end,SetUnitNoSelect=function()end,
        DestroyUnit=function(id)w.destroyed[id]=true;w.planes[id]=nil end,
        MoveCtrl={Enable=function(id)assert(w.planes[id])end,
            Disable=function(id)w.disabled[id]=true end,
            SetPosition=function(id,x,y,z)
                assert(w.planes[id]);w.planes[id]={x,y,z};w.moves[#w.moves+1]={id=id,x=x,y=y,z=z}
                if w.removeAt and #w.moves==w.removeAt then w.buildings[2]=nil end
            end},
    }
    e.Command=function(id,command,p)
        assert(command=='go');w.commands[#w.commands+1]={id=id,x=p.x,y=p.y,z=p.z}
        w.planes[id]={p.x+100,p.y+500,p.z} -- native approach enters horizontal landing radius
    end
    e.VFS={Include=function(path) local f=assert(loadfile(path));setfenv(f,e);return f() end}
    setfenv(assert(loadstring(source)),e)()
    function w.start(piece)return coroutine.create(function()e.vtolLoop(1,piece or 10,1000,2000,3)end)end
    function w.resume(thread,n)
        for i=1,n or 1 do local ok,err=coroutine.resume(thread);assert(ok,err)end
    end
    w.env=e;return w
end
-- Source and destination use piece-world anchors, including different roof
-- heights. Registration does not cache a stale rotated/moved pad position.
do
    local w=world(true);local t=w.start();w.resume(t)
    w.pads[2][20]={1700,420,3600}
    for i=1,220 do w.resume(t);if next(w.destroyed)then break end end
    local spawned=assert(w.spawned[1]);near(spawned.x,1000);near(spawned.y,200);near(spawned.z,3000)
    local route=assert(w.commands[1]);near(route.x,1700);near(route.y,420);near(route.z,3600)
    assert(#w.moves==200,'both alignment and vertical descent must complete')
    for i=1,60 do assert(w.moves[i].y>=540,'approach clipped the rooftop')end
    for i=61,200 do near(w.moves[i].x,1700);near(w.moves[i].z,3600)end
    local last=w.moves[#w.moves];near(last.x,1700);near(last.y,420);near(last.z,3600)
    assert(w.destroyed[spawned.id] and w.disabled[spawned.id]);assert(w.env.GG.VTOLCounter==0)
end
-- No self-destination / center fallback when another pad does not exist.
do
    local w=world(true)
    w.env.GG.VTOLPadReservations={['2:20']=999}
    local t=w.start();w.resume(t,30)
    assert(#w.spawned==0,'civilian flight selected a police-reserved landing pad')
    w.env.GG.VTOLPadReservations['2:20']=nil
    for i=1,30 do w.resume(t);if #w.spawned>0 then break end end
    assert(#w.spawned==1,'releasing the police reservation did not restore civilian traffic')
end
do
    local w=world(false);local t=w.start();w.resume(t,30)
    assert(#w.spawned==0 and #w.commands==0)
end
-- A destroyed destination aborts controlled descent safely, without declaring
-- a successful landing or retaining a MoveCtrl lock on the surviving aircraft.
do
    local w=world(true);w.removeAt=80;local t=w.start()
    for i=1,120 do w.resume(t);if next(w.disabled)then break end end
    assert(#w.moves==80 and next(w.disabled) and not next(w.destroyed))
    assert(w.env.GG.VTOLCounter==1,'an aborted flight still occupies an actual aircraft slot')
end
-- Multiple airport pad threads keep their aircraft and origin IDs separate.
do
    local w=world(true);local t=w.start()
    for i=1,100 do w.resume(t);if #w.moves>=80 then break end end
    w.env.GG.GlobalGameState='war'
    for i=1,30 do w.resume(t);if next(w.destroyed) then break end end
    assert(#w.moves==80 and w.disabled[101] and w.destroyed[101],
        'VTOL failed to abort touchdown, release MoveCtrl and leave the map')
    assert(#w.commands>=2 and w.commands[#w.commands].x==32,'diversion did not use nearby map exit')
    local count=#w.spawned
    w.resume(t,30)
    assert(#w.spawned<=count+1,'airport produced endless emergency evacuations')
end
do
    local w=world(true);w.env.GG.CivilianTransitDangerUntil={[2]=900}
    local t=w.start();w.resume(t,20)
    assert(#w.spawned==0,'healthy origin chose an attacked destination')
end
do
    local w=world(true);local a,b=w.start(10),w.start(11)
    w.resume(a);w.resume(b)
    for i=1,210 do
        w.resume(a);w.resume(b)
        if w.destroyed[101] and w.destroyed[102] then break end
    end
    assert(#w.spawned==2);near(w.spawned[1].x,1000);near(w.spawned[2].x,800)
    assert(w.destroyed[101] and w.destroyed[102]);assert(w.env.GG.VTOLCounter==0)
end
-- Asian procedural roofs dispatch by numeric piece ID, as the build loop
-- does, and split models may legitimately omit some authored roof variants.
do
    local f=assert(io.open('scripts/house_asian_script.lua'));local src=f:read('*a');f:close()
    local block=assert(src:match('(    local padProfiles =.-)    StartThread%(buildHouse%)'))
    local e={pieceName_pieceNr={Roof1=10,Roof5=20,ID_l100_Industrial_RoofBlock1=30},
        TablesOfPiecesGroups={Roof1Sub={11},Roof5Sub={21},ID_l100_Industrial_RoofBlock1Sub={[27]=31}},pairs=pairs}
    setfenv(assert(loadstring(block)),e)()
    assert(e.vtolDeco[10]==11 and e.vtolDeco[20]==21 and e.vtolDeco[30]==31)
    e.pieceName_pieceNr={Roof5=20};e.TablesOfPiecesGroups={Roof5Sub={21}}
    setfenv(assert(loadstring(block)),e)();assert(e.vtolDeco[20]==21 and not e.vtolDeco[10])
end
print('PASS civilian VTOL pads: authored anchors, live transforms, vertical touchdown, concurrent flights, self/dead pad exclusion and live flight quota')
