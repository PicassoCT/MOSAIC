-- Shared between the operative exposure loop and Prometheus. Depth and speed
-- match OPERATIVE_SWIM in gamedata/movedefs.lua.
return {
    wadeDepth = 1, swimDepth = 8, swimSpeedFactor = 0.30,
    damage = 100, intervalSeconds = 10, cloakCooldownSeconds = 60,
    glideStep = 1.52, dropStep = 0.5,
}
