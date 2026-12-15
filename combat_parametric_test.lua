local P=dofile('scripts/animations_melee_parametric.lua')
local function include(name)return dofile('scripts/'..name)end
_G.include=include
local names={center=true,Torso=true,Head=true}
local matrices,infos={},{}
local function piece(name,x,y,z,offset)
    names[name]=name
    matrices[name]={1,0,0,0,0,1,0,0,0,0,1,0,x,y,z,1}
    infos[name]={offset=offset or {0,0,0},min={-.2,-.2,-.2},max={.2,.2,.2}}
end
piece('center',0,0,0);piece('Torso',0,0,8);piece('Head',0,0,14)
for side=1,2 do
    local s=side==1 and -1 or 1
    piece('UpArm'..side,s*3,0,12)
    piece('LowArm'..side,s*4,0,8,{s,0,-4})
    piece('Hand'..side,s*4,0,4,{0,0,-4})
    piece('UpLeg'..side,s,0,0)
    piece('LowLeg'..side,s,0,-5,{0,0,-5})
    piece('Feet'..side,s,0,-10,{0,0,-5})
end
Spring={GetUnitPieceMap=function()return names end,
    GetUnitPieceInfo=function(_,p)return assert(infos[p])end,
    GetUnitPieceMatrix=function(_,p)return (unpack or table.unpack)(assert(matrices[p]))end}
local actor=P.new(1,{hands=true})
local function finite(value)return value==value and math.abs(value)<math.huge end
local differences=0
for style,profile in pairs(P.profiles) do
    for frame=0,profile.frames do
        local _,_,_,recoil=P.envelopes(profile,frame)
        assert(frame>profile.contact or recoil==0,'reaction anticipates contact')
        assert(finite(recoil) and recoil>=0 and recoil<=1)
    end
    for lead=1,2 do for _,defend in ipairs({false,true}) do
        local previous
        for _,power in ipairs({.75,1.3}) do
            local parameters=P.parameters(style,lead,power,power,.4)
            for frame=0,profile.frames,3 do
                local pose=actor.pose(parameters,defend,frame,{0,-5,4},{lead==1 and -1 or 1,-4,-7})
                for _,angles in pairs(pose) do for _,angle in ipairs(angles) do assert(finite(angle),'non-finite procedural pose')end end
                if frame==profile.contact+3 then
                    if previous and math.abs(previous-pose.Torso[1])>1e-5 then differences=differences+1 end
                    previous=pose.Torso[1]
                end
            end
        end
    end end
end
assert(differences>=6,'parameters do not meaningfully vary the motion')
local heavy,resistance=P.bodyDrive(150,75,1,0)
local light=P.bodyDrive(75,150,1,0)
assert(heavy>1 and light<1 and resistance<1,'body check ignores mass advantage')
assert(P.bodyDrive(150,75,1,.8)<heavy,'exhaustion does not weaken the drive')
assert(P.bodyDrive(1e9,1,100,0)<=1.55,'mass creates unbounded movement')
local limited=P.parameters(24,7,99,-2,99)
assert(limited.lead==1 and limited.intensity==1.3 and limited.arc==.75 and limited.exhaustion==1)
-- Unreachable targets must clamp rather than stretch or produce NaNs.
local solve=include('lib_animation_arm_retarget.lua').endpoint(1,{hands=true})
local upper,lower,shortfall=solve(1,{0,-100,4},{-1,0,-1})
assert(shortfall>80)
for _,angle in ipairs(upper)do assert(finite(angle))end
for _,angle in ipairs(lower)do assert(finite(angle))end
print('PASS: six procedural duets, both roles/sides, bounded variation, contact-first recoil, mass/exhaustion response and reach limits')
