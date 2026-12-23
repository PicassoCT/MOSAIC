local house_arab = Building:New{
	corpse					= "",
	maxDamage        	= 3500,
	mass           	= 5000,
	buildCostEnergy    	= 5,
	buildCostMetal    	= 5,
	explodeAs				= "none",
	name = "Housing Block",
	description = "houses civilians",
	buildPic = "house.png",
	iconType = "residential_house",
	Builder					= true,
	levelground				= true,
	FootprintX = 6,
	FootprintZ = 6,
	script 					= "house_arab_script.lua",
	objectName       	= "house_arab.dae",


	isFirePlatform  = true, 
	
	-- 6 x 6 footprint requires exactly 36 yardmap cells (previously 8 x 8).
	YardMap = [[
        yyyyyy
        yyyyyy
        yyyyyy
        yyyyyy
        yyyyyy
        yyyyyy
    ]], 
	

	customparams = {	
		throwsShadow = true,
		normaltex = "unittextures/house_arab_normal.dds",
		helptext			= "Civilian Building",
		baseclass			= "Building", -- TODO: hacks
    },
	
	buildoptions = 
	{
	"civilian_arab0"
	},
	usepiececollisionvolumes = false,
	usepieceboundscache = true,
	-- The line reaches the next building. Cull it with its owning house.
	drawboundsexcludesubtree = "PowerPole1",
	collisionVolumeType = "box",
	collisionvolumescales = "130 50 130",
	collisionVolumeOffsets  = {0.0, 15.0,  0.0},
	category = [[BUILDING RAIDABLE]],

}

return lowerkeys({
	--Temp
	["house_arab0"] = house_arab:New()
	
})
