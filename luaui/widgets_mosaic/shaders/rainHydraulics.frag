#version 150 compatibility
// Water transport only, adapted from Jako & Toth, Fast Hydraulic and Thermal
// Erosion on GPU (2011). One tick is 0.1 s. Flux is water depth transferred
// per tick through the -X, +X, -Z, +Z faces, in that order.
uniform sampler2D heightTex;
uniform sampler2D stateTex;
uniform sampler2D fluxTex;
uniform float waterPass;
uniform float firstStep;
uniform float rainAmount;

const ivec2 X = ivec2(1,0);
const ivec2 Z = ivec2(0,1);

float ground(ivec2 cell) {
    // Recoil's heightmap has a corner sample at each end of both axes.
    vec2 grid = vec2(textureSize(stateTex,0));
    vec2 size = vec2(textureSize(heightTex,0));
    vec2 uv = (vec2(cell)+0.5)/grid;
    return textureLod(heightTex,(uv*(size-1.0)+0.5)/size,0.0).r;
}

vec4 previous(ivec2 cell) {
    return firstStep > 0.5 ? vec4(0.0) : texelFetch(stateTex,cell,0);
}

float surface(ivec2 cell) {
    float h = ground(cell);
    return h > 0.0 ? h + previous(cell).a : 0.0;
}

void main() {
    ivec2 cell = ivec2(gl_FragCoord.xy);
    ivec2 last = textureSize(stateTex,0)-1;
    float h = ground(cell);
    // Sea cells absorb runoff. The four outer map edges are closed.
    if (h <= 0.0) {
        gl_FragColor = vec4(0.0);
        return;
    }
    vec4 old = previous(cell);
    float available = old.a + 0.005*rainAmount;
    if (waterPass < 0.5) {
        vec4 adjacent = vec4(surface(max(cell-X,ivec2(0))),surface(min(cell+X,last)),
                             surface(max(cell-Z,ivec2(0))),surface(min(cell+Z,last)));
        vec4 pipes = firstStep > 0.5 ? vec4(0.0) : texelFetch(fluxTex,cell,0);
        // Damped inertia plus pressure from the free surface, including ponds.
        // Limit the sum, preserving the split even on a steep, nearly dry cell.
        pipes = max(0.60*pipes + 0.125*((h+old.a)-adjacent),vec4(0.0));
        gl_FragColor = pipes * min(1.0,0.80*available/max(dot(pipes,vec4(1.0)),1e-8));
        return;
    }

    vec4 outgoing = texelFetch(fluxTex,cell,0);
    vec4 incoming = vec4(
        cell.x > 0      ? texelFetch(fluxTex,cell-X,0).y : 0.0,
        cell.x < last.x ? texelFetch(fluxTex,cell+X,0).x : 0.0,
        cell.y > 0      ? texelFetch(fluxTex,cell-Z,0).w : 0.0,
        cell.y < last.y ? texelFetch(fluxTex,cell+Z,0).z : 0.0);
    // Infiltration limits a uniformly wet plain to ~0.6 units of standing water.
    float depth = max(0.0,available + dot(incoming-outgoing,vec4(1.0))) * 0.9917;
    vec4 net = outgoing-incoming;
    vec2 discharge = 0.5*(net.yw-net.xz);
    // Smooth the signed discharge before normalizing, so opposing streams
    // cancel at a confluence instead of generating an arbitrary heading.
    vec2 flow = mix(old.rg*old.b,discharge/(0.04+length(discharge)),0.32);
    float strength = length(flow);
    gl_FragColor = vec4(flow/max(strength,1e-6),strength,depth);
}
