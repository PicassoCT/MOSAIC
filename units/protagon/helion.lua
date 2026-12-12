local cfg=VFS.Include('luarules/configs/helion.lua')
return lowerkeys({[cfg.name]=Building:New{
    name='Helion Laser Airspace Blockade',
    description='Military-base morph: citywide missile defence; manufacture up to '..cfg.capacity..' intercepts',
    objectName='helion.dae', script='helionscript.lua', buildPic='helion.png', iconType='nimrod',
    buildCostMetal=cfg.buildMoney, buildCostEnergy=cfg.buildMaterial, buildTime=cfg.buildTime,
    maxDamage=cfg.health, mass=5000, corpse='', explodeAs='none',
    builder=true, canMove=true, canAssist=false, canBeAssisted=false, canReclaim=false,
    workerTime=1, buildDistance=1, terraformSpeed=0,
    buildoptions={cfg.product}, fullHealthFactory=true, showNanoSpray=false,
    footprintX=10, footprintZ=10, yardMap=string.rep(string.rep('o',10)..' ',10),
    levelGround=true, maxSlope=20, blocking=true,
    canCloak=false, initCloaked=false, stealth=false,
    activateWhenBuilt=true, onoffable=true, canAttack=false, sightDistance=500,
    metalMake=0, energyMake=0,
    usepiececollisionvolumes=false, collisionVolumeType='box',
    collisionVolumeScales='90 91 89', collisionVolumeOffsets='-1.84 41.62 -1.72',
    customparams={normaltex='unittextures/building_helion_normal.png',
        helptext='Protagon only. Morph a military base into Helion; the base is consumed. Starts empty. Queue intercepts: '..cfg.chargeMoney..' money + '..
        cfg.chargeMaterial..' material, '..cfg.chargeTime..' seconds each. Stores '..cfg.capacity..
        '. Each hostile ICBM, launcher decoy or cruise missile anywhere on the map consumes one charge. Petals must open and the laser must aim before firing. Fires at most once per second; a salvo can exhaust it. RPGs, mortars and godrods are not intercepted. Cannot cloak; remains operational during standoffs.'},
    category='GROUND BUILDING',
}})
