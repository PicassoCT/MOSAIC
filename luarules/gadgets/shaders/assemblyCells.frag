#version 150 compatibility
uniform sampler2D diffuseTex;
uniform sampler2D materialTex;
uniform vec3 teamColor;
uniform vec3 sunDirection;
uniform vec3 diffuseLight;
uniform vec3 ambientLight;
uniform vec3 build; // base height, cells per model unit, completed layers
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
    // Stagger four adjacent rows. Stable per cell, even when construction stalls.
    float layer = clamp(cell.y, 0., 29.) + 4. * orderInLayer(cell);
    vec4 paint = texture(diffuseTex, uv);
    vec4 material = texture(materialTex, uv);
    if (build.z <= layer || material.a < 0.5) discard;
    vec3 base = mix(paint.rgb, teamColor, paint.a);
    float sun = max(dot(normalize(worldNormal), sunDirection), 0.);
    if (!gl_FrontFacing) {
        float inner = 0.26 + 0.22 * abs(dot(normalize(worldNormal), sunDirection));
        gl_FragColor = vec4(vec3(inner), 1.);
        return;
    }
    gl_FragColor = vec4(base * (ambientLight + sun * diffuseLight + material.r), 1.);
}
