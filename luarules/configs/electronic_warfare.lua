-- Elmos in the horizontal plane. Air altitude does not increase ECM range.
return {
    honeypotRadius = 160,
    hijackRadius = 180,
    lockSeconds = 1,
    impactDamage = 600,
    impactSpeed = 105, -- elmos per second
    shutdownRadius = 100,
    shutdownSeconds = 30,
    shutdownTargets = {
        launcher=true, warheadfactory=true,
        protagonassembly=true, antagonassembly=true,
    },
}
