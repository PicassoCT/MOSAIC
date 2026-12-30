#version 150 compatibility
uniform sampler2D mapDepth, modelDepth;
uniform vec3 viewport; // viewport origin and clip-space convention
uniform vec4 fire, style;
uniform vec2 slope;
uniform float clockTime;
in vec2 localUV;
flat in float energy;
flat in float patchMode;

float hash(vec2 p) {
    vec3 q=fract(p.xyx*0.1031);
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float noise(vec2 p) {
    vec2 i=floor(p),f=fract(p);
    f=f*f*(3.0-2.0*f);
    return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
               mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
void main() {
    if(patchMode<0.5) {
        float a=max(0.0,1.0-dot(localUV,localUV));
        vec3 glow=mix(vec3(1.0,0.13,0.012),vec3(1.0,0.62,0.16),a*a);
        gl_FragColor=vec4(glow*(a*a*energy*style.z),0.0);
        return;
    }
    ivec2 pixel=ivec2(gl_FragCoord.xy-viewport.xy);
    ivec2 extent=textureSize(mapDepth,0);
    if(any(lessThan(pixel,ivec2(0))) || any(greaterThanEqual(pixel,extent))) discard;
    float depth=min(texelFetch(mapDepth,pixel,0).r,texelFetch(modelDepth,pixel,0).r);
    if(depth>=1.0) discard;
    vec2 ndc=(vec2(pixel)+0.5)/vec2(extent)*2.0-1.0;
    vec4 world=gl_ModelViewProjectionMatrixInverse*vec4(ndc,mix(depth*2.0-1.0,depth,viewport.z),1.0);
    vec3 delta=world.xyz/world.w-fire.xyz;
    vec2 p=delta.xz/fire.w;
    float h=(delta.y-dot(p,slope))/fire.w;
    float r2=dot(p,p);
    if(r2>=1.0 || h< -0.4 || h>0.85) discard;
    // World-locked fuel channels with travelling heat on curbs and low walls.
    vec2 flow=p*4.5+vec2(style.x,0.0);
    float t=clockTime*1.8;
    float pool=noise(flow);
    float flicker=noise(flow*2.1+vec2(h*1.4-t,h*4.0-t*1.3)+pool*2.4);
    float crest=noise(flow*4.4+vec2(t*0.47,h*8.0-t*2.1)+flicker);
    float heat=0.48*pool+0.36*flicker+0.16*crest;
    float height=0.10+0.75*smoothstep(0.35,0.85,heat)*(1.0-r2);
    float coverage=(1.0-smoothstep(height*0.45,height,h))*smoothstep(-0.4,-0.12,h);
    float edge=1.0-smoothstep(0.64+0.24*pool,1.0,r2);
    float hot=smoothstep(0.35,0.8,heat+0.13*(1.0-r2)-0.25*max(h,0.0));
    vec3 color=mix(vec3(1.0,0.13,0.013),vec3(1.55,1.12,0.52),hot*hot);
    gl_FragColor=vec4(color*(0.18+0.84*hot)*edge*coverage*style.y*style.z,0.0);
}
