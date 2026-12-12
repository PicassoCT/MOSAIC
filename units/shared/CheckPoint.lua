
local confiscation = VFS.Include('luarules/configs/material_economy.lua').checkpointConfiscation
local Checkpoint = Building:New{
	corpse				= "",
	maxDamage           = 500,
	mass                = 5000,
	buildCostEnergy     = 500,
	buildCostMetal      = 100,
	explodeAs			= "none",


	buildTime =    40,
	Builder = true,
	nanocolor=[[0.20 0.411 0.611]], --
	CanReclaim=false,	
	workerTime = 0.0,
	YardMap = [[oooooooo
				yyyyyyyy
				yyyyyyyy
				yyyyyyyy
				yyyyyyyy
				yyyyyyyy
				yyyyyyyy
				oooooooo
				]],
	buildingMask = 1,			
	maxSlope = 50.0,
	levelGround = false,
	blocking =false,
	MetalStorage = 2500,
	footprintX = 8,
	footprintZ = 8,

	usepiececollisionvolumes = false,
  	collisionVolumeType = "box",
  	collisionvolumescales = "100 50 100",
  	collisionVolumeOffsets  = {0.0, 25.0,  0.0},

	showNanoFrame = true,
	script 					= "checkpointscript.lua",
	objectName        	= "CheckPoint.dae",
	canCloak = false,
	name = "Checkpoint",
	description = "Reveals disguised units. Antagon confiscates civilian cargo in crises; Protagon evacuates civilians during anarchy.",
	buildPic = "CheckPoint.png",
	usepiececollisionvolumes = false,
	
	customparams = {
		helptext		= "Antagon: completed, active checkpoints confiscate nearby Gaia civilian truck payloads during crises, blockades and standoffs. Each load disappears and yields " .. confiscation.materialPerPayload .. " material; the truck survives. Player-owned trucks, weapons and operatives are excluded. Protagon: an enabled, completed checkpoint within 256 map units of a border is a protected evacuation exit during anarchy. Each rescued civilian earns 25 money; refugee trucks include their surviving passengers.",
		baseclass		= "Building",
		normaltex = "unittextures/CheckPoint_normal.dds",
    },
	
	onoffable = true,
	activatewhenbuilt = true,

	category = [[GROUND BUILDING]],
	}



return lowerkeys({
	--Temp
	["checkpoint"] = Checkpoint:New(),
	
})
