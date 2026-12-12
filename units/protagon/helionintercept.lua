local cfg=VFS.Include('luarules/configs/helion.lua')
return lowerkeys({[cfg.product]=Abstract:New{
    name='Helion intercept',
    description='Store one ICBM/cruise-missile intercept ('..cfg.chargeTime..' seconds; maximum '..cfg.capacity..')',
    objectName='DeadDrop.dae', script='smuggledmaterialscript.lua', buildPic='helion.png', iconType='nimrod',
    buildCostMetal=cfg.chargeMoney, buildCostEnergy=cfg.chargeMaterial, buildTime=cfg.chargeTime,
    maxDamage=100, mass=1, corpse='', explodeAs='none',
    blocking=false, canMove=false, canAttack=false, canReclaim=false,
    reclaimable=false, capturable=false, footprintX=1, footprintZ=1,
    energyMake=0, metalMake=0, category='NOTARGET',
    customparams={helptext='Manufactured at Helion. One charge is stored on completion. No more charges can be stored when all three slots are full; charges are lost if the building changes owner.'},
}})
