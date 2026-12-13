-- A white-hot flash and cooling fragments at beam contact, visible in air LOS.
return {
    orbital_scorch = {
        flash = {
            air = true, ground = true, water = true,
            class = [[heatcloud]], count = 1,
            properties = {
                useairlos = true, texture = [[flare]],
                heat = 12, maxheat = 12, heatfalloff = 1.5,
                size = 14, sizegrowth = 3, pos = [[0, 0, 0]], speed = [[0, 0, 0]],
            },
        },
        embers = {
            air = true, ground = true, water = true,
            class = [[CSimpleParticleSystem]], count = 1,
            properties = {
                useairlos = true, texture = [[fireSparks]], directional = true,
                colormap = [[1 1 0.92 0.8   1 0.56 0.1 0.65   0.62 0.09 0.02 0.3   0 0 0 0]],
                airdrag = 0.94, gravity = [[0, -0.15, 0]], pos = [[0, 0, 0]],
                emitvector = [[0, 1, 0]], emitrot = 75, emitrotspread = 65,
                numparticles = 22, particlelife = 12, particlelifespread = 18,
                particlesize = 3, particlesizespread = 4, sizegrowth = -0.08, sizemod = 1,
                particlespeed = 1.5, particlespeedspread = 4,
            },
        },
    },
}
