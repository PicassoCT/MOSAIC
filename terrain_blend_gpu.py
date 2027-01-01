"""Compile shipping GLSL on Mesa EGL and exercise world-space dune blending."""
import os
os.environ.setdefault('MESA_GL_VERSION_OVERRIDE', '3.3COMPAT')
import ctypes as C
import re
from pathlib import Path
import moderngl
import numpy as np

root = Path(__file__).resolve().parents[1]
config = (root/'luarules/configs/terrain_blend.lua').read_text()
sand_uv = tuple(float(v) for v in re.search(r'sandUV\s*=\s*\{([^}]+)\}', config)[1].split(','))
ctx = moderngl.create_standalone_context(backend='egl', require=330)
path = root / 'luarules/gadgets/shaders'
shader = ctx.program(vertex_shader=(path/'terrainBlend.vert').read_text(),
                     fragment_shader=(path/'terrainBlend.frag').read_text())
gl = C.CDLL('libGL.so.1')
for name, args in {
    'glUseProgram': [C.c_uint], 'glBegin': [C.c_uint],
    'glVertex3f': [C.c_float]*3, 'glNormal3f': [C.c_float]*3,
    'glTexCoord2f': [C.c_float]*2, 'glMatrixMode': [C.c_uint],
    'glRotatef': [C.c_float]*4, 'glTranslatef': [C.c_float]*3,
    'glOrtho': [C.c_double]*6, 'glFogf': [C.c_uint,C.c_float],
    'glLoadIdentity': [], 'glEnd': [],
}.items():
    getattr(gl, name).argtypes = args
    getattr(gl, name).restype = None
size = 128
target = ctx.texture((size,size),4,dtype='f4')
fbo = ctx.framebuffer([target]); fbo.use()
ctx.viewport = (0,0,size,size)
y,x = np.mgrid[0:size,0:size]
colour = np.stack([.2+.4*x/size,.25+.3*y/size,np.full_like(x,.2,dtype=float)],-1).astype('f4')
terrain = ctx.texture((size,size),3,colour.tobytes(),dtype='f4')
terrain.filter = (moderngl.LINEAR,moderngl.LINEAR)
terrain.repeat_x = terrain.repeat_y = False
terrain.use(0)
heights = ctx.texture((17,17),1,np.zeros((17,17),'f4').tobytes(),dtype='f4')
heights.filter=(moderngl.LINEAR,moderngl.LINEAR); heights.use(1)
shadow = ctx.depth_texture((4,4),np.zeros((4,4),'f4').tobytes());shadow.use(3)
for name,value in dict(terrainTex=0,heightTex=1,shadowTex=3,
    mapSize=(256,256),atlasWorldSize=(256,256),sunDirection=(0,1,0),
    ambient=(.2,.2,.2),diffuse=(.8,.8,.8),shadowDensity=0,
    blendHeight=12,sandUV=sand_uv).items():shader[name].value=value
shadow_matrix=np.zeros((4,4),'f4');shadow_matrix[2,3]=.5;shadow_matrix[3,3]=1
shader['shadowMatrix'].write(shadow_matrix.T.tobytes())
gl.glFogf(0x0B63,10000);gl.glFogf(0x0B64,20000) # start/end
assert ctx.error == 'GL_NO_ERROR', 'setup GL error'

