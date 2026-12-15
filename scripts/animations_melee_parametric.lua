-- Bounded procedural duets for the motion preview. The arena owns one set of
-- parameters and one clock; actors solve hands against the live partner rig.
local M={}
M.profiles={
    [24]={name='slipping straight',frames=42,contact=21,target='head',arc=.10,slip=1},
    [25]={name='raking body hook',frames=45,contact=24,target='torso',arc=.55,slip=.25},
    [26]={name='driving palm',frames=48,contact=24,target='torso',arc=.05,slip=0},
    [27]={name='body-check assault',frames=60,contact=18,target='torso',arc=0,slip=0,body=true},
    [28]={name='grounded body kick',frames=48,contact=24,target='torso',arc=0,slip=0,groundKick=true},
    [29]={name='elbow drop',frames=54,contact=27,target='torso',arc=0,slip=0,elbowDrop=true},
}
local mathAbs,mathMin,mathMax = math.abs,math.min,math.max
local mathSin,mathCos,mathSqrt = math.sin,math.cos,math.sqrt
local mathRad,mathPi = math.rad,math.pi
local function clamp(value,low,high) return mathMax(low,mathMin(high,value)) end
local function smooth(value)
    value=clamp(value,0,1)
    return value*value*(3-2*value)
end
local function blend(a,b,weight)
    return {a[1]+(b[1]-a[1])*weight,a[2]+(b[2]-a[2])*weight,a[3]+(b[3]-a[3])*weight}
end
local function inverseTurn(v,angles)
    -- Inverse of native Y-X-Z, without constructing temporary matrices.
    local x,y,z=mathRad(angles[1]),mathRad(angles[2]),mathRad(angles[3])
    local a,b,c=mathCos(y)*v[1]-mathSin(y)*v[3],v[2],mathSin(y)*v[1]+mathCos(y)*v[3]
    b,c=mathCos(x)*b+mathSin(x)*c,-mathSin(x)*b+mathCos(x)*c
    return {mathCos(z)*a+mathSin(z)*b,-mathSin(z)*a+mathCos(z)*b,c}
end
function M.parameters(style,lead,intensity,arc,exhaustion,drive,resistance)
    assert(M.profiles[style],'Unknown parametric exchange')
    return {style=style,lead=lead==2 and 2 or 1,intensity=clamp(intensity or 1,.75,1.3),
        arc=clamp(arc or 1,.75,1.25),exhaustion=clamp(exhaustion or 0,0,1),
        drive=clamp(drive or 1,.55,1.55),resistance=clamp(resistance or 1,.65,1.5)}
end
function M.bodyDrive(attackerMass,defenderMass,intensity,exhaustion)
    local ratio=clamp(mathMax(1,attackerMass)/mathMax(1,defenderMass),.5,2)
    local drive=clamp(mathSqrt(ratio)*(intensity or 1)*(1-(exhaustion or 0)*.2),.55,1.55)
    return drive,clamp(1/drive,.65,1.5)
end
function M.envelopes(profile,frame)
    local phase=clamp(frame/profile.contact,0,1)
    local windup=mathSin(mathPi*clamp(phase/.55,0,1))
    local drive=smooth((phase-.45)/.55)
    local recovery=smooth((frame-profile.contact)/(profile.frames-profile.contact))
    -- No defender recoil before contact, including during interpolated keys.
    local recoil=frame<=profile.contact and 0 or mathSin(mathPi*mathSqrt(recovery))
    return windup,drive,recovery,recoil
