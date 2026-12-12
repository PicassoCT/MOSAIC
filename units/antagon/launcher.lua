local Launcher = Building:New{
	corpse				= "",
	maxDamage           = 2000,
	mass                = 500,
	buildCostEnergy     = 5000,
	buildCostMetal      = 5000,
	explodeAs			= "none",

	buildtime			 = 60,
	workerTime = 1.0,
	buildPic = "launcher.png",
	iconType = "launcher",
	Builder = true,
	nanocolor=[[0.20 0.411 0.611]],--
	CanReclaim=false,	
	YardMap ="oooo oooo oooo oooo ",

	footprintX = 4,
	footprintZ = 4,
	buildingMask = 8,
	maxSlope = 50.0,
	levelGround = false,
	blocking =false,
	
	script 					= "launcherscript.lua",
	objectName        	= "launcher.dae",

	name = "Launcher",
	description = "Build ICBM stages to win. Must be half the map's shorter side from allied warhead factories.",

	canCloak =true,
	cloakCost=0.0001,
	ActivateWhenBuilt=1,
	cloakCostMoving =0.0001,
	minCloakDistance = 1.0,
	onoffable=true,
	initCloaked = true,
	decloakOnFire = true,
	cloakTimeout = 5,
	unitRestricted = 2,

	usepiececollisionvolumes = false,
  	collisionVolumeType = "box",
  	collisionvolumescales = "100 70 100",
  	collisionVolumeOffsets  = {0.0, 30.0,  0.0},
	
	customparams = {
		helptext		= "Weapon Launcher. Destroy Helion airspace defences or exhaust their three stored intercepts with cheap decoys or cruise missiles before launching. Launching any decoy or real missile permanently prevents this launcher from cloaking. RPGs and mortars do not consume intercepts.",
		baseclass		= "Building", -- TODO: hacks
		normaltex = "unittextures/component_atlas_normal.dds",
    },
	
		buildoptions = 
	{
		"launcherstep",
        "launcherdecoy"
	},
		category = [[GROUND BUILDING RAIDABLE]],

}

return lowerkeys(
	{
	["launcher"] = Launcher:New()	
	}
)
