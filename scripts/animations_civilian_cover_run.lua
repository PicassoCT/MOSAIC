-- A frightened civilian's low scramble, in native rig axes. The old authored
-- coverwalk stays intact; this separate clip is used by the motion preview.
local M = {frames=32, distance=14}
local names = {'center','UpBody','Head1','UpLeg1','UpLeg2','LowLeg1','LowLeg2',
    'Feet1','Feet2','UpArm1','UpArm2','LowArm1','LowArm2'}
local armNames = {UpArm1=true,UpArm2=true,LowArm1=true,LowArm2=true}
local function clamp(v,lo,hi) return math.max(lo,math.min(hi,v)) end
function M.create(id,armed)
    local map = Spring.GetUnitPieceMap(id)
    -- Armed movement never takes the arms away from the weapon/carry owner.
    local arms = not armed and include('lib_animation_arm_retarget.lua').new(id,{torso='UpBody',hands=true})
    local legs = {}
    for side=1,2 do
        local hip = Spring.GetUnitPieceInfo(id,map['UpLeg'..side]).offset
        local knee = Spring.GetUnitPieceInfo(id,map['LowLeg'..side]).offset
        local ankle = Spring.GetUnitPieceInfo(id,map['Feet'..side]).offset
        local upper,lower = math.sqrt(knee[2]^2+knee[3]^2),math.sqrt(ankle[2]^2+ankle[3]^2)
        assert(upper>0 and lower>0,'Cover run requires the civilian leg chain')
        legs[side] = {hip=hip,knee=knee,ankle=ankle,upper=upper,lower=lower}
    end
    local function pose(frame)
        local phase = frame/M.frames
        local pulse = math.sin(phase*2*math.pi)
        local result = {
            center={0,0,0}, UpBody={32+3*pulse*pulse,2*pulse,4*pulse},
            Head1={-8,0,-5*pulse},
        }
        local floor, posedFloor = math.huge,math.huge
        for side=1,2 do
            local leg = legs[side]
            local p = (phase+(side-1)*.5)%1
            -- The planted foot moves backwards at stage speed. A shorter,
            -- quicker recovery lifts the other foot, with double support.
            local forward,lift
            if p<.6 then
                forward,lift = M.distance*(.3-p),0
            else
                local swing = (p-.6)/.4
                local ease = swing*swing*(3-2*swing)
                forward = M.distance*(-.3+.6*ease)
                lift = (leg.upper+leg.lower)*.09*math.sin(math.pi*swing)
            end
            local height = (leg.upper+leg.lower)*(.76+.012*math.cos(phase*4*math.pi))-lift
            local reach = math.sqrt(forward*forward+height*height)
            local knee = math.acos(clamp((reach*reach-leg.upper^2-leg.lower^2)/(2*leg.upper*leg.lower),-1,1))
            local hip = -math.atan2(forward,height)-math.atan2(leg.lower*math.sin(knee),leg.upper+leg.lower*math.cos(knee))
            result['UpLeg'..side] = {math.deg(hip),0,0}
            result['LowLeg'..side] = {math.deg(knee),0,0}
            result['Feet'..side] = {-math.deg(hip+knee),0,0}
            -- Lower the pelvis by the measured loss in leg extension. Keep
            -- the supporting ankle/flat shoe at its original bind height.
            floor = math.min(floor,leg.hip[3]+leg.knee[3]+leg.ankle[3])
            posedFloor = math.min(posedFloor,leg.hip[3]
                +leg.knee[2]*math.sin(hip)+leg.knee[3]*math.cos(hip)
                +leg.ankle[2]*math.sin(hip+knee)+leg.ankle[3]*math.cos(hip+knee))
            if arms then
                local sign = side==1 and -1 or 1
                local upper,lower
                if side==1 then
                  -- One forearm protects the side of the head; the other is
                  -- held closer to the chest, with small uneven running pulses.
                  upper = {sign*.25,-.65+.04*pulse,-.72}
                  lower = {-sign*.10,-.15,.98}
                else
                  upper = {sign*.22,-.30-.08*pulse,-.93}
                  lower = {-sign*.12,-.65,.75}
                end
                result['UpArm'..side],result['LowArm'..side] = arms(side,upper,lower)
            end
        end
        return result,{.12*pulse,0,floor-posedFloor}
    end
    local function commands(values,move,previous,previousMove,seconds)
        local result = {}
        for _,name in ipairs(names) do
            if not armed or not armNames[name] then
                for axis=1,3 do
                    local target = math.rad(values[name][axis])
                    local prior = math.rad(previous[name][axis])
                    local delta = (target-prior+math.pi)%(2*math.pi)-math.pi
                    result[#result+1] = {c='turn',p=map[name],a=axis,t=target,s=math.max(.01,math.abs(delta)/seconds)}
                end
            end
        end
        for axis=1,3 do
            result[#result+1] = {c='move',p=map.center,a=axis,t=move[axis],
                s=math.max(.01,math.abs(move[axis]-previousMove[axis])/seconds)}
        end
        return result
    end
    local previous,previousMove = pose(0)
    local initial = commands(previous,previousMove,previous,previousMove,1)
    local clip = {}
    for frame=0,M.frames-2,2 do
        local values,move = pose(frame+2)
        clip[#clip+1] = {time=frame,commands=commands(values,move,previous,previousMove,2*.033)}
        previous,previousMove = values,move
    end
    clip[#clip+1] = {time=M.frames,commands={}}
    return clip,initial
end
return M
