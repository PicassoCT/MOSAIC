// Decoded world normal: Y is up. Smooth masks keep terrain and unit roofs
// consistent without a material-dependent alpha flag or binary slope cutoff.
vec2 surfaceWaterWeights(float upwardness) {
    float wet = smoothstep(0.05, 0.65, upwardness);
    // Begin runoff on shallow roof/road inclines, keep truly flat roofs puddled.
    float puddle = smoothstep(0.975, 0.9995, upwardness);
    return vec2(wet,puddle);
}

// Fixed world charts avoid position*dNormal phase distortion on curved roofs.
// Height always increases uphill, so downward animation works for every azimuth.
// Choose the less foreshortened vertical projection; chart boundaries can seam.
vec3 runoffChartAcross(vec3 normal) {
    return abs(normal.x)>abs(normal.z) ? vec3(0,0,normal.x>=0.0 ? -1.0 : 1.0)
                                    : vec3(normal.z>=0.0 ? 1.0 : -1.0,0,0);
}
vec2 runoffChart(vec3 p, vec3 across) {
    return vec2(dot(p,across),-p.y*1.41421356);
}
float surfaceWetNoise(vec2 p);
vec4 roofWaterBeads(vec3 p, vec3 normal, bool building);
// Stable handover to the engine's shore waves. Heights are engine units above
// the same y=0 sea plane used by the existing terrain/submerged-surface masks.
// Keep the inner surf band clear; restore land water gently further uphill.
const float TERRAIN_SHORE_CLEAR_HEIGHT=2.0;
const float TERRAIN_SHORE_FULL_HEIGHT=8.0;
float terrainShoreFade(float height) {
    return smoothstep(TERRAIN_SHORE_CLEAR_HEIGHT,TERRAIN_SHORE_FULL_HEIGHT,height);
}
// RG = signed XZ direction, B = discharge factor, A = retained water depth.
// The solver and the consumer use the same cell centres on rectangular maps.
vec4 terrainFlowAt(vec3 p) {
    vec2 uv=p.xz*flowMapScale;
    if(flowMapScale.x<=0.0 || any(lessThan(uv,vec2(0))) || any(greaterThan(uv,vec2(1))))
        return vec4(0);
    return textureLod(terrainFlowTex,uv,0.0);
}

struct TerrainDrainage {
    vec2 along;
    vec2 flow;
    float weight;
    float wetness;
    float pool;
    vec2 surface;
};

TerrainDrainage terrainDrainage(vec3 p,vec3 n,bool ground) {
    TerrainDrainage d;
    vec2 heading=n.xz;
    d.along=vec2(0);
    d.flow=vec2(0);
    d.wetness=clamp(terrainWetness,0.0,1.0);
    d.pool=0.0;
    d.surface=surfaceWaterWeights(n.y);
    if(ground && flowMapScale.x>0.0) {
        vec4 field=terrainFlowAt(p);
        // Keep local relief authoritative where a coarse cell spans a ridge.
        // On shallow ground the catchment supplies the missing direction.
        float agreement=smoothstep(-0.12,0.0,dot(n.xz,field.rg));
        float strength=field.b*agreement;
        d.flow=field.rg*strength;
        heading+=d.flow;
        d.along=sign(heading)*0.75;
        // Thin runoff stays narrow. Only a supplied stream fills a whole bed.
        d.wetness*=0.30+0.70*smoothstep(0.0,0.82,strength);
        // A level field saturates below 0.60. Above that, draw a connected
        // waterline rather than breaking the basin up with puddle noise.
        // Small irregularities only perturb the shoreline, never its centre.
        if(field.a>0.72) {
            float depth=field.a;
            if(depth<0.92) depth-=0.035*surfaceWetNoise(p.xz/12.0);
            d.pool=smoothstep(0.72,0.88,depth)*smoothstep(0.93,0.995,n.y);
        }
        float running=smoothstep(0.12,0.60,length(d.flow));
        // Tributaries disappear under standing water at the bank.
        d.surface.y=mix(d.surface.y*(1.0-0.85*running),1.0,d.pool);
    }
    d.weight=smoothstep(0.2,0.8,heading.y*heading.y/max(dot(heading,heading),0.00001));
    return d;
}

