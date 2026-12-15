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

-- Compose native Spring Y*X*Z rotations independently, then verify the solved
-- local posture still lies down when its carrier rolls through the reversal.
local carrier=dofile('scripts/lib_combat_preview_carrier.lua')
local function product(a,b)
    local c={{},{},{}}
    for row=1,3 do for col=1,3 do
        c[row][col]=0
        for k=1,3 do c[row][col]=c[row][col]+a[row][k]*b[k][col] end
    end end
    return c
end
local function rotation(x,y,z)
    local sx,cx,sy,cy,sz,cz=math.sin(x),math.cos(x),math.sin(y),math.cos(y),math.sin(z),math.cos(z)
    return product(product({{cy,0,sy},{0,1,0},{-sy,0,cy}},
        {{1,0,0},{0,cx,-sx},{0,sx,cx}}),{{cz,-sz,0},{sz,cz,0},{0,0,1}})
end
for _,roll in ipairs({-76,-42,0,42,76})do
 for _,orbit in ipairs({-90,-25,0,65,90})do
  for _,pitch in ipairs({-90,-84,-48,0,18,42})do
   for _,facing in ipairs({-90,90})do
    local parent=product(rotation(math.rad(roll*.2),0,math.rad(roll)),rotation(0,math.rad(orbit),0))
    local columns={{parent[1][1],parent[2][1],parent[3][1]},
        {parent[1][2],parent[2][2],parent[3][2]},{parent[1][3],parent[2][3],parent[3][3]}}
    local yaw=math.rad(facing+orbit)
    local x,y,z=carrier.angles(columns,math.sin(yaw),math.cos(yaw),math.rad(pitch),.3)
    local world=product(parent,rotation(x,y,z))
    local desired=rotation(math.rad(pitch),yaw,.3)
    for r=1,3 do for c=1,3 do equal(world[r][c],desired[r][c]) end end
   end
  end
 end
end
local x,y,z=carrier.origin({1,0,0,0,0,1,0,0,0,0,1,0,2,3,4,1},10,20,30,
    {1,0,0},{0,1,0},{0,0,1})
equal(x,14);equal(y,23);equal(z,28)
local pitch,roll=carrier.sample({start=20,duration=12,fromPitch=-88,fromRoll=65,pitch=-48,roll=28},26)
equal(pitch,-68);equal(roll,46.5)
print('PASS: grounded world posture survives shared tumble/orbit, attachment origins and continuous recovery')

-- Equivalent Euler solutions must remain on the same branch across a flat
-- posture. A pi jump on yaw/roll makes the renderer swing through a different
-- pose between two otherwise correct simulation-frame matrices.
local identity={{1,0,0},{0,1,0},{0,0,1}}
for _,direction in ipairs({-1,1}) do
    local previous={math.rad(direction*85),.7,.3}
    for step=0,100 do
        local pitch=math.rad(direction*(85+step*.1))
        local angles={carrier.angles(identity,math.sin(.7),math.cos(.7),pitch,.3,previous)}
        local actual,expected=rotation(unpack(angles)),rotation(pitch,.7,.3)
        for r=1,3 do for c=1,3 do equal(actual[r][c],expected[r][c]) end end
        for axis=1,3 do
            assert(math.abs(angles[axis]-previous[axis])<math.rad(1),
                'ground rotation changed Euler branch while crossing a flat posture')
        end
        previous=angles
    end
end
local previous={-.8,math.rad(175),.2}
for degrees=175,185 do
    local yaw=math.rad(degrees)
    local angles={carrier.angles(identity,math.sin(yaw),math.cos(yaw),-.8,.2,previous)}
    assert(math.abs(angles[2]-previous[2])<math.rad(2),'ground rotation wrapped across pi')
    previous=angles
end
print('PASS: continuous ground rotation across both gimbal poles and yaw wrap')
