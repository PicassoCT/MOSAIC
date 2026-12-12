local BuildLauncherStep = Abstract:New{
	name 				= "Launcherstage",
	description 		= "work towards a complete Hyperfast ICBM and end the game",
	maxDamage           = 500,
	mass                = 500,
	buildtime			= 2*60, -- seven stages: 14 minutes with continuous funding
	buildCostMetal     	= 5000,
	buildCostEnergy     = 5000,
	explodeAs			= "none",
	script 				= "launcherstepscript.lua",
	objectName        	= "launcherstep.dae",
	buildPic = "launcherstep.png",

	
	iconType 			= "launcher",

	canCloak 			= true,
	cloakCost 			= 0.0001,
	ActivateWhenBuilt	= 1,
	cloakCostMoving 	= 0.0001,
	minCloakDistance 	= -1,
	onoffable			= true,
	initCloaked 		= true,
	decloakOnFire 		= false,
	cloakTimeout 		= 5,
	MaxSlope 			= 100,

	customparams = {
		helptext		= "Launcher step",
		baseclass		= "Abstract", 
		normaltex = "unittextures/testtex2.dds",
    },
	
	category = [[NOTARGET]],
}


return lowerkeys({
	["launcherstep"] = BuildLauncherStep:New()
})

