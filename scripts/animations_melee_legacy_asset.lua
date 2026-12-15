-- Preserve the asset's four authored fight beats and all sampled variation,
-- but express the arms as rig-relative strikes/guards instead of old angles.
local M={}
local pi,abs,min,max=math.pi,math.abs,math.min,math.max
local rad=math.rad
local function delta(a,b)return (a-b+pi)%(2*pi)-pi end
function M.new(id)
    local map=Spring.GetUnitPieceMap(id)
    local retarget=include('lib_animation_arm_retarget.lua').new(id,{torso='Torso'})
    local getRotation=Spring.UnitScript.GetPieceRotation
    local getMatrix=Spring.GetUnitPieceMatrix
    local getFrame=Spring.GetGameFrame
    local armPieces={}
    local tips={}
    for side=1,2 do
        armPieces[map['UpArm'..side]]={side=side,link='upper'}
        armPieces[map['LowArm'..side]]={side=side,link='lower'}
        local info=Spring.GetUnitPieceInfo(id,map['LowArm'..side])
        tips[side]={(info.min[1]+info.max[1])*.5,(info.min[2]+info.max[2])*.5,(info.min[3]+info.max[3])*.5}
    end
    local function currentDirections()
        local torso={getMatrix(id,map.Torso)}
        local result={}
        for side=1,2 do
            local upper={getMatrix(id,map['UpArm'..side])}
            local lower={getMatrix(id,map['LowArm'..side])}
            local vectors={upper={},lower={}}
            for row=1,3 do
                vectors.upper[row]=lower[12+row]-upper[12+row]
                vectors.lower[row]=0
                for col=1,3 do vectors.lower[row]=vectors.lower[row]+lower[(col-1)*4+row]*tips[side][col] end
            end
            result[side]={}
            for link,v in pairs(vectors) do
                local length=math.sqrt(v[1]^2+v[2]^2+v[3]^2)
                local direction={}
                for col=1,3 do
                    local k=(col-1)*4+1
                    local scale=math.sqrt(torso[k]^2+torso[k+1]^2+torso[k+2]^2)
                    direction[col]=(torso[k]*v[1]+torso[k+1]*v[2]+torso[k+2]*v[3])/max(.001,scale*length)
                end
                result[side][link]=direction
            end
        end
        return result
    end
    local function turnArm(piece,angles,seconds)
        local prior={getRotation(piece)}
        local a={rad(angles[1]),rad(angles[2]),rad(angles[3])}
        local b={pi-a[1],a[2]+pi,a[3]+pi}
        local da,db=0,0
        for axis=1,3 do da=da+delta(a[axis],prior[axis])^2;db=db+delta(b[axis],prior[axis])^2 end
        local chosen=db<da and b or a
        for axis=1,3 do
            local step=delta(chosen[axis],prior[axis])
            Turn(piece,axis,prior[axis]+step,max(.01,abs(step)/seconds))
        end
    end
    return function(clip,speed,startFrame,defend)
        local previous=currentDirections()
        local elapsed=0
        for index=1,#clip-1 do
            local frame=clip[index]
            local lead=index%2==1 and 2 or 1
            local target,other={},{}
            for side=1,2 do
                local sign=side==1 and -1 or 1
                local striking=side==lead and not defend
                local hook=striking and (index==1 or index==4)
                target[side]={
                    upper=striking and {sign*(hook and .55 or .15),hook and -.80 or -.98,.12} or {sign*.25,-.46,-.85},
                    lower=striking and {-sign*(hook and .65 or .05),hook and -.76 or -.99,.08} or {-sign*.12,-.88,.46},
                }
            end
            for _,cmd in ipairs(frame.commands) do
                local offset=0
                if cmd.r then offset=math.random(-math.floor(cmd.r*100),math.floor(cmd.r*100))/100 end
                if cmd.ru or cmd.rl then offset=math.random(math.ceil((cmd.rl or 0)*100),math.floor((cmd.ru or .01)*100))/100 end
                local value=(cmd.t or 0)+offset
                local arm=armPieces[cmd.p]
                if arm then
                    local middle=(cmd.t or 0)+((cmd.rl or 0)+(cmd.ru or 0))*.5
                    target[arm.side][arm.link][cmd.a]=target[arm.side][arm.link][cmd.a]+(value-middle)*.35
                else
                    local angles={getRotation(cmd.p)}
                    other[#other+1]={piece=cmd.p,axis=cmd.a,from=angles[cmd.a],step=delta(value,angles[cmd.a])}
                end
            end
            -- The original final strike had only five source frames. Give it
            -- a complete follow-through instead of cutting its motion short.
            local duration=max(12,clip[index+1].time-frame.time)
            for tick=0,duration-1,3 do
                local nextTick=min(duration,tick+3)
                local weight=nextTick/duration
                weight=weight*weight*(3-2*weight)
                local seconds=(nextTick-tick)/(30*speed)
                for side=1,2 do
                    local vectors={upper={},lower={}}
                    for link,v in pairs(vectors) do for axis=1,3 do
                        v[axis]=previous[side][link][axis]+(target[side][link][axis]-previous[side][link][axis])*weight
                    end end
                    local upper,lower=retarget(side,vectors.upper,vectors.lower)
                    turnArm(map['UpArm'..side],upper,seconds)
                    turnArm(map['LowArm'..side],lower,seconds)
                end
                for _,c in ipairs(other) do
                    local angles={getRotation(c.piece)}
                    local value=c.from+c.step*weight
                    Turn(c.piece,c.axis,value,max(.01,abs(delta(value,angles[c.axis]))/seconds))
                end
                local remaining=startFrame+math.ceil((elapsed+nextTick)/speed)-getFrame()
                if remaining>0 then Sleep(remaining*34) end
            end
            previous=target
            elapsed=elapsed+duration
        end
    end
end
return M
