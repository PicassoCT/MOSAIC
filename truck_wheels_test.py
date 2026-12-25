"""Recoil's GL4 shader treats a nonpositive piece scale as hidden."""
from pathlib import Path
import xml.etree.ElementTree as ET
import numpy as np


def wheels(node, parent):
    transform = node.find('{*}matrix')
    world = parent
    if transform is not None:
        world = parent @ np.fromstring(transform.text, sep=' ').reshape(4, 4)
    geometry = node.find('{*}instance_geometry')
    name = node.get('name', '')
    if geometry is not None and name.lower().startswith('wheel'):
        yield name, world, geometry.get('url')[1:]
    for child in node.findall('{*}node'):
        yield from wheels(child, world)


def check_faces(mesh, transform, name):
    triangles = mesh.find('{*}triangles')
    inputs = {i.get('semantic'): i for i in triangles.findall('{*}input')}
    stride = 1 + max(int(i.get('offset')) for i in inputs.values())
    indices = np.fromstring(triangles.find('{*}p').text, sep=' ', dtype=int).reshape(-1, 3, stride)

    def vectors(semantic):
        item = inputs[semantic]
        source = item if semantic != 'VERTEX' else mesh.find('{*}vertices/{*}input[@semantic="POSITION"]')
        data = mesh.find('{*}source[@id="' + source.get('source')[1:] + '"]/{*}float_array')
        return np.fromstring(data.text, sep=' ').reshape(-1, 3)[indices[:, :, int(item.get('offset'))]]

    points = vectors('VERTEX') @ transform.T
    normals = vectors('NORMAL').mean(axis=1) @ np.linalg.inv(transform)
    faces = np.cross(points[:, 1] - points[:, 0], points[:, 2] - points[:, 0])
    assert (np.sum(faces * normals, axis=1) > 0).all(), (name, 'inverted wheel normals')


pivots = []
count = 0
for path in Path('objects3d').glob('truck_*.dae'):
    root = ET.parse(path)
    for node in root.findall('.//{*}visual_scene/{*}node'):
        for name, world, geometry in wheels(node, np.eye(4)):
            assert np.linalg.det(world[:3, :3]) > 0, (path, name, 'mirrored or hidden wheel')
            count += 1
            if path.stem == 'truck_arab8':
                pivots.append(world[:3, 3])
                check_faces(root.find('.//{*}geometry[@id="' + geometry + '"]/{*}mesh'), world[:3, :3], name)

assert len(pivots) == 6
for side in (-1, 1):
    assert sum(side * p[0] > 0 for p in pivots) == 3
for pivot in pivots:
    assert sum(p[0] * pivot[0] < 0 and np.allclose(p[1:], pivot[1:], atol=1) for p in pivots) == 1
print(f'PASS: {count} truck wheel transforms, three paired axles and outward normals on truck_arab8')
