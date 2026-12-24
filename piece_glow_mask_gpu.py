"""Offscreen test of LUPS' GLSL mask for icons, lit panels and hot metal."""
import ctypes as C
from pathlib import Path
import re
import moderngl as gl
import numpy as np

source = Path("lups/ParticleClasses/UnitPieceLight.lua").read_text()
mask_src, blur_src = re.findall(r"fragment\s*=\s*\[\[(.*?)\]\]",source,re.S)
ctx = gl.create_standalone_context(backend="egl", require=330)
vertex = """#version 150 compatibility
void main() {
    gl_Position=gl_Vertex;
    gl_TexCoord[0]=gl_MultiTexCoord0;
    gl_FrontColor=gl_Color;
}"""
mask = ctx.program(vertex_shader=vertex, fragment_shader=mask_src)
blur = ctx.program(vertex_shader=vertex, fragment_shader=blur_src)
fbo = ctx.simple_framebuffer((8, 8), components=4, dtype='f4')
fbo.use()
api = C.CDLL("libGL.so.1")
api.glColor4f.argtypes = [C.c_float]*4
api.glUseProgram(mask.glo)
api.glColor4f(.25, .6, .9, .3)
for i, name in enumerate(("sceneDepth", "artwork", "shading")):
    mask[name].value = i
depth = ctx.texture((16,16), 1, dtype="f4")
ink = ctx.texture((1,1), 4, dtype="f4")
coverage = ctx.texture((1,1), 4, dtype="f4")

def sample(mode, team=0., opacity=1., scene=1.):
    mask["useArtwork"].value = mode
    depth.write(np.full((16,16),scene,dtype="f4").tobytes())
    ink.write(np.array([.8,.4,.1,team],dtype="f4").tobytes())
    coverage.write(np.array([0,0,0,opacity],dtype="f4").tobytes())
    depth.use(0)
    ink.use(1)
    coverage.use(2)
    fbo.clear()
    api.glRecti(-1,-1,1,1)
    assert ctx.error == "GL_NO_ERROR"
    return np.frombuffer(fbo.read(components=4, dtype="f4"), dtype="f4").reshape(-1,4)[36]

assert np.allclose(sample(2, 1), [.075, .18, .27, .85])
assert np.allclose(sample(2), [.24, .12, .03, .85])
assert np.allclose(sample(2, opacity=.5), [.12, .06, .015, .85])
assert not sample(2,opacity=0).any()
assert not sample(2,scene=.1).any()
assert np.allclose(sample(1), [.06, .072, .027, .85])
assert np.allclose(sample(0), [.075, .18, .27, 0])
print("PASS: GL icon team colour, cutouts, occlusion, artwork and additive heat masks")
