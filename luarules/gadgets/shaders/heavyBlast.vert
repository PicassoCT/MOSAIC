#version 420 core
layout(location=0) in vec2 corner;
layout(location=1) in vec4 site;
layout(location=2) in vec4 params;
layout(location=3) in vec4 terrain;
uniform mat4 vp,viewInv;
uniform float frame;
uniform vec3 sun;
out vec2 uv;
flat out vec4 effect;
flat out vec3 lighting;
flat out float seed;
float random1(float n) {
    return fract(sin(n*27.1765)*13657.15);
}
void main() {
    int part=gl_VertexID/6;
    float radius=params.x, age=max(0.,frame-site.w), t=age/params.y;
    float id=float(part)+params.z*61.;
    vec3 rnd=vec3(random1(id),random1(id+173.),random1(id+361.));
    vec3 right=viewInv[0].xyz,up=viewInv[1].xyz;
    vec3 origin=site.xyz;
    vec3 p=origin;
    float a=6.283185*(rnd.x+params.z*.17);
    vec2 dir=vec2(cos(a),sin(a));
    uv=corner;
    seed=rnd.y;
    effect=vec4(0.,t,1.,age);
    lighting=vec3(dot(sun,right),dot(sun,up),sun.y);
    if(part>=59) {
        // Small irregular flakes in world space. Stagger the descent, then
        // fade at both ends of each cycle so there is no visible respawn.
        float seconds=age/30.;
        float f=fract((seconds-4.)*(.041+.047*rnd.z)+random1(id+37.));
        float flutter=seconds*(1.15+.68*rnd.y)+id;
        vec2 drift=vec2(.55,.21)*f+.045*vec2(sin(flutter),cos(flutter*.74));
        p.xz+=radius*(dir*sqrt(rnd.y)*1.58+drift);
        p.y=mix(max(site.y,terrain.x)+radius*1.17,max(0.,terrain.x),f);
        float size=mix(1.1,3.8,random1(id+53.));
        float turn=sin(flutter*1.43);
        p+=size*(right*(corner.x*(.6+.35*turn)+corner.y*.33*turn)+up*corner.y);
        float fade=smoothstep(120.,310.,age)*(1.-smoothstep(.68,1.,age/terrain.w));
        effect=vec4(6.,f,fade*smoothstep(0.,.16,f)*(1.-smoothstep(.88,1.,f)),turn);
    } else if(t>=1.) {gl_Position=vec4(2.,2.,2.,1.);return;}
    else if (part<=32 && params.w==0.) {gl_Position=vec4(2.,2.,2.,1.);return;}
    else if(part==0) {
        vec2 delta=mat2(dir,vec2(-dir.y,dir.x))*corner*radius*1.14;
        p.xz+=delta;
        p.y=terrain.x+dot(delta,terrain.yz)+1.2;
        effect.z=1.-smoothstep(.48,1.,t);
    } else if(part<23) {
        float angle=6.283185*(float(part)+rnd.x*.7)/22.;
        float d=1.-exp(-t*9.);
        vec2 delta=vec2(cos(angle),sin(angle))*radius*(.21+d*(.85+.43*rnd.z));
        p.xz+=delta;
        p.y=terrain.x+dot(delta,terrain.yz)+radius*(.035+.16*t);
        p+=radius*(.13+.28*d)*(.8+.34*rnd.y)*(right*corner.x+up*corner.y*.62);
        effect.x=1.;
        effect.z=(1.-smoothstep(.035,.48,t))*.45;
    } else if(part<33 || (part>33 && part<58)) {
        bool ember=part>33;
        float life=(ember? .10:.23)*(.55+.6*rnd.z);
        float f=t/life;
        if(f>=1.) {gl_Position=vec4(2.,2.,2.,1.);return;}
        float reach=(ember?1.9:1.32)*(.56+.55*rnd.y);
        vec3 velocity=vec3(dir.x*reach, (.7+1.9*rnd.z)*(1.-2.*f),dir.y*reach);
        p+=radius*vec3(velocity.x*f, .06+(.7+1.9*rnd.z)*f*(1.-f),velocity.z*f);
        vec2 axis=normalize(vec2(dot(velocity,right),dot(velocity,up))+vec2(.0001));
        vec3 travel=right*axis.x+up*axis.y;
        vec3 across=up*axis.x-right*axis.y;
        p+=radius*(travel*corner.x*(ember?.107:.055)+across*corner.y*(ember?.009:.027));
        effect.x=ember?4.:2.;
        effect.z=(1.-f)*(.66+.34*rnd.x);
    } else if(part==33) {
        // Keep the foot of the plume on the impact at street level. A steep
        // overhead view projects its height along the view axis instead.
        float lift=.89+.28*t;
        float growth=1.-exp(-14.*(t+.012));
        float center=.89*(1.-growth)+.52*growth*(1.-up.y)*pow(1.-sqrt(t),2.);
        p+=radius*(up*center+vec3(0.,lift*growth,0.));
        p+=radius*(right*corner.x+up*corner.y)*1.06;
        p.xz+=vec2(.28,.11)*t*t*radius;
        uv.x*=rnd.x<.5?-1.:1.;
        lighting.x*=rnd.x<.5?-1.:1.;
        effect.x=3.;
    } else {
        p+=radius*(right*corner.x+up*corner.y)*1.4;
        p.y+=.23*radius;
        p+=viewInv[2].xyz*radius*.24;
        effect.x=5.;
        effect.z=exp(-age*.23);
    }
    if(effect.z<.002) {gl_Position=vec4(2.,2.,2.,1.);return;}
    gl_Position=vp*vec4(p,1.);
}
