-- Small team-tinted silhouettes. Keep mobile marker sizes independent of
-- model radius, especially on the large offshore objectives.
local profiles, byUnit = {}, {
    satellitegodrod="satellitegodrod", satelliteanti="satelliteanti",
    satellitescan="satellitescan", satelliteshrapnell="satelliteshrapnell",
    air_parachut="parachute", nimrod="nimrod",
    air_copter_aerosol_depressol="aerosoldrone", air_copter_aerosol_orgyanyl="aerosoldrone",
    air_copter_aerosol_tollwutox="aerosoldrone", air_copter_aerosol_wanderlost="aerosoldrone",
}
local function role(icon, image, size, distance, units)
    profiles[icon] = {
        bitmap = "icons/minimap/" .. image .. ".png",
        size = size, distance = distance, radiusadjust = false,
    }
    for _, name in ipairs(units or {icon}) do byUnit[name] = icon end
end

-- Pedestrians already use "civilian" in both cultures. Disguise proxies
-- are ordinary civilians and must remain indistinguishable from them.
role("civilian", "pedestrian", 1.10, 1, {})
role("civilian_car", "car", 1.35, 100, {
    "truck_arab0", "truck_arab1", "truck_arab2", "truck_western0", "truck_western1",
})
role("truck", "truck", 1.40, 100, {
    "truck_arab3", "truck_arab4", "truck_arab5", "truck_arab6", "truck_arab7",
    "truck_arab8", "truck_western2", "truck_western3",
})
role("motorbike", "motorbike", 1.30, 100, {"truck_arab9", "truck_western4"})
-- Dhubai supplies its moored and cruising boats as Building subclasses.
role("decoboat", "boat", 1.50, 100)
role("house_vtol", "vtol", 1.30, 1)
role("advertising_blimp", "blimp", 1.45, 1)
role("policetruck", "policetruck", 1.50, 1)
role("riotpolice", "riotpolice", 1.35, 1)
role("checkpoint", "checkpoint", 1.80, 100)
role("brehmerwall", "wall", 1.15, 100)
role("ruin", "ruin", 1.55, 100, {"house_ruin", "gcscrapheap"})
role("destroyedobjectiveicon", "destroyed", 2.10, 1)
role("operativeasset", "asset", 1.90, 1)
role("operativeinvestigator", "investigator", 1.90, 1)
role("operativepropagator", "propagator", 1.90, 1)
role("civilianagent", "agent", 1.65, 1)
role("deaddropicon", "deaddrop", 1.50, 1)
role("assembly", "assembly", 1.65, 100, {"antagonassembly", "protagonassembly"})
role("propagandaserver", "server", 1.70, 100)
role("helion", "helion", 1.75, 100)
role("armsdealersmuggleroutpost", "smuggler", 1.65, 100)
role("spycam", "camera", 1.35, 1)
role("masssurveillance", "surveillance", 1.65, 1)

-- A diamond always marks an objective. The centre identifies its function.
local objectives = {
    objective_airport = "airport", objective_spaceport = "spaceport",
    objective_artificialglacier = "glacier", objective_geoengineering = "geo",
    objective_cemetery = "cemetery", objective_combatoutpost = "outpost",
    objective_courthouse = "court", objective_factoryship = "ship",
    objective_fire_rescue = "fire", objective_hospital = "hospital",
    objective_industrialcomplex = "industry", objective_irrigationfarming = "farm",
    objective_market = "market", objective_military_gyland = "military_island",
    objective_oilrig = "oil", objective_oilrig_sea = "offshore",
    objective_powerplant = "power", objective_presidentialpalace = "palace",
    objective_printerdock = "dock", objective_prison = "prison",
    objective_pumpstation = "pump", objective_recycling = "recycling",
    objective_refugeecamp = "camp", objective_refugeegyland = "island",
    objective_transrapid = "rail", objective_university = "university",
    objective_westhemhq = "hq",
}
for name, image in pairs(objectives) do role(name, image, 2.10, 100) end

return {profiles=profiles, byUnit=byUnit}
