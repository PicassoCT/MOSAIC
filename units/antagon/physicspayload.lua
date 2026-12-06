local PhysicsPayload = Abstract:New{
	name 				= "Rocket Payload (launcher / standoff)",
	description 		= "Diamond Anvil Cascadefusion / Anti-Matter - Warhead; transport vehicles are limited to civilian walking speed. Deliver to a launcher, or install on a Nimrod, airport or spaceport. Standoff withdraws mobile Protagon military; missile defences remain. Defusal: two godrods after 45s, on host and original factory.",
	maxDamage           = 5000,
	mass                = 5000,
	buildtime			= 5*60,
	buildCostMetal     	= 9000,
	buildCostEnergy     = 9000,
	script 				= "warheadpayloadscript.lua",
	objectName        	= "WarHeadIcon.dae",
	buildPic 			= "physicalpayload.png",
	cantBeTransported 	= false,
	alwaysupright		= true,
	iconType 			= "launcher",
	MaxSlope 			= 100,
	--"explodeAs"			= "commanderexplosion",

	customparams = {
		helptext		= "Warhead",
		baseclass		= "Abstract", 
		normaltex = "unittextures/component_atlas_normal.dds",
    },
	
	category = [[GROUND]],
}


return lowerkeys({
	["physicspayload"] = PhysicsPayload:New()
})

