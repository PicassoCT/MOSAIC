-- The carrier can tumble around a shared grip while each body's posture is
-- expressed relative to the ground. Spring piece rotations use Y * X * Z.
local M={}
local sin,cos,asin,atan2=math.sin,math.cos,math.asin,math.atan2
local sqrt,abs,min,max=math.sqrt,math.abs,math.min,math.max
function M.origin(matrix,x,y,z,front,up,right)
    return x-right[1]*matrix[13]+up[1]*matrix[14]+front[1]*matrix[15],
        y-right[2]*matrix[13]+up[2]*matrix[14]+front[2]*matrix[15],
        z-right[3]*matrix[13]+up[3]*matrix[14]+front[3]*matrix[15]
end
local function nearest(angle,previous)
    return previous+(angle-previous+math.pi)%(2*math.pi)-math.pi
end
function M.angles(parent,fx,fz,pitch,roll,previous)
    local length=sqrt(fx*fx+fz*fz)
    if length<.0001 then fx,fz,length=0,1,1 end
    fx,fz=fx/length,fz/length
    local sp,cp,sr,cr=sin(pitch),cos(pitch),sin(roll),cos(roll)
    local desired={
        {fz*cr+fx*sp*sr,cp*sr,-fx*cr+fz*sp*sr},
        {-fz*sr+fx*sp*cr,cp*cr,fx*sr+fz*sp*cr},
        {fx*cp,-sp,fz*cp},
    }
    local relative={{},{},{}}
    for column=1,3 do for row=1,3 do
        local a,b=parent[row],desired[column]
        relative[column][row]=a[1]*b[1]+a[2]*b[2]+a[3]*b[3]
    end end
    local x=asin(min(1,max(-1,-relative[3][2])))
    local y,z
    if abs(cos(x))<1e-7 then
        -- At a flat posture yaw and roll are coupled. Retain the last roll
        -- instead of resetting it to zero for a single simulation frame.
        z=previous and previous[3] or 0
        y=atan2(-relative[1][3],relative[1][1])+(x>0 and z or -z)
    else
        y,z=atan2(relative[3][1],relative[3][3]),atan2(relative[1][2],relative[2][2])
    end
    if not previous then return x,y,z end
    local a={nearest(x,previous[1]),nearest(y,previous[2]),nearest(z,previous[3])}
    local b={nearest(math.pi-x,previous[1]),nearest(y+math.pi,previous[2]),nearest(z+math.pi,previous[3])}
    local distanceA,distanceB=0,0
    for axis=1,3 do
        distanceA=distanceA+(a[axis]-previous[axis])^2
        distanceB=distanceB+(b[axis]-previous[axis])^2
    end
    -- Both branches describe the same pose. Keeping the closer one prevents
    -- render interpolation from taking a half-turn detour during a tumble.
    if distanceB<distanceA then return unpack(b) end
    return unpack(a)
end
function M.sample(posture,frame)
    local blend=min(1,max(0,(frame-posture.start)/max(1,posture.duration)))
    return posture.fromPitch+(posture.pitch-posture.fromPitch)*blend,
        posture.fromRoll+(posture.roll-posture.fromRoll)*blend
end
return M
