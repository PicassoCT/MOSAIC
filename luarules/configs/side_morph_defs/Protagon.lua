local helion = VFS.Include('luarules/configs/helion.lua')
local economy = VFS.Include('luarules/configs/material_economy.lua')

local protagonDefs = {
   	protagonsafehouse = {
		{
			into = 'propagandaserver',
			metal = 1000,
			energy = 1000,
			time = 30,
			name = 'Propagandaserver',
			text = 'Creates currency and ressources for your side',
			facing = true,
		},	
		{
			into = 'nimrod',
			metal = 1500,
			energy = 3500,
			time = 60,
			name = 'Nimrod',
			text = 'Orbital Railgun',
			facing = true,
		},		
		{
			into = 'protagonassembly',
			metal = 2500,
			energy = 5000,
			time = 60,
			name = 'Automatic Assembly',
			text = 'Builds automated units',
			facing = true,
		},	
			{
			into = 'aicore',
			metal = 5000,
			energy = 2500,
			time = 7*60,
			name = 'AICore',
			text = 'builds electronic warfare units',
			facing = true,
		},		
		{
			into = 'armybase',
			metal = 10000,
			energy = 2500,
			time = 7*60,
			name = 'Military Base',
			text = 'supplies heavy assault and air vehicles',
			facing = true,
		},			
		
	},

}

protagonDefs[helion.morphFrom] = {{
    into = helion.name,
    metal = helion.buildMoney,
    energy = helion.buildMaterial * economy.protagonMaterialMultiplier,
    time = helion.buildTime,
    name = 'Helion Laser Airspace Blockade',
    text = 'Convert this military base into an uncloaked airspace defence. Starts with no intercepts; manufacture them afterward.',
    facing = true,
}}

return protagonDefs
