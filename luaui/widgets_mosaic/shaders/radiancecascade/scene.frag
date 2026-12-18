#version 150 compatibility
uniform sampler2D radianceTex;
uniform sampler2D occupancyTex;
uniform sampler2D mapDepthTex;
uniform sampler2D modelDepthTex;
uniform sampler2D mapNormalTex;
uniform sampler2D modelNormalTex;
uniform sampler2D mapDiffuseTex;
uniform sampler2D modelDiffuseTex;
uniform mat4 inverseProjection;
uniform mat4 inverseView;
uniform vec2 mapSize;
uniform vec2 heightRange;
uniform int clipZeroToOne;
uniform int deferred;
uniform float strength;
uniform float nightIntensity;
uniform float headlightIntensity;
uniform int smoothing;
uniform int localActive;
uniform sampler2D localRadianceTex;
uniform sampler2D localOccupancyTex;
uniform vec2 localOrigin;
uniform float localSpan;
uniform sampler2D headlightTex;
uniform sampler2D headlightLocalTex;
uniform int headlightActive;
uniform int headlightLocalActive;
uniform vec2 headlightOrigin;
uniform float headlightSpan;
uniform sampler2D windowTex;
uniform sampler2D windowGroundTex;
uniform float windowGain;
#ifdef MOBILE_SHADOWS_ENABLED
uniform sampler2D mobileSourceAtlas;
uniform int mobileCascadeSourceActive=0;
uniform int mobileDirectSourceActive=0;
// MOBILE_SHADOWS
// The two source fields share an atlas, but each discrete source is fetched
// without filtering: interpolating XYZ would invent lamps between real ones.
float mobileSourceVisibility(vec4 source,bool direct,vec3 world,vec3 normal,float receiverMask)
{
    if(source.w<=0.0)return 1.0;
    float owner=direct && source.w>=1.0 ? source.w-1.0 : -1.0;
    // Actual surface height and a small world-space bias, independent of the
    // much wider XZ occupancy lookup offset used to find a building's exterior.
    vec3 toward=source.xyz-world;
    float distance2=dot(toward,toward);
    float incidence=distance2>1e-8 ? max(0.0,dot(normal,toward*inversesqrt(distance2))) : 1.0;
    float response=mix(1.0,incidence,receiverMask);
    if(response<=0.0)return 0.0;
    return response*mobileVisibility(source.xyz,world+normal*0.35,owner);
}

