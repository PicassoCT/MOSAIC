"""Real GLSL compatibility test. Run through the external test workspace."""
from pathlib import Path
import ctypes as C
import sys
import moderngl
import numpy as np

ctx = moderngl.create_standalone_context(backend="egl", require=330)
def program(prefix):
    return ctx.program(vertex_shader=Path(prefix+'.vert').read_text(),
                       fragment_shader=Path(prefix+'.frag').read_text())
fuel=program("luaui/widgets_mosaic/shaders/fuel_fire")
paint=program("luarules/gadgets/shaders/smokeRibbon")
gl=C.CDLL('libGL.so.1')
gl.glVertex3f.argtypes=[C.c_float]*3
gl.glColor3f.argtypes=[C.c_float]*3
gl.glRotatef.argtypes=[C.c_float]*4
gl.glTranslatef.argtypes=[C.c_float]*3
gl.glOrtho.argtypes=[C.c_double]*6
w,h=512,384
tex=ctx.texture((w,h),4,dtype='f4')
depth=ctx.depth_texture((w,h))
fb=ctx.framebuffer([tex],depth)
fb.use()
gl.glMatrixMode(0x1701)
gl.glLoadIdentity()
gl.glOrtho(-92,92,-69,69,1,700)
gl.glMatrixMode(0x1700)
gl.glLoadIdentity()
gl.glTranslatef(0,-12,-300)
gl.glRotatef(33,1,0,0)
gl.glRotatef(-16,0,1,0)
def quad(vertices):
    gl.glBegin(7)
    for v in vertices: gl.glVertex3f(*v)
    gl.glEnd()
def ground():
    gl.glColor3f(.041,.032,.026)
    quad([(x,.10*x,z) for x,z in [(-240,-240),(-240,240),(240,240),(240,-240)]])
def geometry():
    gl.glColor3f(.052,.046,.039)
    quad([(-115,-14,-13),(115,-14,-13),(115,76,-13),(-115,76,-13)])
    gl.glColor3f(.085,.075,.065)
    quad([(-60,-14,57),(-44,-14,57),(-44,76,57),(-60,76,57)])
def scene():
    gl.glUseProgram(0)
    ctx.disable(moderngl.BLEND)
    ctx.enable(moderngl.DEPTH_TEST)
    fb.depth_mask=True
    fb.clear()
    ground()
    geometry()
    fb.depth_mask=False
def pixels():
    assert ctx.error=='GL_NO_ERROR'
    return np.frombuffer(tex.read(),np.float32).reshape(h,w,4)[::-1,:,:3].copy()

# Copy only in the fixture. The game samples Recoil's two existing depth buffers.
for i,draw in enumerate((ground,geometry)):
    fb.clear()
    ctx.enable(moderngl.DEPTH_TEST)
    draw()
    data=ctx.texture((w,h),1,depth.read(),dtype='f4')
    data.use(i)
    if i==0: terrain=data
    else: models=data
def uniforms(p,**values):
    for k,v in values.items(): p[k].value=v
uniforms(fuel,mapDepth=0,modelDepth=1,fire=(0,0,0,50),slope=(5,0),viewport=(0,0,0))
def surface(detail,t=1.5,unit=False):
    ctx.enable(moderngl.BLEND)
    ctx.blend_func=moderngl.ONE,moderngl.ONE
    gl.glUseProgram(fuel.glo)
    fuel['clockTime'].value=t
    if detail>0 and not unit:
        fuel['style'].value=(11,detail,1,0)
        quad([(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1)])
    if detail<1:
        fuel['style'].value=(11,0,1-detail,int(unit))
        for i in (range(1,5) if unit else range(8)):
            quad([(-1,-1,i),(1,-1,i),(1,1,i),(-1,1,i)])
def strips(detail,t=1.5):
    if detail==0: return
    ctx.enable(moderngl.BLEND)
    ctx.blend_func=moderngl.ONE,moderngl.ONE_MINUS_SRC_ALPHA
    gl.glUseProgram(paint.glo)
    uniforms(paint,seed=11,direction=(0,1,0),cameraPosition=(69,172,239),
             strandCount=3,strandOpacity=detail*1.6/3,ambient=(.4,.4,.4),
             emission=(3.5,.35),directionalDrift=(1,0,2),sourceGlow=(1,.3,.03,.5),
             colorStart=(1,.84,.42,.95),colorEnd=(.8,.1,.015,0))
    for k in range(3):
        paint['spillPath'+str(k)].value=tuple(4.55*np.cos(11+k*2*np.pi/3)*np.arange(1,5)/4)
    for mode in [3,-1]:
        uniforms(paint,origin=(0,1.2 if mode==3 else 0,0),landingMode=mode,
                 effectTime=t*(2.7 if mode==3 else 2.2),plumeLength=70 if mode==3 else 62.5,
                 plumeWidth=16 if mode==3 else 23.5,curl=.45 if mode==3 else .33)
        for strand in range(3):
            gl.glBegin(5)
            for i in range(49):
                for side in (-1,1): gl.glVertex3f(i/48,side,strand)
            gl.glEnd()
scene()
base=pixels()
surface(1)
projected=pixels()-base
assert np.isfinite(projected).all() and (projected[:,:,0]>.05).sum()>4000
assert np.abs(projected[base[:,:,0]>.08]).max()<.0001,'burn leaked onto foreground wall'
assert projected[base[:,:,0]==np.float32(.052),0].max()>.25,'no flame on adjacent wall'
assert np.abs(projected[:,0,:]).max()<.0001 and np.abs(projected[:,-1,:]).max()<.0001
if 'GL_ARB_clip_control' in ctx.extensions:
    # Preserve the stored depth while remapping clip Z from [-1,1] to [0,1].
    gl.glClipControl(0x8CA1,0x935F)
    gl.glMatrixMode(0x1701)
    gl.glPushMatrix()
    gl.glLoadIdentity()
    gl.glTranslatef(0,0,.5)
    gl.glScalef.argtypes=[C.c_float]*3
    gl.glScalef(1,1,.5)
    gl.glOrtho(-92,92,-69,69,1,700)
    gl.glMatrixMode(0x1700)
    fuel['viewport'].value=(0,0,1)
    scene()
    surface(1)
    assert np.abs(pixels()-base-projected).max()<.002, 'clip range changed fuel contact'
    fuel['viewport'].value=(0,0,0)
    gl.glMatrixMode(0x1701)
    gl.glPopMatrix()
    gl.glMatrixMode(0x1700)
    gl.glClipControl(0x8CA1,0x935E)
    print('PASS: identical contact with zero-to-one clip control')
scene()
surface(0)
distant=pixels()-base
scene()
surface(.5)
mid=pixels()-base
assert np.max(np.abs(mid-.5*(projected+distant)))<.001,'zoom discontinuity'
assert (distant[:,:,0]>.1).sum()>2500,'discs vanished'
scene()
surface(0,1.9)
assert np.max(np.abs(distant-(pixels()-base)))>.2,'no animation'
scene()
surface(0,unit=True)
assert np.max(pixels()-base)>.1,'unit glow missing'
print('PASS: sloped map, wall contact, foreground occlusion, animated discs, crossfade and burn glow')
if '--preview' in sys.argv:
    from PIL import Image
    frames=[]
    for d in [1,.5,0]:
        scene()
        surface(d)
        strips(d)
        frames.append(pixels())
    rgb=np.concatenate(frames,axis=1)
    Image.fromarray((np.clip(rgb,0,1)**.65*255).astype('uint8')).save(sys.argv[-1])
