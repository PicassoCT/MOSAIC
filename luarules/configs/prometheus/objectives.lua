-- Strategic commitments are independent of the adaptive skirmish roster.
return {
    establishFrames = 5400,
    minimumServers = 2,
    -- One minute after the opening economy, commit even with no enemy sightings.
    airspaceFrames = 4*60*30,
    transport = 'truck_western0',
    payload = 'physicspayload',
    infrastructure = {warheadfactory=true, launcher=true},
    productionValues = {
        antagonsafehouse=12, protagonsafehouse=12, propagandaserver=14,
        antagonassembly=20, protagonassembly=20, warheadfactory=30,
        launcher=40, nimrod=16, blacksite=20, hivemind=20,
    },
    evidenceLifetime = 18000,
    investigationFrames = 3600,
    productionRadius = 160,
    raidRange = 140,
    revealBonus = 12,
    revealParentBonus = 8,
}
