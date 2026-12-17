-- Expansion scores use world-distance equivalents; lower is better.
return {
    sampleStep=64,
    maximumAxisCells=160,
    samplesPerFrame=48, -- at most three terrain probes per cell
    operationsPerFrame=1024,
    coreClearance=3,
    routeCacheSize=8,
    maximumEntranceWidth=384,
    maximumEntrances=3,
    defensibilityReward=2000,
    usefulHouses=4,
    objectiveDistanceWeight=0.16,
    enemyExposureWeight=0.65,
    enemyApproachRadius=1200,
    enemyApproachPenalty=1600,
    districtConcentrationPenalty=650,
    localConcentrationRadius=1800,
    localConcentrationPenalty=1400,
    logisticsDistanceWeight=0.3,
}
