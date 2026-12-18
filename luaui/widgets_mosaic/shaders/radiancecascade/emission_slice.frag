#version 150 compatibility
in float worldHeight;
in float sourceHeight;
in vec2 sourceUV;
flat in vec3 ribbonColor;
flat in int ribbon;
flat in vec4 lightAnchor;
uniform vec2 atlasSize;
uniform vec2 heightRange;
uniform sampler2D sourceTex;
uniform sampler2D materialTex;
uniform int textured;
uniform int materialMasked = 0;
uniform float emissionStrength = 1.0;
void main()
{
    if(worldHeight<heightRange.x || worldHeight>=heightRange.y) discard;
    vec3 color=vec3(1.0);
    if(textured!=0) color=ribbon!=0 ? ribbonColor : texture2D(sourceTex,sourceUV).rgb;
    // Spring texture 2: red self-illumination, alpha model coverage. For thin
    // projected faces the geometry shader already averaged masked samples.
    if(materialMasked!=0 && ribbon==0) {
        vec4 material=texture2D(materialTex,sourceUV);
        color*=material.r*material.a;
    }
    // Hologram diffuse alpha is not an emission mask (the hologram shader also
    // uses RGB). Black texels emit nothing; visible-piece registration is kept.
    color=max(color*gl_Color.rgb*emissionStrength,vec3(0.0));
    if(max(color.r,max(color.g,color.b))<=0.001) discard;
    // Keep the original height moment for global and single-target captures.
    float luminance=dot(color,vec3(0.2126,0.7152,0.0722));
    gl_FragData[0]=vec4(color,luminance*sourceHeight/2048.0);
    // Store offsets from this texel, so dimly lit samples retain the
    // same center even at the far end of a 2048-elmo RGBA16F patch.
    vec3 anchor=vec3(0,sourceHeight,0);
    if(lightAnchor.w>0.0) {
        vec2 halfSpan=vec2(gl_ProjectionMatrixInverse[0][0],gl_ProjectionMatrixInverse[1][1]);
        anchor.xz=2.0*halfSpan*(lightAnchor.xz-gl_FragCoord.xy/atlasSize);
        anchor.y=lightAnchor.y;
    }
    gl_FragData[1]=luminance*vec4(anchor,1.0);
}
