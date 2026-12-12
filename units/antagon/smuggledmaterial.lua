local cfg=VFS.Include('luarules/configs/material_economy.lua').smuggler
return lowerkeys({[cfg.product]=Abstract:New{
    name='Smuggled material', description=cfg.batchMoney..' money → '..cfg.batchMaterial..' material',
    buildPic='smuggled_material.png', iconType='placeholder',
    objectName='DeadDrop.dae', script='smuggledmaterialscript.lua',
    buildCostMetal=cfg.batchMoney, buildCostEnergy=0, buildTime=cfg.batchTime,
    maxDamage=100, mass=1, corpse='', explodeAs='none',
    blocking=false, canMove=false, canAttack=false, canReclaim=false,
    reclaimable=false, capturable=false, footprintX=1, footprintZ=1,
    energyMake=0, metalMake=0, category='NOTARGET',
    customparams={helptext='A paid production batch, credited when completed at an active smuggler outpost.'},
}})
