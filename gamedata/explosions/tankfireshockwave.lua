-- One short expanding pressure front below the muzzle, visible only in LOS.
return {
  tankfireshockwave = {
    groundflash = {
      class = [[CSimpleGroundFlash]], count = 1,
      ground = true, water = true,
      properties = {
        colormap = [[0.28 0.24 0.18 0.36   0.11 0.10 0.085 0.16   0 0 0 0]],
        size = 6, sizegrowth = 4.5, texture = [[groundring]], ttl = 9,
      },
    },
  },
}
