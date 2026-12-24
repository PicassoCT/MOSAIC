"""Offscreen burn progression on the game's car body, using compatibility GL.
MESA_GL_VERSION_OVERRIDE=3.3COMPAT python3 tests/vehicle_wreck_heat_gpu.py
"""
import ctypes as C
from pathlib import Path
import xml.etree.ElementTree as ET

import moderngl as gl
import numpy as np
from PIL import Image

root = Path(__file__).resolve().parents[1]
src = root / 'luaui/widgets_mosaic'
vertex = (src / 'shaders/wreck_molten.vert').read_text()
fragment = (src / 'shaders/wreck_molten.frag').read_text()
ctx = gl.create_standalone_context(backend='egl', require=330)
heat = ctx.program(vertex_shader=vertex, fragment_shader=fragment)
base = ctx.program(vertex_shader=vertex, fragment_shader="""#version 150 compatibility
in vec2 uv;
uniform sampler2D finishTex;
void main() { gl_FragColor=vec4(texture2D(finishTex,uv).rgb*0.68,1.0); }
""")
model = ET.parse(root / 'objects3d/truck_vehicleCorpse.dae')
mesh = model.find('.//{*}geometry[@id="center-lib"]/{*}mesh')
def array(name, width):
    data = mesh.find('{*}source[@id="center-'+name+'"]/{*}float_array')
    return np.fromstring(data.text, dtype='f4', sep=' ').reshape(-1,width)
triangles = mesh.find('{*}triangles')
indices = np.fromstring(triangles.find('{*}p').text, dtype='i4', sep=' ').reshape(-1,3)
xyz = np.ascontiguousarray(array('POSITION',3)[indices[:,0]])
normals = np.ascontiguousarray(array('Normal0',3)[indices[:,1]])
uv = np.ascontiguousarray(array('UV0',2)[indices[:,2]])
finish = Image.open(root / 'unittextures/truck_corpse_diffuse.dds').convert('RGB')
texture = ctx.texture(finish.size,3,finish.tobytes())
texture.use(0)
fbo = ctx.simple_framebuffer((192,256),components=4,dtype='f4')
fbo.use()
api = C.CDLL('libGL.so.1')
api.glOrtho.argtypes = [C.c_double]*6
api.glRotatef.argtypes = [C.c_float]*4
api.glMatrixMode(0x1701)
api.glLoadIdentity()
api.glOrtho(-28,28,-37,37,-100,100)
api.glMatrixMode(0x1700)
api.glLoadIdentity()
api.glRotatef(-32,1,0,0)
api.glRotatef(-18,0,0,1)
api.glEnableClientState(0x8074)
api.glEnableClientState(0x8078)
api.glEnableClientState(0x8075)
api.glNormalPointer(0x1406,0,C.c_void_p(normals.ctypes.data))
api.glVertexPointer(3,0x1406,0,C.c_void_p(xyz.ctypes.data))
api.glTexCoordPointer(2,0x1406,0,C.c_void_p(uv.ctypes.data))
def draw(program):
    api.glUseProgram(program.glo)
    api.glDrawArrays(gl.TRIANGLES,0,len(xyz))
    api.glUseProgram(0)
def snapshot(age=None):
    fbo.depth_mask=True
    ctx.enable_only(gl.DEPTH_TEST)
    ctx.depth_func='<='
    fbo.clear(0,0,0,0)
    draw(base)
    if age is not None:
        fbo.depth_mask=False
        ctx.enable(gl.BLEND)
        ctx.blend_func=gl.ONE,gl.ONE
        ctx.polygon_offset=(-0.25,-1)
        heat['burn'].value=(age,1.0,12.0)
        draw(heat)
        ctx.polygon_offset=(0,0)
    assert ctx.error=='GL_NO_ERROR'
    return np.frombuffer(fbo.read(components=4,dtype='f4'),dtype='f4').reshape(256,192,4)
cold = snapshot()
mask = cold[:,:,3] > 0
assert mask.sum()>5000
previous = None
for age in (0.,.25,.5,.75,1.):
    image = snapshot(age)
    emitted = image - cold
    assert np.isfinite(image).all() and (emitted>=0).all()
    # The hot skin can shift by a fraction of a pixel along a mesh edge.
    assert not emitted[:,:,3].any()
    assert np.count_nonzero(emitted[~mask,0]) < mask.sum()*.01
    rgb = emitted[mask,:3].mean(axis=0)
    # Verify the original four HeatDeath colour terms independently of
    # viewing angle, diffuse texture and the nonuniform cooling mask.
    phase=age*np.pi
    expected=(np.array([1.,.8,.3])*max(0,2*np.cos(phase))
              +np.array([.9,.3,.1])*2.5*np.sin(phase)
              +np.array([.4,.1,.05])*2*np.sin(np.pi+phase)
              +np.array([.185,.155,.155])*abs(np.sin(np.pi+phase)))
    if age<1:
        assert rgb[0]>0
        assert np.allclose(rgb/rgb[0],expected/expected[0],atol=2e-4)
    if previous is None:
        assert rgb[0]>0.25
    elif age>=.5:
        assert emitted.sum()<previous.sum()
    previous=emitted
    print('burn fraction',age,'mean emitted RGB',rgb.round(4))
assert np.array_equal(image,cold)
print('PASS: real car geometry, normal-driven melt, cooling and exact cold material')
