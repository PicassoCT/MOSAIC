-- Native rig-space overarm throw for the isolated motion preview.
local M = {releaseKey=3, releaseFrame=27}
function M.create(id)
    local map = Spring.GetUnitPieceMap(id)
    local retarget = include('lib_animation_arm_retarget.lua').new(id,{torso='UpBody',hands=true})
    local poses = {
        {upper={.30,-.25,-.92},lower={-.10,-.38,.92},torso={0,0,0}},
        {upper={.38,.55,.72},lower={-.12,.60,.79},torso={-8,0,-25}},
        {upper={.15,-.94,.30},lower={.05,-.97,.24},torso={14,0,18}},
        {upper={.14,-.83,-.53},lower={.12,-.90,-.35},torso={22,0,25}},
    }
    local function pose(index)
        local p=poses[index]
        local upper,lower=retarget(2,p.upper,p.lower)
        local leftUpper,leftLower=retarget(1,{-.35,-.4,-.84},{.12,-.45,.89})
        return {UpArm2=upper,LowArm2=lower,UpArm1=leftUpper,LowArm1=leftLower,
            UpBody=p.torso,Head1={-p.torso[1]*.4,0,-p.torso[3]*.4}}
    end
    local function commands(target,previous,seconds)
        local out={}
        for _,name in ipairs({'UpArm1','UpArm2','LowArm1','LowArm2','UpBody','Head1'}) do
            for axis=1,3 do
                local angle=math.rad(target[name][axis])
                local delta=(angle-math.rad(previous[name][axis])+math.pi)%(2*math.pi)-math.pi
                out[#out+1]={c='turn',p=map[name],a=axis,t=angle,s=math.max(.01,math.abs(delta)/seconds)}
            end
        end
        return out
    end
    local ready,windup,release,follow=pose(1),pose(2),pose(3),pose(4)
    return {
        {time=0,commands=commands(windup,ready,18*.033)},
        {time=18,commands=commands(release,windup,9*.033)},
        {time=27,commands=commands(follow,release,12*.033)},
        {time=39,commands=commands(ready,follow,18*.033)},
        {time=57,commands={}},
    },commands(ready,ready,1)
end
return M
