local arena=dofile('luarules/configs/raid_arena.lua')
local newGame=dofile('luarules/gadgets/include/raid_game.lua')
local wire=dofile('luarules/gadgets/include/raid_wire.lua')
local states={OnGoing=1,WaitingForUplink=2,VictoryStateSet=4,Aborted=0}
local results={Unknown=10,DefenderWins=11,AggressorWins=12,HouseEmpty=13}
local empty,ai,invalid=false,{},nil
local config={arena=arena,dialogue={protagon={'Stay ready','Entry | line\n100%'}},states=states,results=results,
 gaia=0,aggressorPoints=4,defenderPoints=4,roundFrames=450,uploadFrames=240,
 random=function(a,b)if not a then return .5 end;return a end}
local function make()
 empty=false;ai={};invalid=nil
 local g=newGame(config,{houseEmpty=function()return empty end,isAI=function(t)return ai[t]end,invalid=function()return invalid end})
 local r=g.Create(1,{house=10,target=11,raider=20,attackerTeam=1,defenderTeam=2,faction='protagon',
  x=50,y=0,z=70,targetName='Launcher'},0)
 return g,r
end
local function place(g,r,player,team,seq,x,z,angle)
 local ok,id=g.Command(r.id,r.round,player,team,seq,'place',x,z,angle);assert(ok,id);return id
end
local g,r=make()
assert(not g.Command(1,1,8,9,1,'place',0,0,0),'outsider placed')
assert(not g.Command(1,1,8,1,1,'place',0/0,0,0),'NaN placed')
assert(not g.Command(1,1,8,1,2,'place',10000,0,0),'out of bounds placed')
local a=place(g,r,8,1,3,-50,-50,0)
local d=place(g,r,9,2,1,50,-50,math.pi)
assert(not g.Command(1,1,8,1,3,'place',0,0,0),'replayed placement duplicated')
assert(not g.Command(1,1,8,1,4,'undo',d),'other player figure refunded')
assert(g.Command(1,1,8,1,5,'aim',a,1))
local privateA=g.Snapshot(r,1,8,0);local privateD=g.Snapshot(r,2,9,0);local public=g.Snapshot(r,nil,nil,0)
assert(#privateA.figures==1 and privateA.figures[1].id==a and #privateD.figures==1 and #public.figures==0,'placement disclosure')
privateA.line='Entry | line\n100%\t';local decoded=assert(wire.Decode(wire.Encode({privateA})))
assert(decoded[1].line==privateA.line and decoded[1].figures[1].id==a,'wire lost escaped content')
assert(wire.Decode('return os.execute("bad")')==nil,'decoder accepts executable source')
assert(g.Command(1,1,8,1,6,'undo',a));assert(r.points[1]==4)
assert(not g.Command(1,1,8,1,7,'undo',a) and r.points[1]==4,'double refund')
g.Advance(300);assert(r.objective and r.phase=='placement')
g.Advance(405);assert(r.phase=='reveal')
assert(not g.Command(1,1,9,2,2,'aim',d,0),'late aim accepted')
g.Advance(450);assert(r.round==2 and r.progress==0,'next round did not start')
assert(not g.Command(1,1,8,1,8,'place',0,0,0),'stale round message accepted')
g,r=make();ai[2]=true;g.Advance(405);assert(#g.Snapshot(r,1,8,405).figures==1 and r.points[2]==3,'AI did not deploy before reveal')

-- Simultaneous fire in an unobstructed edge corridor; dead shooters still fire.
g,r=make();a=place(g,r,8,1,1,-20,-50,0);d=place(g,r,9,2,1,20,-50,math.pi)
g.Advance(450);assert(r.lastVolley.kills==2 and #r.lastVolley.shots==2,'volley was sequential')
assert(r.points[1]==4 and r.points[2]==4,'kill points lost')
-- Objectives award each surviving nearby figure +2, without requiring a kill.
g,r=make();a=place(g,r,8,1,1,-50,-50,math.pi)
r.objective={x=-50,z=-50};g.Advance(450);assert(r.points[1]==5,'objective reward lost')
-- Passing remains legal but finite, with ties going to the defender.
g,r=make();for frame=450,1800,450 do g.Advance(frame)end
assert(r.result==11 and r.phase=='uplink' and not r.complete,'pass exhaustion or uplink lost')
local finish=r.finishFrame;g.Advance(finish-1);assert(not r.complete);g.Advance(finish)
assert(r.complete and r.state==4,'result waits on a unit-script animation')
assert(g.Snapshot(r,1,8,finish).progress==100,'uplink progress ignored actual configured duration')
-- A hidden armed citizen occupies the first round of an empty-house raid only.
g,r=make();empty=true;r=g.Create(2,{house=12,target=12,raider=20,attackerTeam=1,defenderTeam=0,
 faction='protagon',x=0,y=0,z=0,targetName='Empty house'},0)
assert(r.empty and #g.Snapshot(r,1,8,0).figures==0)
assert(not g.Command(2,1,9,0,1,'place',0,0,0),'defender placed in empty house')
g.Advance(450);assert(r.round==2 and r.points[1]==3,'empty-house pass did not consume a point')
g.Advance(900);assert(r.result==13,'empty-house conclusion lost')
-- Exercise a real empty-house ambush, with both actors exchanging fire.
g,r=make();empty=true;r=g.Create(2,{house=12,target=12,raider=20,attackerTeam=1,defenderTeam=0,
 faction='protagon',x=0,y=0,z=0,targetName='Empty house'},0)
a=place(g,r,8,1,1,-20,-50,0)
local citizen;for _,f in pairs(r.figures)do if f.side==3 then citizen=f end end
g.Advance(405);citizen.x=20;citizen.z=-50;citizen.angle=math.pi
assert(#g.Snapshot(r,1,8,405).figures==1,'ambush citizen became visible')
g.Advance(450)
assert(r.result==11 and r.lastVolley.kills==2 and #r.lastVolley.shots==2,'armed citizen no longer fights simultaneous fire')
-- Aborting before reveal must not expose opposing placements.
g,r=make();place(g,r,8,1,1,0,0,0);invalid='Raider left the site';g.Advance(10)
assert(r.complete and r.phase=='aborted' and #g.Snapshot(r,2,9,10).figures==0)
g.Close(1,invalid,10);g.Advance(310);assert(not g.raids[1],'closed raid never expired')
-- Both ends of every wall block fire, and the displayed cone matches resolution.
local w=arena.Walls(1)[1];local mx,mz=(w[1]+w[3])/2,(w[2]+w[4])/2
assert(not arena.ClearShot(1,mx-20,mz,mx+20,mz),'wall fails to block a crossing shot')
assert(arena.InCone({x=0,z=0,angle=0},{x=30,z=1}))
assert(not arena.InCone({x=0,z=0,angle=0},{x=-30,z=1}))
assert(not arena.InCone({x=0,z=0,angle=0},{x=30,z=30}))
print('PASS: raid panel privacy, replay/ownership/phase validation, AI, simultaneous volleys, points, objectives, passing, ambush, uplink, cancellation, geometry and wire codec')
