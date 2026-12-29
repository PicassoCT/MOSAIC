-- Bag gravity alignment. One finite worker per unit-script environment.
-- GetUnitPieceMatrix is already model-space (including ancestors).
local bags, running, untilFrame = {}, false, 0
local M = {}
local function norm(x,y,z)
    local n = math.sqrt(x*x+y*y+z*z)
    if n < 1e-8 then return 0,-1,0 end
    return x/n,y/n,z/n
end
local function wrap(a) return (a+math.pi)%(2*math.pi)-math.pi end
-- Rotation columns from Spring's Ry(y) * Rx(x) * Rz(z). The live
-- worker uses scalars so a crowd does not allocate matrices every tick.
local sin, cos, abs, ceil, max = math.sin, math.cos, math.abs, math.ceil, math.max
local function angles(x,y,z)
    local sx,cx,sy,cy,sz,cz=sin(x),cos(x),sin(y),cos(y),sin(z),cos(z)
    return cy*cz+sy*sx*sz,-cy*sz+sy*sx*cz,sy*cx,
           cx*sz,cx*cz,-sx,
           -sy*cz+cy*sx*sz,sy*sz+cy*sx*cz,cy*cx
end

local function rotation(x,y,z)
    local a,b,c,d,e,f,g,h,i=angles(x,y,z)
    return {{a,b,c},{d,e,f},{g,h,i}}
end

-- One component of transpose(model * transpose(script)) * gravity.
local function project(a,b,c,d,e,f,g,h,i, x,y,z, gx,gy,gz)
    return (a*x+d*y+g*z)*gx + (b*x+e*y+h*z)*gy + (c*x+f*y+i*z)*gz
end

local function localGravity(id,piece)
    local a,b,c,_,d,e,f,_,g,h,i,_,_,_,_,last=Spring.GetUnitPieceMatrix(id,piece)
    if not last then return end
    a,b,c=norm(a,b,c)
    d,e,f=norm(d,e,f)
    g,h,i=norm(g,h,i)
    local ax,ay,az,bx,by,bz,cx,cy,cz=angles(Spring.UnitScript.GetPieceRotation(piece))
    local front,up,right=Spring.GetUnitVectors(id)
    if not front then return end
    local x,y,z=right[2],-up[2],-front[2]
    return norm(project(a,b,c,d,e,f,g,h,i,ax,ay,az,x,y,z),
                project(a,b,c,d,e,f,g,h,i,bx,by,bz,x,y,z),
                project(a,b,c,d,e,f,g,h,i,cx,cy,cz,x,y,z))
end

local function align(ax,ay,az,bx,by,bz)
    local dot=max(-1,math.min(1,ax*bx+ay*by+az*bz))
    local x,y,z,w=ay*bz-az*by,az*bx-ax*bz,ax*by-ay*bx,1+dot
    if w < 1e-7 then
        if abs(ax)<0.9 then x,y,z=0,az,-ay else x,y,z=-az,0,ax end
        x,y,z=norm(x,y,z)
        w=0
    else
        local n=math.sqrt(x*x+y*y+z*z+w*w)
        x,y,z,w=x/n,y/n,z/n,w/n
    end
    -- Quaternion -> script YXZ Euler angles, including the gimbal pole.
    local pitch=math.asin(max(-1,math.min(1,2*(w*x-y*z))))
    local yaw,roll
    if abs(cos(pitch))<1e-6 then
        yaw=math.atan2(2*(w*y-x*z),1-2*(y*y+z*z))
        roll=0
    else
        yaw=math.atan2(2*(x*z+w*y),1-2*(x*x+y*y))
        roll=math.atan2(2*(x*y+w*z),1-2*(x*x+z*z))
    end
    return pitch,yaw,roll
