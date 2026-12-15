local cfg = VFS.Include("luarules/configs/electronic_warfare.lua")

-- Recoil calls FireWeapon before iterating the projectiles in a salvo.
-- The script starts a lock. There is no physical hit on the civilian.
return lowerkeys({
    ecmvtolhack = {
        name = "Hack civilian VTOL",
        weaponType = "Melee",
        commandFire = true,
        turret = true,
        canAttackGround = true, -- click underneath a passing air taxi
        range = cfg.hijackRadius,
        heightMod = 0,
        cylinderTargeting = 8,
        reloadTime = cfg.lockSeconds, -- a successful lock consumes the ECM
        projectiles = 0,
        damage = {default = 0},
        impulseFactor = 0,
        weaponVelocity = 10000,
        leadLimit = 0,
        targetMoveError = 0,
        avoidFriendly = false,
        avoidNeutral = false,
        avoidGround = false,
    },
})
