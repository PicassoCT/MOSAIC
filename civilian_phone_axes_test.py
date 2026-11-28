"""Check production keyframes against the actual civilian arm hierarchies.

The baked root turns model Z-up into world Y-up; beneath it local -Y is
forward. Script rotations follow Coil ComposeTransform (right-handed YXZ).
This catches a wrong sign/axis even when Lua targets and clip names are valid.
"""
import math
from pathlib import Path
import subprocess
import xml.etree.ElementTree as ET

NS = {'c': 'http://www.collada.org/2005/11/COLLADASchema'}


def multiply(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]


def rotation(angles):
    x, y, z = angles
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    rx = [[1,0,0,0],[0,cx,-sx,0],[0,sx,cx,0],[0,0,0,1]]
    ry = [[cy,0,sy,0],[0,1,0,0],[-sy,0,cy,0],[0,0,0,1]]
    rz = [[cz,-sz,0,0],[sz,cz,0,0],[0,0,1,0],[0,0,0,1]]
    return multiply(multiply(ry, rx), rz)


LUA = r'''
unpack=unpack or table.unpack
local headerFile=assert(io.open('gamedata/unit_script_header.lua'))
local header=headerFile:read('*a');headerFile:close()
x_axis=tonumber(assert(header:match('local x_axis = (%%d+)')))
y_axis=tonumber(assert(header:match('local y_axis = (%%d+)')))
z_axis=tonumber(assert(header:match('local z_axis = (%%d+)')))
local idle=dofile('scripts/lib_civilian_idle_pose.lua')
local bank=dofile('scripts/animations_civilian_female.lua')
%s
local calibration=idle.calibrate(Spring,1)
dofile('scripts/animations_civilian_conversation.lua').register(bank,idle.conversationRest(calibration))
idle.correctAnimationAxes(bank,calibration)
dofile('scripts/animations_civilian_phone.lua').register(bank,
 dofile('scripts/lib_animation_arm_retarget.lua').new(1,{torso='UpBody',hands=true}))
local names={}
for name in pairs(bank) do
 if name=='UPBODY_FILMING' or name=='UPBODY_PHONE' then names[#names+1]=name end
end
table.sort(names)
local pieces=Spring.GetUnitPieceMap(1);pieces.x_axis=x_axis;pieces.y_axis=y_axis;pieces.z_axis=z_axis
for id=0,4 do
 local pose={}
 local name=idle.apply(pieces,id,0,function(p,a,t)pose[p]=pose[p] or {};pose[p][a]=t end,calibration,false)
 io.write('IDLE_',name,' 0')
 for _,p in ipairs({'UpArm1','LowArm1','UpArm2','LowArm2'})do
  for _,angle in ipairs(pose[p])do io.write(' ',angle)end
 end
 io.write('\n')
end
for frame=0,90,5 do
 local pose={}
 idle.walk(pieces,17,frame,function(p,a,t)pose[p]=pose[p] or {};pose[p][a]=t end,calibration)
 io.write('WALK ',frame)
 for _,p in ipairs({'UpArm1','LowArm1','UpArm2','LowArm2'})do
  for _,angle in ipairs(pose[p])do io.write(' ',angle)end
 end
 io.write('\n')
end
for _,name in ipairs(names) do
 for sample=0,2 do
  local pose={UpArm1={0,0,0},UpArm2={0,0,0},LowArm1={0,0,0},LowArm2={0,0,0}}
  for _,frame in ipairs(bank[name]) do
   for _,cmd in ipairs(frame.commands) do
    if cmd.c=='turn' and pose[cmd.p] then
     local axis=cmd.a==y_axis and z_axis or cmd.a==z_axis and y_axis or x_axis
     local offset=0
     if cmd.rl or cmd.ru then offset=(cmd.rl or 0)+((cmd.ru or .01)-(cmd.rl or 0))*sample/2 end
     pose[cmd.p][axis]=cmd.t+offset
    end
   end
   io.write(name,' ',frame.time)
   for _,piece in ipairs({'UpArm1','LowArm1','UpArm2','LowArm2'}) do
    for _,angle in ipairs(pose[piece]) do io.write(' ',angle) end
   end
   io.write('\n')
  end
 end
end
'''

frames_checked = 0
for culture in ('western', 'arab'):
    for variant in range(6):
        path = Path('objects3d') / f'civilian{variant}_{culture}.dae'
        tree = ET.parse(path)
        matrices = {}
        for node in tree.findall('.//c:visual_scene//c:node', NS):
            element = node.find('c:matrix', NS)
            if element is not None:
                values = list(map(float, element.text.split()))
                matrices[node.get('name')] = [values[i:i+4] for i in range(0,16,4)]
        identity = [[float(i==j) for j in range(4)] for i in range(4)]
        bind = {'UpBody': identity}
        for side in (1,2):
            parent=identity
            for part in ('UpArm','LowArm','Hand'):
                name=f'{part}{side}'
                parent=multiply(parent,matrices[name]);bind[name]=parent
        lua_matrices=','.join(name+'={'+','.join(str(m[row][col]) for col in range(4) for row in range(4))+'}'
                             for name,m in bind.items())
        lua_offsets=','.join(name+'={'+','.join(str(m[axis][3]) for axis in range(3))+'}'
                            for name,m in matrices.items() if name in bind)
        fixture=("local matrices={"+lua_matrices+"};local offsets={"+lua_offsets+"};"
                 "Spring={GetUnitPieceMap=function()local map={};for n in pairs(matrices)do map[n]=n end;return map end,"
                 "GetUnitPieceInfo=function(_,p)return {offset=offsets[p]} end,"
                 "GetUnitPieceMatrix=function(_,p)return unpack(matrices[p]) end}")
        output = subprocess.check_output(['lua','-'], input=LUA % fixture, text=True)
        for row in output.splitlines():
            clip, time, *raw = row.split()
            angles = list(map(float, raw))
            generated = True
            for side in (1,2):
                offset = (side-1)*6
                shoulder = matrices[f'UpArm{side}']
                upper = multiply(shoulder, rotation(angles[offset:offset+3]))
                elbow = multiply(upper, matrices[f'LowArm{side}'])
                lower = multiply(elbow, rotation(angles[offset+3:offset+6]))
                hand = multiply(lower, matrices[f'Hand{side}'])
                length = sum(math.sqrt(sum(matrices[f'{part}{side}'][axis][3]**2 for axis in range(3)))
                             for part in ('LowArm','Hand'))
                forward = shoulder[1][3]-hand[1][3]
                assert forward > -length*(.30 if clip == 'WALK' else .12), (path.name,clip,time,side,'hand behind torso',forward/length)
                if clip in ('UPBODY_FILMING','UPBODY_PHONE') and side == 1:
                    assert forward > length*.15, (path.name,clip,time,'phone hand not in front')
                if generated:
                    # Both arms must remain below horizontal, even at peak emphasis.
                    drop = shoulder[2][3]-elbow[2][3]
                    assert drop > length*.12, (path.name,clip,time,side,'outstretched shoulder')
            frames_checked += 1
print(f'PASS: {frames_checked} phone/filming, walking and idle poses across 12 production rigs; forward hands and lowered shoulders')
