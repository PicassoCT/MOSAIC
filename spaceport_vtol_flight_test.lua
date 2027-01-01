-- Real routes beneath a rotated/scaled Z-up harbour and rotated berth.
local unpack = table.unpack or unpack
local parent = {0,0,-.5,0, -.5,0,0,0, 0,.5,0,0, 20,30,40,1}
local rest = {0,0,-1,0, -1,0,0,0, 0,1,0,0, -2000,1000,3000,1}
local positions, targets, turnTargets, turns = {}, {}, {}, {}
local shown, clock, samples, hiddenAt = false,0,{},nil
local function transform(v)
    return {parent[1]*v[1]+parent[5]*v[2]+parent[9]*v[3],
        parent[2]*v[1]+parent[6]*v[2]+parent[10]*v[3],
        parent[3]*v[1]+parent[7]*v[2]+parent[11]*v[3]}
end
Spring = {
    GetUnitPieceInfo=function() return {parent='harbour',min={-450,-370,-130},max={485,370,325}} end,
    GetUnitPieceMap=function() return {harbour=2} end,
    GetUnitPieceMatrix=function(_,p) return unpack(p==2 and parent or rest) end,
}
function Move(_,axis,value,speed)
    assert(value==value and speed>=0 and speed<math.huge)
    targets[axis]={value=value,speed=speed}
    if speed==0 then positions[axis]=value end
end
function Turn(_,axis,value,speed)
    assert(value==value and speed>=0 and speed<math.huge)
    turnTargets[axis]={value=value,speed=speed}
    if speed==0 then turns[axis]=value end
