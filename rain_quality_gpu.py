"""Compile the widget's real sources and render a wet patch at each quality."""
import subprocess
from world_rain_gpu import *

# Use the Lua assembler, including its decision to omit optional shader code.
loader = """
Spring={}
VFS={LoadFile=function(path)
    local f=assert(io.open(path,'rb'))
    local data=f:read('*a');f:close();return data
end}
local q=dofile('luaui/widgets_mosaic/include/rain_quality.lua')
io.write(assert(q.fragment(%d,'luaui/widgets_mosaic/shaders/')))
"""
mat4=fn(G,'glUniformMatrix4fv',None,I,I,U,P)
u2=fn(G,'glUniform2f',None,I,F,F)
texture(0,up);texture(1,empty);texture(2,(.99,0,0,0));texture(3,(1,0,0,0))
probe="""
void main(){
    uv=gl_FragCoord.xy/viewPortSize;
    vertexNormal=vec3(.5,1,.5);
    depthAtPixel=vec4(.99);
    vec4 drop=vec4(0.);
#if RAIN_QUALITY >= 3
    if(rainAltitude < SPRAY_RANGE.y) {
        vec3 surface=GetWorldPosAtUV(uv,depthAtPixel.r);
        vec3 ray=surface-eyePos;
        drop=drawAirborneSpray(surface, normalize(ray),length(ray));
    }
#endif
    gl_FragColor=vec4(reflectionDetail(.1),drop.a,reflectionDetail(5.),drop.r*drop.a);
}
"""
details=[]
for level in range(1,6):
    source=subprocess.check_output(['lua','-e',loader%level],text=True)
    assert ('vec4 drawAirborneSpray' in source)==(level>=3)
    program(vert,source)
    p=program(vert,source[:source.index('void main(void)')]+probe)
    def val(k,v):uf(loc(p,k),v)
    def matrix(k,rows):
        mat4(loc(p,k),1,0,(F*16)(*[rows[r][c] for c in range(4) for r in range(4)]))
    for k,i in [(b'normaltex',0),(b'normalunittex',1),(b'mapDepthTex',2),
                (b'modelDepthTex',3),(b'dephtCopyTex',2)]:
        ui(loc(p,k),i)
    u2(loc(p,b'viewPortSize'),64,64)
    u3(loc(p,b'eyePos'),0,100,0)
    u3(loc(p,b'sunCol'),.75,.65,.55)
    val(b'clipZeroToOne',1);val(b'rainPercent',1);val(b'rainAltitude',100)
    matrix(b'viewProjection',[[24,0,0,0],[0,0,24,0],[0,-1,0,99],[0,-1,0,100]])
    matrix(b'viewProjectionInv',[[1/24,0,0,0],[0,0,-100,99],[0,1/24,0,0],[0,0,-1,1]])
    samples=[]
    for i in range(12):
        val(b'time',i*.15)
        rgba=render(p)
        assert rgba[0]==float(level>1) and rgba[2]==0
        samples.append(sum(rgba[1::4]))
    assert (max(samples)>0)==(level>=3), (level,samples)
    if level>=3:
        assert len(set(samples))>1
        val(b'time',samples.index(max(samples))*.15)
        assert max(render(p)[3::4])>0, 'airborne spray is fully dark'
        texture(0,wall);assert max(render(p)[1::4])==0;texture(0,up)
        val(b'rainPercent',0);assert max(render(p)[1::4])==0;val(b'rainPercent',1)
        start,end={3:(160,320),4:(320,640),5:(520,960)}[level]
        val(b'rainAltitude',(start+end)/2)
        assert 0<sum(render(p)[1::4])<max(samples)
        val(b'rainAltitude',end);assert max(render(p)[1::4])==0
    val(b'rainAltitude',1450)
    details.append(render(p)[0])
    val(b'rainAltitude',2500);assert max(render(p)[0::4])==0
    print('tier',level,'peak spray',round(max(samples),3),'reflection detail at 1450',round(details[-1],3))
assert all(a<b for a,b in zip(details,details[1:]))
print('PASS: all production shaders, increasing reflection range, close 3D spray, dry and distant cutoffs')
