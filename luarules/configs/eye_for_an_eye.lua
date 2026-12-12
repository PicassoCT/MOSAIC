-- This doctrine is independent of the authoritative launcher game phases.
return {
    installRange = 180,
    evacuationFrames = 90 * 30,
    retaliationFrames = 45 * 30,
    returnSpacing = 96,
    hosts = {nimrod = true, objective_airport = true, objective_spaceport = true},
    payloads = {physicspayload = true, biopayload = true,
        informationpayload = true, potemkinpayload = true}, -- decoys can bluff
    mobileMilitary = {
        ground_truck_mg = true, ground_truck_mortar = true, ground_truck_rocket = true,
        ground_truck_antiarmor = true, ground_truck_ssied = true,
        civilian_truck_mg = true, civilian_truck_mortar = true,
        civilian_truck_rocket = true, civilian_truck_ssied = true,
        ground_tank_day = true, ground_tank_night = true,
        ground_walker_mg = true, ground_walker_flame = true, ground_walker_drone = true,
        air_copter_mg = true, air_copter_antiarmor = true, air_copter_blackhawk = true,
        air_copter_ssied = true, air_copter_aerosol_orgyanyl = true,
        air_copter_aerosol_wanderlost = true, air_copter_aerosol_tollwutox = true,
        air_copter_aerosol_depressol = true,
        air_plane_artillery = true, air_plane_fighterjet = true,
        air_plane_rocket = true, air_plane_sniper = true,
        satellitegodrod = true,
    },
    -- Fixed weapons, agents, scouts and these orbital defences remain operational
    -- and buildable. The launched ICBM is an ORBIT/AIR unit, not a projectile.
    defensiveExceptions = {nimrod = true, satelliteanti = true, noone = true, helion = true,
        satellitescan = true, ground_turret_rocket = true},
    carriedWeapons = {
        ground_turret_mg = true, ground_turret_mortar = true, ground_turret_rocket = true,
        ground_turret_antiarmor = true, ground_turret_ssied = true,
        ground_turret_dronegrenade = true, ground_turret_sniper = true,
    },
    announcements = {
        activated = {file = "sounds/civilian/standoff/activated.ogg",
            text = "City PSA: Eye for an Eye declared. Mobile Protagon military must withdraw. Missile defences remain operational."},
        defused = {file = "sounds/civilian/standoff/defused.ogg",
            text = "City PSA: Warhead defused. Evacuate both marked sites. Orbital retaliation inbound. Protagon forces may return."},
        ended = {file = "sounds/civilian/standoff/ended.ogg",
            text = "City PSA: Eye for an Eye has ended. Withdrawn Protagon forces may return."},
    },
}