end
local function advance(ms)
    for _=1,ms/100 do
        for axis,target in pairs(targets) do
            local old=positions[axis] or 0
            positions[axis]=old+math.max(-target.speed*.1,math.min(target.speed*.1,target.value-old))
        end
        for axis,target in pairs(turnTargets) do
            local old=turns[axis] or 0
            turns[axis]=old+math.max(-target.speed*.1,math.min(target.speed*.1,target.value-old))
        end
        clock=clock+.1
        if shown then samples[#samples+1]={p=transform(positions),time=clock,yaw=turns[3] or 0,pitch=turns[1] or 0} end
    end
end
Sleep=advance
function WaitForMove(_,axis) assert(math.abs((positions[axis] or 0)-targets[axis].value)<1e-6) end
function WaitForTurn(_,axis) assert(math.abs((turns[axis] or 0)-turnTargets[axis].value)<1e-6) end
function Show() shown=true;samples[#samples+1]={p=transform(positions),time=clock,yaw=turns[3] or 0,pitch=turns[1] or 0} end
function Hide() if shown then hiddenAt={p=transform(positions),time=clock} end;shown=false end
local fly=dofile('scripts/lib_spaceport_vtol_flight.lua')(42)
local length=935
local function horizontal(p) return math.sqrt(p[1]^2+p[3]^2)/length end
local function near(a,b) assert(math.abs(a-b)<1e-5,tostring(a)..' ~= '..tostring(b)) end
-- Reconstruct the rendered nose, independently of the flight heading code:
-- mesh forward is (0,-1,0), ComposeTransform uses Rx(pitch) * Rz(yaw).
local function checkNoseAlongTravel()
    for i=2,#samples do
        local s,prior=samples[i],samples[i-1]
        local vx,vz=s.p[1]-prior.p[1],s.p[3]-prior.p[3]
        local distance=math.sqrt(vx*vx+vz*vz)
        if distance>1e-4 then
            local x,y,z=math.sin(s.yaw),-math.cos(s.pitch)*math.cos(s.yaw),-math.sin(s.pitch)*math.cos(s.yaw)
            local nx=rest[1]*x+rest[5]*y+rest[9]*z
            local nz=rest[3]*x+rest[7]*y+rest[11]*z
            local alignment=(nx*vx+nz*vz)/(math.sqrt(nx*nx+nz*nz)*distance)
            assert(alignment>0.999, 'VTOL flies backwards or sideways: nose/travel dot='..alignment)
        end
    end
end
for cycle=1,3 do
    samples={};clock=0
    fly(1,false)
    checkNoseAlongTravel()
    assert(shown and clock>=42,'landing did not stay visible through touchdown')
    near(horizontal(samples[1].p),64)
    near(horizontal(samples[#samples].p),0);near(samples[#samples].p[2],0)
    for _,sample in ipairs(samples) do
        assert(sample.p[2]>=-1e-6,'flight crossed the pad')
        if sample.time>36.01 then
            near(horizontal(sample.p),0);near(sample.yaw,0)
        end
    end
    local last=samples[#samples];local previous=samples[#samples-1]
    assert((previous.p[2]-last.p[2])/.1 < length*.03,'hard touchdown')
    samples={};clock=0
    fly(1,true)
    checkNoseAlongTravel()
    assert(not shown and hiddenAt.time>=42,'premature disappearance')
    near(horizontal(hiddenAt.p),64)
    for _,sample in ipairs(samples) do
        if sample.time<10 then near(horizontal(sample.p),0) end
    end
    assert(horizontal(samples[140].p)<horizontal(samples[200].p),'departure did not accelerate')
    near(positions[1],0);near(positions[2],0);near(positions[3],0)
end

-- Exercise the real traffic scheduler, including a queued launch race.
samples={};clock=0
local completed=fly(1,false,function() return clock>=7 end)
assert(completed==false and not shown,'unsafe incoming VTOL touched down')
assert(hiddenAt.p[2]>0 and horizontal(hiddenAt.p)>60,'diversion disappeared over the pad')
near(positions[1],0);near(positions[2],0);near(positions[3],0)
local file=assert(io.open('scripts/objective_spaceportscript.lua'));local source=file:read('*a');file:close()
local scheduler=assert(source:match('(function vtolLoop%(%).-)%s*function showBubbleSmoke'))
local groups={VTOL={1,2,3}};local queued,flights={},{}
local frame,selected=0,1
local trafficSafe=true
transit={Safe=function() return trafficSafe end}
include=function() return function() return function(id,departing) flights[#flights+1]={id,departing} end end end
Spring.GetGameFrame=function() return frame end
randDict=function() return 1,selected end
StartThread=function(fn,...) queued[#queued+1]={fn=fn,args={...}} end
Sleep=function(ms) frame=frame+ms*.03;coroutine.yield(ms) end
launchState='prepareForLaunch'
local chunk=assert((loadstring or load)('local TableOfPiecesGroups=...\n'..scheduler))
chunk(groups)
local co=coroutine.create(vtolLoop)
local function step() local ok,err=coroutine.resume(co);assert(ok,err) end
local function worker() local item=table.remove(queued,1);item.fn(unpack(item.args)) end
step();worker();assert(#flights==1 and not flights[1][2])
frame=100000;step();assert(#queued==1)
launchState='launching';worker();assert(#flights==1,'queued takeoff escaped launch lockout')
for _=1,5 do step() end
assert(#queued==0,'traffic dispatched during rocket launch')
launchState='recovery';step();worker()
assert(#flights==2 and flights[2][2],'takeoff did not resume after launch')
selected=2;step();selected=3;step();selected=1;frame=200000;step()
assert(#queued==2,'more than two simultaneous flights')
-- Fresh scheduler: no arrivals in crisis, but a parked aircraft can evacuate.
queued,flights={},{};selected=1;frame=0;trafficSafe=false;chunk(groups)
co=coroutine.create(vtolLoop);step();assert(#queued==0)
trafficSafe=true;step();worker();assert(#flights==1 and not flights[1][2])
trafficSafe=false;frame=100000;step();worker()
assert(#flights==2 and flights[2][2],'crisis blocked a parked VTOL evacuation')
selected=2;trafficSafe=true;step();assert(#queued==1)
trafficSafe=false;worker();assert(#flights==2,'queued arrival bypassed crisis closure')
-- Rocket turnaround resets its own pieces while leaving live traffic untouched.
local setup=assert(source:match('(function initialSetup%(%).-)%s*doorSpeed'))
local resetPieces={}
local noop=function() end
local env=setmetatable({vtolTrafficStarted=true,vtolPieces={[1]=true,[2]=true},
    TableOfPiecesGroups={},Spring={GetUnitPieceMap=function() return {VTOL1=1,VTOL2=2,Rocket=3} end},
    reset=function(id) resetPieces[id]=true end,resetAll=function() error('live traffic reset') end,
    WaitForTurns=noop,WaitForMoves=noop,turnFuelTowers=noop,showT=noop,Show=noop,Move=noop,HideRocket=noop,SetRadiancePiece=noop}, {__index=_G})
local setupChunk=assert(loadstring(setup));setfenv(setupChunk,env);setupChunk();env.initialSetup()
assert(resetPieces[3] and not resetPieces[1] and not resetPieces[2], 'rocket cycle reset airborne VTOLs')
print('PASS: nose-first arrivals/departures, long visible flights, transformed/scaled berths, soft touchdown, clear-pad lift, reset, bounded traffic and rocket-launch takeoff lockout')