// Fixed signed projections keep seeded banks stationary. Blend their results,
// never rotate world coordinates by a time-varying per-pixel angle. A projection
// has zero weight as its heading crosses zero and its sign changes.
vec2 terrainAlong(vec3 p,TerrainDrainage d) {
    return d.along*p.xz-p.y*1.41421356;
}

// Advect a broken line of glints along the full flow vector in flooded
// channels. Crossfading two short cycles bounds distortion on winding reaches.
float terrainFloodGlints(vec2 xz,TerrainDrainage d,float pixel) {
    float churn=d.pool*smoothstep(0.32,0.90,length(d.flow))
        *(1.0-smoothstep(2.0,6.0,pixel));
    if(churn<=0.0) return 0.0;
    vec2 phase=fract(terrainFlowTime*0.25+vec2(0,0.5));
    vec2 uv=xz*0.29;
    vec2 shift=4.5*d.flow;
    float a=surfaceWetNoise(uv-phase.x*shift);
    float b=surfaceWetNoise(uv-phase.y*shift+vec2(17,91));
    float foam=mix(b,a,1.0-abs(2.0*phase.x-1.0));
    return churn*smoothstep(0.57,0.88,foam);
}

// World-cell seeds replace the four-tile repeated bank image. Neighbouring
// rows evaluate the same shared port; branches have zero offset/tangent at joins.
float terrainSeed(vec2 id) {
    vec3 q=fract(vec3(id.xyx)*vec3(0.1031,0.1030,0.0973));
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float terrainPort(vec2 edge) { return 0.30+0.40*terrainSeed(edge); }
float terrainPortCount(vec2 edge) { return 1.0+floor(terrainSeed(edge+vec2(109,61))*2.999); }
float terrainTributaryPort(vec2 edge,float i,float count) {
    return (i+0.25+0.5*terrainSeed(edge+vec2(i*17.0,151)))/count;
}
vec3 terrainPathInfo(vec2 at, out vec4 traits) {
    vec2 cell=floor(at), f=fract(at);
    float seed=terrainSeed(cell+vec2(73,19));
    float t=f.y*f.y*(3.0-2.0*f.y);
    float centre=mix(terrainPort(cell),terrainPort(cell+vec2(0,1)),t);
    float bend=sin(3.14159265*f.y);
    centre+=0.075*sin(6.2831853*f.y+seed*6.2831853)*bend*bend;
    float start=0.08+0.22*seed;
    float stop=0.68+0.25*terrainSeed(cell+vec2(17,91));
    float u=clamp((f.y-start)/(stop-start),0.0,1.0);
    float envelope=sin(3.14159265*u); envelope*=envelope;
    float span=(0.06+0.17*terrainSeed(cell+vec2(39,27)))*envelope;
    // Some cells meander without a fork; others split asymmetrically then rejoin.
    span*=step(0.24,seed);
    float skew=0.5+terrainSeed(cell+vec2(11,57));
    float distance=min(abs(f.x-centre-span*skew),abs(f.x-centre+span*(2.0-skew)));
    // One to three incoming and outgoing tributaries share edge IDs with the
    // adjacent cells. They gather into the fork, then fan out to the next row.
    if(f.y<start || f.y>stop) {
        distance=2.0;
        bool incoming=f.y<start;
        vec2 edge=cell+vec2(0,incoming ? 0.0 : 1.0);
        float count=terrainPortCount(edge);
        float gather=incoming ? smoothstep(0.0,start,f.y) : 1.0-smoothstep(stop,1.0,f.y);
        for(int i=0;i<3;i++) {
            if(float(i)<count) {
                float port=terrainTributaryPort(edge,float(i),count);
                float x=mix(port,centre,gather);
                distance=min(distance,abs(f.x-x));
            }
        }
    }
    float width=mix(0.7+0.6*terrainSeed(cell+vec2(0,301)),
                    0.7+0.6*terrainSeed(cell+vec2(0,302)),t);
    float phase=at.y+0.055*sin(6.2831853*f.y)*bend*bend*(seed-0.5);
    // Relative discharge: incoming tributaries share flow while separated,
    // then concentrate it in the common throat. This is an art proxy, not CFD.
    float incomingCount=terrainPortCount(cell);
    float outgoingCount=terrainPortCount(cell+vec2(0,1));
    float forkCount=mix(1.0,2.0,smoothstep(0.01,0.08,span));
    float branches=mix(incomingCount,forkCount,smoothstep(0.0,start,f.y));
    branches=mix(branches,outgoingCount,smoothstep(stop,1.0,f.y));
    float joinIn=exp(-pow((f.y-start)/0.075,2.0))*step(1.5,incomingCount);
    float joinFork=exp(-pow((f.y-stop)/0.075,2.0))*step(0.24,seed);
    traits=vec4(incomingCount/max(branches,1.0),max(joinIn,joinFork),width,branches);
    return vec3(distance/width,phase,centre);
}
vec3 terrainPath(vec2 at) { vec4 traits; return terrainPathInfo(at,traits); }
vec2 terrainFlowChart(vec2 at) {
    // Original 32-unit channel scale; randomization must not increase density.
    vec2 chart=at/32.0;
    // Smooth global warp breaks straight strip alignment without independent
    // tile rotations or offsets (which would disconnect their borders).
    chart.x+=0.24*sin(chart.y*1.13)+0.13*sin(chart.y*0.37+chart.x*0.81);
    chart.y+=0.18*sin(chart.x*1.71);
    return chart;
}
// Derivative-free core is shared by coverage and same-surface relief queries.
vec4 terrainChannelCore(vec2 at,float pixel,float wetness,out vec4 traits) {
    vec3 path=terrainPathInfo(terrainFlowChart(at),traits);
    float radius=mix(0.009,0.19,pow(wetness,1.65));
    float depth=max(1.0-path.x/max(radius,0.001),0.0);
    depth=depth*depth*wetness;
    float phase=path.y*50.2654825;
    float resolved=1.0-smoothstep(1.0,4.0,pixel);
    return vec4(path.x,depth,vec2(cos(phase),sin(phase))*resolved);
}
vec4 terrainChannelFrameInfo(vec2 at,float pixel,float wetness,out vec4 traits) {
    vec4 channel=terrainChannelCore(at,pixel,wetness,traits);
    float radius=mix(0.009,0.19,pow(wetness,1.65));
    float aa=max(fwidth(channel.x)*0.6,0.001);
    channel.x=(1.0-smoothstep(radius-aa,radius+aa,channel.x))
        *smoothstep(0.0,0.025,wetness);
    return channel;
}
vec4 terrainChannelFrame(vec2 at, float pixel) {
    vec4 traits; return terrainChannelFrameInfo(at,pixel,clamp(terrainWetness,0.0,1.0),traits);
}
// x: sparse waves, y: aeration. Small divided flow mainly carries glints.
vec2 terrainFlowRegime(vec4 traits,float wetness) {
    float pressure=traits.x/max(traits.z,0.3);
    float foam=smoothstep(0.45,1.0,wetness)
        *clamp(smoothstep(1.15,2.5,pressure)+traits.y*0.75,0.0,1.0);
    float waves=smoothstep(0.8,1.5,traits.x)*(1.0-foam);
    return vec2(waves,foam);
}
// A confluence alone does not launch spray. Require a receiving shoreline
// (the available impact cue); a full obstacle/ledge field is not available.
float terrainImpactCue(vec3 p,vec3 n) {
    return smoothstep(0.18,0.5,length(n.xz))
        *smoothstep(0.0,1.5,p.y)*(1.0-smoothstep(2.0,6.0,p.y));
}
// Only concentrated, aerated flow contributes shoreline flashes.
float terrainChartSpray(vec2 at,float wetness) {
    vec4 traits;
    vec3 path=terrainPathInfo(terrainFlowChart(at),traits);
    float radius=mix(0.009,0.19,pow(wetness,1.65));
    float inside=1.0-smoothstep(radius*0.65,radius,path.x);
    return inside*traits.y*terrainFlowRegime(traits,wetness).y
        *smoothstep(0.7,1.0,wetness);
}
float terrainRunoffSpray(vec3 p,vec3 n) {
    TerrainDrainage d=terrainDrainage(p,n,true);
    vec2 along=terrainAlong(p,d);
    return mix(terrainChartSpray(vec2(p.z,along.x),d.wetness),
               terrainChartSpray(vec2(p.x,along.y),d.wetness),d.weight)
        *terrainImpactCue(p,n)*terrainShoreFade(p.y);
}
float terrainCrest(vec2 phase) {
    float t=terrainFlowTime*5.3407075;
    // The vector shrinks under mip filtering, removing unresolved glitter.
    float wave=0.5+0.5*dot(phase,vec2(cos(t),sin(t)));
    return wave*wave*wave*min(dot(phase,phase),1.0);
}
float terrainChannelMask(vec2 at, float pixel) {
    return terrainChannelFrame(at,pixel).x;
}
float terrainWaterFilm(vec2 at, float pixel) {
    vec4 channel=terrainChannelFrame(at,pixel);
    return 0.36+channel.x*channel.x*(0.20+0.22*terrainCrest(channel.zw));
}
float getSurfaceRivulets(vec3 p, vec3 normal, bool building) {
    if(building) return roofWaterBeads(p,normal,true).w;
    float pixel=max(length(dFdx(p)),length(dFdy(p)));
    float weight=smoothstep(0.2,0.8,normal.z*normal.z/max(dot(normal.xz,normal.xz),0.00001));
    float a=terrainWaterFilm(vec2(p.x,-p.y*1.41421356),pixel);
    float b=terrainWaterFilm(vec2(p.z,-p.y*1.41421356),pixel);
    return mix(b,a,weight)*smoothstep(0.0,1.5,p.y);
}
float getSurfaceRivulets(vec3 p, vec3 normal) {
    return getSurfaceRivulets(p,normal,false);
}
// x coverage, y rounded water relief, z broken foam coverage, w local depth.
vec2 terrainChartRelief(vec2 at,float pixel,vec4 channel,vec4 traits,float wetness) {
    vec2 regime=terrainFlowRegime(traits,wetness);
    vec2 drift=vec2(at.x*0.7,at.y*0.45-terrainFlowTime*1.9);
    float broken=surfaceWetNoise(drift);
    float resolved=1.0-smoothstep(0.8,3.0,pixel);
    float wavePatch=smoothstep(0.48,0.75,surfaceWetNoise(at/7.0));
    float crest=terrainCrest(channel.zw)*regime.x*wavePatch;
    float glisten=(broken-0.5)*0.05*resolved*(1.0-regime.y);
    float foam=regime.y*smoothstep(0.38,0.66,broken);
    // Low rounded relief: isolated wave packets, fine glints, then churn.
    float relief=0.025+channel.y*0.18+crest*0.07+glisten;
    return vec2(relief,foam);
}
vec4 terrainChartWater(vec2 at,float pixel,float wetness) {
    vec4 traits;
    vec4 channel=terrainChannelFrameInfo(at,pixel,wetness,traits);
    vec2 response=terrainChartRelief(at,pixel,channel,traits,wetness);
    return vec4(channel.x,response.x,channel.x*response.y,channel.y);
}
vec4 terrainChartWater(vec2 at,float pixel) {
    return terrainChartWater(at,pixel,clamp(terrainWetness,0.0,1.0));
}
// Use geometry derivatives for terrain eligibility, never the splat normal.
vec3 terrainGeometricNormal(vec3 p) {
    vec3 n=cross(dFdx(p),dFdy(p));
    n/=max(length(n),0.000001);
    return n.y<0.0 ? -n : n;
}
// Production passes the silhouette-safe depth normal already reconstructed by
// rainGeometryNormal; do not derive a second slope across adjacent surfaces.
vec4 terrainSurfaceWaterGeometry(vec3 p,TerrainDrainage d) {
    float banks=d.surface.x*(1.0-d.surface.y);
    float pixel=max(length(dFdx(p)),length(dFdy(p)));
    vec2 along=terrainAlong(p,d);
    vec4 channels=mix(terrainChartWater(vec2(p.z,along.x),pixel,d.wetness),
                      terrainChartWater(vec2(p.x,along.y),pixel,d.wetness),d.weight);
    float mask=banks*smoothstep(0.0,1.5,p.y);
    // Keep eligibility out of the relief gradient and use the complementary
    // surface fraction for rain ripples and standing water in the compositor.
    return vec4(channels.x*mask,channels.y,channels.z*mask,channels.w*mask);
}

// Mid distance keeps the same warped grid, shared ports and projections.
// Replace the forks, tributaries and neighbouring relief queries with a
// single broad bed per cell. Its width still follows the local water supply.
float terrainMainBed(vec2 at,float wetness,float pixel) {
    vec2 chart=terrainFlowChart(at);
    vec2 cell=floor(chart),f=fract(chart);
    float centre=mix(terrainPort(cell),terrainPort(cell+vec2(0,1)),smoothstep(0.0,1.0,f.y));
    float radius=mix(0.009,0.19,pow(wetness,1.65));
    float edge=max(0.035,pixel/32.0);
    return (1.0-smoothstep(radius-edge,radius+edge,abs(f.x-centre)))
        *smoothstep(0.0,0.025,wetness);
}

float terrainMainChannels(vec3 p,TerrainDrainage d,float pixel) {
    vec2 along=terrainAlong(p,d);
    return mix(terrainMainBed(vec2(p.z,along.x),d.wetness,pixel),
               terrainMainBed(vec2(p.x,along.y),d.wetness,pixel),d.weight)
        *d.surface.x*(1.0-d.surface.y)*smoothstep(0.0,1.5,p.y);
}

// Two overlapping phases advect the existing rain texture without stretching
// the pattern as currents change. Still water keeps a small wind ripple.
vec2 wetSurfaceNormal(vec2 xz,vec2 flow) {
    vec2 phase=fract(terrainFlowTime*0.25+vec2(0.0,0.5));
    vec2 drift=flow*12.0+vec2(1.7,0.9);
    vec2 a=textureLod(noisetex,(xz-drift*phase.x)/1024.0,0.0).rg;
    vec2 b=textureLod(noisetex,(xz-drift*phase.y)/1024.0+vec2(0.37,0.71),0.0).rg;
    return (mix(b,a,1.0-abs(phase.x*2.0-1.0))-0.5)*0.024;
}

// Evaluate both neighbours on this pixel's tangent plane with the same flow
// sample. No depth, silhouette or hydraulic cell boundary enters this gradient.
float terrainReliefAt(vec3 p,TerrainDrainage d,float pixel) {
    vec4 traitsA,traitsB;
    vec2 along=terrainAlong(p,d);
    vec2 a=vec2(p.x,along.y),b=vec2(p.z,along.x);
    vec4 ca=terrainChannelCore(a,pixel,d.wetness,traitsA);
    vec4 cb=terrainChannelCore(b,pixel,d.wetness,traitsB);
    return mix(terrainChartRelief(b,pixel,cb,traitsB,d.wetness).x,
               terrainChartRelief(a,pixel,ca,traitsA,d.wetness).x,d.weight);
}
vec3 terrainReliefGradient(vec3 p,vec3 n,float height,float pixel,TerrainDrainage d) {
    vec3 axis=abs(n.y)<0.9 ? vec3(0,1,0) : vec3(1,0,0);
    vec3 tx=normalize(cross(n,axis)),ty=cross(n,tx);
    float stepSize=clamp(pixel*0.5,0.15,1.25);
    vec2 dh=vec2(terrainReliefAt(p+tx*stepSize,d,pixel),
                 terrainReliefAt(p+ty*stepSize,d,pixel))-height;
    vec3 gradient=(tx*dh.x+ty*dh.y)*(0.18/stepSize);
    return gradient/max(1.0,length(gradient)/0.25);
}

// Standalone probes with a continuous analytic surface.
float terrainReliefAt(vec3 p,vec3 n,float pixel) {
    return terrainReliefAt(p,terrainDrainage(p,n,true),pixel);
}
vec3 terrainReliefGradient(vec3 p,vec3 n,float height,float pixel) {
    return terrainReliefGradient(p,n,height,pixel,terrainDrainage(p,n,true));
}
vec4 terrainSurfaceWater(vec3 p, vec3 shadingNormal) {
    TerrainDrainage d=terrainDrainage(p,terrainGeometricNormal(p),true);
    vec4 water=terrainSurfaceWaterGeometry(p,d);
    return water.x>0.0 ? water : vec4(0);
}

// Stop-and-go motion is monotone: each smooth burst is separated by a rest.
float roofTravel(float age) {
    return 0.30*smoothstep(0.40,0.52,age)
         + 0.35*smoothstep(0.61,0.72,age)
         + 0.35*smoothstep(0.80,0.94,age);
}
vec2 roofPath(float y, vec3 seed) {
    float phase=seed.z*6.2831853;
    return vec2(0.28*sin(y*0.85+phase)+0.12*sin(y*1.9+phase),
                0.238*cos(y*0.85+phase)+0.228*cos(y*1.9+phase));
}
// Analytic cap: xyz is the chart-space gradient and height; w is coverage.
vec4 roofCap(vec2 delta, vec2 radius, float pixel) {
    vec2 filtered=sqrt(radius*radius+vec2(pixel*pixel*0.16));
    vec2 q=delta/filtered;
    float cap=max(1.0-dot(q,q),0.0);
    float energy=radius.x*radius.y/(filtered.x*filtered.y);
    return vec4(-4.0*q/filtered*cap*0.08*energy,
                cap*cap*0.08*energy,cap*cap*energy);
}
// Stable cluster conversion: light rain beads, full rain ~80% rivulet clusters.
// This is a population ratio, not a claim that 80% of roof pixels are wet.
float roofRivuletShare(float rain) {
    return 0.8*smoothstep(0.1,1.0,clamp(rain,0.0,1.0));
}
float roofClusterRivulet(vec2 id, float rain) {
    float threshold=hash3(id+vec2(113,29)).z;
    float share=roofRivuletShare(rain);
    return smoothstep(threshold-0.02,threshold+0.02,share)*smoothstep(0.0,0.02,share);
}
vec4 roofChartWater(vec2 at, float pixel) {
    vec2 cell=floor(at/vec2(3,6));
    vec4 water=vec4(0);
    for(int y=-1;y<=1;++y) for(int x=-1;x<=1;++x) {
        vec2 id=cell+vec2(x,y);
        vec3 seed=hash3(id+vec2(71,19));
        float age=fract(time*(0.10+0.07*seed.x)+seed.z);
        float activeRunoff=roofClusterRivulet(id,rainPercent);
        float travel=roofTravel(age)*activeRunoff;
        float originY=id.y*6.0+(seed.x-0.5)*1.4;
        float head=originY+travel*5.5;
        float base=id.x*3.0+(seed.y-0.5)*2.2;
        float life=1.0-smoothstep(0.95,1.0,age);
        // Stationary beads are cleared as the head passes their position.
        for(int b=0;b<3;++b) {
            vec3 beadSeed=hash3(id+vec2(float(b)*17.0,93));
            float by=originY+0.8+float(b)*1.65+1.2*(beadSeed.x-0.5);
            float side=(beadSeed.y-0.5)*0.9;
            vec2 path=roofPath(by,seed);
            float collected=smoothstep(by-0.25,by+0.25,head);
            float grow=smoothstep(0.0,0.24+0.04*float(b),age);
            vec2 radius=0.5*vec2(0.35+0.18*seed.y,0.48+0.18*seed.x)*mix(0.4,1.0,grow);
            water+=roofCap(at-vec2(base+path.x+side,by),radius,pixel)*grow*(1.0-collected)*life*(1.0-activeRunoff);
        }
        vec2 headPath=roofPath(head,seed);
        float moving=smoothstep(0.37,0.42,age)*life*activeRunoff;
        water+=roofCap(at-vec2(base+headPath.x,head),vec2(0.24,0.32)*(0.8+0.4*travel),pixel)*moving;
        // Meandering rivulet with a steady body and a small travelling swell.
        vec2 path=roofPath(at.y,seed);
        float dx=at.x-base-path.x;
        // Independent stable sizes: mostly fine threads, occasional broader runs.
        vec3 sizeSeed=hash3(id+vec2(197,53));
        float width=mix(0.12,0.38,sizeSeed.x*sizeSeed.x);
        float length=mix(1.4,4.8,sizeSeed.y);
        float start=originY+0.3+sizeSeed.z*(5.4-length);
        // Finite channels stay wet between moving swells, without pulsing off.
        float channelWindow=smoothstep(start,start+0.3,at.y)
            *(1.0-smoothstep(start+length-0.35,start+length,at.y));
        float filtered=sqrt(width*width+pixel*pixel*0.16);
        float q=dx/filtered;
        float behind=head-at.y;
        float window=smoothstep(0.0,0.25,behind)*(1.0-smoothstep(0.5,1.8,behind));
        float relief=channelWindow*activeRunoff*(0.8+0.2*window*moving);
        float h=exp(-q*q)*(0.035+width*0.08)*width/filtered*relief;
        float gx=-2.0*q/filtered*h;
        water+=vec4(gx,-gx*path.y,h,h/0.08);
    }
    return water;
}
// Art calibration: one visual metre is four engine units (one debug square).
const float RAIN_UNITS_PER_METRE=4.0;
const float ROOF_STREAM_SPACING=2.5; // Art-directed spacing, independent of metre calibration.
float permanentStreamEnabled(float lane, float rain) {
    float density=pow(clamp(rain,0.0,1.0),1.35);
    return smoothstep(hash3(vec2(lane,163)).x-0.035,hash3(vec2(lane,163)).x+0.035,density)*smoothstep(0.0,0.05,rain);
}
vec4 permanentRoofStreams(vec2 at, float pixel) {
    float lane=floor(at.x/ROOF_STREAM_SPACING);
    vec4 water=vec4(0);
    for(int i=-1;i<=1;++i) {
        float id=lane+float(i);
        vec3 seed=hash3(vec2(id,163));
        float enabled=permanentStreamEnabled(id,rainPercent);
        // Stable paths and nested rain thresholds: no time-dependent motion.
        vec2 path=roofPath(at.y*0.35,seed);
        float centre=(id+0.2+0.6*seed.y)*ROOF_STREAM_SPACING+path.x*0.4;
        float width=0.065+0.10*seed.z*seed.z;
        float filtered=sqrt(width*width+pixel*pixel*0.16);
        float q=(at.x-centre)/filtered;
        float h=exp(-q*q)*0.016*width/filtered*enabled;
        float gx=-2.0*q/filtered*h;
        water+=vec4(gx,-gx*path.y*0.14,h,h/0.08);
    }
    return water;
}

// Two fixed world projections crossfade instead of abruptly switching axes.
// Both use -worldY: a travelling head can only move down in world height.
vec4 roofWaterBeads(vec3 p, vec3 normal, bool building) {
    vec2 wet=surfaceWaterWeights(normal.y);
    float eligible=building ? wet.x*(1.0-wet.y)*step(0.0,p.y) : 0.0;
    float pixel=max(length(dFdx(p)),length(dFdy(p)));
    float resolved=1.0-smoothstep(2.0,5.0,pixel);
    if(eligible*resolved<0.0001) return vec4(0);
    float weight=smoothstep(0.2,0.8,normal.z*normal.z/max(dot(normal.xz,normal.xz),0.00001));
    vec2 uvA=vec2(p.x,-p.y*1.41421356),uvB=vec2(p.z,-p.y*1.41421356);
    // 40% of the previous diameter, 6.25x the cluster density.
    vec4 a=roofChartWater(uvA*2.5,pixel*2.5)+permanentRoofStreams(uvA,pixel);
    vec4 b=roofChartWater(uvB*2.5,pixel*2.5)+permanentRoofStreams(uvB,pixel);
    vec3 gradient=vec3(a.x*weight,-mix(b.y,a.y,weight)*1.41421356,b.x*(1.0-weight));
    gradient-=normal*dot(normal,gradient);
    return vec4(gradient,clamp(mix(b.w,a.w,weight),0.0,1.0))*eligible*resolved;
}

// Low-amplitude connected wet film under building runoff; world-anchored and
// rain-scaled. It changes the material response without filling every channel.
float roofWetFilm(vec3 p, vec3 n, bool building) {
    vec2 wet=surfaceWaterWeights(n.y);
    float pattern=surfaceWetNoise(p.xz/9.0+vec2(p.y*0.07));
    return (building ? 1.0 : 0.0)*wet.x*(1.0-wet.y)*smoothstep(0.0,1.5,p.y)
        *clamp(rainPercent,0.0,1.0)*(0.08+0.14*pattern);
}

// Convert a sampled height field into a world tangent gradient. Clamp silhouette
// discontinuities; the channel mask itself is never used as emitted colour.
vec3 runoffHeightGradient(float height, vec3 p, vec3 n) {
    vec3 dx=dFdx(p),dy=dFdy(p);
    vec3 a=cross(dy,n),b=cross(n,dx);
    float det=dot(dx,a);
    vec3 gradient=(a*dFdx(height)+b*dFdy(height))/(abs(det)>0.00001 ? det : 1.0);
    return gradient/max(1.0,length(gradient)/0.25);
}

// Stable broad puddles, separate from the fine impact pattern.
float surfaceWetNoise(vec2 p) {
    vec2 cell=floor(p), f=fract(p);
    f=f*f*(3.0-2.0*f);
    return mix(mix(hash3(cell).z,hash3(cell+vec2(1,0)).z,f.x),
               mix(hash3(cell+vec2(0,1)).z,hash3(cell+vec2(1,1)).z,f.x),f.y);
}
float surfacePuddleMask(vec2 p, out float relief) {
    relief=surfaceWetNoise(p/7.0);
    float patch=surfaceWetNoise(p/24.0)*0.7+relief*0.3;
    return smoothstep(0.28,0.7,patch);
}
float surfacePuddleMask(vec2 p) {
    float relief;
    return surfacePuddleMask(p,relief);
}

// The highest ~5% of the existing fine noise inside shallow puddles show
// through the film. Rising water shrinks the islands to their tips.
float puddleGroundExposure(float relief,float pool,float puddle,float flatness,float pixel) {
    float resolved=1.0-smoothstep(0.55,2.0,pixel);
    float tips=smoothstep(0.84,0.92,relief-0.18*pool);
    return tips*resolved*smoothstep(0.1,0.5,puddle)*smoothstep(0.72,1.0,flatness);
}

// Analytic gradient of a small Gaussian water ridge. Keep the existing impact
// seeds, expanding radii and lifetime, but light its curved surface instead of
// painting a uniformly bright circle. Broader pixel filters conserve amplitude.
vec2 surfaceRippleProfile(vec2 position) {
    vec2 p=position*RAIN_RIPPLE_SCALE;
    vec2 cell=floor(p);
    float pixel=max(length(dFdx(p)),length(dFdy(p)));
    float width=sqrt(0.075*0.075+pixel*pixel*0.25);
    float resolved=1.0-smoothstep(0.75,2.0,pixel);
    vec2 gradient=vec2(0);
    for(int z=-1;z<=1;++z) for(int x=-1;x<=1;++x) {
        vec2 id=cell+vec2(x,z);
        vec3 seed=hash3(id);
        float age=mod(time*RAIN_RIPPLE_SPEED*2.0-(seed.x+seed.y)*5.0,2.0*PI)
                  /(RAIN_RIPPLE_SPEED*2.0);
        float radius=age*0.95;
        vec2 radial=p-id-seed.xy;
        float distance=length(radial);
        float life=smoothstep(0.0,0.06,age)*(1.0-smoothstep(0.45,0.85,age));
        float t=(distance-radius)/width;
        float slope=-2.0*t*exp(-t*t)*0.032/width;
        gradient+=radial/max(distance,0.001)*slope*life*(0.075/width);
    }
    return gradient*resolved;
}

