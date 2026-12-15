-- Known boxes and wrist positions verify support under rotation and on slopes.
local map={Head1=1,LowArm1=2,LowArm2=3,Knife=4}
local bounds={
 [1]={min={-1,-2,-1},max={1,2,1}},
 [2]={min={-.5,-.5,-.5},max={.5,.5,.5}},
 [3]={min={-.5,-.5,-.5},max={.5,.5,.5}},
 [4]={min={-100,-100,-100},max={100,100,100}},
}
local positions={{0,5,0},{-2,4,2},{2,4,2},{0,0,0}}
local sloped,frame=false,0
Spring={
 GetGameFrame=function()return frame end,
 GetUnitPieceInfo=function(_,piece)return bounds[piece]end,
 GetUnitPieceMatrix=function(_,piece)
  local p=positions[piece]
  return 1,0,0,0,0,1,0,0,0,0,1,0,p[1],p[2],p[3],1
 end,
 GetUnitPosition=function()return 0,0,0 end,
 GetUnitVectors=function()return {0,0,1},{0,1,0},{-1,0,0}end,
 GetGroundHeight=function(x)return sloped and x*.1 or 0 end,
}
local support=dofile('scripts/lib_combat_preview_ground.lua').new(1,map)
local function equal(a,b)assert(math.abs(a-b)<1e-8,tostring(a)..' ~= '..tostring(b))end
-- Upright: bottom of the head box is Y=3. Hidden knife bounds are irrelevant.
equal(support(),-2.88)
-- Pitch forward 90 degrees: the wrists' Z=2.5 edge becomes the lowest point.
local height=support({{0,-1,0},{0,0,1},{-1,0,0}},0,0)
equal(height,2.62)
-- Center the two wrists at a supplied ground grapple anchor.
local height,x,z=support({{0,0,1},{0,1,0},{-1,0,0}},0,0,100,200)
equal(x,100);equal(z,198);equal(height,-2.88)
-- A single engaged wrist leaves the other arm free to guard or post. Its
-- vertical offset lets the controller solve one contact height for the pair.
local height,x,z,handHeight=support({{0,0,1},{0,1,0},{-1,0,0}},0,0,100,200,1)
equal(x,102);equal(z,198);equal(handHeight,4)
-- Grip changes traverse the space between wrist and head instead of snapping
-- the whole body to a different contact height in one frame.
local _,x,z,h=support({{0,0,1},{0,1,0},{-1,0,0}},0,0,100,200,'head')
equal(x,102);equal(z,198);equal(h,4)
frame=4
local _,mx,mz,mh=support({{0,0,1},{0,1,0},{-1,0,0}},0,0,100,200,'head')
assert(mx<x and mx>100 and mz>z and mz<200 and mh>4 and mh<5)
frame=9
local _,x,z,h=support({{0,0,1},{0,1,0},{-1,0,0}},0,0,100,200,'head')
equal(x,100);equal(z,200);equal(h,5)
local floorA,floorB,wristA,wristB=2,5,4,1
local sharedHeight=math.max(floorA+wristA,floorB+wristB)
assert(sharedHeight-wristA>=floorA and sharedHeight-wristB>=floorB)
sloped=true
local onSlope=support({{0,0,1},{0,1,0},{-1,0,0}},100,198)
equal(onSlope,7.22)
print('PASS: rotated ground support, slope clearance, hand contact anchor, accessory exclusion')
