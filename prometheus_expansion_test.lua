local function loadIn(path,e) return setfenv(assert(loadfile(path)),e)() end
local policy=dofile('luarules/configs/prometheus/expansion.lua')
local probes=0
local starts={[1]={1000,1000},[2]={100,2400},[3]={200,200},[0]={100,100}}
local function ground(x,z)
    local c,r=math.floor(x/64)+1,math.floor(z/64)+1
    local left=c>=2 and c<=18 and r>=2 and r<=31
    local right=c>=26 and c<=45 and r>=2 and r<=31
    local bridges=c>=19 and c<=25 and ((r>=10 and r<=11) or (r>=23 and r<=24))
    local isolated=c>=30 and c<=42 and r>=35 and r<=39
    return left or right or bridges or isolated
end
local e=setmetatable({VFS={Include=dofile},Game={mapSizeX=48*64,mapSizeZ=40*64},UnitDefNames={ground_truck_mg={id=7}}},{__index=_G})
e.Spring={
    GetGroundHeight=function(x,z) return ground(x,z) and 10 or -10 end,
    TestMoveOrder=function(id,x,y,z,dx,dy,dz,terrain,objects,center)
        assert(id==7 and terrain and objects==false and center==false,'survey must ignore hidden objects')
        probes=probes+1;return ground(x,z)
    end,
    GetTeamList=function() return {0,1,2,3} end,
    GetTeamStartPosition=function(id) local p=starts[id];return p[1],0,p[2] end,
    AreTeamsAllied=function(a,b) return a==b or (a==1 and b==3) end,
    GetAllUnits=function() error('expansion must not inspect hidden units') end,
}
local terrain=loadIn('luarules/gadgets/prometheus/expansion_terrain.lua',e)(policy)
local function finish()
    local frames=0
    repeat
        local before=probes
        terrain.Update();frames=frames+1
        assert(probes-before<=policy.samplesPerFrame*3,'unbounded engine queries')
        assert(frames<1000,'terrain survey did not finish')
    until terrain.ready
