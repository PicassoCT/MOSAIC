"""Regression for the ordinary RTS distances/angles missed by close-up tests.
Run python tests/rain_visibility_gpu.py (stdlib + Mesa EGL).
"""
from rain_splashback_gpu import *

# Test a 64-pixel crop of a larger perspective view at map-sized coordinates.
# Camera matrices and depth contain the same float precision as the game.
texture(0,up); texture(1,empty); texture(3,(1,0,0,0))
sf('perspective',1); sf('time',3); sf('rainPercent',1)
sv('sunCol',(.2,.2,.2)); sv('skyCol',(.1,.1,.1))
def scene(angle,distance,pixel_world,x=7492,z=1466):
    a=math.radians(angle)
    forward=(0,-math.sin(a),-math.cos(a)); right=(1,0,0)
    upward=(0,math.cos(a),-math.sin(a)); target=(x,0,z)
    eye=tuple(target[i]-distance*forward[i] for i in range(3))
    f=distance/(32*pixel_world)
    def dot(a,b): return sum(x*y for x,y in zip(a,b))
    mat('viewProjection',[
        [f*right[0],f*right[1],f*right[2],-f*dot(right,eye)],
        [f*upward[0],f*upward[1],f*upward[2],-f*dot(upward,eye)],
        [*forward,-dot(forward,eye)-1], [*forward,-dot(forward,eye)]])
    mat('viewProjectionInv',[[right[i]/f,upward[i]/f,-eye[i],eye[i]+forward[i]]
                              for i in range(3)]+[[0,0,-1,1]])
    sv('eyePos',eye); sf('rainAltitude',eye[1])
    depths=[]
    for y in range(64):
        for x in range(64):
            qx=((x+.5)/64*2-1)/f; qy=((y+.5)/64*2-1)/f
            dy=forward[1]+right[1]*qx+upward[1]*qy
            t=-eye[1]/dy
            depths.extend((1-1/t,0,0,0))
    for slot in [2,4]:
        active(0x84C0+slot); bind(0x0DE1,textures[slot].value)
        upload(0x0DE1,0,0x8814,64,64,0,0x1908,0x1406,(F*len(depths))(*depths))

# The old 3.5% threshold was source alpha. The new effect adds light to
# the wet surface, so measure the same share of its available illumination.
# This neutral fixture is below the water shader's 0.22 luminance floor.
surface_light=.22/(1+.22)
for angle in [30,45,60]:
    for distance,pixel_world in [(500,.3),(1000,.6),(1500,.9)]:
        # The ground now has a world-space puddle mask. Cover both wet and dry
        # areas around the original target instead of requiring spray everywhere.
        visible=0
        for dx in [-32,0,32]:
            for dz in [-32,0,32]:
                scene(angle,distance,pixel_world,7492+dx,1466+dz)
                pixels=render(splash)
                sf('rainPercent',0)
                without=render(splash)
                sf('rainPercent',1)
                count=sum(a-b>.035*surface_light for a,b in zip(pixels[3::4],without[3::4]))
                assert count<64*64*.15,('water veil',angle,distance,count)
                assert all(math.isfinite(v) for v in pixels)
                visible+=count
        assert visible>=9*3,('invisible RTS splashback',angle,distance,visible)
        print('splash pixels above 3.5% of available light in nine patches',angle,distance,visible)

scene(45,1000,.6)
sv('sunCol',(0,0,0))
for sky,dominant in [((.08,.16,.5),2),((.6,.25,.08),0)]:
    sv('skyCol',sky)
    pixels=render(splash)
    visible=[i for i in range(0,len(pixels),4) if pixels[i+3]>.035]
    assert visible
    assert all(pixels[i+dominant]>pixels[i+1] for i in visible),'skylight hue lost'
print('PASS: splash visibility at 30/45/60 degrees and 500/1000/1500 distance; blue/orange skylight without radiance')

# The actual terrain-water mask must retain wet and dry regions at RTS scale.
# Keep the probe above sea level; negative heights intentionally clip runoff.
runoff=program(vert,prefix+'''
uniform float testPixelWorld;
void main(){vec3 n=normalize(vec3(0.1,1,0));
float channel=terrainSurfaceWater(vec3(gl_FragCoord.x*testPixelWorld,20.0-0.1*gl_FragCoord.x*testPixelWorld,gl_FragCoord.y*testPixelWorld),n).x;
gl_FragColor=vec4(vec3(channel),1);}
''')
use(runoff)
uf(loc(runoff,b'terrainWetness'),.5)
for footprint in [.3,.6,.9]:
    uf(loc(runoff,b'testPixelWorld'),footprint)
    pixels=render(runoff)[::4]
    assert max(pixels)>.05 and min(pixels)==0,('runoff disappeared',footprint)
print('PASS: readable wet/dry terrain on a shallow incline at gameplay pixel footprints')
