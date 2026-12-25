local OperativePropagator = Human:New{
	maxDamage         	  	= 750,
	mass                	= 100,
	buildCostEnergy    	  	= 500,
	buildCostMetal     	  	= 2000,
	buildPic 				= "operativepropagator.png",
	iconType 				="operativepropagator",
	explodeAs				= "none",
	name 					= "Propagator",
	corpse = "bodybag",
	description= "Propaganda Operative <recruits Agents/ builds Safehouses / interrogates Intruders>",
	Acceleration = 0.4,
	BrakeRate = 0.3,
	TurnRate = 900,
	MaxVelocity = 2.2,
	MetalStorage = 5000,
	metalMake  = 3,
	energyMake = 1,
	buildtime = 60,
	floater = true,
    movementClass = "OPERATIVE_SWIM",
    maxWaterDepth = 100000,
    waterline = 0,
	
	--orders
	canMove					  = true,
	CanAttack = true,
	CanGuard = true,

	CanMove = true,
	CanPatrol = true,
	CanStop = true,
	script 				= "operativePropagatorScript.lua",
	objectName        	= "operative_propagator.dae",

	
	sightDistance = 100,
	Builder = true,
	nanocolor=[[0.20 0.411 0.611]],--
	CanReclaim=false,	
	workerTime = 1.0,
	buildDistance = 90,
	terraformSpeed = 350,
	showNanoFrame= true,
	onoffable = false,
	transportByEnemy  = true,
	releaseHeld = true, -- a hostage survives when the operative is killed

	--cloaking behaviour
	canCloak =true,
	cloakCost=0.0001,
	cloakCostMoving =0.0001,
	cloakTimeout =  360,
	cloakCostMoving = 0,
	minCloakDistance = 0,
	initCloaked = false,
	stealth= true,
	canSelfDestruct = true, -- Ctrl+D is intercepted by the betrayal gadget
	
	buildoptions = 
	{
		"antagonsafehouse",
		"armsdealersmuggleroutpost",
		"checkpoint",
		"barricade",
		"brehmerwall",

		"spycam",
		"air_copter_scoutlett",			
		"icon_cybercrime",
		"icon_field_material",
		"icon_bribe",

		"air_parachut",
		"stealvehicleicon",
		"icon_investigation",
		"recruitcivilian",

		"ground_turret_ssied",
		"ground_carstop"		
	},

	customParams = {
		helptext		= "Propaganda Operative",
		baseclass		= "Human", -- TODO: hacks
				normaltex = "unittextures/operative_propagator_normal.dds",
    },
	category = "GROUND ARRESTABLE CLOSECOMBATABLE",
	
	fireState= 1,
	
	weapons={
			[1]={
				name  = "raidarrest", --prevents other weapon usage
				onlyTargetCategory = [[RAIDABLE]],
				},				
			[2]={
				name  = "stunpistol",
				onlyTargetCategory = [[GROUND ARRESTABLE]],
			},
			[3]={
				name  = "closecombat",
				onlyTargetCategory = [[CLOSECOMBATABLE]],
				noChaseCategory = [[CLOSECOMBATABLE]],
				}
			},	
	
	sfxtypes = {
		explosiongenerators = {
			"custom:gunmuzzle",
			"custom:pistolmuzzle"
			},
		},
		
	category = [[GROUND ARRESTABLE CLOSECOMBATABLE]],
}


return lowerkeys({
	--Temp
	["operativepropagator"] = OperativePropagator:New(),
	
})
