local E=dofile('scripts/lib_melee_environment.lua')
local function close(a,b)assert(math.abs(a-b)<.001,tostring(a)..' ~= '..tostring(b))end
local body={minX=-4,maxX=8,minZ=-3,maxZ=3}
local wall={id=10,kind='wall',x=50,z=50,ux=1,uz=0,vx=0,vz=1,hu=5,hv=20}
local t,nx,nz=E.sweep(wall,body,0,50,100,50)
close(t,.365);close(nx,-1);close(nz,0)
assert(not E.sweep(wall,body,0,10,100,10),'clear route was rejected')
-- Endpoints both outside do not allow tunnelling through the middle.
assert(E.sweep(wall,body,0,50,200,50)<.2)
local dx,dz=E.penetration(wall,body,40,50)
assert(dx<0 and dz==0)
assert(not E.penetration(wall,body,40+dx,50+dz))
local rotated={id=10,x=50,z=50,ux=0,uz=1,vx=-1,vz=0,hu=5,hv=20}
assert(E.sweep(rotated,body,50,0,50,100),'rotated house became passable')
local units={
 [1]={x=10,z=50,def=1},[2]={x=10,z=50,def=2},[3]={x=10,z=50,def=2},
 [10]={x=50,z=50,def=3,sx=10,sy=30,sz=40},
 [20]={x=100,z=120,def=4,sx=20,sy=12,sz=40},
}
local frame=0
local S={
 ValidUnitID=function(id)return units[id]~=nil end,
 GetUnitIsDead=function()return false end,
 GetUnitTransporter=function(id)return (id==2 or id==3) and 1 or nil end,
 GetUnitPosition=function(id)
  local u=units[id];return u.x,0,u.z,u.x,0,u.z
 end,
 GetUnitVectors=function()return {0,0,1},{0,1,0},{-1,0,0}end,
 GetUnitCollisionVolumeData=function(id)local u=units[id];return u.sx,u.sy,u.sz,0,0,0 end,
 GetUnitPieceMap=function()return {Torso=1}end,
 GetUnitPieceInfo=function()return {min={-4,0,-3},max={8,15,3}}end,
 GetUnitPieceMatrix=function()return 1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1 end,
 GetUnitDefID=function(id)return units[id].def end,
 GetUnitVelocity=function(id)return units[id].vx or 0,0,0 end,
 GetUnitsInRectangle=function(x1,z1,x2,z2)
  local result={}
  for id,u in pairs(units)do if u.x>=x1 and u.x<=x2 and u.z>=z1 and u.z<=z2 then result[#result+1]=id end end
  return result
 end,
 GetGroundHeight=function()return 0 end,GetGameFrame=function()return frame end,
 MoveCtrl={Enable=function(id)units[id].controlled=true end,Disable=function(id)units[id].controlled=false end,
  SetVelocity=function()end,
  SetPosition=function(id,x,y,z)
   local u=units[id];local dx,dz=x-u.x,z-u.z;u.x,u.z=x,z
   for _,child in ipairs({2,3})do units[child].x,units[child].z=units[child].x+dx,units[child].z+dz end
  end},
}
local G={BuildingTable={[10]={x=50,z=50}}}
local defs={[1]={},[2]={},[3]={isBuilding=true},[4]={xsize=2,zsize=4}}
local env=E.new(S,G,defs,1,{[4]=true},{500,500})
env:Start(2,3);env:Goal(150,50)
for i=1,240 do frame=i;env:Step(frame)end
assert(units[1].x<37,'arena crossed a house despite safe destination')
local contact=assert(env:Contact(),'house stopped movement without offering a surface exchange')
assert(contact.kind=='wall' and contact.id==10 and contact.nx==-1)
assert(G.MeleeEnvironmentBuildings.boxes[10].nx==nil,'encounter normal leaked into shared wall index')
env:Hold(contact)
units[10]=nil
assert(not env:Valid(contact),'destroyed house remained a valid contact')
frame=241;env:Step(frame)
assert(not env:Contact())
-- A stationary vehicle can be used, but movement invalidates the contact.
units[1].x,units[1].z=50,120
for _,id in ipairs({2,3})do units[id].x,units[id].z=50,120 end
frame=500;env:Goal(140,120)
for i=501,700 do frame=i;env:Step(frame)end
contact=assert(env:Contact())
assert(contact.id==20 and contact.kind=='car')
units[20].vx=.5
assert(not env:Valid(contact),'moving car dragged the staged fight')
units[20].vx=0
units[20].x=units[20].x+3
assert(not env:Valid(contact),'relocated car retained an old contact point')
units[20]=nil
-- A route remains on the map even when the goal is beyond its edge.
units[1].x,units[1].z=20,200
for _,id in ipairs({2,3})do units[id].x,units[id].z=20,200 end
env:Goal(-100,200)
for i=701,900 do frame=i;env:Step(frame)end
assert(units[1].x>=4,'pair escaped the map edge')
-- Water and steep terrain cannot become shortcuts around a wall.
S.GetGroundHeight=function(x)return x>20.2 and -10 or 0 end
units[1].x,units[1].z=20,200
for _,id in ipairs({2,3})do units[id].x,units[id].z=20,200 end
env:Goal(100,200);frame=901;env:Step(frame)
close(units[1].x,20)
S.GetGroundHeight=function(x)return x>20.2 and 10 or 0 end
env:Goal(100,200);frame=902;env:Step(frame)
close(units[1].x,20)
-- Anticipate a fast-changing pose rather than waiting for the transported
-- body to penetrate the wall on its next native update.
S.GetGroundHeight=function()return 0 end
units[10]={x=50,z=200,def=3,sx=10,sy=30,sz=40}
units[1].x,units[1].z=10,200
for _,id in ipairs({2,3})do units[id].x,units[id].z=10,200 end
env:Goal(100,200)
for i=1000,1120 do frame=i;env:Step(frame)end
env:Hold(assert(env:Contact()))
local torsoShift=0
local S2=setmetatable({GetUnitPieceMatrix=function()
    return 1,0,0,0,0,1,0,0,0,0,1,0,torsoShift,0,0,1
end},{__index=S})
local predicted=E.new(S2,G,defs,1,{[4]=true},{500,500})
predicted:Start(2,3)
frame=1121;predicted:Step(frame)
torsoShift=2
frame=1122;predicted:Step(frame)
assert(units[1].x<31,'fast body expansion was not anticipated')
predicted:Stop()
env:Stop();assert(not units[1].controlled,'movement ownership leaked')
-- Exhausted clinches can request quicker travel, but retain swept clearance
-- and use the actual attachment origin rather than a mesh emitter vertex.
units[10]={x=50,z=50,def=3,sx=10,sy=30,sz=40}
units[1].x,units[1].z=10,50
for _,id in ipairs({2,3})do units[id].x,units[id].z=10,50 end
local stumble=E.new(S,G,defs,1,{[4]=true},{500,500})
stumble:Start(2,3,{[2]=1,[3]=1});stumble:Goal(150,50,1000)
frame=1200;stumble:Step(frame)
assert(units[1].x<=10+40/30+.001,'stumble speed exceeded its cap')
for i=1201,1290 do frame=i;stumble:Step(frame)end
assert(units[1].x<37,'fast exhausted drift crossed the wall')
stumble:Stop();assert(not units[1].controlled)
print('PASS: swept pair clearance, rotated walls, asymmetric bounds, wall/car contacts, target invalidation, terrain/map limits, cleanup')
