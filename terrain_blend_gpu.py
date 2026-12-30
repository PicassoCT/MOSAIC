"""Compile shipping GLSL on Mesa EGL and exercise world-space dune blending."""
import os
os.environ.setdefault('MESA_GL_VERSION_OVERRIDE', '3.3COMPAT')
import ctypes as C
from pathlib import Path
import moderngl
import numpy as np

root = Path(__file__).resolve().parents[1]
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
}.items():
    getattr(gl, name).argtypes = args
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
sand = ctx.texture((1,1),3,np.array([.65]*3,'f4').tobytes(),dtype='f4');sand.use(2)
shadow = ctx.depth_texture((4,4),np.zeros((4,4),'f4').tobytes());shadow.use(3)
for name,value in dict(terrainTex=0,heightTex=1,diffuseTex=2,shadowTex=3,
    mapSize=(256,256),atlasWorldSize=(256,256),sunDirection=(0,1,0),
    ambient=(.2,.2,.2),diffuse=(.8,.8,.8),shadowDensity=0,
    blendHeight=12,grainStrength=.18).items():shader[name].value=value
shadow_matrix=np.zeros((4,4),'f4');shadow_matrix[2,3]=.5;shadow_matrix[3,3]=1
shader['shadowMatrix'].write(shadow_matrix.T.tobytes())
gl.glFogf(0x0B63,10000);gl.glFogf(0x0B64,20000) # start/end
assert ctx.error == 'GL_NO_ERROR', 'setup GL error'

def draw(height=0, normal=(0,1,0), camera_x=0):
    gl.glMatrixMode(0x1701);gl.glLoadIdentity();gl.glOrtho(0,256,0,256,-100,100)
    gl.glMatrixMode(0x1700);gl.glLoadIdentity()
    gl.glTranslatef(-camera_x,0,0);gl.glRotatef(-90,1,0,0)
    inverse=np.array([[1,0,0,camera_x],[0,0,-1,0],[0,1,0,0],[0,0,0,1]],'f4')
    shader['viewInverse'].write(inverse.T.tobytes())
    fbo.clear()
    gl.glUseProgram(shader.glo);gl.glBegin(7);gl.glNormal3f(*normal)
    for a,b in [(0,0),(256,0),(256,256),(0,256)]:
        gl.glTexCoord2f(a/256,b/256);gl.glVertex3f(a,height,b)
    gl.glEnd();gl.glUseProgram(0)
    result=np.frombuffer(target.read(),'f4').reshape(size,size,4).copy()
    error=ctx.error
    assert error == 'GL_NO_ERROR',error
    assert np.isfinite(result).all()
    return result

edge=draw(normal=(.8,.6,0))
expected=colour*(210/255)
assert np.max(abs(edge[:,:,:3]-expected)) < .0001,'base does not match terrain colour/normal'
assert np.all(edge[:,:,3]==1),'sand became transparent'
shifted=draw(normal=(.8,.6,0),camera_x=32)
assert np.max(abs(shifted[:,:-16]-edge[:,16:])) < .0001,'terrain projection slides with camera'
upper=draw(24,(.8,.6,0))
assert np.mean(upper[:,:,:3]) < np.mean(edge[:,:,:3])*.8,'dune lost raised-surface shading'
heights.write(np.full((17,17),8,'f4').tobytes())
assert np.max(abs(draw(8,(.8,.6,0))-edge)) < .0001,'blend uses sea level instead of terrain height'
sand.write(np.array([.9]*3,'f4').tobytes())
assert np.max(abs(draw(8,(.8,.6,0))-edge)) < .0001,'detail leaves a seam at ground contact'
assert np.mean(draw(32)[:,:,:3]) > np.mean(edge[:,:,:3]),'upper sand detail lost'
shader['shadowDensity'].value=1
dark=draw(8)
assert np.allclose(dark[:,:,:3],expected*.2,atol=.0001),'native shadow does not darken dunes'
shader['ambient'].value=(0,0,0);shader['diffuse'].value=(0,0,0)
assert np.max(draw(8)[:,:,:3])==0,'material emits light at night'
print('PASS GPU: shipping shaders, terrain colour/contact normal, camera stability, local terrain height, sand detail, opacity, shadows and dark night')
