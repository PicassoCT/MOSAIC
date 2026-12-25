
return { paperflying = {
    paperwhirl = {
            air = true,
            class = [[CSimpleParticleSystem]],
            count = 3,
            ground = true,
            water = true,
            properties = {
            airdrag = 0.97,
            alwaysvisible = false,
            colormap = [[ 
                            0.00 0.00 0.00  0.000
                            1.0 1.0 1.0 1.0
                            1.0 1.0 1.0 1.0
                            1.0 1.0 1.0 1.0
                            0.00 0.00 0.00  0.000
                        ]],
                directional = true,
                emitrot = 0,
                emitrotspread = 10,
                emitvector = [[0, 0.0001, 0]],
                gravity = [[0, 0.001, 0]],
                numparticles = 1,
                particlelife = 320,
                particlelifespread = 25,
                particlesize = 0.75,
                particlesizespread = 0,
                particlespeed = 0,
                particlespeedspread = 0,
                pos = [[0, 10, 0]],
                sizegrowth = 0.0,
                sizemod = 1.00,
                texture = [[paper]],
                alwaysvisible = false,
                useairlos = true
            }
        }
    }
}
