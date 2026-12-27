-- Local overpressure dust only. The shot ribbon supplies the directional flash.
return {
  tankgunmuzzle = {
    dirt = {
      air = true, ground = true, water = true,
      class = [[CSimpleParticleSystem]], count = 1,
      properties = {
        airdrag = .86,
        colormap = [[0.10 0.083 0.064 0.20   0.065 0.056 0.048 0.13   0 0 0 0]],
        directional = false, emitrot = 83, emitrotspread = 4,
        emitvector = [[0, 1, 0]], gravity = [[0, 0.015, 0]],
        numparticles = 4, particlelife = 11, particlelifespread = 3,
        particlesize = 5, particlesizespread = 1,
        particlespeed = 1.1, particlespeedspread = .35,
        pos = [[0, 0, 0]], sizegrowth = .43, sizemod = 1,
        texture = [[dirt2]], useairlos = false,
      },
    },
  },
}
