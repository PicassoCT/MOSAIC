-- Build a single upper-body keyframe per rig, before setupAnimation binds
-- the axes. Local +Y is behind the shoulders, +Z is up.
return function(bank,solve,arms)
    local commands={}
    local axes={x_axis,y_axis,z_axis}
    local function limb(name,angles)
        for i=1,3 do
            commands[#commands+1]={c="turn",p=name,a=axes[i],t=math.rad(angles[i]),s=3.6}
        end
    end
    local left,right=arms[1].shoulder,arms[2].shoulder
    local span=math.abs(right[1]-left[1])
    for side=1,2 do
        local sign=side==1 and -1 or 1
        local target={
            (left[1]+right[1])/2+sign*span*0.14,
            (left[2]+right[2])/2+span*0.34,
            (left[3]+right[3])/2+span*0.51,
        }
        local upper,lower=solve(side,target,{sign,-0.48,0.25})
        limb("UpArm"..side,upper)
        limb("LowArm"..side,lower)
    end
    limb("UpBody",{0,0,0})
    limb("Head1",{8,0,0})
    bank.UPBODY_SURRENDER={{time=1,commands=commands},{time=33,commands={}}}
end
