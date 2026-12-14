-- Animation-only paired weapon pressure and ground struggle for the preview.
local M={}
local upperParts={'Torso','Head','UpArm1','UpArm2','LowArm1','LowArm2'}
local pressure={upper={.30,-.55,-.78},lower={-.22,-.72,.66}}
local grips={
 gun={upper={.18,-.82,-.54},lower={-.08,-.98,.16}},
 rush={upper={.46,-.86,.18},lower={-.42,-.80,.43}},
 blade={upper={.28,-.60,-.75},lower={-.12,-.86,.49}},
 bladeReach={upper={.18,-.91,-.36},lower={-.12,-.98,.12}},
 evade={upper={.40,-.62,-.67},lower={-.35,-.65,.68}},
 ground={upper={.36,-.77,.52},lower={-.38,-.88,.27}},
 brace={upper={.35,-.85,-.39},lower={-.18,-.95,-.25}},
}
local profiles={
 {name='FIREARM_RUSH',times={0,6,12,18,24,30},attack='rush',defend='gun',lean=12},
 {name='KNIFE_DRAW',times={0,6,12,18,24,30},attack='blade',defend='blade',lean=5},
 {name='KNIFE_DRAW_EMPTY',times={0,6,12,18,24,30},attack='evade',defend='evade',lean=5},
 {name='KNIFE',times={0,6,12,18,24,36},attack='bladeReach',defend='evade',lean=7},
 {name='KNIFE_EVADE',times={0,6,12,18,24,36},attack='evade',defend='evade',lean=-9},
 {name='KNIFE_DISARM',times={0,6,12,18,24,30},attack='rush',defend='blade',lean=10},
}
local function blend(a,b,w,side)
    return {side*(a[1]+(b[1]-a[1])*w),a[2]+(b[2]-a[2])*w,a[3]+(b[3]-a[3])*w}
end
function M.register(bank,retarget,axes)
    for _,profile in ipairs(profiles) do
        for _,defend in ipairs({false,true}) do
            local poses={}
            local parts={}
            for _,part in ipairs(upperParts)do parts[#parts+1]=part end
            for beat=1,#profile.times do
                local pulse=beat%2==0 and 1 or -1
                local weight=beat==3 and 1 or .55
                local pose={Torso={profile.lean*(defend and -.5 or 1),0,pulse*(defend and -11 or 13)},Head={-4,0,-pulse*5}}
                for arm=1,2 do
                    local side=arm==1 and -1 or 1
                    local grip=grips[defend and profile.defend or profile.attack]
                    -- All installed firearm props are on arm 1. The free arm
                    -- stays engaged; only the armed hand carries blade motion.
                    if arm==2 then grip=grips.evade end
                    pose['UpArm'..arm],pose['LowArm'..arm]=retarget(arm,
                        blend(pressure.upper,grip.upper,weight,side),blend(pressure.lower,grip.lower,weight,side))
                end
                poses[beat]=pose
            end
            local clip={}
            for beat=1,#poses-1 do
                local commands={}
                local seconds=(profile.times[beat+1]-profile.times[beat])*.033
                for _,part in ipairs(parts)do for axis=1,3 do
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
    include('animations_melee_ground_story.lua').register(bank,retarget,axes)
end
return M
