#version 150 compatibility
uniform sampler2D sheet;
uniform vec4 cell; // top-left origin and size, atlas UV
uniform vec4 style; // opacity, time, accent, projector cone
uniform vec3 projectorTint; // beam mode 2 uses the blimp artwork colour
out vec4 fragColor;
void main() {
    vec2 p=gl_TexCoord[0].xy;
    float t=style.y;
    vec3 neon=mix(vec3(.12,.93,1.),vec3(1.,.23,.57),style.z);
    if (style.w>0.) {
        if (style.w>1.5) neon=projectorTint;
        float h=clamp(.5+.5*p.y,0.,1.);
        float d=abs(p.x)/(.09+.85*h);
        float beam=(1.-smoothstep(.76,1.,d))*(1.-h)*(.65+.13*sin(d*21.+t*3.));
        fragColor=vec4(neon*beam*.48,beam*.08)*style.x;
        return;
    }
    // A soft spill outside the frame, with a second fine inner keyline.
    vec2 q=abs(p)-vec2(.93,.95);
    float edge=length(max(q,0.))+min(max(q.x,q.y),0.)-.06;
    float inside=1.-smoothstep(-.02,.01,edge);
    float rim=exp(-abs(edge)*38.);
    float halo=exp(-abs(edge)*12.)*(1.-smoothstep(.14,.22,edge));
    vec2 uv=clamp(vec2(.5+.5*p.x,.5-.5*p.y),.016,.984);
    vec2 sampleUV=cell.xy+cell.zw*uv;
    // Recoil flips DDS textures on import. The artwork grid starts at the top.
    vec3 ink=texture(sheet,vec2(sampleUV.x,1.-sampleUV.y)).rgb;
    float scan=.91+.085*sin(gl_FragCoord.y*2.35-t*5.);
    float sweep=1.-smoothstep(.0,.08,abs(uv.y-fract(t*.61+style.z)));
    float a=inside*.87;
    vec3 rgb=ink*scan*1.14*a+neon*((.06+.13*sweep)*inside+rim*.54+halo*.19);
    fragColor=vec4(rgb,a)*style.x;
}
