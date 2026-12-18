// Shared by the camera-local propagation, resolve and receiver shaders.
// Sorting and spatial filtering act on contributions, never on positions.
#define LIGHT_PAIRS 1
struct LightPair {
    vec4 first, second;
    vec3 rgb1, rgb2;
};
LightPair emptyLights()
{
    return LightPair(vec4(0),vec4(0),vec3(0),vec3(0));
}
float lightEnergy(vec3 rgb)
{
    return dot(rgb,vec3(0.2126,0.7152,0.0722));
}
void addLight(inout LightPair pair,vec4 lamp,vec3 rgb)
{
    if(lamp.w<=0.0 || lightEnergy(rgb)<=0.0)return;
    if(lamp==pair.first) {
        pair.rgb1+=rgb;
        return;
    }
    if(lamp==pair.second) {
        rgb+=pair.rgb2;
    } else if(lightEnergy(rgb)<=lightEnergy(pair.rgb2))return;
    if(lightEnergy(rgb)>lightEnergy(pair.rgb1)) {
        pair.second=pair.first;pair.rgb2=pair.rgb1;
        pair.first=lamp;pair.rgb1=rgb;
    } else {
        pair.second=lamp;pair.rgb2=rgb;
    }
}

// One RGBA32F texel carries two actual XZ positions, two heights and an
// RGB split. Each channel holds an exactly representable 24-bit integer.
// A lone emitter keeps its original XYZ. Negative W tags a packed pair.
vec3 pairGrid(vec2 origin,float span,vec2 world)
{
    // Allow rays to reach the final interval outside the local patch.
    float reach=min(world.x,world.y)*(170.0/1024.0);
    float stepSize=max(1.0,ceil((0.5*span+reach+32.0)/2047.0));
    return vec3(floor((origin+span*0.5)/stepSize)-2048.0,stepSize);
}
float packXZ(vec2 xz,vec3 grid)
{
    vec2 cell=clamp(floor(xz/grid.z+0.5)-grid.xy,vec2(0),vec2(4095));
    return dot(cell,vec2(1,4096));
}
vec4 unpackLamp(float code,float y,vec3 grid)
{
    vec2 xz=(vec2(mod(code,4096.0),floor(code/4096.0))+grid.xy)*grid.z;
    return vec4(xz.x,0.5*y,xz.y,1);
}
vec3 unpackRGB(float code)
{
    return vec3(mod(code,256.0),mod(floor(code/256.0),256.0),floor(code/65536.0));
}
vec4 packLights(LightPair pair,vec3 total,vec3 grid)
{
    if(pair.second.w<=0.0)return pair.first;
    vec2 heights=clamp(floor(vec2(pair.first.y,pair.second.y)*2.0+0.5),vec2(0),vec2(4095));
    vec3 share=clamp(pair.rgb2/max(total,vec3(1e-8)),vec3(0),vec3(1));
    float split=dot(floor(share*255.0+0.5),vec3(1,256,65536));
    return vec4(packXZ(pair.first.xz,grid),packXZ(pair.second.xz,grid),
                dot(heights,vec2(1,4096)),-1.0-split);
}
void addCascade(inout LightPair pair,vec4 record,vec3 rgb,vec3 grid)
{
    if(record.w>=0.0) {
        if(record.w>0.0)addLight(pair,record,rgb);
        return;
    }
    vec3 secondary=rgb*(unpackRGB(-1.0-record.w)/255.0);
    addLight(pair,unpackLamp(record.x,mod(record.z,4096.0),grid),rgb-secondary);
    addLight(pair,unpackLamp(record.y,floor(record.z/4096.0),grid),secondary);
}
#ifdef HEIGHT_AWARE
uniform sampler2D anchorTex;
uniform int anchorsActive;
LightPair contributions;
vec3 grid;
vec4 emitterAt(vec2 uv,vec4 emission,vec2 origin,vec2 span)
{
    vec2 xz=origin+uv*span;
    float height=emission.a*2048.0/max(lightEnergy(emission.rgb),1e-6);
    if(anchorsActive!=0 && all(greaterThanEqual(uv,vec2(0))) && all(lessThan(uv,vec2(1)))) {
        vec4 anchor=texture2D(anchorTex,uv);
        if(anchor.w>1e-6) {
            vec2 size=vec2(textureSize(anchorTex,0));
            vec2 center=(floor(uv*size)+0.5)/size;
            xz=origin+span*center+anchor.xz/anchor.w;
            height=anchor.y/anchor.w;
        }
    }
    // Use the same lattice for single hits and either slot of a mixed hit.
    return unpackLamp(packXZ(xz,grid),clamp(floor(2.0*height+0.5),0.0,4095.0),grid);
}
void addProbes(vec4 a,vec4 b,vec4 c,vec4 d,vec3 ca,vec3 cb,vec3 cc,vec3 cd,vec2 w)
{
    addCascade(contributions,a,ca*(0.25*(1.0-w.x)*(1.0-w.y)),grid);
    addCascade(contributions,b,cb*(0.25*w.x*(1.0-w.y)),grid);
    addCascade(contributions,c,cc*(0.25*(1.0-w.x)*w.y),grid);
    addCascade(contributions,d,cd*(0.25*w.x*w.y),grid);
}
#endif
