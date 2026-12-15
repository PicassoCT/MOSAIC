-- Native rig-space overarm throw for the isolated motion preview.
local M = {releaseKey=18, releaseFrame=34}
local mathAbs,mathMax,mathMin = math.abs,math.max,math.min
local mathSqrt,mathSin,mathCos = math.sqrt,math.sin,math.cos
local mathAcos,mathAtan2,mathDeg,mathRad = math.acos,math.atan2,math.deg,math.rad
local function clamp(value) return mathMax(-1,mathMin(1,value)) end
function M.create(id)
    local map = Spring.GetUnitPieceMap(id)
    local retarget = include('lib_animation_arm_retarget.lua').new(id,{torso='UpBody',hands=true})
    local legs = {}
    for side=1,2 do
        local hip = Spring.GetUnitPieceInfo(id,map['UpLeg'..side]).offset
        local knee = Spring.GetUnitPieceInfo(id,map['LowLeg'..side]).offset
        local ankle = Spring.GetUnitPieceInfo(id,map['Feet'..side]).offset
        legs[side] = {hip=hip,knee=knee,ankle=ankle,
            upper=mathSqrt(knee[2]^2+knee[3]^2),lower=mathSqrt(ankle[2]^2+ankle[3]^2)}
    end
    -- Targets are reached at these times; release starts the follow-through.
    -- Plant before the torso unwinds, then keep the lead foot fixed while the
    -- pelvis crosses onto it. The off arm pulls back as the throwing arm drives.
    local poses = {
        {time=0, upper={.30,-.25,-.92},lower={-.10,-.38,.92},torso={0,0,-5},
            offUpper={-.3,-.25,-.92},offLower={.1,-.65,.75},feet={0,0},shift=0,height=.97},
        {time=8, upper={.40,.30,-.85},lower={-.10,.50,.86},torso={-5,0,-18},
            offUpper={-.3,-.65,-.70},offLower={.1,-.85,.45},feet={2.8,-1},shift=-.6,height=.94,lift=.7},
        {time=22,upper={.40,.50,.76},lower={-.10,.60,.79},torso={-10,0,-35},
            offUpper={-.25,-.85,-.45},offLower={.1,-.92,.35},feet={3.8,-1},shift=-.8,height=.94},
        {time=28,upper={.25,-.45,.86},lower={-.10,.75,.66},torso={5,0,-6},
            offUpper={-.35,-.3,-.86},offLower={.1,-.7,.70},feet={3.8,-1},shift=.5,height=.95},
        {time=M.releaseFrame,upper={.12,-.93,.35},lower={.03,-.97,.24},torso={18,0,22},
            offUpper={-.3,.2,-.93},offLower={.1,-.5,.86},feet={3.8,-1},shift=1.6,height=.94},
        {time=44,upper={-.2,-.72,-.66},lower={-.3,-.72,-.62},torso={30,0,38},
            offUpper={-.35,.4,-.84},offLower={.1,-.4,.91},feet={3.8,-1},shift=2,height=.91},
        -- Let the empty throwing arm swing past the hip, then settle with
        -- soft elbows. Returning both forearms upward held a mantis-like pose.
        {time=58,upper={.12,.18,-.98},lower={-.06,.06,-.99},torso={12,0,14},
            offUpper={-.15,.08,-.98},offLower={.06,-.22,-.97},feet={3.8,1.8},shift=2,height=.95,liftBack=.7},
        {time=72,upper={.12,-.06,-.99},lower={-.06,-.23,-.97},torso={3,0,3},
            offUpper={-.14,-.10,-.98},offLower={.06,-.28,-.96},feet={3.8,1.8},shift=2,height=.97},
        {time=82,upper={.12,-.08,-.99},lower={-.06,-.20,-.98},torso={0,0,0},
            offUpper={-.14,-.08,-.99},offLower={.06,-.24,-.97},feet={3.8,1.8},shift=2,height=.97},
    }
    local function pose(p)
        local upper,lower=retarget(2,p.upper,p.lower)
        local leftUpper,leftLower=retarget(1,p.offUpper,p.offLower)
        local values = {UpArm2=upper,LowArm2=lower,UpArm1=leftUpper,LowArm1=leftLower,
            UpBody=p.torso,Head1={-p.torso[1]*.4,0,-p.torso[3]*.4}}
        local floor,posedFloor = math.huge,math.huge
        for side=1,2 do
            local leg=legs[side]
            local lift=(side==1 and p.lift or side==2 and p.liftBack) or 0
            local forward=p.feet[side]-p.shift
            local height=(leg.upper+leg.lower)*p.height-lift
            local reach=mathSqrt(forward*forward+height*height)
            local knee=mathAcos(clamp((reach*reach-leg.upper^2-leg.lower^2)/(2*leg.upper*leg.lower)))
            local hip=-mathAtan2(forward,height)-mathAtan2(leg.lower*mathSin(knee),leg.upper+leg.lower*mathCos(knee))
            values['UpLeg'..side]={mathDeg(hip),0,0}
            values['LowLeg'..side]={mathDeg(knee),0,0}
            values['Feet'..side]={-mathDeg(hip+knee),0,0}
            floor=mathMin(floor,leg.hip[3]+leg.knee[3]+leg.ankle[3])
            posedFloor=mathMin(posedFloor,leg.hip[3]+leg.knee[2]*mathSin(hip)+leg.knee[3]*mathCos(hip)
                +leg.ankle[2]*mathSin(hip+knee)+leg.ankle[3]*mathCos(hip+knee))
        end
        return values,{0,-p.shift,floor-posedFloor}
    end
    local function commands(target,move,previous,previousMove,seconds)
        local out={}
        for _,name in ipairs({'UpArm1','UpArm2','LowArm1','LowArm2','UpBody','Head1',
            'UpLeg1','UpLeg2','LowLeg1','LowLeg2','Feet1','Feet2'}) do
            for axis=1,3 do
                local angle=mathRad(target[name][axis])
                local delta=(angle-mathRad(previous[name][axis])+math.pi)%(2*math.pi)-math.pi
                out[#out+1]={c='turn',p=map[name],a=axis,t=angle,s=mathMax(.01,mathAbs(delta)/seconds)}
            end
        end
        for axis=1,3 do
            out[#out+1]={c='move',p=map.center,a=axis,t=move[axis],
                s=mathMax(.01,mathAbs(move[axis]-previousMove[axis])/seconds)}
        end
        return out
    end
    local previous,previousMove=pose(poses[1])
    local initial=commands(previous,previousMove,previous,previousMove,1)
    local clip={}
    for index=2,#poses do
        local from,to=poses[index-1],poses[index]
        -- Interpolate the intended limb directions, then solve native angles.
        -- A single long interpolation between Euler keys swung the arm out to
        -- the side even though the endpoint skeletons looked like an overarm throw.
        for frame=from.time,to.time-2,2 do
            local weight=(frame+2-from.time)/(to.time-from.time)
            local sample={}
            for _,name in ipairs({'upper','lower','torso','offUpper','offLower','feet'}) do
                sample[name]={}
                for axis=1,#from[name] do sample[name][axis]=from[name][axis]+(to[name][axis]-from[name][axis])*weight end
            end
            for _,name in ipairs({'shift','height','lift','liftBack'}) do
                sample[name]=(from[name] or 0)+((to[name] or 0)-(from[name] or 0))*weight
            end
            local target,move=pose(sample)
            clip[#clip+1]={time=frame,commands=commands(target,move,previous,previousMove,2*.033)}
            previous,previousMove=target,move
        end
    end
    clip[#clip+1]={time=poses[#poses].time,commands={}}
    return clip,initial
end
return M
