local weaponName = "molotow" --this is the actually maschinegune of the inferno trooper
local spillRadius = 50
local weaponDef = {
	name = "molotow cocktail",
	weaponType = [[Cannon]],

--------------------------------------------------------------
    --Physic/flight path
	range = 150,
    reloadtime = 90,
    weaponVelocity = 320,
    startVelocity = 50,
    weaponAcceleration = 50,

    cameraShake = 12;
    FixedLauncher = true,
    accuracy = 600,
    tolerance = 150,
    tracks = false,
    Turnrate = 16000,
    collideFriendly = true,
    BurnBlow = false,
    highTrajectory = 0,
    collideFeature= true,

    --- -APPEARANCE
 	model = "molotow.s3o",

    explosionGenerator="fireball",
    -- Moving fire trail is rendered by FlamePainter (Light Effects widget).

    --- -TARGETING
    turret = true,
    --CylinderTargetting=true,
    avoidFeature = false,
    avoidFriendly = false,
	soundtrigger = 1,
	fireStarter = 100,
    noSelfDamage = true,

 	--damage
	damage = {
		default = 50,
		heavyarmor = 75,
	},
	areaOfEffect = spillRadius,
    customParams = { spill_radius = spillRadius },
	craterMult = 1,
	impulseFactor = 3.0,

    --?FIXME***

	soundStart = "sounds/weapons/molotow/throw.ogg",
    soundHit = "sounds/weapons/molotow/impact.ogg",

}

return lowerkeys({ [weaponName] = weaponDef })