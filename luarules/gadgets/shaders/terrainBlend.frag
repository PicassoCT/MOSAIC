#version 150 compatibility
uniform sampler2D terrainTex;
uniform sampler2D heightTex;
uniform sampler2D diffuseTex;
uniform sampler2DShadow shadowTex;
uniform mat4 shadowMatrix;
uniform vec2 mapSize;
uniform vec2 atlasWorldSize;
uniform vec3 sunDirection;
uniform vec3 ambient;
uniform vec3 diffuse;
uniform float shadowDensity;
uniform float blendHeight;
uniform float grainStrength;
in vec3 worldPosition;
in vec3 worldNormal;
in vec2 materialUV;
in float fogDistance;
out vec4 fragColor;

float groundHeight(vec2 p) {
    // Recoil's height texture has a vertex at both ends of each map axis.
    vec2 size=vec2(textureSize(heightTex,0));
    vec2 uv=(clamp(p/mapSize,vec2(0),vec2(1))*(size-1.0)+0.5)/size;
    return texture(heightTex,uv).r;
}
void main() {
    vec2 p=worldPosition.xz;
    float h=groundHeight(p);
    float above=max(0.0,worldPosition.y-h);
    // Break up the transition without moving it with the camera or time.
    float ripple=sin(p.x*.11+sin(p.y*.07))*sin(p.y*.13);
    float upper=smoothstep(0.0,blendHeight*(1.0+.12*ripple),above);
    vec3 groundNormal=normalize(vec3(groundHeight(p-vec2(8,0))-groundHeight(p+vec2(8,0)),
        16.0,groundHeight(p-vec2(0,8))-groundHeight(p+vec2(0,8))));
    vec3 normal=normalize(mix(groundNormal,normalize(worldNormal),upper));
    vec3 ground=texture(terrainTex,clamp(p/atlasWorldSize,vec2(0),vec2(1))).rgb;
    vec3 sand=texture(diffuseTex,materialUV).rgb;
    float grain=clamp(dot(sand,vec3(.2126,.7152,.0722))/.65,.65,1.35);
    vec3 albedo=ground*mix(1.0,grain,grainStrength*upper);
    float shadow=1.0;
    if (shadowDensity>0.0) {
        vec4 s=shadowMatrix*vec4(worldPosition,1);
        s.xy+=vec2(.5);
        s.z-=.00005;
        shadow=mix(1.0,textureProj(shadowTex,s),shadowDensity);
    }
    // Match SMF's diffuse-light scale; retain the raised dune's own shading.
    vec3 lit=albedo*(ambient+diffuse*max(dot(normal,normalize(sunDirection)),0.0)*shadow)*(210.0/255.0);
    float fog=clamp((gl_Fog.end-fogDistance)*gl_Fog.scale,0.0,1.0);
    fragColor=vec4(mix(gl_Fog.color.rgb,lit,fog),1.0);
}