end
local function update(config,frame)
    local id,piece=config.unitID,config.pieceId
    local gx,gy,gz=localGravity(id,piece)
    if not gx then return end
    if (config.iterations or 0)>0 then
        config.amplitude=0.18
        config.swingStart=frame
        config.iterations=0
    end
    local age=(frame-(config.swingStart or frame))/30
    local angle=(config.amplitude or 0)*math.exp(-age*3)*sin(age*9)
    -- Swing within the same local frame as gravity, never against world up.
    local c,s=cos(angle),sin(angle)
    gy,gz=gy*c-gz*s,gy*s+gz*c
    local a=config.downAxis
    local x,y,z=align(a[1],a[2],a[3],gx,gy,gz)
    -- The target is recomputed every three frames; no blocking WaitForTurn.
    -- align() returns native YXZ Euler components, as read by GetPieceRotation.
    -- The script header swaps the animation aliases y_axis and z_axis.
    Turn(piece,1,x,0)
    Turn(piece,2,y,0)
    Turn(piece,3,z,0)
end
local function worker()
    SetSignalMask(0)
    repeat
        if not next(bags) then running=false; return end
        local frame=Spring.GetGameFrame()
        for _,config in pairs(bags) do update(config,frame) end
        Sleep(100)
    until Spring.GetGameFrame()>untilFrame
    -- End exactly vertical, without retaining the final swing offset.
    local frame=Spring.GetGameFrame()
    for _,config in pairs(bags) do config.amplitude=0; update(config,frame) end
    running=false
end
function M.wake(milliseconds)
    if not next(bags) then return end
    untilFrame=max(untilFrame,Spring.GetGameFrame()+ceil((milliseconds or 0)*0.03)+30)
    if not running then running=true; StartThread(worker) end
end
function M.add(id,piece,parentPieceMap,speed,iterations,downAxis)
    if not downAxis then
        local info=Spring.GetUnitPieceInfo(id,piece)
        -- A bag's bounds centre points down from its handle, including in
        -- sideways T-poses. A hooked cane supplies its shaft axis instead.
        local lo,hi=info.min,info.max
        downAxis={norm((lo[1]+hi[1])*0.5,(lo[2]+hi[2])*0.5,(lo[3]+hi[3])*0.5)}
    end
    local config={unitID=id,pieceId=piece,downAxis=downAxis,iterations=iterations or 0}
    bags[piece]=config
    M.wake(1000)
    return config
end
function M.remove(piece)
    bags[piece]=nil
    if not next(bags) then untilFrame=0 end
end
function M.owns(piece) return bags[piece]~=nil end
-- A batch never yields. Positive-speed commands schedule future motion, so
-- adjacent axes can share the same pre-turn or pre-move snapshot. An instant
-- command can change the pose immediately and invalidates that snapshot.
local lastPiece, lastKind, px, py, pz, longest
function M.beginPose()
    if not next(bags) then return end
    lastPiece, longest = nil, nil
    return bags
end

function M.trackCommand(piece,axis,target,speed,kind)
    local duration=0
    if speed and speed>0 then
        if piece~=lastPiece or kind~=lastKind then
            if kind=="turn" then
                px,py,pz=Spring.UnitScript.GetPieceRotation(piece)
            else
                px,py,pz=Spring.UnitScript.GetPieceTranslation(piece)
            end
            lastPiece,lastKind=piece,kind
        end
        local value = (axis==1 and px or axis==2 and py or axis==3 and pz) or 0
        local delta = target-value
        duration = abs(kind=="turn" and wrap(delta) or delta)/speed
    else
        lastPiece=nil
    end
    -- Start a dormant worker before the first command, as for individual poses.
    if not running then M.wake(0) end
    if not longest or duration>longest then longest=duration end
end

function M.turn(piece,axis,target,speed)
    if bags[piece] then return end
    M.trackCommand(piece,axis,target,speed,"turn")
    Turn(piece,axis,target,speed)
end

function M.finishPose()
    if longest then M.wake(longest*1000) end
end

-- Pure math exposed for regression tests.
M.rotation,M.align=rotation,align
return M
