#version 150 compatibility
uniform sampler2D historyTex;
uniform sampler2D maskTex;
uniform sampler2D mapDepthTex;
uniform vec2 viewOrigin;
uniform int fitTerrain;
uniform int clipZeroToOne;
uniform float historyTime;
uniform float lineWidth;
uniform float gain;
uniform int capture;
uniform vec2 heightRange;
in vec2 worldXZ;
// SHORE_COMMON
float viewZ(float depth) {
    float z=clipZeroToOne!=0 ? depth : depth*2.0-1.0;
    vec4 eye=gl_ProjectionMatrixInverse*vec4(0.0,0.0,z,1.0);
    return eye.z/eye.w;
}
void main() {
    vec2 uv=gl_TexCoord[0].st;vec4 mask=texture2D(maskTex,uv);
    float h=max(mask.b,0.0);
    if(mask.a<0.5 || mask.g<0.001 || (capture!=0 && (h<heightRange.x || h>=heightRange.y))) discard;
    float width=max(lineWidth,fwidth(mask.r));
    float front=shoreFront(worldXZ,mask,width);
    float trail=texture2D(historyTex,uv).r*exp2(-max(0.0,shoreTime-historyTime)/halfLife);
    float value=(front+0.8*trail)*intensity*gain;
    if(value<0.0001) discard;
    // A coarse shore triangle can sink into the sand between its vertices.
    // Close only local gaps (one terrain square). LEQUAL still hides the
    // waves behind units and bridges. Never pull the water down to the seabed.
    gl_FragDepth=gl_FragCoord.z;
    if(fitTerrain!=0 && capture==0) {
        float ground=texelFetch(mapDepthTex,ivec2(gl_FragCoord.xy-viewOrigin),0).r;
        if(ground<gl_FragCoord.z && abs(viewZ(ground)-viewZ(gl_FragCoord.z))<8.0)
            gl_FragDepth=max(0.0,ground-1.2e-7);
    }
    // Cool blue with a greener core, no white blanket or alpha darkening.
    vec3 color=mix(vec3(0.015,0.36,0.8),vec3(0.025,0.95,0.7),clamp(front+0.8*trail,0.0,1.0));
    vec3 radiance=color*value;
    float luminance=dot(radiance,vec3(0.2126,0.7152,0.0722));
    gl_FragData[0]=vec4(radiance,capture!=0 ? luminance*h/2048.0 : 0.0);
    // Shore light is distributed. Its anchor is the emitting texel itself.
    gl_FragData[1]=capture!=0 ? vec4(0.0,h,0.0,1.0)*luminance : vec4(0.0);
}
