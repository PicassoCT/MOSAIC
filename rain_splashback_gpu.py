"""Render the production texture splashbacks, with independent wet-surface and zoom checks."""
from world_rain_gpu import *

# Sample the actual rain noise, including its independent strength/phase channels.
noise = Image.open(root.parents[1]/'images/noisetextures/rgbnoise.png').convert('RGBA')
raw = C.create_string_buffer(noise.tobytes())
for slot in range(len(textures), 9):
    t = U()
    gen(1, C.byref(t))
    textures.append(t)
    active(0x84C0+slot)
    bind(0x0DE1, t.value)
    param(0x0DE1, 0x2801, 0x2601)
    param(0x0DE1, 0x2800, 0x2601)
upload(0x0DE1, 0, 0x8058, *noise.size, 0, 0x1908, 0x1401, raw)
splash = program(vert, prefix+'''
uniform float shift;
uniform float perspective;
uniform float showPuddles;
void main(){
    uv = gl_FragCoord.xy / viewPortSize;
    float depth = texture2D(mapDepthTex,uv).r;
    vec3 surface = GetWorldPosAtUV(uv,depth);
    vec3 scene = GetWorldPosAtUV(uv,texture2D(dephtCopyTex,uv).r);
    bool puddle;
    vertexNormal = GetGroundVertexNormal(uv,NormalIsOnGround,NormalIsOnUnit,puddle,NormalIsSky);
    float visible = rainSurfaceVisibility(surface,scene,depth,texture2D(dephtCopyTex,uv).r);
    // Flat patch with a 3-unit pixel footprint eliminates subpixel ripple relief.
    vec2 at = perspective>0.5 ? surface.xz : (gl_FragCoord.xy+vec2(shift,0))*3.0;
    GetGroundReflectionRipples(vec3(at.x,12,at.y));
    vec4 layer = composeRainEffects(vec3(0), vec4(0,0,0,1), NONE, NONE, runoffEnergy);
    vec3 energy = NormalIsSky ? vec3(0) : layer.rgb * layer.a * visible;
    gl_FragColor = showPuddles > 0.5 ? vec4(surfacePuddleMask(at))
                                     : vec4(energy, max(energy.r,max(energy.g,energy.b)));
}
''')
use(splash)
u2=fn(G,'glUniform2f',None,I,F,F)
um=fn(G,'glUniformMatrix4fv',None,I,I,U,P)
def sf(name,value): uf(loc(splash,name.encode()),value)
def sv(name,value): u3(loc(splash,name.encode()),*value)
def mat(name,rows):
    um(loc(splash,name.encode()),1,0,(F*16)(*[rows[r][c] for c in range(4) for r in range(4)]))
for slot,name in enumerate(['normaltex','normalunittex','mapDepthTex','modelDepthTex',
                            'dephtCopyTex','rainRadianceTex','rainOccupancyTex','screentex','noisetex']):
    ui(loc(splash,name.encode()),slot)
texture(0,up); texture(1,empty); texture(2,(.5,0,0,0)); texture(3,(1,0,0,0))
texture(4,(.5,0,0,0)); texture(5,(1,0,0,0)); texture(6,empty); texture(7,empty)
u2(loc(splash,b'viewPortSize'),64,64)
sf('clipZeroToOne',1)
mat('viewProjectionInv',[[8,0,0,128],[0,0,-100,50],[0,8,0,128],[0,0,0,1]])
sv('eyePos',(128,50,128)); sv('sunCol',(.1,.2,.4)); sv('skyCol',(.1,.25,.6))
sf('time',.2); sf('rainPercent',1); sf('terrainWetness',1)
def at_height(h):
    sf('rainAltitude',h)
    return render(splash)
def off():
    assert max(render(splash))==0

sf('showPuddles',1); mask=render(splash); sf('showPuddles',0)
assert min(mask)==0 and max(mask)==1
near = at_height(35)
far = at_height(1900)
assert near != far and near == at_height(225) and far == at_height(650)
for h,expected in [(35,near),(437.5,at_height(437.5)),(1900,far)]:
    assert 4 < sum(a>.01 for a in expected[3::4]) < 450
    # Outside deep puddles the wet film still gets 40% of the ripple signal.
    thin = max(v for v,m in zip(expected[3::4],mask[3::4]) if m==0)
    assert 0 < thin < max(expected), ('thin film lost splashes or overpowers deep puddles',h,thin)
    assert at_height(h)==expected
    sf('shift',1); shifted=render(splash); sf('shift',0)
    for y in range(64):
        row=y*64*4
        assert shifted[row:row+63*4]==expected[row+4:row+64*4], 'splash texture slid during pan'
    sf('time',.45); assert render(splash)!=expected; sf('time',.2)
mid = at_height(437.5)
assert max(abs(c-.5*(a+b)) for a,b,c in zip(near,far,mid)) < .005, 'zoom must crossfade fixed samples'
assert max(abs(c-.5*b) for b,c in zip(far,at_height(3900))) < .005
assert max(at_height(4600))==0
assert at_height(35)==near
sf('rainPercent',0); off(); sf('rainPercent',1)
sf('terrainWetness',0); off(); sf('terrainWetness',1)
texture(0,wall); off(); texture(0,empty); texture(2,(1,0,0,0)); off()
texture(0,up); texture(2,(.5,0,0,0))
texture(1,up); texture(3,(.4,0,0,0)); assert render(splash)==near
texture(1,empty); texture(3,(1,0,0,0))
texture(4,(.1,0,0,0)); off(); texture(4,(.5,0,0,0))
sv('sunCol',(0,0,0)); sv('skyCol',(0,0,0)); off()
sf('rainLightActive',1); sf('rainLightStrength',2); sf('rainLightIntensity',1)
u2(loc(splash,b'rainMapSize'),512,512); u2(loc(splash,b'rainLightHeight'),0,128)
lit=render(splash)
assert max(lit[::4])>0 and max(lit[1::4])==max(lit[2::4])==0
texture(6,(1,0,0,0)); off(); sf('rainLightActive',0)
print('PASS: animated near/far flashes, stable pan, zoom blend, orbital fade, dry/vertical/sky/hidden surfaces, roofs and coloured radiance')

# The midgame report freezes at t=15. Under linear filtering, interpolated
# start times used to make almost every impact fade out together at this phase.
# This fixture measures the added ground light, including the final wet blend.
wetness=.627485
sf('rainPercent',.635789); sf('terrainWetness',wetness)
sv('sunCol',(.15,.15,.15)); sv('skyCol',(.12,.12,.12))
for altitude in (88,515,1449,1887):
    sf('rainAltitude',altitude)
    energy=[]
    for i in range(24):
        sf('time',15+i/21.6)
        light=render(splash)[3::4]
        if i==0:
            assert sum(v>12/255 for v in light)>=3, ('faint report frame',altitude,max(light))
        energy.append(sum(light))
    assert min(energy)>.25*max(energy), ('synchronized dimming',altitude,min(energy),max(energy))
sf('terrainWetness',1); sf('rainPercent',1); sf('time',.2)
print('PASS: visible impacts at the report phase and no synchronized dimming over a full pulse cycle')
