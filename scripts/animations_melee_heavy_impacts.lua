-- Large readable silhouettes for the overhead camera. Defender recoil starts
-- at contact; anticipation, impact and follow-through have different rhythms.
local M={}
local parts={'Torso','Head','UpArm1','UpArm2','LowArm1','LowArm2',
    'UpLeg1','UpLeg2','LowLeg1','LowLeg2'}
local profiles={
    HEAVY_HOOK={times={0,6,12,15,18,24,30,36},
        weight={0,-.35,-1,1,1.15,.85,.35,0},
        recoil={0,0,0,0,1,.75,.35,0},twist=42,lean=12},
    DRIVING_KICK={times={0,6,12,18,21,30,39,48},
        weight={0,.25,.65,1,1,.55,.15,0},
        recoil={0,0,0,0,1,.8,.3,0},twist=20,lean=-12,kick=true},
    HEAD_CHECK={times={0,3,9,12,15,21,27,30},
        weight={0,-.3,-.6,1,1,.6,.2,0},
        recoil={0,0,0,0,1,.7,.2,0},twist=12,lean=30,head=true},
    KNEE_CHECK={times={0,6,9,15,18,24,30,36},
        weight={0,.25,.5,1,1,.6,.2,0},
        recoil={0,0,0,0,1,.7,.2,0},twist=12,lean=10,knee=true},
}
local function makePose(profile,beat,defend,retarget)
    local w=profile.weight[beat]
    local recoil=profile.recoil[beat]
    local pose={Torso={defend and -26*recoil or profile.lean*w,0,
        defend and -30*recoil or profile.twist*w},Head={defend and 34*recoil or -6,0,
        defend and 24*recoil or -12*w},
        UpLeg1={-26,0,16},UpLeg2={6,0,-14},LowLeg1={42,0,0},LowLeg2={22,0,0}}
    for arm=1,2 do
        local side=arm==1 and -1 or 1
        local upper,lower={.22,-.12,-.97},{-.12,-.22,.97}
        if defend then
            upper={.25,-.08,-.96};lower={-.10,-.16,.98}
        elseif profile.head or profile.knee then
            upper={.25,-.82,.35};lower={-.35,-.65,.65}
        elseif arm==1 and not profile.kick then
            upper={.22+.55*math.abs(w),-.12-.58*w,-.97+1.39*math.max(0,w)}
            lower={-.12-.72*w,-.22-.15*math.abs(w),.97-.56*math.max(0,w)}
        elseif profile.kick then
            -- The free arms counterbalance the kick; they stay asymmetric.
            upper={.30+.22*w,-.55+(arm==1 and .45 or -.22)*w,-.78+.24*w}
            lower={-.22,-.72+.35*w,.66}
        end
        pose['UpArm'..arm],pose['LowArm'..arm]=retarget(arm,
            {side*upper[1],upper[2],upper[3]},{side*lower[1],lower[2],lower[3]})
    end
    if defend then
        pose.UpLeg1={-26-34*recoil,0,16+14*recoil}
        pose.UpLeg2={6+22*recoil,0,-14}
        pose.LowLeg1={42+42*recoil,0,0}
        pose.LowLeg2={22+14*recoil,0,0}
    elseif profile.knee then
        pose.UpLeg1={-12-85*w,0,8}
        pose.LowLeg1={22+95*w,0,0}
        pose.LowLeg2={18+16*w,0,0}
    elseif profile.kick then
        local chamber=({0,.5,1,0,0,.8,.35,0})[beat]
        pose.UpLeg1={-12-82*w,0,8}
        pose.LowLeg1={22+100*chamber,0,0}
        pose.UpLeg2={-8+10*w,0,-8}
        pose.LowLeg2={18+12*w,0,0}
    else
        pose.UpLeg1={-26-22*w,0,16}
        pose.UpLeg2={6+20*w,0,-14}
        pose.LowLeg1={42+22*math.abs(w),0,0}
    end
    if profile.head and not defend then pose.Head={-18*w,0,-8*w} end
    return pose
end
function M.register(bank,retarget,axes)
    for name,profile in pairs(profiles)do
        for _,defend in ipairs({false,true})do
            local clip={}
            local previous=makePose(profile,1,defend,retarget)
            for beat=1,#profile.times-1 do
                local pose=makePose(profile,beat+1,defend,retarget)
                local seconds=(profile.times[beat+1]-profile.times[beat])*.033
                local commands={}
                for _,part in ipairs(parts)do for axis=1,3 do
                    local delta=(math.rad(pose[part][axis]-previous[part][axis])+math.pi)%(2*math.pi)-math.pi
                    commands[#commands+1]={c='turn',p=part,a=axes[axis],t=math.rad(pose[part][axis]),
                        s=math.max(.15,math.abs(delta)/seconds)}
                end end
                clip[#clip+1]={time=profile.times[beat],commands=commands}
                previous=pose
            end
            clip[#clip+1]={time=profile.times[#profile.times],commands={}}
            bank['MELEE_'..name..(defend and '_DEFEND' or '_ATTACK')]=clip
        end
    end
end
return M
