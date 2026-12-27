
local Spycam = Building:New{
	corpse				= "",
	maxDamage           = 10,
	mass                = 50,
	buildCostEnergy     = 100,
	buildCostMetal      = 50,
	explodeAs			= "none",
	buildTime =    3,
	nanocolor=[[0.20 0.411 0.611]], --
	YardMap =    [[o]],
	buildingMask = 8,
	maxSlope = 50.0,
	levelGround = false,
	blocking =false,
	sightDistance = 100,
	upright  = false,

	footprintX = 1,
	footprintZ = 1,
	showNanoFrame= true,
	script 				= "spycamscript.lua",
	objectName        	= "spycam.dae",

	name = "Argus | Spot Bombers",
	description = "Spots disguised bombers in its viewing cone. Sight 100. No civilian fee.",
	buildPic = "argus.png",
	
	customparams = {
		helptext		= "Cheap street camera. Watches for disguised bombers. Does not disrupt production.",
		baseclass		= "Building",
		ecmhackable		= true,
    },
	
	
	category = [[GROUND BUILDING SURVEILANCE]],
	}



local cfg=VFS.Include("luarules/configs/mass_surveillance.lua")
-- Keep this out of SURVEILANCE. That category identifies disguised bombers.
local MassSurveillance=Building:New{
    name="Mass Surveillance | Halt Production",
    description="Stops enemy production within "..cfg.shutdown..". No cloak detection. Civilian entries fund Antagon. Zappable.",
    objectName="mass_surveillance.dae", script="mass_surveillance.lua",
    buildPic="mass_surveillance.png", iconType="masssurveillance",
    maxDamage=240, mass=250, buildTime=25, buildCostMetal=500, buildCostEnergy=500,
    metalStorage=0, corpse="", explodeAs="none",
    footprintX=1, footprintZ=1, yardMap="o", buildingMask=8,
    blocking=false, levelGround=false, maxSlope=50, upright=true,
    canCloak=false, initCloaked=false, stealth=false, activateWhenBuilt=true,
    sightDistance=cfg.sight, airSightDistance=cfg.sight, sightEmitHeight=49,
    usePieceCollisionVolumes=false, collisionVolumeType="cylY",
    collisionVolumeScales="9 54 9", collisionVolumeOffsets="0 27 0",
    category="GROUND BUILDING",
    customParams={baseclass="Building",helptext="Build inside a completed civilian courtyard. Ordinary sight "
        ..cfg.sight..". Pauses enemy factories within "..cfg.shutdown
        ..". Does not expose disguises. Each civilian entry earns Antagon half a checkpoint fee."},
}

return lowerkeys({
    spycam=Spycam:New(),
    masssurveillance=MassSurveillance,
})