#ifdef LIGHT_PAIRS
// One shared budget for local spill, live lamps and objective lights. Fold
// repeated taps before tracing. RGB belongs to its source, so a blocked red
// light never removes the blue contribution of a second lamp.
LightPair localLights;
LightPair shadowLights;
vec3 localGrid;
void collectCascade(ivec2 tap,vec3 color)
{
    vec4 record=texelFetch(mobileSourceAtlas,tap,0);
    addCascade(localLights,record,color,localGrid);
}
vec3 unpackDirect(float code)
{
    vec3 rgb=unpackRGB(code);
    return rgb/max(vec3(1),255.0-rgb);
}
void collectDirect(vec2 uv,vec3 gain)
{
    ivec2 size=textureSize(headlightLocalTex,0);
    vec2 pixel=uv*vec2(size)-0.5;
    ivec2 base=ivec2(floor(pixel));
    vec2 w=fract(pixel);
    for(int i=0;i<4;++i) {
        ivec2 offset=ivec2(i%2,i/2);
        ivec2 tap=clamp(base+offset,ivec2(0),size-ivec2(1));
        vec4 record=texelFetch(mobileSourceAtlas,tap+ivec2(size.x,0),0);
        float weight=(offset.x==0 ? 1.0-w.x : w.x)*(offset.y==0 ? 1.0-w.y : w.y);
        vec3 color=texelFetch(headlightLocalTex,tap,0).rgb*weight*gain;
        if(record.x<=-5376.0) {
            vec4 source=mobileData(int(-record.x));
            if(record.z>0.0) {
                // Both contributions underwent the same filtering. Normalize
                // per channel against the possibly saturated RGBA8 footprint.
                vec3 a=unpackDirect(record.y),b=unpackDirect(record.w);
                vec3 second=color*b/max(a+b,vec3(1e-6));
                addLight(shadowLights,mobileData(int(record.z)),second);
                color-=second;
            }
            addLight(shadowLights,source,color);
        } else {
            // Single-layer fallback retains the world-space record.
            addLight(shadowLights,record,color);
        }
    }
}
void mergeSpill(vec4 lamp,vec3 color)
{
    // Match a live lamp to its own lower-rate cascade spill. Prefer its
    // exact current position and owner over the quantized cascade anchor.
    if(lamp.w<=0.0)return;
    lamp.w=0.5;
    if(shadowLights.first.w>0.0 && distance(lamp.xyz,shadowLights.first.xyz)<1.5)
        lamp=shadowLights.first;
    else if(shadowLights.second.w>0.0 && distance(lamp.xyz,shadowLights.second.xyz)<1.5)
        lamp=shadowLights.second;
    addLight(shadowLights,lamp,color);
}
vec3 shadowLoss(vec4 source,vec3 color,vec3 world,vec3 normal,float receiverMask)
{
    // Objective cones already apply the receiver normal in objectiveLighting.
    float mask=source.w==0.25 ? 0.0 : receiverMask;
    return color*(1.0-mobileSourceVisibility(source,true,world,normal,mask));
}
vec3 applyMobileShadows(vec3 light,vec3 world,vec3 normal,float receiverMask)
{
    if(shadowLights.first.w<=0.0)return light;
    vec3 loss=shadowLoss(shadowLights.first,shadowLights.rgb1,world,normal,receiverMask);
    // Fade in the second ray above the cutoff to avoid a new moving seam.
    float share=lightEnergy(shadowLights.rgb2)/max(lightEnergy(light),1e-6);
    if(share>=0.20 && shadowLights.second.w>0.0)
        loss+=smoothstep(0.20,0.25,share)*shadowLoss(shadowLights.second,
            shadowLights.rgb2,world,normal,receiverMask);
    return max(light-loss,vec3(0));
}
#else
float mobileFieldVisibility(vec2 uv,bool direct,vec3 world,vec3 normal,float receiverMask)
{
    if(mobileShadowActive==0 || (direct ? mobileDirectSourceActive : mobileCascadeSourceActive)==0)
        return 1.0;
    if(any(lessThan(uv,vec2(0))) || any(greaterThanEqual(uv,vec2(1))))return 1.0;

    // Filter visibility across source boundaries like the light field. A
    // nearest-source decision on blended light stamps square holes onto roads.
    // Keep each ray's height and owner intact, including overlapping headlights.
    ivec2 size=textureSize(mobileSourceAtlas,0);size.x/=2;
    vec2 p=uv*vec2(size)-0.5;
    ivec2 base=ivec2(floor(p));
    vec2 w=fract(p);
    ivec2 lo=clamp(base,ivec2(0),size-ivec2(1));
    ivec2 hi=clamp(base+ivec2(1),ivec2(0),size-ivec2(1));
    if(direct){lo.x+=size.x;hi.x+=size.x;}
    vec4 a=texelFetch(mobileSourceAtlas,lo,0);
    vec4 b=texelFetch(mobileSourceAtlas,ivec2(hi.x,lo.y),0);
    vec4 c=texelFetch(mobileSourceAtlas,ivec2(lo.x,hi.y),0);
    vec4 d=texelFetch(mobileSourceAtlas,hi,0);
    // Fold duplicate lamp records before walking the caster grid.
    vec4 weights=vec4((1.0-w.x)*(1.0-w.y),w.x*(1.0-w.y),(1.0-w.x)*w.y,w.x*w.y);
    if(b==a){weights.x+=weights.y;weights.y=0.0;}
    if(c==a){weights.x+=weights.z;weights.z=0.0;}
    else if(c==b){weights.y+=weights.z;weights.z=0.0;}
    if(d==a){weights.x+=weights.w;weights.w=0.0;}
    else if(d==b){weights.y+=weights.w;weights.w=0.0;}
    else if(d==c){weights.z+=weights.w;weights.w=0.0;}
    float result=0.0;
    for(int i=0;i<4;++i) {
        if(weights.x>0.0)
            result+=weights.x*mobileSourceVisibility(a,direct,world,normal,receiverMask);
        if(dot(weights.yzw,vec3(1.0))<=0.0)break;
        a=b;b=c;c=d;
        weights=vec4(weights.yzw,0.0);
    }
    return result;
}
#endif
#else
// A failed optional shadow shader must not remove the existing scene lighting.
// These constants also remove both extra samplers from the fallback program.
float mobileVisibility(vec3 source,vec3 receiver,float ownerID) { return 1.0; }
float mobileReceiverMask(vec3 world) { return 0.0; }
float mobileFieldVisibility(vec2 uv,bool direct,vec3 world,vec3 normal,float receiverMask) { return 1.0; }
#endif
// Finite 3D cones for objective floodlights/searchlights. These share the scene
// depth and normals; no extra framebuffer, model shader or engine setting.
const int MAX_OBJECTIVE_LIGHTS=24;
uniform int objectiveLightCount=0;
uniform vec4 objectivePosRange[MAX_OBJECTIVE_LIGHTS];
uniform vec4 objectiveDirCos[MAX_OBJECTIVE_LIGHTS];
uniform vec4 objectiveColorGain[MAX_OBJECTIVE_LIGHTS];
float objectiveVisibility(vec3 lamp,vec3 world)
{
    float cell=max(mapSize.x,mapSize.y)/float(textureSize(occupancyTex,0).x);
    float endT=max(0.0,1.0-cell*1.5/max(length(world-lamp),1.0));
    for(int j=0;j<16;++j) {
        vec3 p=mix(lamp,world,endT*(float(j)+0.5)/16.0);
        // The coarse source cell may contain the tower below its roof lamp.
        // Start testing beyond that cell, and stop before the receiver's face.
        if(length(p-lamp)>cell*1.5 && p.y>=heightRange.x && p.y<heightRange.y &&
           all(greaterThanEqual(p.xz,vec2(0))) && all(lessThan(p.xz,mapSize)) &&
           texture2D(occupancyTex,p.xz/mapSize).r>0.5) return 0.0;
    }
    return 1.0;
}
vec3 objectiveLighting(vec3 world,vec3 normal)
{
    vec3 light=vec3(0);
    for(int i=0;i<MAX_OBJECTIVE_LIGHTS;++i) {
        if(i>=objectiveLightCount) break;
        vec3 delta=world-objectivePosRange[i].xyz;
        float distance2=dot(delta,delta),range=objectivePosRange[i].w;
        if(distance2>=range*range || distance2<0.000001) continue;
        float distance=sqrt(distance2);
        vec3 ray=delta/distance;
        float outer=objectiveDirCos[i].w;
        float cone=smoothstep(outer,mix(outer,1.0,0.4),dot(ray,objectiveDirCos[i].xyz));
        float incidence=max(0.0,dot(normal,-ray));
        if(cone*incidence<0.001) continue;
        float fade=1.0-smoothstep(range*0.65,range,distance);
        float energy=cone*incidence*fade/(1.0+12.0*distance*distance/(range*range));
        vec3 beam=objectiveColorGain[i].rgb*objectiveColorGain[i].a*energy*
            objectiveVisibility(objectivePosRange[i].xyz,world);
#ifdef LIGHT_PAIRS
        if(mobileShadowActive!=0)addLight(shadowLights,vec4(objectivePosRange[i].xyz,0.25),beam);
        light+=beam;
#else
        light+=beam*mobileVisibility(objectivePosRange[i].xyz,world+normal*0.35,-1.0);
#endif
    }
    return light;
}
vec3 filteredLight(sampler2D field,sampler2D occupancy,vec2 uv,bool gather)
{
    if(any(lessThan(uv,vec2(0))) || any(greaterThanEqual(uv,vec2(1)))) return vec3(0);
    if(texture2D(occupancy,uv).r>0.5) return vec3(0);
    ivec2 size=textureSize(field,0);
    if(smoothing==0) {
        vec3 sampleLight=max(texture2D(field,uv).rgb,vec3(0));
#ifdef LIGHT_PAIRS
        if(gather && lightEnergy(sampleLight)>0.0)collectCascade(ivec2(uv*vec2(size)),sampleLight);
#endif
        return sampleLight;
    }
    vec2 p=uv*vec2(size)-0.5, weight=fract(p);
    ivec2 base=ivec2(floor(p));
    vec3 sum=vec3(0);float total=0.0;
    for(int y=0;y<2;++y) for(int x=0;x<2;++x) {
        ivec2 tap=clamp(base+ivec2(x,y),ivec2(0),size-ivec2(1));
        vec2 target=(vec2(tap)+0.5)/vec2(size);
        bool visible=texture2D(occupancy,target).r<=0.5;
        float distance=length((target-uv)*vec2(textureSize(occupancy,0)));
        int steps=min(8,max(1,int(ceil(distance*2.0))));
        for(int i=0;i<8;++i) {
            if(i>=steps || !visible) break;
            visible=texture2D(occupancy,mix(uv,target,(float(i)+0.5)/float(steps))).r<=0.5;
        }
        if(visible) {
            float w=(x==0 ? 1.0-weight.x : weight.x)*(y==0 ? 1.0-weight.y : weight.y);
            vec3 color=max(texelFetch(field,tap,0).rgb,vec3(0))*w;
            sum+=color;total+=w;
#ifdef LIGHT_PAIRS
            if(gather && lightEnergy(color)>0.0)collectCascade(tap,color);
#endif
        }
    }
#ifdef LIGHT_PAIRS
    if(gather && total>0.00001) {
        localLights.rgb1/=total;
        localLights.rgb2/=total;
    }
#endif
    return total>0.00001 ? sum/total : vec3(0);
}
vec3 worldPosition(vec2 uv,float depth)
{
    float z=clipZeroToOne!=0 ? depth : depth*2.0-1.0;
    vec4 view=inverseProjection*vec4(uv*2.0-1.0,z,1.0);
    view/=view.w;
    return (inverseView*view).xyz;
}
void main()
{
    vec2 uv=gl_TexCoord[0].st;
    float depth=texture2D(mapDepthTex,uv).r;
    bool model=false;
    if(deferred!=0) {
        float modelDepth=texture2D(modelDepthTex,uv).r;
        model=modelDepth<depth;
        if(model) depth=modelDepth;
    }
    if(depth>=0.999999) discard; // sky/cleared buffer
    vec3 world=worldPosition(uv,depth);
    bool cascadeBand=world.y>=max(0.0,heightRange.x) && world.y<heightRange.y;
    if(!cascadeBand && windowGain<=0.0 && objectiveLightCount==0)discard;
    vec3 normal,albedo;
    if(deferred!=0) {
        vec3 encoded=model ? texture2D(modelNormalTex,uv).rgb : texture2D(mapNormalTex,uv).rgb;
        if(length(encoded)<0.2) discard;
        normal=normalize(encoded*2.0-1.0);
        albedo=model ? texture2D(modelDiffuseTex,uv).rgb : texture2D(mapDiffuseTex,uv).rgb;
    } else {
        // Depth-copy fallback: no material buffers or second colour copy.
        vec3 dx=dFdx(world),dy=dFdy(world);
        vec3 n=cross(dx,dy);
        if(dot(n,n)<1e-12) discard;
        normal=normalize(n);
        vec3 camera=(inverseView*vec4(0,0,0,1)).xyz;
        if(dot(normal,camera-world)<0.0) normal=-normal;
        albedo=vec3(0.5);
    }
    // Sample the exterior of a wall rather than its occupied column. Never
    // interpolate a bright sample from the opposite side of an occupied cell.
    vec2 cell=mapSize/vec2(textureSize(occupancyTex,0));
    float receiverMask=(model || deferred==0) ? mobileReceiverMask(world) : 0.0;
    // A vehicle is not an occupied building column. Keep its light lookup at
    // the actual depth-buffer surface, not a coarse texel away across the car.
    vec2 surfaceOffset=mix(cell*1.25,vec2(0.35),receiverMask);
    vec2 sampleUV=(world.xz+normal.xz*surfaceOffset)/mapSize;
    if(any(lessThan(world.xz,vec2(0))) || any(greaterThanEqual(world.xz,mapSize))) discard;
    if(any(lessThan(sampleUV,vec2(0))) || any(greaterThanEqual(sampleUV,vec2(1)))) discard;
#ifdef MOBILE_SHADOWS_ENABLED
    mobileSetTerrainReceiver(deferred!=0 && !model);
#endif
    bool gather=false;
#ifdef LIGHT_PAIRS
    localLights=emptyLights();
    shadowLights=emptyLights();
    gather=mobileShadowActive!=0 && mobileCascadeSourceActive!=0 && cascadeBand;
    localGrid=pairGrid(localOrigin,localSpan,mapSize);
    vec3 spillGain=vec3(0.0);
#endif
    vec3 light=filteredLight(radianceTex,occupancyTex,sampleUV,false);
    if(localActive!=0) {
        vec2 localCell=vec2(localSpan)/vec2(textureSize(localOccupancyTex,0));
        vec2 localUV=(world.xz+normal.xz*mix(localCell*1.25,vec2(0.35),receiverMask)-localOrigin)/localSpan;
        float edge=min(min(localUV.x,localUV.y),min(1.0-localUV.x,1.0-localUV.y));
        float blend=smoothstep(0.0,0.18,edge);
        if(blend>0.0) {
            vec3 detail=filteredLight(localRadianceTex,localOccupancyTex,localUV,gather);
#ifdef LIGHT_PAIRS
            spillGain=vec3(blend);
#else
            if(any(greaterThan(detail,vec3(0.00001))))
                detail*=mobileFieldVisibility(localUV,false,world,normal,receiverMask);
#endif
            light=mix(light,detail,blend);
        }
    }
    if(headlightActive!=0) {
        vec3 direct=vec3(0);
        // Cone emission has already been ray-clipped against building occupancy.
        if(texture2D(occupancyTex,sampleUV).r<=0.5)
            direct=max(texture2D(headlightTex,sampleUV).rgb,vec3(0));
        if(headlightLocalActive!=0) {
            vec2 hu=(world.xz+normal.xz*surfaceOffset-headlightOrigin)/headlightSpan;
            float edge=min(min(hu.x,hu.y),min(1.0-hu.x,1.0-hu.y));
            float blend=smoothstep(0.0,0.18,edge);
            if(blend>0.0 && texture2D(occupancyTex,sampleUV).r<=0.5) {
                vec3 localDirect=max(texture2D(headlightLocalTex,hu).rgb,vec3(0));
#ifdef LIGHT_PAIRS
                direct=mix(direct,localDirect,blend);
                // Attribute just the winning channels of max(spill,direct).
                // Never darken the global, unshadowed part of either blend.
                vec3 wins=step(light,direct*headlightIntensity);
                if(mobileShadowActive!=0 && mobileDirectSourceActive!=0 && cascadeBand &&
                   any(greaterThan(localDirect*wins,vec3(0.00001)))) {
                    collectDirect(hu,wins*(blend*headlightIntensity));
                }
#else
                if(any(greaterThan(localDirect,vec3(0.00001))))
                    localDirect*=mobileFieldVisibility(hu,true,world,normal,receiverMask);
                direct=mix(direct,localDirect,blend);
#endif
            }
        }
        // Slow vehicle emission is only 8% spill. Max, rather than addition,
        // preserves full direct intensity without counting it twice.
#ifdef LIGHT_PAIRS
        spillGain*=1.0-step(light,direct*headlightIntensity);
#endif
        light=max(light,direct*headlightIntensity);
    }
    if(!cascadeBand)light=vec3(0);
#ifdef LIGHT_PAIRS
    if(gather) {
        mergeSpill(localLights.first,localLights.rgb1*spillGain);
        mergeSpill(localLights.second,localLights.rgb2*spillGain);
    }
#endif
    light+=objectiveLighting(world,normal);
#ifdef LIGHT_PAIRS
    if(mobileShadowActive!=0)light=applyMobileShadows(light,world,normal,receiverMask);
#endif
    // Direct facade light joins only here. It is NEVER a cascade emission input
    // or a fog source, and must not be projected onto roofs above the ground.
    if(windowGain>0.0 && !model && normal.y>0.25 && world.y>=0.0){
        float ground=texture2D(windowGroundTex,world.xz/mapSize).r;
        float tolerance=max(4.0,2.0*max(abs(dFdx(world.y)),abs(dFdy(world.y))));
        if(abs(world.y-ground)<tolerance)
            // Completed window fields contain only nonnegative additive light.
            // Scaling replaces the old max(0) and uses the same atlas sample.
            light+=texture2D(windowTex,world.xz/mapSize).rgb*windowGain;
    }
    // Emission carries per-source intensity. Apply scene gain once,
    // after bounded artistic gain. Preview exposure does not enter this pass.
    vec3 added=(vec3(1)-exp(-light*strength))*clamp(nightIntensity,0.0,1.0)*clamp(albedo,0.0,1.0);
    gl_FragColor=vec4(added,0.0);
}
