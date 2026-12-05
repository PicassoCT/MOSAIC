local PotemkinPayload = Abstract:New{
	name 				= "Potemkin Payload (launcher / standoff)",
	description 		= "fake Warhead; deliver to a launcher, or install on a Nimrod, airport or spaceport. Standoff withdraws mobile Protagon military; missile defences remain. Defusal: two godrods after 45s, on host and original factory.",
	maxDamage           = 5000,
	mass                = 5000,
	buildtime			= 5*60,
	buildCostMetal     	= 900,
	buildCostEnergy     = 900,
	explodeAs			= "none",
	script 				= "warheadpayloadscript.lua",
	objectName        	= "WarHeadIcon.dae",
	buildPic 			= "potemkinpayload.png",
	cantBeTransported 	= false,
	alwaysupright		= true,
	iconType 			= "launcher",
	MaxSlope 			= 100,

	customparams = {
		helptext		= "Warhead",
		baseclass		= "Abstract", 
		normaltex = "unittextures/component_atlas_normal.dds",
    },
	
	category = [[GROUND]],
}


return lowerkeys({
	["potemkinpayload"] = PotemkinPayload:New()
})

