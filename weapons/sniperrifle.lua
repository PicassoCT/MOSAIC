---http://springrts.com/wiki/Weapon_Variables#Cannon_.28Plasma.29_Visuals
local weaponName = "sniperrifle"
local weaponDef = {
	name = "barret-s64",

	weaponType = [[MissileLauncher]],

	
	model="sniperProj.s3o",
	soundStart = "sounds/weapons/sniper/sniperFire.ogg",
	soundHit= "sounds/weapons/sniper/sniperHit.wav",
	noSelfDamage = true,
	-- Apply a bullet hit directly, without a second blast-radius test on the hit piece.
	impactOnly = true,
	areaOfEffect = 1,
	--physics
	startVelocity  = 2400,
	weaponAcceleration = 100,
	
	weaponVelocity = 2450,
	reloadtime = 40,
	range = 1024,
	sprayAngle = 1,
	tolerance = 50,
	turret = true,
	craterMult = 50,	 
	PredictBoost			 =0.6,
	soundtrigger=1,
	--behaviour
	commandFire= true,
	tracks = false,
	avoidFriendly = true,
	avoidNeutral = true,
	--appearance
	rgbColor = [[0.5 0.5 0.5]],		 	 
	size = 12,

	

	----------------------------------------------------------------
	ImpulseBoost=2.8,
	impulseFactor = 10,
	areaOfEffect = 1,
	damage = {
		default = 580,
		HeavyArmor =480,
	},	 
	
	smokeTrail = false,
    CegTag = "shelltunnel",
}
return lowerkeys({[weaponName] = weaponDef})