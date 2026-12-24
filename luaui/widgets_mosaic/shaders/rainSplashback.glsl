// The two channels of the existing 256px noise texture choose the strength
// and phase of each impact. Only time changes, so panning keeps it in place.
float splashFlash(vec2 position, float texelSize, float clock) {
    vec2 seed = textureLod(noisetex, position / (256.0 * texelSize), 0.0).rg;
    float phase = abs(fract(clock * 0.9 + seed.g) - 0.5);
    return smoothstep(0.66, 0.93, seed.r) * (1.0 - smoothstep(0.02, 0.19, phase));
}

float rainSplashback(vec2 position) {
    if (rainPercent <= 0.001 || rainAltitude >= 4600.0) return 0.0;

    // Crossfade fixed world scales. Changing the UV scale during zoom would
    // slide every flash across the pavement. Only the transition samples both.
    float coarse = smoothstep(225.0, 650.0, rainAltitude);
    float flash = 0.0;
    if (coarse < 1.0) flash += (1.0 - coarse) * splashFlash(position, 0.29, time);
    if (coarse > 0.0) flash += coarse * splashFlash(position, 3.0, time);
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

    float flash = splashFlash(surface.xz, 0.29, terrainFlowTime);
    vec3 light = max(sunCol, vec3(0)) * 0.65 + max(skyCol, vec3(0)) * 0.7;
    if (rainLightActive > 0.5) light += rainLocalLight(surface);
    return vec4(light / (vec3(1) + light), 0.4 * flash * strength * fade);
}
