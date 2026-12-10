"""Compile and draw the shipping border hologram in an offscreen GL context."""
from pathlib import Path
import re,ctypes
import moderngl,numpy as np
source=Path('luarules/gadgets/gfx_border_blockade.lua').read_text()
vertex=re.search(r'vertex=\[\[(.*?)\]\]',source,re.S).group(1)
fragment=re.search(r'fragment=\[\[(.*?)\]\]',source,re.S).group(1)
ctx=moderngl.create_standalone_context(backend='egl',require=330)
p=ctx.program(vertex_shader=vertex,fragment_shader=fragment)
t=ctx.texture((384,128),4,dtype='f4');f=ctx.framebuffer([t]);f.use();ctx.viewport=(0,0,384,128)
f.clear();p['effectTime'].value=1
lib=ctypes.CDLL('libGL.so.1')
lib.glUseProgram.argtypes=[ctypes.c_uint];lib.glBegin.argtypes=[ctypes.c_uint]
lib.glVertex3f.argtypes=[ctypes.c_float]*3;lib.glTexCoord2f.argtypes=[ctypes.c_float]*2
lib.glUseProgram(p.glo);lib.glBegin(7)
for x,y,u,v in [(-1,-1,0,0),(1,-1,192,0),(1,1,192,64),(-1,1,0,64)]:
 lib.glTexCoord2f(u,v);lib.glVertex3f(x,y,0)
lib.glEnd();lib.glUseProgram(0)
a=np.frombuffer(t.read(),'f4').reshape(128,384,4)
assert ctx.error=='GL_NO_ERROR' and np.isfinite(a).all()
assert .3<a[:,:,3].max()<.5,'warning must remain translucent'
assert a[0,:,3].max()<.02 and a[-1,:,3].max()<.02,'hologram edges must fade'
assert (a[64,:,0]>.9).sum()>100 and (a[64,:,0]<.02).sum()>100,'orange and black stripes missing'
print('PASS GPU: shipping border shader compiles; diagonal orange/black bands, translucency and height fades render correctly')
