#version 150 compatibility
uniform sampler2D sceneDepth;
uniform vec2 viewportSize, viewportOrigin;
uniform float effectTime, seed, density, emission, glow, opacity, phase;
uniform vec3 smokeColor, hotColor, ambient;
uniform int shape, steps, volumeAxis;
uniform float gradientSign;
uniform float windDeform, proxyScale;
flat in vec3 cloudWind, cloudUp;
noperspective in vec4 nearH;
noperspective in vec4 farH;
out vec4 fragColor;
float hash(vec3 p) {
    p=fract(p*.1031); p+=dot(p,p.yzx+33.33); return fract((p.x+p.y)*p.z);
}
float noise(vec3 p) {
    vec3 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
    return mix(mix(mix(hash(i),hash(i+vec3(1,0,0)),f.x),
                   mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),f.x),f.y),
               mix(mix(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),f.x),
                   mix(hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)),f.x),f.y),f.z);
}
float field(vec3 p, out float heat, out float light) {
    p*=proxyScale;
    // Keep world-up even in calm weather, avoiding a noise jump when wind starts.
    vec3 flow=proxyScale>1.0 ? cloudUp+cloudWind*1.8 : vec3(0.0,1.0,0.0);
    if(windDeform>0.0) {
        // Backtrace the density shape: the bottom stays fed while the top bends
        // downwind. Two travelling waves roll the silhouette along its normal.
        float height=dot(p,cloudUp);
        float freeSmoke=smoothstep(-.85,.8,height);
        float gust=.85+.15*sin(effectTime*.55+seed);
        p-=cloudWind*freeSmoke*freeSmoke*gust;
        float roll=sin(height*5.0-effectTime*1.3+seed)
            +.5*sin(dot(p,cloudWind)*9.0-height*3.0-effectTime*.9+seed*.37);
        p-=p/max(length(p),.001)*(roll*.16*windDeform*freeSmoke);
    }
    if(volumeAxis==0) p=p.yxz;
    if(volumeAxis==2) p=p.xzy;
    if(shape==1) p.y*=gradientSign;
    // Only wind-deformed profiles use the padded proxy.
    if(proxyScale>1.0) {
        if(volumeAxis==0) flow=flow.yxz;
        if(volumeAxis==2) flow=flow.xzy;
    }
    vec3 q=p*3.8+vec3(seed*.37,0.0,seed*.13)-flow*effectTime;
    q.xz+=.35*vec2(sin(p.y*5.0+effectTime),cos(p.y*4.0-effectTime*.7));
    float n=noise(q)*.72+noise(q*2.07+7.3)*.28;
    float envelope;
    if(shape==1) { // elongated exhaust, hot toward the +Y nozzle end
        float y=clamp(p.y*.5+.5,0.0,1.0);
        float radius=mix(.65,.22,y);
        envelope=1.0-length(vec3(p.x/radius,p.y*.95,p.z/radius));
        heat=clamp(y*.85+.35-length(p.xz)*.5,0.0,1.0);
    } else if(shape==2) {
        envelope=1.0-length(vec2((length(p.xz)-.55)/.3,p.y/.6));
        heat=.35;
    } else if(shape==4) {
        // The rising bubble rolls outwards into a turbulent torus. Keep
        // a central dome so the cap reads from the overhead RTS camera.
        float rise=1.0-exp(-phase*12.0);
        float r=length(p.xz);
        float h=p.y-mix(-.43,.49,rise);
        float rim=.40*rise;
        vec2 roll=vec2(r-rim,h);
        vec3 eddy=q+vec3(p.x*h, rim-r, p.z*h)*2.1;
        float foam=noise(eddy*2.15+vec3(0.,effectTime,3.2));
        float folds=(n-.5)*.85+(foam-.5)*.58;
        float cap=1.-length(roll/vec2(.445,.40-.09*rise))+folds;
        float dome=1.-length(vec2(r/.55,(h-.065)/.38))+.65*folds;
        float foot=smoothstep(-.8,-.25,p.y);
        float column=1.-r/(.16+.19*(1.-foot)+.065*n)+.62*folds;
        column=min(column,-h*4.);
        float dust=1.-length(vec2((r-.61)/.34,(p.y+.755)/.145));
        dust+=folds*.55-1.6*smoothstep(.08,.46,phase);
        envelope=max(max(cap,dome),max(column,dust));
        float burning=max(max(cap,dome),column*.55);
        heat=smoothstep(-.12,.62,burning)*(.55+foam)*(.71-.23*rise);
        n=.29+.48*n+.23*foam;
    } else if(shape==5) {
        // Keep a hot, fragmented base attached to the rubble while the
        // upper smoke billows and is advected by the existing wind field.
        float h=clamp((p.y+.8)*.6,0.,1.);
        float r=length(p.xz);
        float width=.34+.32*h+.23*(1.-smoothstep(0.,.32,h));
        envelope=min(1.-r/width,(.89-p.y)*1.8)+(n-.5)*.65;
        float tongues=noise(q*2.85-vec3(0.,effectTime*1.35,0.));
        heat=(1.-smoothstep(.06,.43,h+.18*r-.25*(tongues-.5)))*(.45+1.25*tongues);
        n=.15+.85*n;
    } else if(shape==3) { // rising cap, stalk and expanding ground dust
        float cap=1.0-length((p-vec3(0,.38,0))/vec3(.78,.48,.78));
        float stalk=1.0-length((p-vec3(0,-.2,0))/vec3(.25,.65,.25));
        float ring=1.0-length(vec2((length(p.xz)-.62)/.26,(p.y+.78)/.14));
        float mushroom=max(max(cap,stalk),ring);
        float fireball=1.0-length((p-vec3(0,-.25,0))/vec3(.65,.6,.65));
        envelope=mix(fireball,mushroom,smoothstep(.015,.14,phase));
        heat=(1.0-smoothstep(.02,.5,phase))*clamp(.8+n*.6-p.y*.2,0.0,1.0);
    } else {
        envelope=1.0-length(p);
        heat=(1.0-smoothstep(.0,.7,phase))*(.5+n*.5);
    }
    // A single offset coarse-noise sample gives inexpensive directional relief.
    // This is a lighting approximation, not a secondary shadow ray march.
    float lightNoise=noise(q+vec3(.55,.7,.3));
    light=clamp(.55+(n-lightNoise)*2.4+p.y*.12,.16,1.0);
    if(shape==4 || shape==5) {
        heat*=smoothstep(-.12,.43,envelope);
        light=clamp(light*1.25-.18,.06,1.18);
    } else heat*=smoothstep(.02,.65,envelope)*smoothstep(.32,.8,n);
    // Density is zero before reaching proxy edges: no visible box boundary.
    float edge=1.0-smoothstep(.87,1.0,max(max(abs(p.x),abs(p.y)),abs(p.z)));
    return max(envelope+(n-.55)*.65,0.0)*smoothstep(.24,.66,n)*edge;
}
void main() {
    vec3 ro=nearH.xyz/nearH.w;
    vec3 farPoint=farH.xyz/farH.w;
    vec3 rd=normalize(farPoint-ro);
    // Signed epsilon handles perfectly axial rays without division by zero.
    vec3 safeDir=mix(vec3(-1.0),vec3(1.0),greaterThanEqual(rd,vec3(0.0)))*max(abs(rd),vec3(1e-7));
    vec3 a=(-vec3(1.0)-ro)/safeDir,b=(vec3(1.0)-ro)/safeDir;
    vec3 lo=min(a,b),hi=max(a,b);
    float entry=max(max(lo.x,lo.y),max(lo.z,0.0));
    float exitT=min(min(hi.x,hi.y),hi.z);
    vec2 uv=(gl_FragCoord.xy-viewportOrigin)/viewportSize;
    float depth=texture(sceneDepth,uv).r;
    vec4 sceneH=mix(nearH,farH,depth);
    vec3 scenePoint=sceneH.xyz/sceneH.w;
    exitT=min(exitT,dot(scenePoint-ro,rd));
    if(exitT<=entry) discard;
    float stepSize=(exitT-entry)/float(steps);
    float jitter=hash(vec3(floor(gl_FragCoord.xy),seed));
    vec4 result=vec4(0.0);
    for(int i=0;i<32;i++) {
        if(i>=steps || result.a>.985) break;
        float t=entry+(float(i)+.25+.5*jitter)*stepSize;
        vec3 p=ro+rd*t;
        float heat,light;
        float d=field(p,heat,light)*density;
        // Soft intersection with scene depth, measured in normalized volume units.
        d*=smoothstep(0.0,.06,exitT-t);
        float alpha=1.0-exp(-d*stepSize*proxyScale*3.0);
        vec3 smoke=smokeColor*(ambient*.4+vec3(light*.8));
        vec3 color=mix(smoke,hotColor*emission,clamp(heat*min(emission,1.0),0.0,1.0));
        // Broad self-illumination keeps flames and identifying aerosol colours
        // readable outside the hottest knots. Alpha still gates all emitted RGB.
        if(shape==4 || shape==5) {
            // White-hot interior through amber to carbon at the cooling rim.
            float fire=clamp(heat*emission,0.,1.62);
            color=smoke+hotColor*vec3(fire,fire*fire,fire*fire*fire);
            if(shape==4) color+=vec3(.66,.62,.56)*fire*(1.-smoothstep(.0,.032,phase));
        }
        color+=hotColor*glow;
        result.rgb+=(1.0-result.a)*alpha*color;
        result.a+=(1.0-result.a)*alpha;
    }
    fragColor=result*opacity; // premultiplied RGB; transparent smoke cannot leave a glow
}
