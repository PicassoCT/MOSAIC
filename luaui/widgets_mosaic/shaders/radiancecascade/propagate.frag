#version 150 compatibility

uniform sampler2D emissionTex;
uniform sampler2D occupancyTex;
uniform sampler2D parentTex;
#ifdef HEIGHT_AWARE
uniform sampler2D parentSourceTex;
// LIGHT_PAIR_HELPERS
#endif
uniform vec2 mapSize;
uniform int cascadeIndex;
uniform int hasParent;
uniform float baseInterval;

uniform int localField;
uniform vec2 domainOrigin;
uniform vec2 worldSize;
uniform sampler2D coarseEmissionTex;
uniform sampler2D coarseOccupancyTex;
#ifdef CACHE_VISIBILITY
// Four parent directions x four taps. Keep "not tested" distinct from
// "blocked": a dark parent or a local hit can become lit on the next solve.
uniform sampler2D visibilityTex;
uniform int visibilityValid;
uint knownPaths, openPaths;
#endif
bool insidePatch(vec2 uv) {
    return all(greaterThanEqual(uv,vec2(0))) && all(lessThan(uv,vec2(1)));
}
bool validPosition(vec2 uv) {
    if(localField==0) return insidePatch(uv);
    vec2 world=domainOrigin+uv*mapSize;
    return all(greaterThanEqual(world,vec2(0))) && all(lessThan(world,worldSize));
}
vec4 emissionAt(vec2 uv) {
    if(localField==0 || insidePatch(uv)) return texture2D(emissionTex,uv);
    return texture2D(coarseEmissionTex,(domainOrigin+uv*mapSize)/worldSize);
}
float occupancyAt(vec2 uv) {
    if(localField==0 || insidePatch(uv)) return texture2D(occupancyTex,uv).r;
    return texture2D(coarseOccupancyTex,(domainOrigin+uv*mapSize)/worldSize).r;
}

#if defined(HEIGHT_AWARE) && !defined(LIGHT_PAIRS)
float sourceWeight(vec3 color) { return dot(max(color,vec3(0.0)),vec3(0.2126,0.7152,0.0722)); }
void chooseSource(vec4 candidate,vec3 color,float weight,inout vec4 selected,inout float strongest)
{
    float energy=sourceWeight(color)*weight;
    if(candidate.w>0.0 && energy>strongest) { selected=candidate; strongest=energy; }
}
vec4 emissionSource(vec2 uv,vec4 emitted)
{
    vec2 position=domainOrigin+uv*mapSize;
    float height=emitted.a*2048.0/max(sourceWeight(emitted.rgb),0.000001);
    return vec4(position.x,height,position.y,1.0);
}
#endif


// Injected: BASE_PROBES, CASCADE_COUNT, MAX_TRACE_STEPS.
// Each cascade occupies the same texture area: quarter the probes, four times
// the angular samples. Direction tiles prevent filtering across directions.
// A parent probe starts its interval elsewhere. Test the connector from the
// child probe to that entry point before interpolating, otherwise bright parent
// probes on the other side of a wall leak through the coarse spatial grid.
bool clearParentPath(vec2 originUV, ivec2 probe, int probes, int direction, int directions)
{
    vec2 parentUV=(vec2(probe)+0.5)/float(probes);
    float angle=6.28318530718*(float(direction)+0.5)/float(directions);
    float entryDistance=baseInterval*(pow(4.0,float(cascadeIndex+1))-1.0)/3.0;
    vec2 entryUV=parentUV+vec2(cos(angle),sin(angle))*entryDistance/mapSize;
    vec2 delta=(entryUV-originUV)*mapSize;
    vec2 texelWorld=mapSize/vec2(textureSize(occupancyTex,0));
    int steps=min(MAX_TRACE_STEPS,max(1,int(ceil(length(delta)/(0.5*min(texelWorld.x,texelWorld.y))))));
    for(int i=0;i<MAX_TRACE_STEPS;++i) {
        if(i>=steps) break;
        vec2 uv=mix(originUV,entryUV,(float(i)+0.5)/float(steps));
        if(!validPosition(uv)) return false;
        if(occupancyAt(uv)>0.5) return false;
    }
    return true;
}

vec4 visibleParentTap(vec2 originUV, ivec2 probe, int probes, ivec2 tile, int direction,
                      int directions, int corner, out vec4 source)
{
    source=vec4(0.0);
    vec4 value=texelFetch(parentTex,tile*probes+probe,0);
    // Preserve the current transmittance for dark taps, even on a cache hit.
    if(max(value.r,max(value.g,value.b))<=0.0) return value;
#ifdef CACHE_VISIBILITY
    uint bit=1u << uint((direction & 3)*4+corner);
    if((knownPaths & bit)==0u) {
        knownPaths |= bit;
        if(clearParentPath(originUV,probe,probes,direction,directions)) openPaths |= bit;
    }
    if((openPaths & bit)==0u) return vec4(0.0);
#else
    if(!clearParentPath(originUV,probe,probes,direction,directions)) return vec4(0.0);
#endif
#ifdef HEIGHT_AWARE
    source=texelFetch(parentSourceTex,tile*probes+probe,0);
#endif
    return value;
}

