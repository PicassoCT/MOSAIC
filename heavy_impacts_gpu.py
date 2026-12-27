"""Render production impact shaders, including packed PNG, through a real GL4 VAO."""
from pathlib import Path
import math
import moderngl as gl
import numpy as np
from PIL import Image

root = Path(__file__).resolve().parents[1]
src = root / 'luarules/gadgets/shaders'
ctx = gl.create_standalone_context(backend='egl', require=420)
program = ctx.program(vertex_shader=(src/'heavyBlast.vert').read_text(),
                      fragment_shader=(src/'heavyBlast.frag').read_text())
atlas = Image.open(root/'bitmaps/heavy_blast.png')
assert atlas.mode == 'RGBA' and atlas.width == atlas.height
texture = ctx.texture(atlas.size, 4, atlas.tobytes())
texture.build_mipmaps()
texture.use(0)
quad = [-1,-1, 1,-1, 1,1, -1,-1, 1,1, -1,1]
mesh = ctx.buffer(np.array(quad*(59+512), 'f4').tobytes())
events = ctx.buffer(np.array([0,0,0,0,108,156,3,1,0,0,0,0], 'f4').tobytes())
vao = ctx.vertex_array(program, [(mesh, '2f', 'corner'),
                       (events, '4f 4f 4f /i', 'site', 'params', 'terrain')])
fbo = ctx.simple_framebuffer((320,320), components=4, dtype='f4')
fbo.use()
program['sun'].value = (.5,.707,.5)
ctx.enable(gl.BLEND)
ctx.blend_func = gl.ONE,gl.ONE_MINUS_SRC_ALPHA

def draw(age, degrees, snow=False):
    angle = math.radians(degrees)
    c, s = math.cos(angle), math.sin(angle)
    inv = np.array([[1,0,0,0],[0,c,s,0],[0,-s,c,0],[0,0,0,1]],'f4')
    vp = np.diag([1/240,1/240,-1/800,1])@inv.T
    vp[1,3] = -.35*c
    program['vp'].write(vp.T.astype('f4').tobytes())
    program['viewInv'].write(inv.T.copy().tobytes())
    program['frame'].value = age
    fbo.clear()
    vao.render(vertices=512*6 if snow else 354,first=354 if snow else 0,instances=1)
    px = np.frombuffer(fbo.read(components=4,dtype='f4'), np.float32).reshape(320,320,4)
    assert np.isfinite(px).all()
    return px

for angle in (18, 54, 89):
    fire,smoke,end = [draw(age,angle) for age in (6,67,155.99)]
    assert fire[:,:,0].max()>1 and (fire[:,:,0]>.8).sum()>300
    assert (smoke[:,:,3]>.3).sum()>1000 and smoke[:,:,0].max()<.7
    assert end.max()<.01, 'blast did not fade out'
# A nearly vertical view must not displace the fireball down-screen.
v,u = np.where(draw(4,89)[:,:,0]>1)
assert abs(u.mean()-160)<10 and abs(v.mean()-160)<10
print('PASS GL4 blast atlas, fire, smoke, zoom angle, centering and fade on',ctx.info['GL_RENDERER'])

events.write(np.array([0,0,0,0,410,210,3,1,0,0,0,1380], 'f4').tobytes())
assert draw(100,45,True).max()==0 and draw(1380,45,True).max()==0
ash=draw(420,45,True)
assert ash[:,:,3].sum()>20 and np.array_equal(ash,draw(420,45,True))
assert np.abs(ash-draw(430,45,True)).sum()>20
assert draw(420,45).max()==0, 'lingering flash'
print('PASS nuclear fallout motion, pause, independent fade and expiration')
