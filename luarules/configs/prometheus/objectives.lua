-- Strategic commitments are independent of the adaptive skirmish roster.
return {
    establishFrames = 5400,
    minimumServers = 2,
    -- One minute after the opening economy, commit even with no enemy sightings.
    airspaceFrames = 4*60*30,
    transport = 'truck_western0',
    payload = 'physicspayload',
    -- Two 1,600-damage Javelins can defeat a 1,800 HP battery. Unlike
    -- cruise missiles these aren't in the Helion interception set.
    counterHelion = {aircraft='air_copter_antiarmor', limit=2, memory=4*60*30, approach=420},
    infrastructure = {warheadfactory=true, launcher=true},
    productionValues = {
        antagonsafehouse=12, protagonsafehouse=12, propagandaserver=14,
        antagonassembly=20, protagonassembly=20, warheadfactory=30,
        launcher=40, nimrod=16, blacksite=20, hivemind=20,
    },
    -- One uncertain clue or a denial. Baselines: exposed operative 10,
    -- known safehouse 12, assembly 20, warhead factory 30, launcher 40.
    deadDrop = {value=8, minHealth=.60, maxDistance=2400, etaMargin=1.35,
        pickupSeconds=4, ambushRadius=350, minGain=1,
        -- Propagator/Investigator 66 * .35, Asset 132 * .175.
        disguisedSpeed=23.1, watchedPickup=2, watchedApproach=.75},
    evidenceLifetime = 18000,
    investigationFrames = 3600,
    productionRadius = 160,
    raidRange = 140,
    revealBonus = 12,
    revealParentBonus = 8,
}
