#version 420 core
uniform sampler2D plume;
in vec2 uv;
flat in vec4 effect;
flat in vec3 lighting;
flat in float seed;
layout(location=0) out vec4 color;

vec4 cell(float index,vec2 pos) {
    vec2 tile=vec2(mod(index,8.),floor(index/8.));
    return texture(plume,(tile+clamp(pos,.018,.982))*.125);
}
void main() {
    float r2=dot(uv,uv),t=effect.y,fade=effect.z;
    int part=int(effect.x);
    if(part==6) {
        float a=(1.-smoothstep(.17,1.,r2))*fade*(.67+.19*effect.w);
        vec3 ash=mix(vec3(.21,.19,.175),vec3(.97,.92,.84),smoothstep(.05,.52,seed));
        color=vec4(ash*a,a);
    } else if(part==3) {
        vec2 pos=.5+.5*vec2(uv.x,-uv.y);
        float f=min(t*63.,62.999);
        vec4 field=mix(cell(floor(f),pos),cell(floor(f)+1.,pos),fract(f));
        float a=field.a*(1.-.28*smoothstep(.15,.55,t));
        float slope=dot(vec2(dFdx(field.g),dFdy(field.g)),lighting.xy);
        float light=clamp(field.r+.1*lighting.z-.17*clamp(16.*slope,-1.,1.),0.,1.);
        vec3 smoke=mix(vec3(.055,.049,.048),vec3(.39,.375,.36),light*light);
        float heat=field.b;
        vec3 flame=vec3(2.4,1.3,.56)*vec3(heat,heat*heat,pow(heat,4.));
        color=vec4((smoke+flame)*a,a);
    } else if(part==0) {
        float angle=atan(uv.y,uv.x);
        float grain=cell(26.,.5+.21*uv).r;
        float ripple=.07*sin(8.*angle+seed*20.)+.045*sin(19.*angle)+.024*cos(31.*angle+seed);
        float ray=sin(angle*32.+2.*sin(angle*11.)+grain*5.)*.5+.5;
        float edge=sqrt(r2)-ripple*smoothstep(.1,.45,r2)-.18*(grain-.4);
        float core=(1.-smoothstep(.38,.7,edge))*(.48+.25*grain);
        float rim=(1.-smoothstep(.0,.068,abs(edge-.56)))*.32;
        float streaks=(1.-smoothstep(.58,.93,edge))*smoothstep(.10,.43,r2)*ray*ray*.29;
        color=vec4(vec3(.044,.033,.026),1.)*(fade*min(.89,core+rim+streaks));
    } else if(part==1) {
        float dust=max(0.,1.-r2);
        color=vec4(.44,.35,.27,1.)*(dust*dust*fade);
    } else if(part==2) {
        float a=1.-smoothstep(.23,.94,r2+.11*sin(uv.x*12.+seed));
        color=vec4(.105,.078,.057,1.)*(a*fade);
    } else if(part==4) {
        float a=max(0.,1.-r2)*fade;
        color=vec4(2.9,1.24,.34,.45)*a;
    } else {
        float a=exp(-r2*5.)*fade;
        color=vec4(2.3,1.25,.48,.12)*a;
    }
}
