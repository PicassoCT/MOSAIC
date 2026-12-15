-- Spawn the stage; its two actors are owned and cleaned up by the preview.
local units = {
    combat_motion_test = {
        name = 'Combat motion test',
        description = 'Cover run, Molotow throw and civilian / three operative fighting styles',
        objectName = 'closeCombatArena.s3o',
        script = 'combat_motion_test_script.lua',
        -- Capacity counts footprint usage, not actors (the engine rounds it).
        transportSize = 9000, transportCapacity = 16, transportMass = 9000,
        holdSteady = true, releaseHeld = false, isFirePlatform = false,
        cantBeTransported = true,
        customParams = {normaltex = 'unittextures/testtex2.dds'},
    },
    combat_motion_civilian = {
        name = 'Civilian motion preview actor',
        objectName = 'civilian0_western.dae',
        script = 'combat_motion_actor_script.lua',
        cantBeTransported = false,
        customParams = {normaltex = 'unittextures/western_civilian_normal.dds'},
    },
    combat_motion_asset = {
        name = 'Operative asset motion preview actor',
        objectName = 'operative_asset.dae',
        script = 'combat_motion_actor_script.lua',
        cantBeTransported = false,
        customParams = {normaltex = 'unittextures/operative_asset_normalpha.dds'},
    },
    combat_motion_propagator = {
        name = 'Propagator survivor motion preview actor',
        objectName = 'operative_propagator.dae',
        script = 'combat_motion_actor_script.lua',
        cantBeTransported = false,
        customParams = {normaltex = 'unittextures/operative_propagator_normal.dds'},
    },
    combat_motion_investigator = {
        name = 'Investigator military motion preview actor',
        objectName = 'operative_investigator.DAE',
        script = 'combat_motion_actor_script.lua',
        cantBeTransported = false,
        customParams = {normaltex = 'unittextures/operative_investigator_normal.dds'},
    },
}
-- Direct entry into the new duets for visual iteration; the original stage
-- still plays its complete authored repertoire and civilian weapon sequence.
units.combat_motion_test_parametric={}
for key,value in pairs(units.combat_motion_test) do units.combat_motion_test_parametric[key]=value end
units.combat_motion_test_parametric.name='Parametric combat motion test'
units.combat_motion_test_parametric.description='Variable strikes, body checks, ground attacks and stumbling clinches'
units.combat_motion_test_parametric.customParams={normaltex='unittextures/testtex2.dds',combat_motion_focus='parametric'}
units.combat_motion_test_finishers={}
for key,value in pairs(units.combat_motion_test) do units.combat_motion_test_finishers[key]=value end
units.combat_motion_test_finishers.name='Combat finisher motion test'
units.combat_motion_test_finishers.description='Strangling, neck-twist and regained-gun finishes, all four rigs and alternating winners'
units.combat_motion_test_finishers.customParams={normaltex='unittextures/testtex2.dds',combat_motion_focus='finishers'}
units.combat_motion_test_execution={}
for key,value in pairs(units.combat_motion_test) do units.combat_motion_test_execution[key]=value end
units.combat_motion_test_execution.name='Regained-gun execution motion test'
units.combat_motion_test_execution.description='Knockdown, victory, recovered firearm and paired execution motion'
units.combat_motion_test_execution.customParams={normaltex='unittextures/testtex2.dds',combat_motion_focus='execution'}
units.combat_motion_test_hurt={}
for key,value in pairs(units.combat_motion_test) do units.combat_motion_test_hurt[key]=value end
units.combat_motion_test_hurt.name='Hurt reaction combat motion test'
units.combat_motion_test_hurt.description='Abdomen, cheek and rib self-checks interrupted by an attacking opponent'
units.combat_motion_test_hurt.customParams={normaltex='unittextures/testtex2.dds',combat_motion_focus='hurt'}
for _,def in pairs(units) do
    def.buildCostEnergy, def.buildCostMetal, def.buildTime = 0, 0, 1
    def.maxDamage, def.mass = 9000, 100
    def.footprintX, def.footprintZ = 1, 1
    def.canMove, def.canAttack, def.blocking = false, false, false
    def.maxSlope, def.maxWaterDepth, def.sightDistance = 90, 1000, 200
    def.category, def.explodeAs, def.selfDestructAs = 'NOTARGET', 'NOWEAPON', 'NOWEAPON'
    def.corpse = ''
end
return lowerkeys(units)
