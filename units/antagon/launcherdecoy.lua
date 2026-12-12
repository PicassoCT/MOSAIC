local cfg = VFS.Include('luarules/configs/launcher_decoy.lua')
return lowerkeys({launcherdecoy = Abstract:New{
    name = 'Decoy missile',
    description = 'Unarmed launch: draw one Helion intercept (' .. cfg.buildTime .. ' seconds)',
    objectName = 'launcherICBM.dae', script = 'launcherdecoyscript.lua',
    buildPic = 'launcherstep.png', iconType = 'launcher',
    buildCostMetal = cfg.money, buildCostEnergy = cfg.material, buildTime = cfg.buildTime,
    maxDamage = 30, mass = 100, corpse = '', explodeAs = 'none', selfDestructAs = 'none',
    footprintX = 1, footprintZ = 1, blocking = false, upright = true,
    canMove = false, canAttack = false, canCloak = false, initCloaked = false,
    reclaimable = false, capturable = false, canBeAssisted = false,
    energyMake = 0, metalMake = 0, sightDistance = 0,
    sfxtypes = {explosiongenerators = {'custom:cruisemissiletrail'}},
    customparams = {
        normaltex = 'unittextures/component_atlas_normal.dds',
        helptext = 'One-step launcher decoy. Costs ' .. cfg.money .. ' money and ' .. cfg.material ..
            ' material. Launches automatically when completed and permanently prevents its launcher from cloaking; needs no warhead or ICBM stages. A ready Helion spends one intercept to bring it down in an arc into the city. Has no payload, does no damage and cannot win the game.',
    },
    category = 'ORBIT AIR',
}})