vec4 fetchParent(vec2 worldUV, int direction, out vec4 source)
{
    source=vec4(0.0);
    int probes = BASE_PROBES >> (cascadeIndex + 1);
    int tiles = 2 << (cascadeIndex + 1);
    ivec2 tile = ivec2(direction % tiles, direction / tiles);
    vec2 p = worldUV * float(probes) - 0.5;
    ivec2 b = ivec2(floor(p));
    vec2 w = fract(p);
    ivec2 a = clamp(b, ivec2(0), ivec2(probes - 1));
    ivec2 c = clamp(b + ivec2(1), ivec2(0), ivec2(probes - 1));
    vec4 s00,s10,s01,s11;
    vec4 q00 = visibleParentTap(worldUV,a,probes,tile,direction,tiles*tiles,0,s00);
    vec4 q10 = visibleParentTap(worldUV,ivec2(c.x,a.y),probes,tile,direction,tiles*tiles,1,s10);
    vec4 q01 = visibleParentTap(worldUV,ivec2(a.x,c.y),probes,tile,direction,tiles*tiles,2,s01);
    vec4 q11 = visibleParentTap(worldUV,c,probes,tile,direction,tiles*tiles,3,s11);
#ifdef LIGHT_PAIRS
    addProbes(s00,s10,s01,s11,q00.rgb,q10.rgb,q01.rgb,q11.rgb,w);
#elif defined(HEIGHT_AWARE)
    // Preserve a real contributing hit. Interpolating positions could invent
    // a light halfway between two differently coloured, differently high lamps.
    float strongest=0.0;
    chooseSource(s00,q00.rgb,(1.0-w.x)*(1.0-w.y),source,strongest);
    chooseSource(s10,q10.rgb,w.x*(1.0-w.y),source,strongest);
    chooseSource(s01,q01.rgb,(1.0-w.x)*w.y,source,strongest);
    chooseSource(s11,q11.rgb,w.x*w.y,source,strongest);
#endif
    return mix(mix(q00,q10,w.x),mix(q01,q11,w.x),w.y);
}

void main()
{
#ifdef LIGHT_PAIRS
    grid=pairGrid(domainOrigin,mapSize.x,worldSize);
    contributions=emptyLights();
#endif
    int probes = BASE_PROBES >> cascadeIndex;
    int tiles = 2 << cascadeIndex;
    ivec2 pixel = ivec2(gl_FragCoord.xy);
#ifdef CACHE_VISIBILITY
    uvec4 flags=visibilityValid!=0 ? uvec4(texelFetch(visibilityTex,pixel,0)) : uvec4(0);
    knownPaths=flags.x | (flags.y<<8u);
    openPaths=flags.z | (flags.w<<8u);
#endif
    ivec2 probe = pixel % probes;
    ivec2 tile = pixel / probes;
    int direction = tile.x + tile.y * tiles;
    int directions = tiles * tiles;
    vec2 originUV = (vec2(probe) + 0.5) / float(probes);
    float angle = 6.28318530718 * (float(direction) + 0.5) / float(directions);
    vec2 ray = vec2(cos(angle),sin(angle));
    float interval = baseInterval * pow(4.0,float(cascadeIndex));
    float start = baseInterval * (pow(4.0,float(cascadeIndex))-1.0) / 3.0;
    vec2 texelWorld = mapSize / vec2(textureSize(emissionTex,0));
    // Half an emission texel per step, bounded by the injected loop limit.
    int steps = min(MAX_TRACE_STEPS, max(1,int(ceil(interval / (0.5 * min(texelWorld.x,texelWorld.y))))));
    vec4 result = vec4(0.0,0.0,0.0,1.0); // RGB radiance, A transmittance
    vec4 representative=vec4(0.0);
    for (int i=0; i<MAX_TRACE_STEPS; ++i) {
        if (i>=steps) break;
        float distance = start + (float(i)+0.5) * interval / float(steps);
        vec2 uv = originUV + ray * distance / mapSize;
        if (!validPosition(uv)) {
            result.a=0.0; // no clamped edge emission and no out-of-map parent
            break;
        }
        vec4 sampleEmission=emissionAt(uv);
        vec3 emitted = sampleEmission.rgb;
        // An emitting surface may occupy the same cell as its host building.
        if (max(emitted.r,max(emitted.g,emitted.b)) > 0.001) {
            result=vec4(emitted,0.0);
#ifdef LIGHT_PAIRS
            representative=emitterAt(uv,sampleEmission,domainOrigin,mapSize);
#elif defined(HEIGHT_AWARE)
            representative=emissionSource(uv,sampleEmission);
#endif
            break;
        }
        if (occupancyAt(uv) > 0.5) {
            result.a=0.0;
            break;
        }
    }
    if (result.a > 0.0 && hasParent != 0) {
        vec4 farInterval=vec4(0.0);
        float strongest=0.0;
        for (int child=0; child<4; ++child) {
            vec4 candidate;
            vec4 value=fetchParent(originUV,direction*4+child,candidate);
            farInterval += value * 0.25;
#if defined(HEIGHT_AWARE) && !defined(LIGHT_PAIRS)
            chooseSource(candidate,value.rgb,0.25,representative,strongest);
#endif
        }
        result.rgb += result.a * farInterval.rgb;
        result.a *= farInterval.a;
#ifdef LIGHT_PAIRS
        representative=packLights(contributions,result.rgb,grid);
#endif
    }
#ifdef HEIGHT_AWARE
    // Keep the radiance carrier unshadowed by mobile geometry. Visibility is
    // evaluated at the actual receiver height; a ground shadow must not remove
    // light from a roof or bridge above a car.
    gl_FragData[0]=result;
    gl_FragData[1]=representative;
#ifdef CACHE_VISIBILITY
    // Store exact bytes in a float attachment, independent of colour dithering.
    gl_FragData[2]=vec4(knownPaths & 255u,knownPaths >> 8u,openPaths & 255u,openPaths >> 8u);
#endif
#else
    gl_FragColor=result;
#endif
}
