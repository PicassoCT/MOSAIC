local cfg=VFS.Include('luarules/configs/material_economy.lua').smuggler
return lowerkeys({armsdealersmuggleroutpost=Building:New{
    name='Arms Dealer / Smuggler Outpost',
    description='Border supply: spend money to manufacture material; refugee traffic exposes the route',
    buildPic='armsdealersmuggleroutpost.png', iconType='house',
    objectName='armsdealersmuggleroutpost.dae', script='armsdealersmuggleroutpostscript.lua',
    maxDamage=cfg.health, mass=500, corpse='', explodeAs='none',
    buildCostMetal=cfg.buildMoney, buildCostEnergy=0, buildTime=cfg.buildTime,
    energyMake=0, metalMake=0, metalStorage=500, energyStorage=1000,
    builder=true, canMove=true, canAssist=false, canBeAssisted=false, canReclaim=false,
    workerTime=1, buildDistance=1, terraformSpeed=0,
    buildoptions={cfg.product}, fullHealthFactory=true, showNanoSpray=false,
    buildingMask=cfg.buildingMask,
    footprintX=10, footprintZ=10, yardMap=string.rep('oooooooooo ',10),
    maxSlope=30, levelGround=false, blocking=true,
    canCloak=true, initCloaked=true, cloakCost=0, cloakCostMoving=0,
    minCloakDistance=-1, decloakOnFire=false, stealth=true,
    onoffable=true, activateWhenBuilt=true, canAttack=true, fireState=2, sightDistance=500,
    usepiececollisionvolumes=false, collisionVolumeType='box',
    collisionVolumeScales='160 28 144', collisionVolumeOffsets='0 14 0',
    customparams={normaltex='unittextures/CheckPoint_normal.dds',
        helptext='Build within '..cfg.borderDistance..' of a map border. Each '..cfg.batchTime..
            '-second batch costs '..cfg.batchMoney..' money and yields '..cfg.batchMaterial..
            ' material. Refugee pickups head to your nearest completed Antagon safehouse during production and on completion. '..
            'Enemy sight, damage or hostile mobile ground troops within '..cfg.revealRadius..
            ' permanently reveal the outpost and activate four machine guns and one mortar.'},
    weapons={
        {name='heavymachinegun',onlyTargetCategory='GROUND BUILDING'},
        {name='heavymachinegun',onlyTargetCategory='GROUND BUILDING'},
        {name='heavymachinegun',onlyTargetCategory='GROUND BUILDING'},
        {name='heavymachinegun',onlyTargetCategory='GROUND BUILDING'},
        {name='mortar',onlyTargetCategory='GROUND BUILDING'},
    },
    category='GROUND BUILDING',
}})
