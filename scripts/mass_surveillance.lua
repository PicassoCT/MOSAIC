-- The shared Z-up actor header swaps Y and Z. This mast is native Y-up.
local x_axis,y_axis,z_axis=1,2,3
-- Pan1 faces model +Z. The four clevises are a quarter turn apart.
-- The two axes intersect at the lens housing, 11 units out and 43 up.
local atan2,abs,sqrt,min,max=math.atan2,math.abs,math.sqrt,math.min,math.max
local spGetUnitPosition=Spring.GetUnitPosition
local spGetUnitVelocity=Spring.GetUnitVelocity
local spIsPosInLos=Spring.IsPosInLos
local swivel,tilt=math.rad(62),math.rad(63)
local originX,originY,originZ,frontX,frontZ,sideX,sideZ
local heads={}
local pitchAxis={x_axis,z_axis,x_axis,z_axis}
local pitchSign={1,-1,-1,1}
for i=1,4 do
    heads[i]={pan=piece("Pan"..i),eye=piece("Eye"..i),phase=(unitID*13+i*57)%240}
end

local function aim(i,h,yaw,pitch,speed)
    if not h.yaw or abs(h.yaw-yaw)>.009 then
        Turn(h.pan,y_axis,yaw,speed)
        h.yaw=yaw
    end
    if not h.pitch or abs(h.pitch-pitch)>.009 then
        Turn(h.eye,pitchAxis[i],pitchSign[i]*pitch,speed and speed*.78)
        h.pitch=pitch
    end
end

function script.Create()
    Spring.SetUnitBlocking(unitID,false)
    for i,h in ipairs(heads) do aim(i,h,0,.32) end
end

-- The synced gadget lends us its existing list for this call only. Track
-- visible bodies, including ordinary-looking cover, never the hidden owner.
local function consider(id,ally)
    local x,y,z=spGetUnitPosition(id)
    if not x then return end
    local dx,dz=x-originX,z-originZ
    local d2=dx*dx+dz*dz
    if d2<15^2 or d2>260^2 or not spIsPosInLos(x,y+5,z,ally) then return end

    local side=dx*sideX+dz*sideZ
    local front=dx*frontX+dz*frontZ
    local i,forward,lateral
    if abs(front)>=abs(side) then
        if front>=0 then i,forward,lateral=1,front,side
        else i,forward,lateral=3,-front,-side end
    elseif side>=0 then i,forward,lateral=2,side,-front
    else i,forward,lateral=4,-side,front end
    local h=heads[i]
    -- Hold a passer over slightly closer neighbours to avoid crowd jitter.
    local vx,_,vz=spGetUnitVelocity(id)
    local moving=vx and vx*vx+vz*vz>.01
    local score=d2*(h.target==id and .38 or 1)+(moving and 0 or 260^2)
    if not h.best or score<h.score or (score==h.score and id<h.best) then
        h.best,h.score=id,score
        h.forward,h.lateral,h.down=forward-11,lateral,originY+43-(y+5)
    end
end

function surveillanceSweep(frame,people,count)
    if not people then
        for i,h in ipairs(heads) do
            h.target,h.patrolling,h.last=nil,nil,nil
            aim(i,h,0,tilt,1.3)
        end
        return
    end
    if not originX then
        originX,originY,originZ=spGetUnitPosition(unitID)
        local front,_,right=Spring.GetUnitVectors(unitID)
        frontX,frontZ,sideX,sideZ=front[1],front[3],-right[1],-right[3]
    end
    local ally=Spring.GetUnitAllyTeam(unitID)
    for i=1,count do consider(people[i],ally) end
    for i,h in ipairs(heads) do
        if h.best then
            local yaw=atan2(h.lateral,h.forward)
            local pitch=atan2(h.down,sqrt(h.lateral*h.lateral+h.forward*h.forward))
            aim(i,h,max(-swivel,min(swivel,yaw)),max(0,min(tilt,pitch)),2.35)
            h.target,h.best,h.last=h.best,nil,frame
        elseif not h.last or frame-h.last>=24 then
            h.target=nil
            -- Long deliberate sweeps with a pause at each end.
            local phase=(frame+h.phase)%240
            local direction=phase<120 and -.68 or .68
            if h.patrolling~=direction then
                aim(i,h,direction,.29+.055*i,.43)
                h.patrolling=direction
            end
        end
        if h.target then h.patrolling=nil end
    end
end

function script.Killed()
    return 0
end
