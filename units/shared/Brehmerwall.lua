
local Brehmerwall = Building:New{
	corpse				= "",
	maxDamage           = 10000,
	mass                = 500,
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
	maxSlope = 50.0,
	levelGround = false,
	blocking =true,
	MetalStorage = 2500,
	upright  = false,

	footprintX = 2,
	footprintZ = 4,
	showNanoFrame= true,
	script 					= "wallscript.lua",
	objectName        	= "brehmerwall.dae",

	name = "Wall",
	description = "Area denial: blocks ground movement; vulnerable to breaching cannon",
	buildPic = "Brehmerwall.png",
	
	customparams = {
		helptext		= "Build on land to block ground traffic.",
		baseclass		= "Building",
		normaltex = "unittextures/CheckPoint_normal.dds",
    },
	
	
	category = [[GROUND BUILDING]],
	}



return lowerkeys({
	--Temp
	["Brehmerwall"] = Brehmerwall:New(),
	
})
