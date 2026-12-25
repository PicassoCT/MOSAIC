-- Engine metal is money; engine energy is material.
local doctrine = VFS.Include('luarules/configs/eye_for_an_eye.lua')
local military = {}
for name in pairs(doctrine.mobileMilitary) do military[name] = true end
for name in pairs(doctrine.carriedWeapons) do military[name] = true end
for name in pairs({satelliteanti=true, ground_turret_cm_transport=true,
    air_copter_scoutlett=true, helion=true, protagon_morph_armybase_helion=true}) do military[name] = true end
return {
    militaryNames = military,
    warheadNames = doctrine.payloads,
    protagonMaterialMultiplier = 1.4,
    protagonEscalationIncomeMultiplier = 2,
    crisisIncomeMultiplier = 0.1,
    checkpointConfiscation = {
        materialPerPayload = 100,
        restrictions = {crisis=true, blockade=true, standoff=true},
        -- Cargo bodies and their attached baggage; never operatives, weapons
        -- or strategic warheads. Carrier eligibility uses the civilian pool.
        payloadNames = {truckpayload=true, truckpayloadservice=true,
            truckpayloadparade=true, truckpayloadrefugee=true,
            truckpayloadfortnox=true, civilianloot=true},
    },
    trade = {spend=1000, receive=100, protagonEscalationReceive=2000, buildTime=30, moneyDeposit=1,
        buy='icon_buy_material', sell='icon_sell_material'},
    fieldTrade = {product='icon_field_material', money=1000, material=250, buildTime=30},
    smuggler = {
        name='armsdealersmuggleroutpost', product='icon_smuggledmaterial',
        borderDistance=384, buildingMask=2, revealRadius=450, health=600,
        buildMoney=1500, buildTime=30,
        batchMoney=500, batchMaterial=250, batchTime=30,
        truckIntervalFrames=10*30, maxTrucks=6, truckLifetimeFrames=180*30,
        -- Older open-bed pickups with a rear refugee payload mount.
        carriers={'truck_arab0','truck_arab1','truck_arab2','truck_arab3','truck_arab4','truck_arab5'},
        payload='truckpayloadrefugee', destination='antagonsafehouse',
    },
}
