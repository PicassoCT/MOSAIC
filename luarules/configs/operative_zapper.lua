-- Shared by the synced tool and the owning client's Prometheus strategy.
VFS.Include("luarules/configs/commandsIDs.lua")
local operatives, machines = {}, {}
local function registerNames(set,names)
    for _,name in ipairs(names) do
        local def = UnitDefNames[name]
        if def then set[def.id] = true end
    end
end
registerNames(operatives,{"operativeasset","operativeinvestigator","operativepropagator"})
-- Military chassis and exposed surveillance hardware. Disguises, ordinary traffic, strategic
-- buildings, missiles and their payloads are never candidates.
registerNames(machines,{
    "masssurveillance",
    "air_copter_mg","air_copter_antiarmor","air_copter_ssied","air_copter_scoutlett",
    "air_parachut_dropdrone","air_copter_blackhawk","air_copter_aerosol_orgyanyl",
    "air_copter_aerosol_wanderlost","air_copter_aerosol_tollwutox","air_copter_aerosol_depressol",
    "ground_turret_mg","ground_turret_mortar","ground_turret_sniper","ground_turret_rocket",
    "ground_turret_antiarmor","ground_turret_ssied","ground_turret_dronegrenade",
    "ground_turret_cm_airstrike","ground_turret_cm_transport","ground_turret_cm_antiarmor",
    "ground_turret_cm_airtransport","ground_walker_mg","ground_walker_drone","ground_walker_flame",
    "ground_tank_day","ground_tank_night","ground_truck_mg","ground_truck_mortar",
    "ground_truck_rocket","ground_truck_antiarmor","ground_truck_ssied",
    "civilian_truck_mg","civilian_truck_mortar","civilian_truck_rocket","civilian_truck_ssied",
})

return {
    command=CMD_OPERATIVE_ZAPPER, contact="MosaicZapperContact",
    range=180, reloadSeconds=60, stunSeconds=3,
    readyParam="zapper_ready_frame", deathParam="zapper_death_frame",
    operatives=operatives, machines=machines,
}
