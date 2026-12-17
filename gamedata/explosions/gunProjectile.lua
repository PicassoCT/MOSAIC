return {
  ["gunprojectile"] = {
  
  fakelight = {
      air                = false,
      class              = [[CSimpleGroundFlash]],
      count              = 0,
      ground             = true,
      water              = false,
      properties = {
        colormap           = [[1 0.4 0.7 1  1 0.6 0.12 1    0 0 0 0.1]],
        size               = [[8 r-5]],
        sizegrowth         = [[2 r-3]],
        texture            = [[ar2groundflash]],
        ttl                = [[9 r4 r-4]],
      },
    },  

               
       
    -- Keep both speeds and compensate for fewer particles over the six-frame fade.
    Flash = {
      air                = true,
      class              = [[CSimpleParticleSystem]],
      count              = 1,
      ground             = true,
      water              = false,
        alwaysvisible = true,
      properties = {
        airdrag            = 1,
        colormap           = [[
          1 0.75 0.375 0.01   1 0.75 0.30 0.01   1 0.75 0.225 0.01
          1 0.75 0.15 0.01   0.833 0.50 0.10 0.01   0.417 0.25 0.05 0.01
          0 0 0 0.01
        ]],
        directional        = true,
        emitrot            = 0,
        emitrotspread      = 0,
        emitvector         = [[dir]],
        gravity            = [[0, 0, 0]],
        numparticles       = 4,
        particlelife       = 6,
        particlelifespread = 0,
        particlesize       = 0.5,
        particlesizespread = 1,
        particlespeed      = 0.05,
        particlespeedspread = 0.05,
        pos                = [[0, 0, 0]],
        sizegrowth         = [[0.6 r.35]],
        sizemod            = 1.0,
        texture            = [[gunshot]],
        useairlos          = false,
      },
    },
            Flash2 = {
      air                = true,
      class              = [[CSimpleParticleSystem]],
      count              = 1,
      ground             = true,
      water              = false,
      alwaysvisible = true,
      properties = {
        airdrag            = 1,
        colormap           = [[
          1 0.50 0.375 0.01   1 0.583 0.30 0.01   1 0.667 0.225 0.01
          1 0.75 0.15 0.01   0.833 0.50 0.10 0.01   0.417 0.25 0.05 0.01
          0 0 0 0.01
        ]],
        directional        = true,
        emitrot            = 0,
        emitrotspread      = 0,
        emitvector         = [[dir]],
        gravity            = [[0, 0, 0]],
        numparticles       = 4,
        particlelife       = 6,
        particlelifespread = 0,
        particlesize       = 0.5,
        particlesizespread = 1,
        particlespeed      = 0.1,
        particlespeedspread = 0,
        pos                = [[0, 0, 0]],
        sizegrowth         = [[0.6 r.35]],
        sizemod            = 1.0,
        texture            = [[gunshot]],
        useairlos          = false,
      },
    },
 
       
 
       
  },
 
}