-- Scripted front-mounted pulse; distances are map units, speeds units/second.
local M = {
    armTimeMs = 1000,
    sampleTimeMs = 100,
    contactGraceMs = 150, -- one final armed hit if collision stops the truck
    reloadTimeMs = 200,
    targetReloadTimeMs = 800,
    minimumTravel = 12,
    minimumForwardSpeed = 0.1, -- GetUnitVelocity units/frame
    damage = 2,
    retainedSpeed = 0.9, -- one 10% horizontal speed loss per successful pulse
    hitNeutralCivilians = false,
    defaultRadius = 30,
    -- Measured ground-front corner radius plus eight units of clearance.
    modelRadius = {
        truck_arab0=25, truck_arab1=25, truck_arab2=25,
        truck_arab3=25, truck_arab4=25, truck_arab5=25,
        truck_arab6=32, truck_arab7=30, truck_arab8=28,
        truck_western0=23, truck_western1=23, truck_western2=24,
        truck_western3=30, apc=29,
    },
}

function M.ImpulseSpeed(vehicleMass, topSpeed, targetMass)
    -- AddUnitImpulse takes delta velocity, NOT force divided by engine mass.
    -- Compress momentum ratios for gameplay; heavy targets resist the shove.
    return math.min(4, 1.8 * math.sqrt(math.max(0, vehicleMass) / 1800
        * math.max(0, topSpeed) / 126 * 100 / math.max(1, targetMass)))
end

return M
