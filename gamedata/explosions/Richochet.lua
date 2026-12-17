return {
	["Ricochet"] = {
		
		bitmapmuzzleflame = {
			air = true,
			class = [[CBitmapMuzzleFlame]],
			count = 4,
			ground = true,
			underwater = 1,
			water = true,
			properties = {
				colormap = [[0.8 0.5 0.1 0.01	0.9 0.4 0.2 0.01	0.0 0.0 0.0 0.01]],
				dir = [[0.1r0.9r-0.9,0.2r0.8,0.1r0.9r-0.9]],
				frontoffset = 0,
				fronttexture = [[]],
				length = 12,
				sidetexture = [[ricochet2]],
				size = 0.1,
				sizegrowth = 6.01,
				ttl = 15,
			},
		},
		-- One forward streak replaces three coincident draws. Keep the warm
		-- tail bright as it expands and compensate for the lost overlap at
		-- the edges with 5% more linear coverage (same aspect and lifetime).
		sparkstretch = {
			air = true,
			class = [[CBitmapMuzzleFlame]],
			count = 1,
			ground = true,
			underwater = 1,
			water = true,
			properties = {
				colormap = [[
					1 0.96 0.27 0.024   1 0.95 0.34 0.024   1 0.94 0.41 0.024
					1 0.92 0.47 0.024   1 0.90 0.54 0.024   1 0.82 0.41 0.024
					1 0.58 0.27 0.024   0.73 0.30 0.14 0.024   0 0 0 0.024
				]],
				dir = [[dir]],
				frontoffset = 0,
				fronttexture = [[]],
				length = 21,
				sidetexture = [[ricochet]],
				size = 2.1,
				sizegrowth = 3.01,
				ttl = 10,
			},
		},
		sparkstretchOnwards = {
			air = true,
			class = [[CBitmapMuzzleFlame]],
			count = 1,
			ground = true,
			underwater = 1,
			water = true,
			properties = {
				colormap = [[0.8 0.5 0.1 0.01	0.9 0.4 0.2 0.01	0.0 0.0 0.0 0.01]],
				dir = [[dir]],
				frontoffset = 0,
				fronttexture = [[]],
				length = 20,
				sidetexture = [[ricochet2]],
				size = 2,
				sizegrowth = -3.01,
				ttl = 10,
			},
		},
		
		sparkcore = {
			air = true,
			class = [[CBitmapMuzzleFlame]],
			count = 3,
			ground = true,
			underwater = 1,
			water = true,
			properties = {
				colormap = [[0.8 0.5 0.1 0.01	0.9 0.4 0.2 0.01	0.0 0.0 0.0 0.01]],
				dir = [[0.1r0.9r-0.9,0.2r0.8,0.1r0.9r-0.9]],
				frontoffset = 0,
				fronttexture = [[]],
				length = 5,
				sidetexture = [[ricochet]],
				size = 1,
				sizegrowth = 3.01,
				ttl = 10,
			},
		},
		
		
		
	},
	
}
