"""Check held-weapon proportions in the actual exported propagator rig."""
import math
import xml.etree.ElementTree as ET

NS = {'c': 'http://www.collada.org/2005/11/COLLADASchema'}
root = ET.parse('objects3d/operative_propagator.dae').getroot()
nodes = {n.get('name'): n for n in root.findall('.//c:visual_scene//c:node', NS)}

def points(name):
    node = nodes[name]
    matrix = list(map(float, node.find('c:matrix', NS).text.split()))
    ref = node.find('c:instance_geometry', NS).get('url')[1:]
    geometry = root.find(f'.//c:geometry[@id="{ref}"]', NS)
    source = geometry.find('.//c:vertices/c:input[@semantic="POSITION"]', NS).get('source')[1:]
    values = list(map(float, geometry.find(f'.//c:source[@id="{source}"]/c:float_array', NS).text.split()))
    return [[sum(matrix[axis*4+k]*values[i+k] for k in range(3)) for axis in range(3)]
            for i in range(0, len(values), 3)]

def extent(name):
    vertices = points(name)
    return math.sqrt(sum((max(p[a] for p in vertices)-min(p[a] for p in vertices))**2 for a in range(3)))

arm = extent('LowArm1')
for name in ('Gun', 'Pistol'):
    assert nodes[name] in list(nodes['Hand1']), f'{name} lost its hand attachment'
    ratio = extent(name)/arm
    assert .8 < ratio < 1.5, (name, 'oversized or tiny held weapon', ratio)
assert nodes['MuzzleFlashPistol'] in list(nodes['Pistol']), 'muzzle no longer follows weapon scaling'
print('PASS: propagator weapons fit the forearm scale; hand and muzzle hierarchy retained')
