-- Load these before UnitDefs resolve their iconType. Unknown types resolve
-- to the engine dot and lose their original name at that point.
local icons = {
    default = {size=1, radiusadjust=true},
    house = {bitmap="icons/house.png", size=2, radiusadjust=true, distance=100},
    residential_house = {bitmap="icons/house.png", size=2, radiusadjust=true, distance=0.5},
}

icons.honeypot = {bitmap="unitpics/Honeypot.png", size=1.5, distance=1, radiusadjust=false}

local function register(name, bitmap, size, distance, radiusAdjust)
    icons[name] = {
        bitmap="icons/" .. bitmap, size=size or 1,
        distance=distance or 1, radiusadjust=radiusAdjust or false,
    }
end

-- Existing role artwork, including icons whose filenames differ from the
-- icon names in the unit definitions.
local artwork = {
    antagonsafehouse="antagonsafehouse", protagonsafehouse="protagonsafehouse",
    doubleagent="doubleagent", nimrod="nimrod", launcher="launcher",
    interrogationicon="interrogationicon", recruitcivilian="recruitcivilian",
    icon_raid="raidicon", blacksite="blacksite", hivemind="hivemind", ai="ai",
    ground_tank_day="tank", ground_tank_night="tank", ground_walker_mg="ground_walker_mg",
    ground_turret_ssied="ground_turret_iied", ground_turret_cm="ground_turret_cm",
    ground_turret_rocket="ground_turret_rocket", ground_turret_mg="ground_turret_mg",
    ground_carstop="ground_carstop", truck_mg="truck_mg", truck_rocket="truck_rocket",
    truck_assembly="truck_assembly", truck_iied="truck_iied", truck_police="truck_police",
    truck_antiarmour="truck_antiarmour", air_antiarmour="air_antiarmour", air_gun="air_gun",
    air_sniper="air_sniper", air_iied="air_iied", air_copter_ssied="air_iied",
    aerosoldrone="AeroSolDrone", parachute="parachute",
}
for name, image in pairs(artwork) do register(name, image .. ".png") end
register("raidicon", "raidicon.png", 1.5, 100, true)
register("stealvehicleicon", "StealVehicleIcon.png", 1.5, 100, true)
register("satellitegodrod", "orbitalstrike_sat.png", 0.75)
register("satelliteanti", "antisattelit_sat.png", 0.75)
register("satellitescan", "surveilance_sat.png", 0.75)
register("satelliteshrapnell", "ShrapnellSatellite.png", 0.75)

for name, bitmap in pairs(VFS.Include("gamedata/unit_icon_variants.lua")) do
    register(name, bitmap)
end
local minimap = VFS.Include("gamedata/minimap_icons.lua")
for name, profile in pairs(minimap.profiles) do icons[name] = profile end
return icons