def draw(height=0, normal=(0,1,0), camera_x=0, uv=(.21,.64), composite=False):
    gl.glMatrixMode(0x1701);gl.glLoadIdentity();gl.glOrtho(0,256,0,256,-100,100)
    gl.glMatrixMode(0x1700);gl.glLoadIdentity()
    gl.glTranslatef(-camera_x,0,0);gl.glRotatef(-90,1,0,0)
    assert ctx.error == 'GL_NO_ERROR', 'matrix setup error'
    inverse=np.array([[1,0,0,camera_x],[0,0,-1,0],[0,1,0,0],[0,0,0,1]],'f4')
    shader['viewInverse'].write(inverse.T.tobytes())
    assert ctx.error == 'GL_NO_ERROR', 'inverse uniform error'
    native=(.8,.7,.1,1)
    fbo.clear(*(native if composite else (0,0,0,0)))
    assert ctx.error == 'GL_NO_ERROR', 'framebuffer clear error'
    if composite:
        ctx.enable(moderngl.BLEND)
        ctx.blend_func=(moderngl.SRC_ALPHA,moderngl.ONE_MINUS_SRC_ALPHA,moderngl.ZERO,moderngl.ONE)
    else:
        ctx.disable(moderngl.BLEND)
    assert ctx.error == 'GL_NO_ERROR', 'pre draw error'
    gl.glUseProgram(shader.glo)
    assert ctx.error == 'GL_NO_ERROR', 'use shader error'
    gl.glBegin(7);gl.glNormal3f(*normal)
    for a,b in [(0,0),(256,0),(256,256),(0,256)]:
        gl.glTexCoord2f(*uv);gl.glVertex3f(a,height,b)
    gl.glEnd()
    assert ctx.error == 'GL_NO_ERROR', 'immediate draw error'
    gl.glUseProgram(0)
    assert ctx.error == 'GL_NO_ERROR', 'unbind error'
    result=np.frombuffer(target.read(),'f4').reshape(size,size,4).copy()
    error=ctx.error
    assert error == 'GL_NO_ERROR',error
    assert np.isfinite(result).all()
    return result

edge=draw(normal=(.8,.6,0))
expected=colour*(210/255)
assert np.max(abs(edge[:,:,:3]-expected)) < .0001,'base does not match terrain colour/normal'
assert np.all(edge[:,:,3]==1),'sand became transparent'
# Actual exported Foyer014 UVs span .633481–.711044; mixed foyer/base
# variants also use the upper part of that same authored yellow patch.
for uv in ((.21,.69),(.21,.711044)):
    assert np.allclose(draw(uv=uv),edge),'upper sand UVs omitted from overlay'
assert np.allclose(draw(0,uv=(.21,.72),composite=True)[:,:,:3],(.8,.7,.1)), 'adjacent atlas material recoloured'
shifted=draw(normal=(.8,.6,0),camera_x=32)
assert np.max(abs(shifted[:,:-16]-edge[:,16:])) < .0001,'terrain projection slides with camera'
native=np.array([.8,.7,.1])
upper=draw(24,(.8,.6,0),composite=True)
assert np.allclose(upper[:,:,:3],native),'crest does not retain original rendered material'
mid=draw(6)
assert np.all((mid[:,:,3]>.3)&(mid[:,:,3]<.7)),'transition alpha missing'
composite=draw(6,composite=True)
expected_mid=mid[:,:,:3]*mid[:,:,3:]+native*(1-mid[:,:,3:])
assert np.allclose(composite[:,:,:3],expected_mid,atol=.0001),'gradient does not blend into original sand'
assert np.all(composite[:,:,3]==1),'underlying opaque dune became transparent'
assert np.allclose(draw(0,uv=(.5,.5),composite=True)[:,:,:3],native),'non-sand material recoloured'
heights.write(np.full((17,17),8,'f4').tobytes())
assert np.max(abs(draw(8,(.8,.6,0))-edge)) < .0001,'blend uses sea level instead of terrain height'
shader['shadowDensity'].value=1
dark=draw(8)
assert np.allclose(dark[:,:,:3],expected*.2,atol=.0001),'native shadow does not darken dunes'
shader['ambient'].value=(0,0,0);shader['diffuse'].value=(0,0,0)
assert np.max(draw(8)[:,:,:3])==0,'material emits light at night'
print('PASS GPU: shipping shaders, terrain colour/contact normal, camera stability, local terrain height, original crest material, alpha gradient, UV mask, opaque compositing, shadows and dark night')
