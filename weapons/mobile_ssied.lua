local weaponName = "mobile_ssied"
local weaponDef = {
    name = "Standardized Smart Improvised Explosive Device",
      --weaponType=[[Cannon]],
	canAttackGround  = true	,
	proximityPriority  = 2.0,
    reloadtime = 19,
    CameraShake = 6,
    accuracy = 10,
    explosionGenerator = "custom:bigbulletimpact",
    avoidFeature = false,
    avoidFriendly = false,
	collideFriendly  = false,
    commandFire = true,

    ImpulseBoost = 1.2,
    ImpulseFactor = 3,
    damage = {
        default = 1600,
    },
    areaOfEffect = 250,
    craterMult = 0,
    soundHit = "weapons/ssied/explode.ogg",
    --
    turret = true,
    range = 35,
    weaponvelocity = 250,
}

return lowerkeys({ [weaponName] = weaponDef })