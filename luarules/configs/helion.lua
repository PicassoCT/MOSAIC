return {
    name='helion', morphFrom='armybase', product='icon_helionintercept', capacity=3,
    buildMoney=3000, buildMaterial=3000, buildTime=90, health=1800,
    chargeMoney=500, chargeMaterial=1000, chargeTime=90,
    cooldownFrames=30, acquisitionFrames=15,
    unitTargets={launchedicbm=true,launcherdecoy=true},
    decoyUnitTargets={launcherdecoy=true},
    interceptionEffect='missile_explosion',
    projectileTargets={cm_airstrike=true,cm_antiarmor=true,cm_transport=true,cm_airtransport=true},
}
