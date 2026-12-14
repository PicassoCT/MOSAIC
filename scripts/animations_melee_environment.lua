-- Paired surface impacts for live operatives. Source axes are converted by
-- each existing animation player; actor and arena use the same contact beat.
local M={}
local parts={'Torso','Head','UpArm1','UpArm2','LowArm1','LowArm2'}
local profiles={
    WALL_IMPACT={lean=-24,head=28,twist=15},
    CAR_IMPACT={lean=42,head=-16,twist=24},
}
local times={0,6,12,18,21,30,42,54}
function M.register(bank,retarget,axes)
    for name,profile in pairs(profiles)do
        for _,defend in ipairs({false,true})do
            local poses={}
            for beat,weight in ipairs({0,.25,.65,1,1,.65,.35,0})do
                local reaction=defend and ({0,0,0,0,1,.8,.4,0})[beat] or weight
                local p={Torso={defend and profile.lean*reaction or 20*weight,0,
                    (defend and -1 or 1)*profile.twist*reaction},
                    Head={defend and profile.head*reaction or -6,0,-8*reaction}}
                for arm=1,2 do
                    local side=arm==1 and -1 or 1
                    local upper,lower
                    if defend then
                        -- One arm guards the opponent, the other braces at
                        -- the surface as the shoulders/back or torso hit it.
                        if arm==1 then upper,lower={.22,-.42,-.75},{-.10,-.3,.96}
                        else upper,lower={.55,.12+.5*reaction,-.25},{.15,.85,-.35} end
                    else
                        upper,lower={.26,-.70-.22*weight,.3},{-.25,-.72-.2*weight,.4}
                    end
                    p['UpArm'..arm],p['LowArm'..arm]=retarget(arm,
                        {side*upper[1],upper[2],upper[3]},{side*lower[1],lower[2],lower[3]})
                end
                poses[beat]=p
            end
            local clip={}
            for beat=1,#times-1 do
                local commands={}
                for _,part in ipairs(parts)do for axis=1,3 do
                    local delta=math.rad(poses[beat+1][part][axis]-poses[beat][part][axis])
                    commands[#commands+1]={c='turn',p=part,a=axes[axis],t=math.rad(poses[beat+1][part][axis]),
                        s=math.max(.1,math.abs(delta)/((times[beat+1]-times[beat])/30))}
                end end
                clip[#clip+1]={time=times[beat],commands=commands}
            end
            clip[#clip+1]={time=54,commands={}}
            bank['MELEE_'..name..(defend and '_DEFEND' or '_ATTACK')]=clip
        end
    end
end
return M
