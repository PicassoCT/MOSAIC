local function noop()end
local locs={{100,0,100},{100,0,200},{100,0,100},{101,0,200},{100,0,0}}
for _,v in ipairs(locs) do v[1]=v[1]+2000;v[3]=v[3]+2000 end
local goal,rotation,speeds,current=nil,nil,{},{0,0,0}
local e=setmetatable({script={},GG={},include=noop,unitID=1,VFS={Include=noop},
 Game={gameSpeed=30,mapSizeX=8192,mapSizeZ=8192},x_axis=1,y_axis=3,z_axis=2,Spring={
 UnitScript={GetPieceRotation=function() return unpack(current) end},
 GetUnitPosition=function(id) if locs[id] then return unpack(locs[id]) end end,
 GetUnitPiecePosDir=function(_,id) if id==7 then return 100,20,100 elseif id==8 then return 100,20,200 end end,
 SetUnitMoveGoal=function(id,x,y,z) goal={x,y,z} end,
 SetUnitRotation=function(...) rotation={...} end},
 Turn=function(p,a,d,s) assert(s>=0 and s<math.huge); speeds[a]=s end
},{__index=_G})
for _,f in ipairs({'lib_UnitScript','lib_Animation'})do setfenv(assert(loadfile('scripts/'..f..'.lua')),e)()end
assert(e.Signum(0)==0 and e.Signum(-4)==-1 and e.Signum(4)==1)
for j=2,5 do
 goal=nil;e.runAwayFrom(1,j,1200)
 local x,z=goal[1]-2100,goal[3]-2100
 assert(math.abs(x*x+z*z-1200^2)<1e-6)
 if j~=3 then assert(x*(locs[j][1]-2100)+z*(locs[j][3]-2100)<0) end
end
e.runAwayFromPlace(1,2000,0,2050,20000)
assert(goal[1]==8160 and goal[3]==5130,'flee ray should hit east edge before the corner')
locs[1]={100,0,100}
goal=nil;e.runAwayFrom(1,6,1200);assert(not goal)
e.setUnitRotationToPoint(1,100,0,100);assert(not rotation)
local v=e.normVector({x=0,y=0,z=0});assert(v.x==0 and v.y==0 and v.z==0)
assert(e.normVector({x=3,y=4,z=0}).y==.8)
assert(not e.GetRayIntersectPiecesPosition(1,{7},{5,20,1},{0,0,0}))
assert(not e.GetRayIntersectPiecesPosition(1,{},{5,20,1},{0,1,0}))
assert(e.GetRayIntersectPiecesPosition(1,{7,8},{100,0,188},{0,2,0})==8)
assert(e.triAngleTwoSided(0,0)==0 and e.triAngleTwoSided(1,0)==math.pi/2)
e.syncTurn(1,7,-35,0,0,5)
assert(math.abs(speeds[1]-5)<1e-8 and speeds[2]==0 and speeds[3]==0)
current={math.rad(170),0,math.rad(10)}
e.syncTurn(1,7,-170,0,0,4)
assert(math.abs(speeds[1]-4)<1e-8 and math.abs(speeds[3]-2)<1e-8)
current={0,0,0};e.syncTurn(1,7,0,0,0,4)
assert(speeds[1]+speeds[2]+speeds[3]==0)
local house=io.open('scripts/house_western_script.lua'):read('*a')
local code=house:match('(function getRotationFromPiece%([^\n]*\n.-\nend)')
setfenv(assert(loadstring(code)),e)()
assert(e.getRotationFromPiece(7,180)==180 and e.getRotationFromPiece(8)==90)
print('PASS: flee, zero vectors, facing, rays, synchronized turns and centred house pieces')