end
function M.new(id,options)
    local map=Spring.GetUnitPieceMap(id)
    local torsoName=options.torso or 'Torso'
    local torsoPiece=assert(map[torsoName])
    local headName=options.head or 'Head'
    local solve,arms,torsoBasis=include('lib_animation_arm_retarget.lua').endpoint(id,options)
    local legSolve,legs,centerBasis=include('lib_animation_arm_retarget.lua').endpoint(id,
        {torso='center',upper='UpLeg',lower='LowLeg',tip='Feet'})
    local retarget=include('lib_animation_arm_retarget.lua').new(id,options)
    local spGetUnitPieceMatrix=Spring.GetUnitPieceMatrix
    local spGetUnitPosition=Spring.GetUnitPosition
    local spGetUnitVectors=Spring.GetUnitVectors
    local spGetUnitPieceMap=Spring.GetUnitPieceMap
    local spGetUnitPieceInfo=Spring.GetUnitPieceInfo
    local partnerCache={}
    local function worldPoint(owner,piece,offset)
        local m={spGetUnitPieceMatrix(owner,piece)}
        local p={m[13],m[14],m[15]}
        if offset then for row=1,3 do for col=1,3 do p[row]=p[row]+m[(col-1)*4+row]*offset[col] end end end
        local x,y,z=spGetUnitPosition(owner)
        local front,up,right=spGetUnitVectors(owner)
        return {x-right[1]*p[1]+up[1]*p[2]+front[1]*p[3],
            y-right[2]*p[1]+up[2]*p[2]+front[2]*p[3],
            z-right[3]*p[1]+up[3]*p[2]+front[3]*p[3]}
    end
    local function targetPoint(partner,kind,forLeg)
        if partnerCache.id~=partner then
            local pieces=spGetUnitPieceMap(partner)
            partnerCache={id=partner}
            for key,piece in pairs({head=pieces.Head1 or pieces.Head,torso=pieces.UpBody or pieces.Torso}) do
                local info=spGetUnitPieceInfo(partner,piece)
                partnerCache[key]={piece=piece,offset={(info.min[1]+info.max[1])*.5,
                    (info.min[2]+info.max[2])*.5,(info.min[3]+info.max[3])*.5}}
            end
        end
        local target=partnerCache[kind]
        local world=worldPoint(partner,target.piece,target.offset)
        local origin=worldPoint(id,forLeg and map.center or torsoPiece)
        local front,up,right=spGetUnitVectors(id)
        local localPoint={0,0,0}
        for axis=1,3 do
            local delta=world[axis]-origin[axis]
            localPoint[1]=localPoint[1]-right[axis]*delta
            localPoint[2]=localPoint[2]+up[axis]*delta
            localPoint[3]=localPoint[3]+front[axis]*delta
        end
        local result={0,0,0}
        local basis=forLeg and centerBasis or torsoBasis
        for col=1,3 do for row=1,3 do result[col]=result[col]+basis[row][col]*localPoint[row] end end
        return result
    end
    local function pose(parameters,defend,frame,target,footTarget)
        local profile=M.profiles[parameters.style]
        local windup,drive,recovery,recoil=M.envelopes(profile,frame)
        local lead=parameters.lead
        local sign=lead==1 and -1 or 1
        local intensity=parameters.intensity
        local effort=1+parameters.exhaustion*.2
        local action=drive*(1-recovery)
        local twist=defend and -sign*24*recoil*intensity or sign*(25*action-18*windup)*intensity
        local torso={defend and -20*recoil*intensity or 4+14*action*effort,0,twist}
        local result={[torsoName]=torso,[headName]={defend and 32*recoil*intensity or -5,0,-twist*.45},
            center={0,0,0},UpLeg1={-26,0,12},UpLeg2={8,0,-12},LowLeg1={42,0,0},LowLeg2={20,0,0},
            Feet1={-16,0,0},Feet2={-28,0,0}}
        local slip=profile.slip*windup*intensity
        if not defend then torso[2]=sign*10*slip;torso[3]=torso[3]+sign*9*slip end
        result.UpLeg1[1]=result.UpLeg1[1]-(defend and 25*recoil or 18*action)
        result.LowLeg1[1]=result.LowLeg1[1]+(defend and 34*recoil or 24*action)
        result.UpLeg2[1]=result.UpLeg2[1]+(defend and 14*recoil or 16*action)
        if profile.body then
            torso[1]=defend and -12*recoil/parameters.resistance or 18+24*drive
            torso[3]=sign*(defend and -14 or 10)*drive
            result[headName]={defend and 22*recoil or -14,0,-torso[3]*.5}
            result.UpLeg1={-38-30*drive,0,18};result.LowLeg1={64+40*drive,0,0}
            result.UpLeg2={12-25*drive,0,-14};result.LowLeg2={28+38*drive,0,0}
        elseif profile.groundKick or profile.elbowDrop then
            if defend then
                torso[1]=8+12*recoil;torso[3]=sign*(12+20*recoil)
                result[headName]={12+16*recoil,0,-sign*12}
                result.UpLeg1={-64-18*recoil,0,20};result.LowLeg1={96,0,0}
                result.UpLeg2={-26+12*recoil,0,-18};result.LowLeg2={52,0,0}
            elseif profile.groundKick then
                torso[1]=-8-10*action;torso[3]=sign*12*action
            else
                torso[1]=16+18*drive;torso[3]=sign*(18-30*drive)
                result.UpLeg1={-32-38*drive,0,18};result.LowLeg1={58+45*drive,0,0}
                result.UpLeg2={10-34*drive,0,-18};result.LowLeg2={24+44*drive,0,0}
            end
        end
        for side=1,2 do
            local arm=arms[side]
            local reach=arm.upperLength+arm.lowerLength
            local armSign=side==1 and -1 or 1
            local guard={arm.shoulder[1]*.70,-reach*.35,arm.shoulder[3]-reach*.05}
            local goal=guard
            if profile.body then
                goal=blend(guard,{target[1]+armSign*reach*.13,target[2],target[3]-reach*.10},drive)
            elseif profile.elbowDrop and not defend and side==lead then
                local goalDirection=inverseTurn(target,torso)
                for axis=1,3 do goalDirection[axis]=goalDirection[axis]-arm.shoulder[axis]end
                local upper=blend({armSign*.35,.25,.90},goalDirection,drive)
                result['UpArm'..side],result['LowArm'..side]=retarget(side,upper,{-.15*armSign,.35,.92})
            elseif not defend and side==lead and not profile.groundKick then
                local cock={guard[1]+armSign*reach*profile.arc*parameters.arc,
                    guard[2]+reach*.18,guard[3]-reach*.13}
                goal=blend(guard,cock,windup)
                goal=blend(goal,target,drive)
                -- Curve the approach but end exactly on the shared contact
                -- target. Recovery folds back to guard instead of holding out.
                goal[1]=goal[1]+armSign*reach*profile.arc*parameters.arc*mathSin(mathPi*drive)
                goal=blend(goal,guard,recovery)
            elseif defend then
                goal={guard[1],guard[2]-reach*.08*drive,guard[3]+reach*.12*drive}
            else
                goal={guard[1],guard[2]+reach*.06*action,guard[3]+reach*.12*action}
            end
            local pole={armSign,.10,-.65-parameters.exhaustion*.15}
            if not result['UpArm'..side] then
                result['UpArm'..side],result['LowArm'..side]=solve(side,inverseTurn(goal,torso),inverseTurn(pole,torso))
            end
        end
        if profile.groundKick and not defend then
            local leg=legs[lead]
            local reach=leg.upperLength+leg.lowerLength
            local rest={leg.shoulder[1],leg.shoulder[2],leg.shoulder[3]-reach*.93}
            local chamber={rest[1],rest[2]-reach*.32,leg.shoulder[3]-reach*.38}
            local goal=blend(rest,chamber,windup)
            goal=blend(goal,footTarget,drive)
            goal=blend(goal,rest,recovery)
            result['UpLeg'..lead],result['LowLeg'..lead]=legSolve(lead,goal,{sign*.1,-1,.3})
            result['Feet'..lead]={0,0,0}
        end
        return result
    end
    return {
        pose=pose,
        target=targetPoint,
        pieces=map,
        profiles=M.profiles,
    }
end
return M
