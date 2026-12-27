-- Elmos, simulation frames and material (engine energy).
return {
    memory = 8*60*30,
    close = {enterForce=12, holdForce=8, enterMaterial=8000, holdMaterial=3000,
        assaultShare=.55, screenShare=.25, regroupRadius=480, step=560,
        sweepFrames=45*30, retryFrames=30*30},
    survive = {losses=2, enterForce=5, recoverForce=9, minimumFrames=60*30},
    -- The pieces that can keep a side in play take precedence over income.
    priority = {
        launcher=7, physicspayload=7, biopayload=7, informationpayload=7, warheadfactory=7,
        operativepropagator=6, operativeinvestigator=6,
        antagonsafehouse=5, protagonsafehouse=5,
        antagonassembly=4, protagonassembly=4,
        propagandaserver=3, blacksite=3, hivemind=3, nimrod=3,
    },
    airOnly = {ground_truck_rocket=true},
}
