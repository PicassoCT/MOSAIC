"""Resolve the surrender clip on every civilian rig. Check the actual palm
centres in torso space after Recoil's YXZ rotations, not just the keyframes."""
from pathlib import Path
import math
import subprocess
import xml.etree.ElementTree as ET
import numpy as np

def rotation(angles):
    x,y,z=angles
    a,b,c=map(math.cos,angles)
    i,j,k=map(math.sin,angles)
    t=np.eye(4)
    t[:3,:3]=np.array([[b,0,j],[0,1,0],[-j,0,b]])@np.array([[1,0,0],[0,a,-i],[0,i,a]])@np.array([[c,-k,0],[k,c,0],[0,0,1]])
    return t

def lua_data(d):
    return '{'+','.join(k+'={'+','.join(map(str,v.flatten(order="F")))+'}' for k,v in d.items())+'}'

code="""
unpack=unpack or table.unpack
x_axis,y_axis,z_axis=1,3,2
local parts,centres=%s,%s
Spring={
    GetUnitPieceMap=function()local m={} for k in pairs(parts) do m[k]=k end return m end,
    GetUnitPieceMatrix=function(_,p)return unpack(parts[p]) end,
    GetUnitPieceInfo=function(_,p)return {min=centres[p],max=centres[p]}end
}
local bank={}
local arm=dofile("scripts/lib_animation_arm_retarget.lua")
dofile("scripts/animations_civilian_surrender.lua")(bank,arm.endpoint(1,{torso="UpBody"}))
local axes={[1]=1,[3]=2,[2]=3}
for _,cmd in ipairs(bank.UPBODY_SURRENDER[1].commands) do print(cmd.p,axes[cmd.a],cmd.t) end
"""
for culture in ('western','arab'):
    for idx in range(6):
        path=Path('objects3d')/f'civilian{idx}_{culture}.dae'
        tree=ET.parse(path)
        mats,centres={},{}
        for node in tree.findall('.//{*}visual_scene//{*}node'):
            name=node.get('name')
            if not name.startswith(('UpArm','LowArm','Hand','Head1')):continue
            mats[name]=np.fromstring(node.find('{*}matrix').text,sep=' ').reshape(4,4)
            ref=node.find('{*}instance_geometry').get('url')[1:]
            mesh=tree.find('.//{*}geometry[@id="'+ref+'"]/{*}mesh')
            src=mesh.find('{*}vertices/{*}input').get('source')[1:]
            points=np.fromstring(mesh.find('{*}source[@id="'+src+'"]/{*}float_array').text,sep=' ').reshape(-1,3)
            centres[name]=(points.min(0)+points.max(0))/2
        bind={'UpBody':np.eye(4)}
        for side in ('1','2'):
            transform=np.eye(4)
            for part in ('UpArm','LowArm','Hand'):
                name=part+side
                transform=transform@mats[name];bind[name]=transform
        output=subprocess.check_output(['lua','-'],input=code%(lua_data(bind),lua_data(centres)),text=True)
        pose={}
        for line in output.splitlines():
            name,axis,value=line.split()
            pose.setdefault(name,np.zeros(3))[int(axis)-1]=float(value)
        head=mats['Head1']@np.r_[centres['Head1'],1]
        for side in ('1','2'):
            upper=mats['UpArm'+side]@rotation(pose['UpArm'+side])
            elbow=upper@mats['LowArm'+side]
            hand=elbow@rotation(pose['LowArm'+side])@mats['Hand'+side]@np.r_[centres['Hand'+side],1]
            assert hand[1]>head[1] and hand[2]>mats['Head1'][2,3],(path,side,'nape',head,hand)
            assert abs(elbow[0,3])>abs(hand[0]) and abs(hand[0])<2,(path,side,'elbow',elbow[:,3],hand)
print('PASS: both palms behind the head and elbows out on 12 actual civilian models')
