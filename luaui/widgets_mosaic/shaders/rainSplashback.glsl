// Only the closest bead in each row can cover this point. Vary the launch
// speed and size per sector, keeping each droplet stable as it travels.
float splashBeads(vec2 offset, float radius, float count, float rotation) {
    float angle = atan(offset.y, offset.x == 0.0 ? 0.00001 : offset.x);
    float sector = fract(angle / (2.0 * PI) + rotation) * count;
    vec2 seed = fract(floor(sector) * vec2(0.618, 0.382) + rotation * vec2(31.0, 17.0));
    float reach = 0.76 + 0.38 * seed.x;
    float radial = length(offset) / radius - reach;
    float arc = (fract(sector) - 0.5) * (2.0 * PI / count) * reach;
    float width = (PI / count) * reach * (0.87 + 0.13 * seed.y);
    float d2 = (radial * radial + arc * arc) / (width * width);
    return max(0.0, 1.0 - d2);
}

// X is the rebounding spray. Y is the pale mist left on the surface.
vec2 splashFlash(vec2 position, vec3 toEye, float pixel, float spacing, float clock) {
    vec2 grid = position / spacing;
    // Interpolating neighbouring start times synchronizes whole streets.
    vec3 seed = textureLod(noisetex, (floor(grid) + 0.5) / 256.0, 0.0).rgb;
    if (seed.r <= 0.60) return vec2(0.0);
    float age = fract(clock * (0.77 + 0.33 * seed.b) + seed.g + 0.62);
    float blur = smoothstep(0.06, 0.19, pixel / spacing);
    if (age >= (blur < 1.0 ? 0.46 : 0.26)) return vec2(0.0);

    // Reserve room for the expanding crown inside its own noise cell.
    vec2 centre = 0.5 + (fract(seed.bg * vec2(17.0, 31.0)) - 0.5) * 0.32;
    vec2 base = fract(grid) - centre;
    float distanceFromHit = length(base);
    if (distanceFromHit > 0.34) return vec2(0.0);

    // The soft rim spreads along the ground and dissipates after the beads
    // land. Fade it out as the hole in the centre becomes too small to see.
    float strength = smoothstep(0.60, 0.88, seed.r);
    float fog = 0.0;
    if (blur < 1.0) {
        float remaining = 1.0 - age / 0.46;
        float rim = 0.23 - 0.16 * remaining * remaining * remaining;
        float width = 0.11 - 0.05 * remaining;
        fog = 1.0 - smoothstep(0.0, width, abs(distanceFromHit - rim));
        fog *= 0.26 * (1.0 - blur) * smoothstep(0.01, 0.13, age)
            * (1.0 - smoothstep(0.20, 0.46, age));
        if (age >= 0.26) return vec2(0.0, strength * fog);
    }

    // Project a short rise and fall onto the existing wet surface. The mist
    // stays close to the impact while the two rows rebound to different heights.
    float t = age / 0.26;
    float lift = 4.0 * t * (1.0 - t);
    vec2 rise = toEye.xz * (0.085 * lift);
    float radius = 0.055 + 0.13 * t * (2.0 - t);
    float mist = 1.0 - smoothstep(0.0, radius + 0.12, length(base + 0.25 * rise));

    // Blend unresolved beads into one soft glint before they start to alias.
    float spray = 1.0 - smoothstep(0.05, 0.23, length(base + 0.5 * rise));
    if (blur < 1.0) {
        float high = splashBeads(base + rise, radius, 9.0, seed.b);
        float low = splashBeads(base + 0.36 * rise, 0.88 * radius, 12.0, seed.g);
        spray = mix(1.8 * high + 1.3 * low, spray, blur);
    }
    float pulse = smoothstep(0.0, 0.035, age) * (1.0 - smoothstep(0.075, 0.26, age));
    // Limit overlapping highlights, including the shoreline alpha contribution.
    return strength * vec2(min(2.0, pulse * spray + 0.44 * lift * mist), fog);
}

vec2 rainSplashback(vec2 position, vec3 toEye, float pixel) {
    if (rainPercent <= 0.001 || rainAltitude >= 4600.0) return vec2(0.0);

    // Crossfade fixed world scales. Changing the UV scale during zoom would
    // slide every flash across the pavement. Only the transition samples both.
    float coarse = smoothstep(225.0, 650.0, rainAltitude);
    vec2 flash = vec2(0.0);
    if (coarse < 1.0) flash += (1.0 - coarse) * splashFlash(position, toEye, pixel, 0.87, time);
    if (coarse > 0.0) flash += coarse * splashFlash(position, toEye, pixel, 6.0, time);
    return flash * (1.0 - smoothstep(3200.0, 4600.0, rainAltitude));
}

// Whiten the mist up to the brightest available channel. A dark patch
// stays dark and a monochromatic streetlight still tints the whole impact.
vec3 splashLight(vec2 splash, vec3 light) {
    float peak = max(light.r, max(light.g, light.b));
    return splash.x * light + splash.y * min(1.7 * light, vec3(peak));
}

// Concentrated flows still flash where they hit the shore. Use the visible
// bank's own slope and channel mask, without searching neighbouring depths.
vec4 drawRunoffSpray(vec3 surface, vec3 normal) {
    if (rainIsolation > 2.5 || terrainWetness <= 0.7 || rainAltitude >= 1100.0 ||
        normal.y < 0.25 || surface.y <= TERRAIN_SHORE_CLEAR_HEIGHT || surface.y >= 6.0)
        return NONE;

    float distanceToEye = length(surface - eyePos);
    float fade = 1.0 - smoothstep(500.0, 1100.0, distanceToEye);
    if (fade <= 0.0 || terrainImpactCue(surface, normal) <= 0.0) return NONE;
    float strength = terrainRunoffSpray(surface, normal);
    if (strength < 0.03) return NONE;

    vec3 toEye = (eyePos - surface) / max(distanceToEye, 0.001);
    vec2 flash = splashFlash(surface.xz, toEye, distanceToEye / viewPortSize.y, 0.87, terrainFlowTime);
    float total = flash.x + flash.y;
    if (total <= 0.0) return NONE;
    vec3 light = max(sunCol, vec3(0)) * 0.65 + max(skyCol, vec3(0)) * 0.7;
    if (rainLightActive > 0.5) light += rainLocalLight(surface);
    return vec4(splashLight(flash / total, light / (vec3(1) + light)), 0.4 * total * strength * fade);
}