end
finish()
local left={x=16.5*64,z=15.5*64}
local right={x=26.5*64,z=15.5*64}
local isolated={x=35.5*64,z=36.5*64}
local a,b,c=terrain.Region(left),terrain.Region(right),terrain.Region(isolated)
assert(a and b and c and a.id~=b.id and b.id~=c.id,'separate districts')
assert(a.entrances==2 and b.entrances==2,'two separate bridges, not one merged shoreline')
assert(#terrain.crossings==2,'survey must record each shared bridge once')
for _,p in ipairs(terrain.crossings) do
    assert(p.width==128 and p.facing==0 and p.x>1152 and p.x<1600 and (p.z==640 or p.z==1472))
end
assert(a.entranceWidth==128 and b.entranceWidth==128,'bridge widths')
assert(terrain.Connected(left,right)==true and terrain.Connected(left,isolated)==false,'ground connectivity')
local route
for _=1,50 do route=terrain.Routes(left);if route then break end;terrain.Update() end
assert(route and terrain.RouteDistance(route,right)>right.x-left.x+400,'bridge detour must count')
assert(terrain.RouteDistance(route,isolated)==nil,'no invented path over water')
do
    local coast=loadIn('luarules/gadgets/prometheus/operative_coast.lua',e)(terrain)
    local def={id=7,speed=66}
    local via=assert(coast.Plan(10,def,right,left,300),'Missed dry bridge approach')
    assert(#via>0 and #via<=8)
    local x,z=right.x,right.z
    for i=1,#via+1 do
        local p=via[i] or {left.x,10,left.z}
        for n=1,100 do
            assert(ground(x+(p[1]-x)*n/100,z+(p[3]-z)*n/100),'Bridge route crossed water')
        end
        x,z=p[1],p[3]
    end
    assert(coast.Cost(def,left,isolated,100^2)==(100+60*66)^2)
    assert(coast.Cost(def,left,right,100^2)==100^2)
    assert(not coast.Plan(10,def,left,isolated,390),'Invented land access to island')
    assert(not coast.Plan(10,def,left,{x=left.x-128,z=left.z},480),'Dry move was rerouted')
end
local planner=loadIn('luarules/gadgets/prometheus/expansion.lua',e)(1,0,terrain,policy)
planner.CaptureStarts()
assert(#planner.enemyStarts==1 and planner.enemyStarts[1].team==2,'exclude Gaia and allied starts')
local remembered=planner.enemyStarts[1].x
starts[2]={2000,2000};planner.CaptureStarts()
assert(planner.enemyStarts[1].x==remembered,'starting knowledge must not track enemy movement')
planner.enemyStarts={}
local origin={x=17.5*64,z=10.5*64}
local candidates={
    {id=1,pos={x=16.5*64,z=10.5*64}},
    {id=2,pos={x=26.5*64,z=10.5*64}},
    {id=3,pos={x=28.5*64,z=10.5*64}},
    {id=4,pos={x=28.5*64,z=12.5*64}},
    {id=5,pos={x=30.5*64,z=12.5*64}},
    {id=6,pos=isolated},
}
local scores,details=planner.Evaluate(origin,candidates,{}, {},nil)
assert(scores[2]<scores[1],'usable bridged district should beat nearest lone house')
assert(scores[6]==nil,'reject inaccessible island')
assert(details[2].entrances==2 and details[2].houses==4,'reviewable district diagnostics')
local concentrated=planner.Evaluate(origin,candidates,{candidates[3].pos,candidates[4].pos},{},nil)
assert(concentrated[1]<concentrated[2],'do not put every asset on the attractive island')
local single=planner.Evaluate(origin,{candidates[1],candidates[2]}, {},{},nil)
assert(single[1]<single[2],'tiny housing capacity must not earn a full island reward')
local unavailableLogistics=planner.Evaluate(origin,candidates,{}, {},{isolated})
assert(unavailableLogistics[1]==nil and unavailableLogistics[2]==nil,'require reachable factory/launcher counterpart')
local withObjective=planner.Evaluate(origin,candidates,{}, {candidates[2].pos},nil)
assert(withObjective[1]-scores[1]>withObjective[2]-scores[2],'public objective access matters')
planner.enemyStarts={{x=candidates[2].pos.x,z=candidates[2].pos.z}}
local exposed=planner.Evaluate(origin,candidates,{}, {},nil)
assert(exposed[2]-scores[2]>exposed[1]-scores[1],'known enemy starting area is risky without LOS')
assert(exposed[1]<exposed[2],'enemy start changes expansion preference')
-- Flat mainland: close grouping still costs even without named island portals.
e.Spring.GetGroundHeight=function() return 10 end
e.Spring.TestMoveOrder=function() probes=probes+1;return true end
terrain=loadIn('luarules/gadgets/prometheus/expansion_terrain.lua',e)(policy)
finish()
planner=loadIn('luarules/gadgets/prometheus/expansion.lua',e)(1,0,terrain,policy)
local near={id=10,pos={x=1000,z=1000}}
local far={id=11,pos={x=1800,z=1000}}
local empty=planner.Evaluate(near.pos,{near,far},{},{},nil)
local spread=planner.Evaluate(near.pos,{near,far},{{x=950,z=1000},{x=1050,z=1000}},{},nil)
assert(empty[10]<empty[11] and spread[11]<spread[10],'local dispersion also works on open mainland')
-- Terrain-only move rejection (cliffs), even when height is above sea level.
e.Spring.TestMoveOrder=function(_,x,_,z) probes=probes+1;return ground(x,z) end
terrain=loadIn('luarules/gadgets/prometheus/expansion_terrain.lua',e)(policy)
finish()
assert(terrain.Connected(left,isolated)==false,'impassable cliffs must split terrain too')
e.Spring.TestMoveOrder=nil
local unavailable=loadIn('luarules/gadgets/prometheus/expansion_terrain.lua',e)(policy)
unavailable.Update()
local fallback=loadIn('luarules/gadgets/prometheus/expansion.lua',e)(1,0,unavailable,policy)
local fallbackScores=fallback.Evaluate(near.pos,{near,far},{},{},nil)
assert(fallbackScores[10]<fallbackScores[11],'keep useful placement when terrain API is unavailable')
print('PASS Prometheus expansion: bounded terrain survey, bridges, islands, detours, housing, objectives, starting intelligence, logistics and dispersed investment')
