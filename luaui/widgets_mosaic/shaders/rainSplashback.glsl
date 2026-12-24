// Fetch one unfiltered seed per impact. Interpolating neighbouring start
// times makes most of the street brighten and dim in phase. The mask below
// softens the expanding highlight while its centre stays fixed in world space.
float splashFlash(vec2 position, float spacing, float clock) {
    vec2 grid = position / spacing;
    vec3 seed = textureLod(noisetex, (floor(grid) + 0.5) / 256.0, 0.0).rgb;
    float age = fract(clock * (0.77 + 0.33 * seed.b) + seed.g + 0.62);
    float pulse = smoothstep(0.0, 0.035, age) * (1.0 - smoothstep(0.075, 0.26, age));
    vec2 centre = 0.5 + (fract(seed.bg * vec2(17.0, 31.0)) - 0.5) * 0.36;
    float radius = 0.04 + 0.19 * smoothstep(0.0, 0.22, age);
    float rim = 1.0 - smoothstep(0.025, 0.105, abs(length(fract(grid) - centre) - radius));
    return smoothstep(0.60, 0.88, seed.r) * pulse * rim;
}

float rainSplashback(vec2 position) {
    if (rainPercent <= 0.001 || rainAltitude >= 4600.0) return 0.0;

    // Crossfade fixed world scales. Changing the UV scale during zoom would
    // slide every flash across the pavement. Only the transition samples both.
    float coarse = smoothstep(225.0, 650.0, rainAltitude);
    float flash = 0.0;
    if (coarse < 1.0) flash += (1.0 - coarse) * splashFlash(position, 0.87, time);
    if (coarse > 0.0) flash += coarse * splashFlash(position, 6.0, time);
    return flash * (1.0 - smoothstep(3200.0, 4600.0, rainAltitude));
}

// Concentrated flows still flash where they hit the shore. Use the visible
// bank's own slope and channel mask, without searching neighbouring depths.
vec4 drawRunoffSpray(vec3 surface, vec3 normal) {
    if (rainIsolation > 2.5 || terrainWetness <= 0.7 || rainAltitude >= 1100.0 ||
        normal.y < 0.25 || surface.y <= TERRAIN_SHORE_CLEAR_HEIGHT || surface.y >= 6.0)
        return NONE;

    float fade = 1.0 - smoothstep(500.0, 1100.0, length(surface - eyePos));
    if (fade <= 0.0 || terrainImpactCue(surface, normal) <= 0.0) return NONE;
    float strength = terrainRunoffSpray(surface, normal);
    if (strength < 0.03) return NONE;

    float flash = splashFlash(surface.xz, 0.87, terrainFlowTime);
    vec3 light = max(sunCol, vec3(0)) * 0.65 + max(skyCol, vec3(0)) * 0.7;
    if (rainLightActive > 0.5) light += rainLocalLight(surface);
    return vec4(light / (vec3(1) + light), 0.4 * flash * strength * fade);
}
