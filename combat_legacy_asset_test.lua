-- The native asset adapter must preserve the authored beat/variation inputs
-- while producing distinct attacking and defending paths on a finite clock.
x_axis,y_axis,z_axis=1,2,3
local clip=dofile('scripts/animation_assasin_male.lua').FIGHTING
local map=setmetatable({},{__index=function(_,key)return key end})
local turns,clock,paths={},0,{}
Spring={GetUnitPieceMap=function()return map end,
 GetUnitPieceInfo=function()return {min={0,-1,-1},max={0,-1,-1}}end,
 GetUnitPieceMatrix=function(_,p)
  local x=p:find('1') and -1 or 1
  local y=p:find('LowArm') and -1 or 0
  return 1,0,0,0,0,1,0,0,0,0,1,0,x,y,0,1
 end,
 GetGameFrame=function()return math.floor(clock)end,
 UnitScript={GetPieceRotation=function(p)return unpack(turns[p] or {0,0,0})end}}
unpack=unpack or table.unpack
function include(name)
 assert(name=='lib_animation_arm_retarget.lua')
 return {new=function()return function(side,upper,lower)
  paths[#paths+1]={side=side,upper=upper,lower=lower}
  local function angles(v)return {v[1]*30,v[2]*30,v[3]*30}end
  return angles(upper),angles(lower)
 end end}
end
function Turn(p,a,t,s)
 assert(t==t and s==s and s>0,'nonfinite legacy motion')
 turns[p]=turns[p] or {0,0,0};turns[p][a]=t
end
function Sleep(ms)assert(ms>0);clock=clock+ms*.03 end
local expected=0
for _,frame in ipairs(clip) do for _,cmd in ipairs(frame.commands) do
 if cmd.r then expected=expected+1 end
 if cmd.rl or cmd.ru then expected=expected+1 end
end end
local random=math.random
local draws=0
math.random=function(...)draws=draws+1;return random(...)end
local play=dofile('scripts/animations_melee_legacy_asset.lua').new(1)
local outcomes={}
for _,defend in ipairs({false,true}) do
 turns,clock,paths,draws={},0,{},0
 math.randomseed(13)
 play(clip,1.6,0,defend)
 assert(draws==expected,'legacy random choices were removed or resampled each frame')
 assert(clock>=56/1.6 and clock<60/1.6,'legacy animation clock stalled or truncated its last strike')
 assert(#paths>8,'legacy arms still snap directly between four poses')
 outcomes[defend and 2 or 1]=paths
end
math.random=random
assert(#outcomes[1]==#outcomes[2],'legacy roles lost their shared clock')
local different=false
for i,pose in ipairs(outcomes[1]) do
 if math.abs(pose.upper[2]-outcomes[2][i].upper[2])>.2 then different=true end
end
assert(different,'defender mirrored every attack')
assert(#clip==5 and clip[1].time==1 and clip[5].time==50,'adapter rewrote the authored source clip')
print('PASS: legacy asset keeps authored beats and RNG, eases arms, separates roles and finishes on a bounded clock')
