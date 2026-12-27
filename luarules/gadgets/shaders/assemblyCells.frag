#version 150 compatibility
uniform sampler2D diffuseTex;
uniform sampler2D materialTex;
uniform vec3 teamColor;
uniform vec3 sunDirection;
uniform vec3 diffuseLight;
uniform vec3 ambientLight;
uniform vec4 build; // base height, cells per model unit, progress, layer count
in vec3 localPos;
in vec3 worldNormal;
in vec2 uv;

float orderInLayer(vec3 cell) {
    vec3 p = fract(cell * 0.1031);
    p += dot(p, p.yzx + 33.33);
    return fract((p.x + p.y) * p.z);
}

void main() {
    vec3 cell = floor((localPos - vec3(0., build.x, 0.)) * build.y);
    // Stagger two adjacent rows. Stable per cell, even when construction stalls.
    const float stagger = 2.;
    float last = build.w - 1.;
    float layer = clamp(cell.y, 0., last) + stagger * orderInLayer(cell);
    vec4 paint = texture(diffuseTex, uv);
    vec4 material = texture(materialTex, uv);
    if (build.z * (last + stagger) <= layer || material.a < 0.5) discard;
    vec3 base = mix(paint.rgb, teamColor, paint.a);
    float sun = max(dot(normalize(worldNormal), sunDirection), 0.);
    if (!gl_FrontFacing) {
        float inner = 0.26 + 0.22 * abs(dot(normalize(worldNormal), sunDirection));
        gl_FragColor = vec4(vec3(inner), 1.);
        return;
    }
    gl_FragColor = vec4(base * (ambientLight + sun * diffuseLight + material.r), 1.);
}
