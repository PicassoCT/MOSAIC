local policy=VFS.Include('luarules/configs/material_economy.lua')
local cfg,field=policy.trade,policy.fieldTrade
local product=Abstract:New{
    buildPic='placeholder.png', iconType='placeholder',
    objectName='DeadDrop.dae', script='smuggledmaterialscript.lua',
    buildTime=cfg.buildTime, maxDamage=100, mass=1, corpse='', explodeAs='none',
    blocking=false, canMove=false, canAttack=false, canReclaim=false,
    reclaimable=false, capturable=false, footprintX=1, footprintZ=1,
    energyMake=0, metalMake=0, category='NOTARGET',
}
return lowerkeys({
    [field.product]=product:New{
        buildPic='buy_material.png', name='Black market delivery',
        description=field.money..' money → '..field.material..' material ('..field.buildTime..' seconds)',
        buildCostMetal=field.money, buildCostEnergy=0, buildTime=field.buildTime,
        buildingMask=8, levelGround=false,
        customparams={helptext='Place on a house plot to buy supplies locally. Finish the delivery to collect the material. The border outpost offers a better rate.'},
    },
    [cfg.buy]=product:New{
        buildPic='buy_material.png',
        name='Buy material', description=cfg.spend..' money → '..cfg.receive..' material; Protagon escalation: '..cfg.protagonEscalationReceive..' material',
        buildCostMetal=cfg.spend, buildCostEnergy=0,
        customparams={helptext='Safehouse exchange, '..cfg.buildTime..' seconds. Paid during production; the rate at completion determines the payout. Protagon receives '..cfg.protagonEscalationReceive..' material during escalation or a standoff, otherwise '..cfg.receive..'. Uses the recruitment queue.'},
    },
    [cfg.sell]=product:New{
        buildPic='sell_material.png',
        name='Sell material', description=cfg.spend..' material → '..cfg.receive..' money ('..cfg.buildTime..' seconds)',
        -- Spring requires at least one money for every build. Return that
        -- deposit with the proceeds, so the net conversion remains 10:1.
        buildCostMetal=cfg.moneyDeposit, buildCostEnergy=cfg.spend,
        customparams={helptext='Safehouse exchange. Pays '..(cfg.receive+cfg.moneyDeposit)..
            ' money on completion, including the returned '..cfg.moneyDeposit..'-money deposit. Uses the recruitment queue.'},
    },
})
