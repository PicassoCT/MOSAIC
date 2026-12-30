#version 150 compatibility
uniform vec4 fire; // xyz origin, radius
uniform vec4 style; // seed, detail, opacity, unit glow
uniform vec2 slope; // terrain rise across one radius
uniform float clockTime;
uniform vec3 viewport;
out vec2 localUV;
flat out float energy;
flat out float patchMode;

void main() {
    float index=gl_Vertex.z;
    vec2 uv=gl_Vertex.xy;
    localUV=uv;
    patchMode=0.0;
    energy=1.0;
    if(index<0.0) {
        // Project a conservative, local bounding square, never a fullscreen pass.
        // Reconstruct the nearest opaque surface in the fragment shader.
        patchMode=1.0;
        vec4 eye=gl_ModelViewMatrix*vec4(fire.xyz,1.0);
        float reach=fire.w*1.35;
        eye.xy+=uv*reach;
        eye.z=min(-1.0,eye.z+reach);
        gl_Position=gl_ProjectionMatrix*eye;
        gl_Position.z=(viewport.z-1.0)*gl_Position.w;
        return;
    }
    float seed=fract(sin(style.x*12.98+index*71.37)*4375.13);
    float phase=fract(clockTime*(0.78+seed*0.42)+seed+index*0.38197);
    float angle=style.x+index*2.39996+seed*0.45+phase*0.41;
    vec2 radial=vec2(cos(angle),sin(angle));
    vec2 side=vec2(-radial.y,radial.x);
    float envelope=smoothstep(0.0,0.22,phase)*(1.0-smoothstep(0.38,1.0,phase));
    float size=mix(0.58,0.22,phase);
    vec3 offset;
    if(style.w>0.5) {
        // Soft flares move with the burning body. Orient each around world up.
        vec2 lateral=radial*uv.x+side*uv.y*0.58;
        offset=vec3(lateral.x,0.30+phase*0.68+uv.y,lateral.y);
        energy=envelope*0.7;
    } else if(index==0.0) {
        // Constant footprint underneath the pulsing lobes.
        offset=vec3(uv.x,0.036,uv.y);
        energy=0.97;
    } else {
        vec2 plane=radial*(0.47+uv.x*size)+side*uv.y*size*0.82;
        offset=vec3(plane.x,0.035+phase*0.12+(uv.y+1.0)*size*0.21,plane.y);
        energy=envelope*1.45;
    }
    vec3 p=fire.xyz+offset*fire.w;
    p.y+=dot(offset.xz,slope);
    gl_Position=gl_ModelViewProjectionMatrix*vec4(p,1.0);
}
