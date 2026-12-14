-- Paired cinematic grappling clips used only by the motion preview.
-- Semantic arm directions are retargeted to each installed actor rig.
local M={}
local parts={'Torso','Head','UpArm1','UpArm2','LowArm1','LowArm2'}
local profiles={
 {name='CHOKEHOLD',times={0,6,12,24,36,48,60},
  attack={upper={.10,-.80,.58},lower={-.65,-.74,.18}},
  defend={upper={.25,-.95,.12},lower={-.25,.65,.72}},lean=8,twist=12},
 {name='THROW',times={0,6,12,21,30,48,66},
  attack={upper={.25,-.66,-.71},lower={-.38,-.92,.08}},
  defend={upper={.32,-.88,.18},lower={-.22,-.80,.15}},lean=19,twist=28},
 {name='ELBOW_CHECK',times={0,3,12,15,21,24,27},
  attack={upper={.12,-.95,.28},lower={-.20,.15,.97}},
  defend={upper={.12,-.73,.67},lower={-.58,-.38,.72}},lean=10,twist=16},
}
local function direction(a,b,w,side)
 return {side*(a[1]+(b[1]-a[1])*w),a[2]+(b[2]-a[2])*w,a[3]+(b[3]-a[3])*w}
end
function M.register(bank,retarget,axes)
 for _,profile in ipairs(profiles) do
  for _,defend in ipairs({false,true}) do
   local poses={}
   for beat,weight in ipairs({.25,.4,1,.95,1,.65,.25}) do
    local torque=(beat%2==0 and -1 or 1)*profile.twist
    local pose={Torso={defend and -profile.lean*.35 or profile.lean,0,torque*(defend and -.6 or 1)},
     Head={defend and 12 or -4,0,-torque*.4}}
    local grip=defend and profile.defend or profile.attack
    for arm=1,2 do
     local side=arm==1 and -1 or 1
     local w=weight
     if profile.name=='ELBOW_CHECK' and arm==1 then w=.5 end
     pose['UpArm'..arm],pose['LowArm'..arm]=retarget(arm,
      direction({.30,-.55,-.78},grip.upper,w,side),
      direction({-.22,-.72,.66},grip.lower,w,side))
    end
    poses[beat]=pose
   end
   local clip={}
   for beat=1,#poses-1 do
    local commands={}
    local seconds=(profile.times[beat+1]-profile.times[beat])*.033
    for _,part in ipairs(parts) do for axis=1,3 do
     local value=math.rad(poses[beat+1][part][axis])
     local delta=(value-math.rad(poses[beat][part][axis])+math.pi)%(2*math.pi)-math.pi
     commands[#commands+1]={c='turn',p=part,a=axes[axis],t=value,s=math.max(.01,math.abs(delta)/seconds)}
    end end
    clip[#clip+1]={time=profile.times[beat],commands=commands}
   end
   clip[#clip+1]={time=profile.times[#profile.times],commands={}}
   bank['MELEE_'..profile.name..(defend and '_DEFEND' or '_ATTACK')]=clip
  end
 end
end
return M
