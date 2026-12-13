
local Barricade = Building:New{
	corpse				= "",
	maxDamage           = 10000,
	mass                = 5500,
	buildCostEnergy     = 100,
	buildCostMetal      = 50,
	explodeAs			= "none",


	buildTime =    20,
	Builder = true,
	nanocolor=[[0.20 0.411 0.611]], --
	CanReclaim=false,	

	workerTime = 0.065,
	YardMap =    [[oo
				   oo
				   oo
				   oo]],
	buildingMask = 1,
	maxWaterDepth = 0,
	MaxSlope = 50,
	MetalStorage = 2500,
	upright = false,

	footprintX = 2,
	footprintZ = 4,
	showNanoFrame= true,
	script 					= "barricadescript.lua",
	objectName        	= "barricade.dae",
	pushResistant = true,

	name = "Add hoc fortification",
	description = "Area denial: channels ground forces into defended approaches",
	buildPic = "barricade.png",
	iconType = "barricade",
	
	customparams = {
		helptext		= "Build on land to block ground traffic.",
		baseclass		= "Building",
		normaltex = "unittextures/CheckPoint_normal.dds",
    },
	
	
	category = [[GROUND BUILDING]],
	}



return lowerkeys({
	--Temp
	["barricade"] = Barricade:New(),
	
})
