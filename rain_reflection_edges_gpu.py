"""A depth step is not a reflecting wall; a continuous plane remains a valid hit."""
from world_rain_gpu import *
u2=fn(G,'glUniform2f',None,I,F,F)
um=fn(G,'glUniformMatrix4fv',None,I,I,U,P)
p=program(vert,prefix+'''
uniform float quality;
void main(){gl_FragColor=rayMarchForReflection(vec3(-40,0,-50),normalize(vec3(1,0,-0.1)),quality);}
''')
use(p)
def check_quality():
    for step in range(1,21):
        uf(loc(p,b'quality'),step/20)
        yield max(render(p)[3::4])
def mat(name,rows):
 um(loc(p,name),1,0,(F*16)(*[rows[r][c] for c in range(4) for r in range(4)]))
mat(b'viewProjection',[[.01,0,0,0],[0,.01,0,0],[0,0,-.01,0],[0,0,0,1]])
mat(b'viewProjectionInv',[[100,0,0,0],[0,100,0,0],[0,0,-100,0],[0,0,0,1]])
mat(b'viewMatrix',[[1,0,0,0],[0,1,0,0],[0,0,1,0],[0,0,0,1]])
uf(loc(p,b'clipZeroToOne'),0)
u2(loc(p,b'viewPortSize'),64,64)
ui(loc(p,b'dephtCopyTex'),2);ui(loc(p,b'screentex'),0)
texture(0,(1,.5,.2,1))
def depths(values):
 active(0x84C0+2);bind(0x0DE1,textures[2].value)
 data=[v for d in values for v in ((d/100+1)*.5,0,0,0)]
 upload(0x0DE1,0,0x8814,64,64,0,0x1908,0x1406,(F*len(data))(*data))
# The ray never touches either plane: its apparent crossing is a 4-unit jump.
depths([56 if x<32 else 52 for y in range(64) for x in range(64)])
assert max(check_quality())==0,'depth-edge false reflection accepted'
# The same ray really intersects an unbroken plane at depth 56.
depths([56]*4096)
assert min(check_quality())>.9,'valid planar reflection lost'
print('PASS: false depth-edge hit rejected; continuous plane still reflected')

# Quantized samples of a continuous tilted plane must not be confused with a
# silhouette step. This is the ordinary nearest-filtered depth-buffer case.
for slope in [.03,.06,-.03]:
 depths([56+slope*((x+.5)/64*200-100) for y in range(64) for x in range(64)])
 assert min(check_quality())>.5,('valid tilted reflection lost',slope)
print('PASS: continuous tilted planes survive depth quantization')

# Instrument actual depth reads on a long empty ray. The screen and light
# textures stay constant so that only the reflection budget can change.
sample='float depth = texture2D(dephtCopyTex, screenUV).r;'
assert prefix.count(sample)==1
counted=prefix.replace('bool reflectionDepthDelta(', 'float reads=0.0; float fourthDepth=0.0;\nbool reflectionDepthDelta(')
counted=counted.replace(sample,'reads += 1.0; if (reads==4.0) fourthDepth=-position.z/256.0; '+sample)
p=program(vert,counted+'''
uniform float footprint;
uniform float layerWeight;
void main(){
    vertexNormal=vec3(.5,1,.5);
    NormalIsWaterPuddle=true;
    float detail=reflectionDetail(footprint);
    vec4 r=getReflection(vec3(0,0,-50),vec3(.2,.1,.03),detail,layerWeight);
    gl_FragColor=vec4(reads/64.0,detail,r.r,fourthDepth);
}
''')
use(p)
mat(b'viewProjection',[[.0005,0,0,0],[0,.0005,0,0],[0,0,-.0005,0],[0,0,0,1]])
mat(b'viewProjectionInv',[[2000,0,0,0],[0,2000,0,0],[0,0,-2000,0],[0,0,0,1]])
mat(b'viewMatrix',[[1,0,0,0],[0,1,0,0],[0,0,1,0],[0,0,0,1]])
u3(loc(p,b'eyePos'),0,10,0)
ui(loc(p,b'dephtCopyTex'),2);ui(loc(p,b'noisetex'),1);ui(loc(p,b'screentex'),0)
texture(1,empty);texture(2,(1,0,0,0))
def probe(altitude,pixel=.1,weight=1):
    uf(loc(p,b'rainAltitude'),altitude)
    uf(loc(p,b'footprint'),pixel)
    uf(loc(p,b'layerWeight'),weight)
    count,detail,red,fourth=render(p)[:4]
    return round(count*64),detail,red,fourth
samples=[probe(h) for h in range(600,1701,50)]
counts=[s[0] for s in samples]
print('depth reads on empty ray at 600–1700',counts)
assert counts[0]==32 and counts[-1]==0 and max(counts[1:-1])<=32
assert counts==sorted(counts,reverse=True) and len(set(counts))>=10
# Moving existing samples can make a window edge flicker as detail fades.
assert samples[0][3] > 0 and all(s[3]==samples[0][3] for s in samples if s[0]>=4)
assert all(abs(red-.2*(1-detail))<.005 for _,detail,red,_ in samples)
assert probe(90,2.) == samples[-1] and probe(90,.1)==samples[0]
assert probe(90,weight=0)==(0,1,0,0)
assert probe(90,weight=.001)[0]==0
assert probe(1690)[0]==0
assert 0 < probe(90,weight=.006)[0] < 32
# An unbroken nearby surface must crossfade to local light without a pop,
# even as the last depth sample is removed or the trace gets coarser.
texture(2,((64/2000+1)*.5,0,0,0))
hits=[probe(h) for h in range(600,1701,25)]
for count,detail,red,_ in hits:
    assert abs(red-(detail+.2*(1-detail)))<.006, (count,detail,red)
assert hits[0][0]==10, 'near hit should use four probes and six refinements'
assert hits[-1][0]==0
print('PASS: stable reflection probes, decreasing work with zoom, footprint and layer weight, smooth hit fade')
