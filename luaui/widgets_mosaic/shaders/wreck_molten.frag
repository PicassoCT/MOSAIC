#version 150 compatibility
uniform sampler2D finishTex;
uniform vec3 burn; // elapsed fraction, flame visibility, individual heat pattern
in vec3 body;
in vec2 uv;
in vec3 fNormal;

// PicassoCT, Journeywar LuaRules/Gadgets/jw_HeatDeathShader.lua (6c212174).
// A car burns once. Avoid wrapping time back to the initial flash at expiry.
vec3 heatDeath(float t)
{
    const vec3 hit = vec3(1.0, 0.8, 0.3);
    const vec3 glowing = vec3(0.9, 0.3, 0.1);
    const vec3 cooldown = vec3(0.4, 0.1, 0.05);
    const vec3 wreck = vec3(0.185, 0.155, 0.155);
    float phase = t * 3.14159265;
    float averageShadow = (dot(fNormal.xy, fNormal.xy) + 2.0 * fNormal.z) / 3.25;
    // Over [0, pi], sin(pi + phase) is -sin(phase). Combine the three
    // terms sharing that wave, retaining the original weights.
    vec3 color = hit * (2.0 * max(0.0, cos(phase)))
               + (glowing * 2.5 - cooldown * 2.0 + wreck) * max(0.0, sin(phase));
    return color * (1.0 - averageShadow);
}

void main()
{
    // truck_vehicleCorpse's center mesh has Z up. Keep the hottest steel
    // under the fire, with the wheels and the ends of the car cooling first.
    vec3 p = (body - vec3(0.0, -2.0, 0.0)) / vec3(13.0, 32.0, 10.0);
    float core = 1.0 - smoothstep(0.05, 1.3, dot(p.xy, p.xy * vec2(0.45, 1.2)));
    float panel = smoothstep(-0.88, -0.15, p.z);
    float soot = dot(texture2D(finishTex, uv).rgb, vec3(0.25, 0.6, 0.15));
    // Stationary hot patches and thin seams follow the body through turns.
    float grain = sin(dot(body, vec3(0.83, 0.41, 1.23)) + burn.z);
    float vein = sin(body.x * 0.54 + sin(body.y * 0.41 + burn.z) * 2.4
                     + body.z * 0.73 + 0.68 * grain + soot * 2.8);
    float seam = 1.0 - smoothstep(0.0, 0.36, abs(vein));
    float warmth = 0.31 + 0.26 * core + 0.17 * panel + 0.25 * soot + 0.14 * seam + 0.042 * grain;
    float hotArea = warmth * smoothstep(0.0, 0.35, warmth - 0.82 * burn.x);
    // Add only emitted light. The engine's soot, team tint and reflections
    // stay in the underlying material and are unchanged after burnout.
    float gain = burn.y * (0.25 + 0.75 * panel) * (1.0 - smoothstep(0.72, 1.0, burn.x));
    gl_FragColor = vec4(heatDeath(burn.x) * hotArea * gain, 0.0);
}
