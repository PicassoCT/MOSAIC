function gadget:GetInfo()
    return {
        name = "CityInhabitants Behaviour Gadget",
        desc = "Coordinates Traffic ",
        author = "Picasso",
        date = "3rd of May 2010",
        license = "GPL3",
        layer = 1,
        version = 1,
        enabled = true
    }
end

if not gadgetHandler:IsSyncedCode() then
    local function receiveConversation(_, speaker, partner, text, duration)
        if Script.LuaUI("CivilianConversation") then
            Script.LuaUI.CivilianConversation(speaker, partner, text, duration)
        end
    end
    function gadget:Initialize()
        gadgetHandler:AddSyncAction("CivilianConversation", receiveConversation)
    end
    function gadget:Shutdown()
        gadgetHandler:RemoveSyncAction("CivilianConversation")
    end
    return
end

VFS.Include("scripts/lib_UnitScript.lua")
VFS.Include("scripts/lib_debug.lua")
VFS.Include("scripts/lib_mosaic.lua")
VFS.Include("scripts/lib_staticstring.lua")

local GameConfig = getGameConfig()
--if not Game.version then Game.version = GameConfig.game.version end
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitHealth = Spring.GetUnitHealth
local spSetUnitHealth = Spring.SetUnitHealth
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetGameFrame = Spring.GetGameFrame
local spGetGroundHeight = Spring.GetGroundHeight

local spSetUnitAlwaysVisible = Spring.SetUnitAlwaysVisible
local spRequestPath = Spring.RequestPath
local spCreateUnit = Spring.CreateUnit
local spDestroyUnit = Spring.DestroyUnit

local UnitDefNames = getUnitDefNames(UnitDefs)

local AllCiviliansTypeTable = getCivilianTypeTable(UnitDefs)
local scrapHeapTypeTable = getBuildingScrapHeapTypeTable(UnitDefs)
local MobileCivilianDefIds = getMobileCivilianDefIDTypeTable(UnitDefs)
local CivAnimStates = getCivilianAnimationStates()
local PanicAbleCivliansTable = getPanicableCiviliansTypeTable(UnitDefs)

local closeCombatArenaDefID = UnitDefNames["closecombatarena"].id

GG.BusesTable = GG.BusesTable or {}
GG.CivilianTable = {} -- [id ] ={ defID, startNodeID }
GG.UnitArrivedAtTarget = {} -- [id] = true UnitID -- Units report back once they reach this target
GG.CivilianUnitInternalLogicActive = {} -- {string state, string behaviour}

local RouteTabel = {} -- Every start has a subtable of reachable nodes 	
local boolInitialized = false

local TruckTypeTable = getCultureUnitModelTypes(GameConfig.game.culture,
                                                "truck", UnitDefs)
assert(TruckTypeTable, toString("gameCivilians:",TruckTypeTable))
--assert(count(TruckTypeTable) > 0, toString("gameCivilians:",TruckTypeTable))

-- Parade carriers use the same traffic lifecycle in every culture. Keep the
-- ordinary random spawn pool and service-payload quotas culture-specific.
local paradePayloadCatalog = VFS.Include("scripts/lib_truck_parade_payloads.lua")
local paradeCarrierTypes, trafficVehicleTypes = {}, {}
for defID, value in pairs(TruckTypeTable) do trafficVehicleTypes[defID] = value end
for _, name in ipairs(paradePayloadCatalog.carrierNames) do
    local def = UnitDefNames[name]
    if def then
        paradeCarrierTypes[def.id] = true
        trafficVehicleTypes[def.id] = true
    end
end

local houseTypeTable = getCultureUnitModelTypes(GameConfig.game.culture,
                                                "house", UnitDefs)
local allCivilianHouses = getCultureUnitModelTypes("international", "house", UnitDefs)

assert(houseTypeTable)
assert(count(houseTypeTable) > 0)

local civilianWalkingTypeTable = getCultureUnitModelTypes(  GameConfig.game.culture,
                                                            "civilian", UnitDefs)

local individualNamedTypes = getIndividualCulturalNamedTypes(UnitDefs)
assert(civilianWalkingTypeTable)
assert(count(civilianWalkingTypeTable) > 0)

local loadableTruckType = getLoadAbleTruckTypes(UnitDefs, GameConfig.game.culture)
local motorcycleTypes = getMotorBikeTypeTable(UnitDefs)
--echo("Loadable TruckTypes: ".. toString(loadableTruckType))
local refugeeableTruckType = getRefugeeAbleTruckTypes(UnitDefs, TruckTypeTable, GameConfig.game.culture)
local gaiaTeamID = Spring.GetGaiaTeamID() 
local servicePayloadCatalog = VFS.Include("scripts/lib_truck_service_payloads.lua")
GG.CivilianServicePayloadSelection = GG.CivilianServicePayloadSelection or {}
local servicePayloadSelector = servicePayloadCatalog.newSelector({
    unitDefs = UnitDefs, unitDefNames = UnitDefNames,
    loadableTypes = loadableTruckType, civilianTypes = TruckTypeTable,
    gaiaTeamID = gaiaTeamID, state = GG.CivilianServicePayloadSelection,
})
local hotelCards = VFS.Include("luarules/gadgets/include/hotel_cards.lua")(
    Spring, GG, _G, gaiaTeamID, civilianWalkingTypeTable, trafficVehicleTypes)
local trafficPoint
local OpimizationFleeing = {accumulatedCivilianDamage = 0}
local chanceOfCivilianSpawningFromTruck = GameConfig.civilians.traffic.passengerSpawnChance
local newTrafficActivities = VFS.Include("luarules/gadgets/include/civilian_traffic_activities.lua")
local trafficActivities = newTrafficActivities({gameConfig=GameConfig,
    types=trafficVehicleTypes, freight=loadableTruckType, motorcycles=motorcycleTypes,
    walkers=civilianWalkingTypeTable})
local newCivilianLife = VFS.Include("luarules/gadgets/include/civilian_daily_life.lua")
local civilianLife = newCivilianLife({gameConfig=GameConfig, walkers=civilianWalkingTypeTable,
    trucks=trafficVehicleTypes, raining=isRaining, trafficManaged=true})
GG.CivilianLife = civilianLife
local lastDangerReport = {}
-- Only walkers lent to a faction by the anarchy script reserve a slot.
-- Captures, recruited agents, traffic and disguises never enter this table.
local crisisWalkers = {}
local nextRepair = {}
local repairPolicy = GameConfig.city.repairs
local repairInterval = GameConfig.game.dayLengthFrames * repairPolicy.intervalDays
local repairableHouses = getCivilianHouseTypeTable(UnitDefs)

-- Cache API functions used by callbacks in this scope.
local mathCeil = math.ceil
local mathCos = math.cos
local mathFloor = math.floor
local mathMax = math.max
local mathMin = math.min
local mathRandom = math.random
local mathSin = math.sin
local mathSqrt = math.sqrt
local spEcho = Spring.Echo
local spGetAllUnits = Spring.GetAllUnits
local spGetUnitPieceMap = Spring.GetUnitPieceMap
local spGetUnitRadius = Spring.GetUnitRadius
local spGetUnitTransporter = Spring.GetUnitTransporter
local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
local spSetGameRulesParam = Spring.SetGameRulesParam
local spSetUnitPosition = Spring.SetUnitPosition
local spSetUnitTooltip = Spring.SetUnitTooltip
local spTestMoveOrder = Spring.TestMoveOrder
local spUnitAttach = Spring.UnitAttach
local spValidUnitID = Spring.ValidUnitID
local tableSort = table.sort

local function isCivilianPassenger(id)
    if GG.HumanShield and GG.HumanShield.IsHostage(id) then return true end
    return type(id) == "number" and id == id and spValidUnitID(id)
        and spGetUnitTransporter(id) ~= nil
end

local function isHostageWitness(id)
    return GG.HumanShield and GG.HumanShield.IsWitness and GG.HumanShield.IsWitness(id)
end

local civilianIntercepts = VFS.Include("scripts/lib_civilian_intercepts.lua")
function startInternalBehaviourOfState(unitID, name, ...)
    if not GG.CivilianTable[unitID] or spGetUnitTeam(unitID) ~= gaiaTeamID then return false end
    if isCivilianPassenger(unitID) then return false end
    if not GG.CivilianUnitInternalLogicActive then
        GG.CivilianUnitInternalLogicActive = {}
    end

    local internalState = GG.CivilianUnitInternalLogicActive[unitID]
    local state = internalState
    if type(internalState) == "table" then
        state = internalState.state
    end
    local takeover=civilianIntercepts.crowdTakeovers[name]
    if takeover and (civilianIntercepts.IsDetained(GG,unitID) or
        civilianIntercepts.IsStunned(Spring,unitID) or (GG.AerosolAffectedCivilians or {})[unitID]) then return false end
    if state == GameConfig.civilians.activityStates.started then
        local crowd=type(internalState)=="table" and civilianIntercepts.crowdActivities[internalState.behaviour]
        if not civilianIntercepts.emergencyStarts[name] and not (takeover and crowd) then return false end
        if type(internalState)=="table" and internalState.behaviour=="aerosol" then return false end
        civilianLife:Interrupt(unitID)
    end

    local args = {...}
    local env = Spring.UnitScript.GetScriptEnv(unitID)
    if env and env[name] then
        trafficActivities:Cancel(unitID)
        return Spring.UnitScript.CallAsUnit(unitID,
                                            env[name],
                                            args[1],
                                            args[2],
                                            args[3],
                                            args[4])
    end

    return false
end

function callInternalFunction(unitID, name)
    local env = Spring.UnitScript.GetScriptEnv(unitID)

    if env and env[name] then
       return Spring.UnitScript.CallAsUnit(unitID, 
                                     env[name]                                     )
    end
end

function makePasserBysLook(unitID)
    ux, uy, uz = spGetUnitPosition(unitID)
    foreach(getInCircle(unitID, GameConfig.civilians.curiosity.radius, gaiaTeamID),
        function(id)
            -- filter out civilians
            if id then
                defID = spGetUnitDefID(id)
                if defID and PanicAbleCivliansTable[defID] then return id end
            end
        end, 
        function(id)
        if not GG.CivilianTable[id] or spGetUnitTeam(id) ~= gaiaTeamID then return end
        if mathRandom(0, 100) > GameConfig.civilians.curiosity.disasterInterestPercent then
            offx, offz = mathRandom(25, 50) * randSign(),
                         mathRandom(25, 50) * randSign()
            Command(id, "go", {x = ux + offx, y = uy, z = uz + offz}, {})
            -- TODO Set Behaviour filming
            filmingDurationMs = mathRandom(5000,15000)
            startInternalBehaviourOfState(id, "startFilmLocation", ux,uy,uz, filmingDurationMs)
        elseif mathRandom(0, 100) > GameConfig.civilians.curiosity.disasterWailingPercent then
            offx, offz = mathRandom(0, 10) * randSign(),
                         mathRandom(0, 10) * randSign()
            Command(id, "go", {x = ux + offx, y = uy, z = uz + offz}, {})
            wailDurationMs = mathRandom(5000,25000)
            startInternalBehaviourOfState(id, "startWailing",wailDurationMs)
       end
    end)
end

function gadget:UnitDestroyed(unitID, unitDefID, teamID, attackerID)
    hotelCards.Remove(unitID)
    trafficActivities:Remove(unitID)
    nextRepair[unitID] = nil
    crisisWalkers[unitID] = nil
    civilianLife:UnitDestroyed(unitID, attackerID)
    -- Explicit parade carriers may be outside this culture's ordinary pool,
    -- so their records cannot rely on that pool's periodic population sweep.
    GG.CivilianTable[unitID] = nil
    GG.UnitArrivedAtTarget[unitID] = nil
    lastDangerReport[unitID] = nil
    if temporaryStoppedTilFrame then temporaryStoppedTilFrame[unitID] = nil end
    if GG.AerosolAffectedCivilians then GG.AerosolAffectedCivilians[unitID] = nil end
    if GG.TollWutoxAfflicted then GG.TollWutoxAfflicted[unitID] = nil end
	if GG.BusesTable and GG.BusesTable[unitID] then
	   GG.BusesTable[unitID] =  nil
	end
    -- if building, get all Civilians/Trucks nearby in random range and let them get together near the rubble
    if teamID == gaiaTeamID and attackerID then
        makePasserBysLook(unitID)
        -- other gadgets worries about propaganda price
    end
end

function gadget:UnitCreated(unitID, unitDefID, teamID, attackerID)
    if GG.DiedPeacefully then GG.DiedPeacefully[unitID] = nil end
    if teamID == gaiaTeamID then trafficActivities:Register(unitID, unitDefID) end
    civilianLife:UnitCreated(unitID, unitDefID)
    -- if bble
    if teamID == gaiaTeamID and unitDefID == closeCombatArenaDefID then
        makePasserBysLook(unitID)
        -- other gadgets worries about propaganda price
    end
  
    if individualNamedTypes[unitDefID] then
        name = setIndividualCivilianName(unitID, GG.GameConfig.game.culture, UnitDefs)
    end
end

function gadget:UnitTaken(unitID, unitDefID, oldTeam, newTeam)
    if newTeam ~= gaiaTeamID then crisisWalkers[unitID] = nil end
    trafficActivities:Remove(unitID)
    if GG.CivilianTable[unitID] and GG.CivilianUnitInternalLogicActive then
        GG.CivilianUnitInternalLogicActive[unitID] = nil
    end
    GG.CivilianTable[unitID] = nil
    GG.UnitArrivedAtTarget[unitID] = nil
    if GG.TravelFunctionRegistry then GG.TravelFunctionRegistry[unitID] = nil end
    if temporaryStoppedTilFrame then temporaryStoppedTilFrame[unitID] = nil end
end

function gadget:UnitGiven(unitID, unitDefID, newTeam, oldTeam)
    trafficActivities:Remove(unitID)
    if GG.CivilianTable[unitID] and GG.CivilianUnitInternalLogicActive then
        GG.CivilianUnitInternalLogicActive[unitID] = nil
    end
    GG.CivilianTable[unitID] = nil
    GG.UnitArrivedAtTarget[unitID] = nil
    if GG.TravelFunctionRegistry then GG.TravelFunctionRegistry[unitID] = nil end
    if temporaryStoppedTilFrame then temporaryStoppedTilFrame[unitID] = nil end
    if newTeam == gaiaTeamID then
        trafficActivities:Register(unitID, unitDefID)
    end
end

function gadget:UnitFromFactory(unitID, unitDefID, teamID, factoryID)
    local def = UnitDefs[unitDefID]
    if not def or not def.name:find("truck") then return end
    local fx, _, fz = spGetUnitPosition(factoryID)
    if not fx then return end
    local house, nearest
    for _, id in ipairs(spGetUnitsInCylinder(fx, fz, 180, gaiaTeamID) or {}) do
        if allCivilianHouses[spGetUnitDefID(id)] then
            local hx, _, hz = spGetUnitPosition(id)
            local distance = hx and (fx - hx)^2 + (fz - hz)^2
            if distance and distance < (spGetUnitRadius(id) or 90)^2
                and (not nearest or distance < nearest) then
                house, nearest = id, distance
            end
        end
    end
    if not house then return end
    local curb = trafficPoint(house, unitDefID)
    if curb then spSetUnitPosition(unitID, curb.x, curb.y, curb.z) end
end


local playerCommandKinds = {}
local function registerPlayerCommand(cmd, kind)
    if type(cmd)=="number" then playerCommandKinds[cmd]=kind end
end
registerPlayerCommand(CMD.MOVE,"move")
registerPlayerCommand(CMD.STOP,"stop")
registerPlayerCommand(CMD.ATTACK,"attack")
registerPlayerCommand(CMD.PATROL,"patrol")
registerPlayerCommand(CMD.GUARD,"guard")
registerPlayerCommand(CMD.REPAIR,"repair")
registerPlayerCommand(CMD.RECLAIM,"reclaim")
registerPlayerCommand(CMD.CLOAK,"cloak")
function gadget:UnitCommand(unitID, unitDefID, unitTeam, cmdID, cmdParams, cmdOpts, cmdTag, playerID, fromSynced, fromLua)
    -- Meta-conspiracy evidence intentionally records only a command category.
    -- Never retain player/team/unit identity, target IDs, coordinates or options.
    if unitTeam==gaiaTeamID or fromLua then return end
    local kind = cmdID and cmdID < 0 and "build" or playerCommandKinds[cmdID]
    if kind then civilianLife:ObservePlayerAction(kind) end
end

function gadget:UnitDamaged(unitID, unitDefID, unitTeam, damage, paralyzer,
                            weaponID, projectileID, attackerID, attackerDefID,
                            attackerTeam)
    if damage and damage > 0 and (MobileCivilianDefIds[unitDefID] or trafficVehicleTypes[unitDefID] or houseTypeTable[unitDefID]) then
        local frame = spGetGameFrame()
        local guards=GG.RefugeeExitGuards
        if guards and attackerID and not paralyzer then guards.GuardHit(unitID,attackerID) end
        trafficActivities:Cancel(unitID, frame + 30 * 30)
        if frame >= (lastDangerReport[unitID] or 0) then
            lastDangerReport[unitID] = frame + 30
            civilianLife:ReportDanger(unitID, damage)
        end
        OpimizationFleeing.accumulatedCivilianDamage = OpimizationFleeing.accumulatedCivilianDamage + damage

        if not OpimizationFleeing[unitID] then OpimizationFleeing[unitID] = 0 end

        if attackerID and OpimizationFleeing[unitID] <= spGetGameFrame() then
            --Spring.Echo(attackerID .. " attacked civilian "..unitID)
            T = foreach(getInCircle(unitID,  GameConfig.civilians.panic.radius, gaiaTeamID),
                function(id)
                    if id then
                        defID = spGetUnitDefID(id)
                        if trafficVehicleTypes[defID] then
                            return id
                        end
                    end
                end,
                function (id)
                     if not OpimizationFleeing[id] then OpimizationFleeing[id] = 0 end

                     if OpimizationFleeing[id] <= spGetGameFrame() then
                        startInternalBehaviourOfState(id, "startFleeing", attackerID)
                        OpimizationFleeing[id] = spGetGameFrame() + mathRandom(15,35)
                     end
                end
                )

            if trafficVehicleTypes[unitDefID] then
                startInternalBehaviourOfState(unitID, "startFleeing", attackerID)
                OpimizationFleeing[unitID] = spGetGameFrame() + mathRandom(15,35)
             end       
        end
    end
end

--will not be called with boolInitialized true
function spawnInitialPopulation(frame)  
    -- great Grid of placeable Positions 
    --Spring.Echo("spawnInitialPopulation reached")
    if GG.CitySpawnComplete and GG.CitySpawnComplete == true then
        --Spring.Echo("spawnInitialPopulation began")
        regenerateRoutesTable()
        checkReSpawnPopulation()
        issueArrivedUnitsCommands()

        boolInitialized = true
        --Spring.Echo("spawnInitialPopulation completed")
    end
end

local FAIR_POPULATION_GRID = 4

local function getPopulationSector(x, z)
    if not x or not z then return nil end
    local sx = mathMin(FAIR_POPULATION_GRID,
        mathMax(1, mathFloor((x / Game.mapSizeX) * FAIR_POPULATION_GRID) + 1))
    local sz = mathMin(FAIR_POPULATION_GRID,
        mathMax(1, mathFloor((z / Game.mapSizeZ) * FAIR_POPULATION_GRID) + 1))
    return (sz - 1) * FAIR_POPULATION_GRID + sx
end

local function buildFairSpawnSectors()
    local sectors = {}
    for startNode, goals in pairs(RouteTabel) do
        if type(startNode) == "number" and type(goals) == "table" and #goals > 0
            and doesUnitExistAlive(startNode) then
            local x, _, z = spGetUnitPosition(startNode)
            local sector = getPopulationSector(x, z)
            if sector then
                sectors[sector] = sectors[sector] or {}
                sectors[sector][#sectors[sector] + 1] = startNode
            end
        end
    end
    for _, nodes in pairs(sectors) do tableSort(nodes) end
    return sectors
end

local function getWalkingPopulationBySector()
    local occupancy = {}
    for id, data in pairs(GG.CivilianTable or {}) do
        if type(id) == "number" and type(data) == "table"
            and civilianWalkingTypeTable[data.defID] and doesUnitExistAlive(id) then
            local x, _, z = spGetUnitPosition(id)
            local sector = getPopulationSector(x, z)
            if sector then occupancy[sector] = (occupancy[sector] or 0) + 1 end
        end
    end
    return occupancy
end

local function getFairSpawnNode(sectors, occupancy)
    local leastOccupied
    local candidateSectors = {}

    for sector, nodes in pairs(sectors) do
        if #nodes > 0 then
            local population = occupancy[sector] or 0
            if leastOccupied == nil or population < leastOccupied then
                leastOccupied = population
                candidateSectors = {sector}
            elseif population == leastOccupied then
                candidateSectors[#candidateSectors + 1] = sector
            end
        end
    end

    if #candidateSectors == 0 then return nil end
    tableSort(candidateSectors)
    local sector = candidateSectors[mathRandom(1, #candidateSectors)]
    local nodes = sectors[sector]
    local startNode = nodes[mathRandom(1, #nodes)]

    if not doesUnitExistAlive(startNode) then return nil end
    local x, y, z = spGetUnitPosition(startNode)
    if not x then return nil end

    -- Reserve this slot immediately so a whole spawn batch round-robins across
    -- equally populated sectors instead of selecting the same sector repeatedly.
    occupancy[sector] = (occupancy[sector] or 0) + 1
    return x, y, z, startNode
end

-- Buildings are route nodes, but vehicle positions must stay outside their
-- footprint. Prefer the side facing the next node when several curbs work.
local function houseExtent(id)
    local def = UnitDefs[spGetUnitDefID(id)] or {}
    local footprint = mathMax(def.footprintX or 0, def.footprintZ or 0) * 8 * mathSqrt(2)
    return mathMax(spGetUnitRadius(id) or 0, footprint)
end

local function outsideHouses(x, z)
    for _, id in ipairs(spGetUnitsInCylinder(x, z, 180, gaiaTeamID) or {}) do
        if allCivilianHouses[spGetUnitDefID(id)] then
            local hx, _, hz = spGetUnitPosition(id)
            if hx and (x-hx)^2+(z-hz)^2 <= houseExtent(id)^2 then return false end
        end
    end
    return true
end

trafficPoint = function(buildingID, vehicleDefID, towardID)
    local x, _, z = spGetUnitPosition(buildingID)
    if not x then return nil end
    local tx, tz
    if towardID then tx, _, tz = spGetUnitPosition(towardID) end
    for ring = 0, 2 do
        local radius = houseExtent(buildingID) + 40 + ring * 80
        local best, score
        for i = 0, 7 do
            local angle = i * math.pi / 4
            local px, pz = x + mathCos(angle) * radius, z + mathSin(angle) * radius
            if px > 16 and pz > 16 and px < Game.mapSizeX - 16 and pz < Game.mapSizeZ - 16 then
                local py = spGetGroundHeight(px, pz)
                if py >= 0 and spTestMoveOrder(vehicleDefID, px, py, pz)
                    and outsideHouses(px, pz) then
                    local cost = tx and ((px - tx)^2 + (pz - tz)^2) or i
                    if not score or cost < score then best, score = {x = px, y = py, z = pz}, cost end
                end
            end
        end
        if best then return best end
    end
end

local function getTrafficSpawnRoute()
    -- RouteTabel maps building IDs to destination lists. Even when ID 1
    -- exists, the start must come from the keys, never from the array part.
    if not next(RouteTabel) then return end
    for attempt = 1, 6 do
        local startNode, goals = randDict(RouteTabel)
        if type(startNode) == "number" and type(goals) == "table" and #goals > 0
            and doesUnitExistAlive(startNode) then
            local goalNode = goals[mathRandom(1, #goals)]
            if type(goalNode) == "number" and goalNode ~= startNode
                and doesUnitExistAlive(goalNode) and spGetUnitPosition(goalNode) then
                return startNode, goalNode
            end
        end
    end
end

temporaryStoppedTilFrame = {}
local recovery = VFS.Include("luarules/gadgets/include/civilian_recovery.lua")({
    life=civilianLife, config=GameConfig.civilians, walkers=civilianWalkingTypeTable,
    houses=allCivilianHouses, curb=trafficPoint, stopped=temporaryStoppedTilFrame,
})
function checkResetTemporaryStopped(frame)
    local temporaryCopy = temporaryStoppedTilFrame
    for id, endFrame in pairs(temporaryCopy) do
        if endFrame and frame > endFrame then
            if GG.CivilianTable[id] and spGetUnitTeam(id)==gaiaTeamID and doesUnitExistAlive(id) then
                setSpeedEnv(id, 1.0)
            end
            temporaryStoppedTilFrame[id] = nil
        end
    end
end



local function joinSide(id, team)
    local data = GG.CivilianTable[id]
    if not data or not civilianWalkingTypeTable[data.defID] or GG.DisguiseCivilianFor[id]
        or team == gaiaTeamID or spGetUnitTeam(id) ~= gaiaTeamID then return end
    -- TransferUnit synchronously revokes the old travel event via UnitTaken.
    -- A new record prevents a stale callback from driving the return trip.
    if Spring.TransferUnit(id, team) then
        crisisWalkers[id] = {defID=data.defID, startID=data.startID}
    end
end

local function countCrisisWalkers()
    local reserved = 0
    local peaceful = GG.GlobalGameState == GameConfig.game.states.normal
    for id, data in pairs(crisisWalkers) do
        if peaceful then
            crisisWalkers[id] = nil
            if spGetUnitTeam(id) == gaiaTeamID and spGetUnitDefID(id) == data.defID
                and not GG.CivilianTable[id] and not GG.DisguiseCivilianFor[id] then
                -- The arrival queue also recovers a home lost during fighting.
                GG.CivilianTable[id] = data
                GG.UnitArrivedAtTarget[id] = true
            end
        else
            reserved = reserved + 1
        end
    end
    return reserved
end

function checkReSpawnPopulation()
    local counter = countCrisisWalkers()
    toDeleteTable = {}
    --assertTable(GG.CivilianTable)
    for id, data in pairs(GG.CivilianTable) do
        if id and civilianWalkingTypeTable[data.defID] then
            if doesUnitExistAlive(id) == true then
                counter = counter + 1
            else
                toDeleteTable[id] = true
            end
        end
    end
    --assertTable(toDeleteTable)
    for id, data in pairs(toDeleteTable) do GG.CivilianTable[id] = nil end

    if counter < getNumberOfUnitsAtTime(GameConfig.city.population.persons) then
        local stepSpawn = mathMin(GameConfig.city.population.persons - counter,
                                   GameConfig.performance.civilianBatchSize)
        -- --echo(counter.. " of "..GameConfig.city.population.persons .." persons spawned")
        -- Equalize actual pedestrian headcount across occupied map sectors.
        -- Building density does not buy a district additional population share.
        local fairSpawnSectors = buildFairSpawnSectors()
        local fairOccupancy = getWalkingPopulationBySector()
        for i = 1, stepSpawn do
            x, _, z, startNode = getFairSpawnNode(fairSpawnSectors, fairOccupancy)
            --assert(x > 0 and x < Game.mapSizeX, x)
            --assert(z > 0 and z < Game.mapSizeZ, z)
            if x and startNode and RouteTabel[startNode] and #RouteTabel[startNode] > 0 then
                goalNode = getSafeRandom(RouteTabel[startNode], RouteTabel[startNode][1])
                civilianType = randDict(civilianWalkingTypeTable)
                local vehicle = civilianLife:VehicleOrigin(spGetGameFrame())
                if vehicle then
                    local vx, _, vz = spGetUnitPosition(vehicle)
                    local side = vehicle % 2 == 0 and 1 or -1
                    local px, pz = vx + side * 48, vz + 24
                    local py = spGetGroundHeight(px,pz)
                    if py >= 0 and spTestMoveOrder(civilianType,px,py,pz) then x,z=px,pz
                    else vehicle=nil end
                end
                id = spawnAMobileCivilianUnit(civilianType, x, z, startNode, goalNode)
                if id and vehicle then civilianLife:SpawnedFromVehicle(id,vehicle) end
            else
               --echo("game_civilans: Found no startnode.")
               regenerateRoutesTable()
            end
        end
    else -- decimate arrived cvilians who are not DisguiseCivilianFor
        decimateArrivedCivilians(absDistance(getNumberOfUnitsAtTime(GameConfig.city.population.persons), counter), civilianWalkingTypeTable)
    end
end

function attachPayload(payloadID, truckID)
    if not payloadID then return end
    local pieces = spGetUnitPieceMap(truckID)
    if pieces and pieces.attachPoint then
        spUnitAttach(truckID, payloadID, pieces.attachPoint)
        -- UnitAttach has no success result. A full truck can reject this load.
        if spGetUnitTransporter(payloadID) == truckID then
            spSetUnitAlwaysVisible(payloadID, true)
            return payloadID
        end
    end
    spDestroyUnit(payloadID, false, true)
end

function loadTruck(id, loadType)
    local carrierDefID = spGetUnitDefID(id)
    local paradeLoad = loadType == "truckpayloadparade"
        and paradeCarrierTypes[carrierDefID] and spGetUnitTeam(id) == gaiaTeamID
    if not loadableTruckType[carrierDefID] and not paradeLoad then return end
    local selected, eligible = servicePayloadSelector:Select(carrierDefID, loadType, spGetUnitTeam(id))
    local payloadID = createUnitAtUnit(gaiaTeamID, selected, id)
    if not payloadID and selected ~= loadType then
        -- An unavailable new asset must not leave ordinary traffic unladen.
        selected = loadType
        payloadID = createUnitAtUnit(gaiaTeamID, selected, id)
    end
    if payloadID then
        local attachedID = attachPayload(payloadID, id)
        if attachedID then servicePayloadSelector:RecordSpawn(eligible, selected) end
        return attachedID
    end
end

function loadRefugee(id, loadType)
    if refugeeableTruckType[spGetUnitDefID(id)] then
        --Spring.Echo("createUnitAtUnit ".."game_civilians.lua")   
        payLoadID = createUnitAtUnit(gaiaTeamID, loadType, id)
        if payLoadID then 
            return attachPayload(payLoadID, id)
        end
    end
end

function checkReSpawnTraffic()
    ----echo("checkReSpawnTraffic1")
    counter = 0
    toDeleteTable = {}
    if GG.CivilianTable then
        --assertTable(GG.CivilianTable)
        for id, data in pairs(GG.CivilianTable) do
            if id and TruckTypeTable[data.defID] then
                if doesUnitExistAlive(id) == true then
                    counter = counter + 1
                else
                    toDeleteTable[id] = true
                end
            end
        end
    end
    ----echo("checkReSpawnTraffic2")
    --assertTable(toDeleteTable)
    for id, data in pairs(toDeleteTable) do GG.CivilianTable[id] = nil end
      ----echo("checkReSpawnTraffic2.1")
    if counter < getNumberOfUnitsAtTime(GameConfig.city.population.vehicles) then
        local stepSpawn = mathMin(GameConfig.performance.civilianBatchSize,
                                   GameConfig.city.population.vehicles - counter)
        ----echo("checkReSpawnTraffic2.2")
        -- --echo(counter.. " of "..GameConfig.city.population.vehicles .." vehicles spawned")
        for i = 1, stepSpawn do
            local startNode, goalNode = getTrafficSpawnRoute()
            if startNode then
                local truckType = randDict(TruckTypeTable)
                local curb = trafficPoint(startNode, truckType, goalNode)
                if curb then
                    local id = spawnAMobileCivilianUnit(truckType, curb.x, curb.z, startNode, goalNode)
                    if id then loadTruck(id, "truckpayload") end
                end
            end
        end
    else
        ----echo("checkReSpawnTraffic2.8")
        --assertTable(TruckTypeTable)
        decimateArrivedCivilians(absDistance( getNumberOfUnitsAtTime(GameConfig.city.population.vehicles), counter), TruckTypeTable)
          ----echo("checkReSpawnTraffic2.9")
    end
    ----echo("checkReSpawnTraffic3")
end

function getNumberOfUnitsAtTime(value)
    h, m, _, pTime = getDayTime()
    piValue= math.pi * pTime
    mixValue = 0
    if piValue > math.pi*0.25 and  piValue < 0.8* math.pi then
        mixValue = mathSin(piValue)
    end
    blendedFactor = mix(1, GameConfig.civilians.population.nightReductionFactor, mixValue)
    --		--echo("Time:"..h..":"..m.." %:"..pTime.."->"..blendedFactor)
    return value * blendedFactor
end

function buildRouteSquareFromTwoUnits(unitOne, unitTwo, uType)
    local Route = {}

    x1, y1, z1 = spGetUnitPosition(unitOne)
    if doesUnitExistAlive(unitOne) == false then
        x1,y1,z1 = Game.mapSizeX/100 * mathRandom(10,90), 0, Game.mapSizeZ/100 * mathRandom(10,90)
    end

    x2, y2, z2 = spGetUnitPosition(unitTwo)
    if not x2 then     x2,y2,z2 = x1 + mathRandom(100,256)*randSign(), y1, z1 + mathRandom(100,256)*randSign() end

    if trafficVehicleTypes[uType] then
        local start = trafficPoint(unitOne, uType, unitTwo)
        local finish = trafficPoint(unitTwo, uType, unitOne)
        if not start or not finish then return nil end
        x1, y1, z1 = start.x, start.y, start.z
        x2, y2, z2 = finish.x, finish.y, finish.z
    end

    index = 1
    Route[index] = {}
    Route[index].x = x1
    Route[index].y = y1
    Route[index].z = z1

    index = index + 1
    Route[index] = {}

    boolLongWay = (distance(x1, y1, z1, x2, y2, z2) > 2048) or maRa()

    if boolLongWay == false then
        if spGetGroundHeight(x1, z2) > 5 then
            Route[index].x = x1
            Route[index].y = spGetGroundHeight(x1,z2)
            Route[index].z = z2

            index = index + 1
            Route[index] = {}
        end
    end

    Route[index].x = x2
    Route[index].y = y2
    Route[index].z = z2
    if trafficVehicleTypes[uType] then Route[index].trafficDestination = unitTwo end

    index = index + 1
    Route[index] = {}

    if boolLongWay == false then
        if spGetGroundHeight(x2, z1) > 5 then
            Route[index].x = x2
            Route[index].y = spGetGroundHeight(x2,z1)
            Route[index].z = z1

            index = index + 1
            Route[index] = {}
        end
    end

    Route[index].x = x1
    Route[index].y = y1
    Route[index].z = z1

    if trafficVehicleTypes[uType] then Route[index].trafficDestination = unitOne end

    return Route
end

function regenerateRoutesTable()
    -- Spring.Echo("Regenerating Routes Tabel")
    local newRouteTabel = {}
    TruckType = randDict(TruckTypeTable)

    if count(GG.BuildingTable) < 2 then 
        echo("regenerateRoutesTable no buildings");
        RouteTabel = newRouteTabel; 
        return 
    end
    for thisBuildingID, data in pairs(GG.BuildingTable) do -- [BuildingUnitID] = {x=x, z=z} 
        --echo("regenerateRoutesTable1")
        newRouteTabel[thisBuildingID] = {}
        for otherID, oData in pairs(GG.BuildingTable) do -- [BuildingUnitID] = {x=x, z=z} 		
            if thisBuildingID ~= otherID and isRouteTraversable(TruckType, thisBuildingID, otherID) then
                --echo("regenerateRoutesTable2")
                newRouteTabel[thisBuildingID][#newRouteTabel[thisBuildingID] + 1] = otherID
            end
        end
    end
    RouteTabel = newRouteTabel
end

function isRouteTraversable(defID, unitA, unitB)
    vA = getUnitPositionV(unitA)
    vB = getUnitPositionV(unitB)

    path = spRequestPath(UnitDefNames["truck_arab0"].moveDef.id, vA.x, vA.y,
                         vA.z, vB.x, vB.y, vB.z)

    return path ~= nil
end

function getCultureDependentDiretion(culture)
    if culture == "arabic" then return 0 end
    
    return mathMax(1, mathFloor(mathRandom(1, 3)))
 end

function spawnUnit(defID, x, z, paradeCarrier)
    -- Population origins are occupied building plots. Recheck the shared
    -- property sets at this boundary so a contaminated pool cannot put a
    -- second building or a ruin inside the existing house.
    local permittedParade = paradeCarrier == true and paradeCarrierTypes[defID]
    if (not MobileCivilianDefIds[defID] and not permittedParade) or allCivilianHouses[defID]
        or scrapHeapTypeTable[defID] then
        return nil
    end
    if not x then
        --echo("Spawning unit of typ " .. UnitDefs[defID].name ..                 " with no coords")
    end
    
    local dir = getCultureDependentDiretion(GameConfig.game.culture)
    local h = spGetGroundHeight(x, z)
    local id = spCreateUnit(defID, x, h, z, dir, gaiaTeamID)

    if id then
        --spSetUnitNoSelect(id, true)
        spSetUnitAlwaysVisible(id, true)
        return id
    end
end

-- truck or Person
function spawnAMobileCivilianUnit(defID, x, z, startID, goalID, paradeCarrier)
    local id = spawnUnit(defID, x, z, paradeCarrier)
    if id then
        -- assert(goalID)
        -- assert(startID)
        GG.CivilianTable[id] = {
            defID = defID,
            startID = startID,
            goalID = goalID
        }
        GG.UnitArrivedAtTarget[id] = true
        if civilianWalkingTypeTable[defID] then civilianLife:Register(id,startID) end
        return id
    end
end

function setUpRefugeeWayPoints()
    if not GG.CivilianEscapePointTable then GG.CivilianEscapePointTable = {} end
    for i = 1,4 do 
        GG.CivilianEscapePointTable[i] = mathRandom(1,1000)/1000
    end
end

local startFrame = spGetGameFrame() + 30*5
function gadget:Initialize()
    GG.StartCivilianBehaviour = startInternalBehaviourOfState
    -- Initialize global tables

    GG.CivilianTable = {}
    GG.DisguiseCivilianFor = {}
    GG.DiedPeacefully = {}
    GG.AerosolAffectedCivilians = {}
    GG.UnitArrivedAtTarget = {}
    GG.TravelFunctionRegistry= {}
    spSetGameRulesParam ( "culture",GameConfig.game.culture )
    startFrame = spGetGameFrame() + 30*5
    setUpRefugeeWayPoints()
    GG.CivilianLife = civilianLife
    GG.CivilianTraffic = {
        JoinSide = joinSide,
        GetRoutes = function() return RouteTabel end,
        Point = trafficPoint,
        Recovery = recovery,
        Spawn = spawnAMobileCivilianUnit,
        SpawnParade = function(defID, x, z, startID, goalID)
            if not paradeCarrierTypes[defID] then return nil end
            return spawnAMobileCivilianUnit(defID, x, z, startID, goalID, true)
        end,
        Load = loadTruck,
        BeginTravel = function(id)
            local data = GG.CivilianTable[id]
            return data and giveWaypointsToUnit(id, data.defID, data.startID) or false
        end,
    }
    local units = spGetAllUnits(); tableSort(units)
    for _, id in ipairs(units) do
        civilianLife:UnitCreated(id,spGetUnitDefID(id))
        if spGetUnitTeam(id)==gaiaTeamID then trafficActivities:Register(id,spGetUnitDefID(id)) end
    end
end

function gadget:Shutdown()
    GG.CivilianTraffic = nil
    GG.StartCivilianBehaviour = nil
    trafficActivities:Shutdown()
    civilianLife:Shutdown()
end

-----------------------------------------------------------------------------------------------------------------------
-----------------------------  Civilian Behaviour Part  ---------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------------

function travelInitialization(evtID, frame, persPack, startFrame, myID)
    boolDone = false

    if not myID then
        spEcho("Civilian function has no myID")
        return true, nil, persPack
    end

    if doesUnitExistAlive(myID) == false then 
        return true, nil, persPack
    end

    --update information
    hp, maxHp = spGetUnitHealth(myID)
    if not persPack.myHP then persPack.myHP = hp end
    if hp < maxHp * 0.5 then persPack.boolDamaged = true end

    if persPack.isTruck == nil then persPack.isTruck = trafficVehicleTypes[spGetUnitDefID(myID)] ~= nil end
    -- Vehicle breaks now happen at reserved destinations, after native braking.

    x, y, z = spGetUnitPosition(myID)

    if x and not persPack.currPos then
        persPack.currPos = {x = x, y = y, z = z}
    end

    if not persPack.maxTimeChattingInFrames  then persPack.maxTimeChattingInFrames  = 20 * 30 end
    if not persPack.arrivedDistance  then persPack.arrivedDistance = 300 end
    if not persPack.stuckCounter  then persPack.stuckCounter = 0 end

    --make sure only one instance of this function exists per UnitDefs - newer Ones prefered
    if not GG.TravelFunctionRegistry[myID] then GG.TravelFunctionRegistry[myID] = startFrame end

    if GG.TravelFunctionRegistry[myID] > startFrame then
        return true, nil, persPack, x,y,z, hp
    else
        GG.TravelFunctionRegistry[myID] = startFrame
    end

    if not persPack.boolAnarchy then persPack.boolAnarchy = false end

    -- <External GameState Handling>
    if GG.AerosolAffectedCivilians and GG.AerosolAffectedCivilians[myID] then
        return true, nil, persPack, x,y,z, hp
    end

    if GG.GlobalGameState and 
        GG.GlobalGameState == GameConfig.game.states.normal and
        persPack.boolAnarchy == true then 
        persPack.boolAnarchy = false
    end

    if GG.GlobalGameState and 
        GG.GlobalGameState ~= GameConfig.game.states.normal and
        not persPack.boolAnarchy  then
        startInternalBehaviourOfState(myID, "startAnarchyBehaviour")
        persPack.boolAnarchy = true
        return true, frame + mathRandom(30 * 5, 30 * 25), persPack, x,y,z, hp
    end
    -- </External GameState Handling>

    --first move order
    if not persPack.firstTime then
        local active = GG.CivilianUnitInternalLogicActive and GG.CivilianUnitInternalLogicActive[myID]
        local state = type(active) == "table" and active.state or active
        if state == GameConfig.civilians.activityStates.started then
            return true, frame + 15, persPack, x,y,z, hp
        end
        persPack.firstTime = true 
        persPack.goalIndex = mathMin(persPack.goalIndex + 1, #persPack.goalList)
        persPack = moveToLocation(myID, persPack)
    end
    
return boolDone, nil, persPack, x,y,z, hp
end

--1 (x 0, y n)
--2 (x mapSize, y n)
--3 (x n, 0)
--4 (x n, mapSize)

function getEscapePoint(index)
    if index == 1 then return 25,  GG.CivilianEscapePointTable[index] * Game.mapSizeZ end
    if index == 2 then return Game.mapSizeX,  GG.CivilianEscapePointTable[index] * Game.mapSizeZ end
    if index == 3 then return GG.CivilianEscapePointTable[index] *Game.mapSizeX, 25 end
    if index == 4 then return GG.CivilianEscapePointTable[index] *Game.mapSizeX, Game.mapSizeZ end
    spEcho("Unknown EscapePoint")
end

function isGoalWarzone(persPack)
    local goal = persPack.goalList[persPack.goalIndex]
    return goal and GG.CityAreaState and GG.CityAreaState:IsDangerous(goal.x, goal.z) or false
end

function travelInWarTimes(evtID, frame, persPack, startFrame, myID)
    boolDone = false
 -- avoid combat zones
     if maRa() == true and isGoalWarzone(persPack) and not persPack.boolRefugee then 
        if refugeeableTruckType[spGetUnitDefID(myID)] then
            persPack.boolRefugee = true 
            spSetUnitTooltip(myID, "Refugee from ".. getCountryByCulture(GameConfig.game.culture ,getDetermenisticMapHash(Game) + mathRandom(0,1)*randSign()))
            local payloadID = loadTruck(myID, "truckpayloadrefugee")
         
            if payloadID then
                civiliansNearby = foreach(getAllNearUnit(myID, 128),
                                function (id)
                                    defID = spGetUnitDefID(id)
                                    if civilianWalkingTypeTable[defID] and not GG.DisguiseCivilianFor[myID] then
                                        return id
                                    end
                                end
                                )
                if #civiliansNearby > 0 and maRa() == true then
                    id = getRandomElementFromTable(civiliansNearby)
                    if id then
                        map = getPieceMap(payloadID)
                        key,value= randDict(map)
                        spUnitAttach ( payloadID, id,  value )
                    end
                end
            end
        end
    end

    --Refugeebehaviour
    if persPack.boolRefugee == true then
    
        --Find known CivilianEscapePointTable (StartPoints) 
        if not persPack.CivilianEscapeIndex then persPack.CivilianEscapeIndex = mathRandom(1,4) end
        if GG.RefugeeExitGuards and GG.GlobalGameState ~= GameConfig.game.states.normal then
            GG.RefugeeExitGuards.Register(myID, persPack.CivilianEscapeIndex)
        end
        local evacuation = GG.RefugeeEvacuation
        local anarchy = evacuation and evacuation.Active()
        if anarchy and evacuation.Route(myID,frame) then
            return true, frame+30, persPack
        end

        ex,ez = getEscapePoint(persPack.CivilianEscapeIndex)
        ey = spGetGroundHeight(ex,ez)

        if not anarchy and distanceUnitToPoint(myID, ex,ey,ez) < 150 then
            spDestroyUnit(myID, false, true)
            return true, nil, persPack
        else
            Command(myID, "go", {x = ex,y = ey,z = ez }, {})
          return true, frame + mathRandom(15,45), persPack
        end
     end

    if distanceUnitToPoint(myID, persPack.goalList[persPack.goalIndex].x, persPack.goalList[persPack.goalIndex].y,
                           persPack.goalList[persPack.goalIndex].z) < 150 then
        
        persPack.goalIndex = persPack.goalIndex + 1

        if persPack.goalIndex > #persPack.goalList then
            GG.UnitArrivedAtTarget[myID] = true
            return true, nil, persPack
        end
        moveToLocation(myID,persPack)
    end

  return boolDone, frame + 30, persPack
end


function getUnitNearestTalkableAlly(id)
    -- Build a dense numeric array explicitly. foreach() may preserve holes from
    -- rejected candidates; table.sort cannot compare a numeric unitID with nil.
    local resultUnits = {}
    local nearby = getAllNearUnit(id, GameConfig.civilians.conversation.range, gaiaTeamID) or {}
    for _, ad in pairs(nearby) do
        if type(ad) == "number" and ad ~= id then
            local defID = spGetUnitDefID(ad)
            if defID and civilianWalkingTypeTable[defID] and civilianLife:CanSocialize(ad) then
                resultUnits[#resultUnits + 1] = ad
            end
        end
    end

    tableSort(resultUnits)
    if #resultUnits > 0 then return resultUnits[mathRandom(1,#resultUnits)] end
    return nil
end

function sozialize(evtID, frame, persPack, startFrame, myID)
    boolDone = false
    if not civilianLife:CanSocialize(myID) then
        if persPack.boolStartAChat then persPack.boolStartAChat = false end
        return false,nil,persPack
    end

  ---ocassionally detour toward the nearest ally or enemy
    if not persPack.boolStartAChat and randChance(80) and
        civilianWalkingTypeTable[persPack.mydefID] and 
        persPack.maxTimeChattingInFrames > 150  then  
           --[[ --echo("Soizialize with partnerID ")--]]
            persPack.chatPartnerID = getUnitNearestTalkableAlly(myID)
            if persPack.chatPartnerID then                
--                echo(myID.." starting a chat with "..persPack.chatPartnerID.. " at "..locationstring(myID)) 
                persPack.boolStartAChat = true
                persPack.chatDeadline = frame + 20*30
            end
    end

    if persPack.boolStartAChat == true then 
        if frame >= persPack.chatDeadline or persPack.maxTimeChattingInFrames <= 0 or
            not persPack.chatPartnerID or
            not doesUnitExistAlive(persPack.chatPartnerID) then
                --echo(myID.." chat has ended")
                persPack.boolStartAChat = false
                persPack.stranded = nil
                persPack = moveToLocation(myID, persPack)
            return true, frame + mathRandom(15,30), persPack
        end
    end

    if  persPack.boolStartAChat == false then
        persPack.maxTimeChattingInFrames = persPack.maxTimeChattingInFrames + 10
    end

    if persPack.boolStartAChat == true and persPack.chatPartnerID then
        local partnerID = persPack.chatPartnerID 
        if not civilianLife:CanSocialize(partnerID) then
            persPack.boolStartAChat=false
            persPack.stranded = nil
            persPack=moveToLocation(myID, persPack)
            return true,frame+30,persPack
        end
        if distanceUnitToUnit(myID, partnerID) > GameConfig.civilians.conversation.range then
            --echo(myID.." moving to chat ")
             px, py, pz = spGetUnitPosition(partnerID)
            Command(myID, "go", {x = px, y = py, z = pz}, {})
            Command(partnerID, "go", {
                            x = px + mathRandom(-20, 20),
                            y = py,
                            z = pz + mathRandom(-20, 20)
                        }, {})

            return true, frame + 30 , persPack        
        else 
            --stop and chat 
          --echo(myID.." chatting at "..locationstring(partnerID))
            Command(myID, "stop")
            Command(partnerID, "stop")
            -- Readiness controls when to chat, not how long the conversation lasts.
            -- Bias toward shorter chats without ever going below the minimum.
            local timeChattingInFrames = GameConfig.civilians.conversation.minDurationFrames + mathFloor(
                (GameConfig.civilians.conversation.maxDurationFrames - GameConfig.civilians.conversation.minDurationFrames) *
                mathRandom() * mathRandom() + 0.5)
            local timeChattingInMs = frameToMs(timeChattingInFrames)
            startInternalBehaviourOfState(myID, "startChatting", timeChattingInMs, partnerID)
            startInternalBehaviourOfState(partnerID, "startChatting", timeChattingInMs, myID)
            civilianLife:Conversation(myID,partnerID,timeChattingInFrames)
            persPack.maxTimeChattingInFrames  = 0
            -- Polling remains cheap and lets danger interrupt long conversations.
            return true, frame + 15, persPack
        end    
    end
    return boolDone, nil, persPack
end  


function snychronizedSocialEvents(evtID, frame, persPack, startFrame, myID)
    local prayerSlot = getPrayerSlot(frame)
    local prayerCall = GG.ActivePrayerCall
    if prayerSlot and prayerCall and prayerCall.slot == prayerSlot and civilianWalkingTypeTable[persPack.mydefID] and
       persPack.lastPrayerSlot ~= prayerSlot then
        -- Decide once per civilian and prayer window. A failed roll must not
        -- be retried every event-stream tick throughout the same window.
        persPack.lastPrayerSlot = prayerSlot
        if maRa() and startInternalBehaviourOfState(myID, "startPraying", prayerCall.index) then
            Command(myID, "stop")
            persPack.stranded = nil
            return true, frame + 1, persPack
        end
    end

    if GG.SocialEngineeredPeople and GG.SocialEngineeredPeople[myID] and GG.SocialEngineers[GG.SocialEngineeredPeople[myID]] then
        Command(myID, "stop")
        persPack.stranded = nil
        -- A stunned civilian cannot start protesting. Retry without dispatching
        -- the same blocked behaviour and STOP order every simulation frame.
        if civilianIntercepts.IsStunned(Spring, myID) then
            return true, frame + 5, persPack
        end
        startInternalBehaviourOfState(myID, "startPeacefullProtest", GG.SocialEngineeredPeople[myID])
        return true, frame + 1, persPack
    end

    return false, nil, persPack
end

local metaStuckDetection = function(id,pack,frame,x,z)
    if not GG.CivilianTraffic then return end
    if GG.GlobalGameState ~= GameConfig.game.states.normal then pack.boolStartAChat = nil end
    if pack.boolStartAChat or (pack.boolRefugee and GG.RefugeeEvacuation and GG.RefugeeEvacuation.Active()) then
        pack.stranded = nil
        return
    end
    local action = recovery.Step(id,pack,frame,x,z)
    if not action then return end
    if action == "removed" or action == "leaving" then return action end
    if pack.boolRefugee and GG.GlobalGameState ~= GameConfig.game.states.normal then
        if action == "reroute" and pack.CivilianEscapeIndex then
            for offset=1,3 do
                local side = (pack.CivilianEscapeIndex-1+offset)%4+1
                local ex,ez = getEscapePoint(side)
                if spGetGroundHeight(ex,ez) >= 0 then
                    pack.CivilianEscapeIndex = side
                    break
                end
            end
        end
        return -- travelInWarTimes owns the border order
    end
    if action == "retry" then
        pack.goalIndex = mathMin(pack.goalIndex+1,#pack.goalList)
    else
        local goal = pack.goalList[pack.goalIndex]
        local point = recovery.NewDestination(id,pack.mydefID,x,z,frame,goal.venue or goal.trafficDestination)
        if point then
            pack.goalList, pack.goalIndex = {point}, 1
        end
    end
    moveToLocation(id,pack)
    return action
end

function moveToLocation(myID, pack)
    local goal = pack.goalList[pack.goalIndex]
    Command(myID, "go", {x=mathCeil(goal.x), y=mathCeil(goal.y), z=mathCeil(goal.z)}, {})
    return pack
end

-- A route advances exactly once per curb arrival. Junctions, passengers,
-- scripted convoys and passing vehicles do not count as deliveries.
local function deliverRepairs(id, pack, house, frame)
    if frame < (nextRepair[house] or 0) or not GG.BuildingTable or not GG.BuildingTable[house]
        or not repairableHouses[spGetUnitDefID(house)] or spGetUnitTeam(house) ~= gaiaTeamID
        or not trafficActivities:IsFreightDelivery(id, pack, frame) then return end
    local hp, maximum, _, _, built = spGetUnitHealth(house)
    if not hp or hp <= 0 or hp >= maximum or built ~= 1 then return end
    local x, _, z = spGetUnitPosition(house)
    if not x or not GG.CityAreaState or not GG.CityAreaState:PeacefulFor(x, z, GameConfig.game.dayLengthFrames)
        or spGetUnitRulesParam(house, "raid_interior_hidden") == 1 then return end
    local repaired = mathMin(maximum, hp + repairPolicy.healthPerDelivery)
    local env = Spring.UnitScript.GetScriptEnv(house)
    if env and env.BuildingBlockRepaired then
        if not Spring.UnitScript.CallAsUnit(house, env.BuildingBlockRepaired, hp, repaired, maximum) then return end
    end
    spSetUnitHealth(house, {health=repaired})
    nextRepair[house] = frame + repairInterval
end

function travelInPeaceTimes(evtID, frame, persPack, startFrame, myID)
    boolDone = false

    -- if near Destination increase goalIndex
    if distanceUnitToPoint(myID, persPack.goalList[persPack.goalIndex].x, persPack.goalList[persPack.goalIndex].y,
                           persPack.goalList[persPack.goalIndex].z) < 100 then

        local goal = persPack.goalList[persPack.goalIndex]
        if persPack.isTruck and goal.trafficDestination then
            deliverRepairs(myID, persPack, goal.trafficDestination, frame)
        end
        if civilianLife:Arrive(myID,goal,frame) then
            return true, frame + 15, persPack
        end

        if persPack.boolDamaged == true and maRa() == true then persPack.boolTraumatized = true end
        
        persPack.goalIndex = persPack.goalIndex + 1
        if persPack.goalIndex > #persPack.goalList then
            GG.UnitArrivedAtTarget[myID] = true
            return true, nil, persPack
        else
            persPack = moveToLocation(myID, persPack)
        end
    end

    return boolDone, nil, persPack
end

CivilianInternalDebugStateStartTabel = {}
local PRAYER_STATE_GRACE_FRAMES = 15 * 30

function unitInternalLogic(evtID, frame, persPack, startFrame, myID)
    local activeStates = GG.CivilianUnitInternalLogicActive
    local internalState = activeStates and activeStates[myID]
    if not internalState then
        return false, nil, persPack
    end

    -- Accept legacy scalar states during migration, but all current writers
    -- publish { state = ..., behaviour = ... } records.
    local state = internalState
    local behaviour = "unknown"
    if type(internalState) == "table" then
        state = internalState.state
        behaviour = internalState.behaviour or behaviour
    end

    local currentFrame = spGetGameFrame()
    if state == GameConfig.civilians.activityStates.started then
        local stateStartFrame = CivilianInternalDebugStateStartTabel[myID]
        if not stateStartFrame then
            stateStartFrame = currentFrame
            CivilianInternalDebugStateStartTabel[myID] = stateStartFrame
        end

        local prayerTimedOut = behaviour == "pray" and
            currentFrame - stateStartFrame >
                getPrayDurationInFrames() + PRAYER_STATE_GRACE_FRAMES

        if not prayerTimedOut then
            return true, frame + 15, persPack
        end

       --echo(myID .. " prayer state timed out; restoring civilian movement")
        setSpeedEnv(myID, GameConfig.civilians.movement.walkingSpeedFactor)
        state = GameConfig.civilians.activityStates.ended
    end

    if state == GameConfig.civilians.activityStates.ended then
        local stateStartFrame = CivilianInternalDebugStateStartTabel[myID]
        if stateStartFrame then
            local durationFrames = currentFrame - stateStartFrame
          --  echo(myID .. " internal state " .. behaviour .. " lasted " ..                 (durationFrames / 30) .. " s")
        end

        if behaviour == "pray" then
            -- Also covers a prayer thread that was signalled before cleanup.
            setSpeedEnv(myID, GameConfig.civilians.movement.walkingSpeedFactor)
        end

        local goal = persPack.goalList and persPack.goalList[persPack.goalIndex]
        if goal and not civilianLife:ResumeGroup(myID) then
            Command(myID, "go", {
                x = mathCeil(goal.x),
                y = mathCeil(goal.y),
                z = mathCeil(goal.z)
            }, {})
        end

        activeStates[myID] = nil
        CivilianInternalDebugStateStartTabel[myID] = nil
        persPack.stuckCounter = 0
        persPack.stranded = nil
        return true, frame + 15, persPack
    end

    echo(myID .. " has invalid civilian internal state; clearing it")
    activeStates[myID] = nil
    CivilianInternalDebugStateStartTabel[myID] = nil
    return false, nil, persPack
end

function packStep(persPack, nextFrame, currentFrame)
    if nextFrame then
        persPack.LastStepFrame = (nextFrame - currentFrame)
    end
    return persPack
end

function travellFunction(evtID, frame, persPack, startFrame)
    --  only apply if Unit is still alive
    local myID = persPack.unitID

    -- Ownership callbacks revoke registration immediately, including UnitTaken
    -- before the engine publishes the new team. Pending events then expire.
    local registration=GG.CivilianTable[myID]
    if not registration or registration~=persPack.trafficRegistration then return nil,persPack end
    if spGetUnitTeam(myID) ~= gaiaTeamID then
        trafficActivities:Remove(myID)
        GG.CivilianTable[myID] = nil
        GG.UnitArrivedAtTarget[myID] = nil
        return nil, persPack
    end
    local guards=GG.RefugeeExitGuards
    if guards and guards.ControlsMovement(myID) then
        persPack.stuckCounter, persPack.stranded, persPack.currPos = 0,nil,nil
        return frame+15,packStep(persPack,frame+15,frame)
    end
    -- Passengers keep the same traffic record, but their carrier owns movement.
    -- Pause before arrival, stuck detection or social routines can remove him.
    if isCivilianPassenger(myID) or isHostageWitness(myID) then
        trafficActivities:Cancel(myID)
        if not doesUnitExistAlive(myID) then return nil, persPack end
        persPack.stuckCounter = 0
        persPack.stranded = nil
        persPack.currPos = nil
        return frame + 15, packStep(persPack, frame + 15, frame)
    end
    if (GG.CityParade and GG.CityParade:OwnsUnit(myID)) or
       (GG.CivilianGatherings and GG.CivilianGatherings:OwnsUnit(myID)) then
        trafficActivities:Cancel(myID)
        if not doesUnitExistAlive(myID) then return nil, persPack end
        persPack.stuckCounter = 0
        persPack.stranded = nil
        return frame + 15, packStep(persPack, frame + 15, frame)
    end

    local boolDone, retFrame, _, x, y, z = travelInitialization(evtID,frame,persPack,startFrame,myID)
    if boolDone then
        persPack.stranded = nil
        return retFrame,packStep(persPack,retFrame,frame)
    end

    local holding, nextTrafficFrame = trafficActivities:Step(myID,persPack,frame)
    if holding then
        persPack.stranded = nil
        return nextTrafficFrame,packStep(persPack,nextTrafficFrame,frame)
    end

    if civilianLife:Step(myID,persPack,frame) then
        persPack.stranded = nil
        return frame + 15, packStep(persPack,frame+15,frame)
    end

    boolDone, retFrame, persPack = unitInternalLogic(evtID, frame, persPack, startFrame, myID)
    if boolDone then
        persPack.stranded = nil
        return retFrame,packStep(persPack,retFrame,frame)
    end

    local action = metaStuckDetection(myID,persPack,frame,x,z)
    if action == "removed" then return nil,persPack end
    if action then return frame+15,packStep(persPack,frame+15,frame) end

    if GG.GlobalGameState == GameConfig.game.states.normal and not persPack.boolTraumatized then

        boolDone, retFrame, persPack = snychronizedSocialEvents(evtID, frame, persPack, startFrame, myID)
        if boolDone == true then return retFrame,packStep(persPack, retFrame, frame) end    

        boolDone, retFrame, persPack = sozialize(evtID, frame, persPack, startFrame, myID)
        if boolDone == true then return retFrame,packStep(persPack, retFrame, frame) end

        boolDone, retFrame, persPack = travelInPeaceTimes(evtID, frame, persPack, startFrame, myID)
        if boolDone == true then return retFrame,packStep(persPack, retFrame, frame) end

    else
        boolDone, retFrame, persPack = travelInWarTimes(evtID, frame, persPack, startFrame, myID)
        if boolDone == true then return retFrame,packStep(persPack, retFrame, frame) end
    end

    retFrame = frame + mathRandom(60, 90)
    return retFrame, packStep(persPack, retFrame, frame)
end

-----------------------------------------------------------------------------------------------------------------------
-----------------------------------------------------------------------------------------------------------------------

function getTargetNodeInWalkingDistance(startNodeID, defaultTargetNode)
    --assert(startNodeID)
    --assert(doesUnitExistAlive(startNodeID)==true, "Unit is dead")
    local listOfTargetNodes = RouteTabel[startNodeID]
    --assert(#listOfTargetNodes > 0)
    local listInRange = {}
    if #listOfTargetNodes == 0  then return defaultTargetNode end
    if #listOfTargetNodes == 1 then return listOfTargetNodes[1] end

    for i=1, #listOfTargetNodes do
        if distanceUnitToUnit(startNodeID, listOfTargetNodes[i]) < GameConfig.civilians.movement.maxWalkingDistance then
            listInRange[#listInRange + 1 ]= listOfTargetNodes[i]
        end
    end

    nrOfTargetsInRange = #listInRange
    if nrOfTargetsInRange == 0 then return defaultTargetNode end
    if nrOfTargetsInRange == 1 then return listInRange[1] end
    if nrOfTargetsInRange > 1 then 
        index = mathRandom(1,#listInRange)
        return listInRange[index] 
    end

return defaultTargetNode
end

function giveWaypointsToUnit(uID, uType, startNodeID)
    if isCivilianPassenger(uID) then return false end
    -- RouteTabel is rebuilt from buildings, some of which can subsequently
    -- disappear. Never feed stale/non-numeric IDs into Spring C callins.
    if type(uID)~="number" or type(startNodeID)~="number"
        or not doesUnitExistAlive(uID) or not doesUnitExistAlive(startNodeID)
        or not spGetUnitPosition(uID) or not spGetUnitPosition(startNodeID) then
        return false
    end

    local registration=GG.CivilianTable[uID]
    if not registration or spGetUnitTeam(uID)~=gaiaTeamID then return false end

    local candidates=RouteTabel[startNodeID]
    if type(candidates)~="table" then return false end
    local validCandidates={}
    for _,candidate in ipairs(candidates) do
        if type(candidate)=="number" and doesUnitExistAlive(candidate)
            and spGetUnitPosition(candidate) then
            validCandidates[#validCandidates+1]=candidate
        end
    end
    if #validCandidates==0 then return false end

    local walking=civilianWalkingTypeTable[uType]
    local targetNodeID
    if walking then
        targetNodeID=civilianLife:SelectTarget(uID,startNodeID,validCandidates)
    else
        local choice=mathRandom(1,#validCandidates)
        targetNodeID=trafficActivities:MealTarget(uID,uType,validCandidates,choice,spGetGameFrame())
            or validCandidates[choice]
    end
    if type(targetNodeID)~="number" or not doesUnitExistAlive(targetNodeID)
        or not spGetUnitPosition(targetNodeID) then return false end

    local route=walking and civilianLife:BuildRoute(uID,startNodeID,targetNodeID)
    route=route or buildRouteSquareFromTwoUnits(startNodeID,targetNodeID,uType)
    if not route or not route[1] then return false end
    if trafficVehicleTypes[uType] then route=trafficActivities:PrepareRoute(uID,route) end

    GG.EventStream:CreateEvent(travellFunction, { -- persistance Pack
        mydefID = uType,
        myTeam = spGetUnitTeam(uID),
        unitID = uID,
        trafficRegistration = registration,
        goalIndex = 1,
        goalList = route
    }, spGetGameFrame() + mathMax(1, uID % 100), uID)
    return true
end

function testClampRoute(Route, defID) return Route end

-- If a route vanished with its building there is no travel event left.
-- Keep just this failed arrival queued, and retry on the existing batch clock.
local function recoverArrival(id,data)
    local frame = spGetGameFrame()
    local x,_,z = spGetUnitPosition(id)
    if not x then return false end
    local action = recovery.Step(id,data,frame,x,z)
    if action == "removed" then return false end
    data.retryFrame = frame + (action == "leaving" and 15 or 90)
    if action == "retry" or action == "reroute" then
        for _, house in ipairs(recovery.Nearby(x,z,false,frame)) do
            if RouteTabel[house.id] and giveWaypointsToUnit(id,data.defID,house.id) then
                data.startID, data.retryFrame, data.stranded = house.id, nil, nil
                return false
            end
        end
    end
    return true
end

function issueArrivedUnitsCommands()
    if not GG.UnitArrivedAtTarget or next(GG.UnitArrivedAtTarget) == nil then
        return
    end

    local held = {}
    for id in pairs(GG.UnitArrivedAtTarget) do
        local data=GG.CivilianTable[id]
        if type(id) ~= "number" then
            -- Invalid arrivals must not reach an engine unit-ID argument.
        elseif spGetUnitTeam(id) ~= gaiaTeamID then
            GG.CivilianTable[id] = nil
        elseif isCivilianPassenger(id) or isHostageWitness(id) then
            if data then data.stranded, data.retryFrame = nil, nil end
            held[id] = true
        elseif (GG.CityParade and GG.CityParade:OwnsUnit(id)) or
            (GG.CivilianGatherings and GG.CivilianGatherings:OwnsUnit(id)) then
            if data then data.stranded, data.retryFrame = nil, nil end
            held[id] = true
        elseif GG.CityParade and GG.CityParade:OnArrived(id) then
            -- A float retires at an ordinary traffic destination.
        elseif type(id)=="number" and type(data)=="table"
            and type(data.startID)=="number"
            and doesUnitExistAlive(id) then
            if data.retryFrame and data.retryFrame > spGetGameFrame() then
                held[id] = true
            elseif (data.stranded and data.stranded.leaving) or
                giveWaypointsToUnit(id,data.defID,data.startID) == false then
                if recoverArrival(id,data) then held[id] = true end
            else
                data.retryFrame, data.stranded = nil, nil
            end
        end
    end
    GG.UnitArrivedAtTarget = held
end

function decimateArrivedCivilians(nrToDecimate, typeTable)
    nrToDecimate = mathFloor(nrToDecimate)
    -- --echo("Decimation called"..nrToDecimate)
    if nrToDecimate <= 0 then return end
    --assertTable(GG.UnitArrivedAtTarget)
    newUnitsArrivedAtTarget = {}
    for id, bArrived in pairs(GG.UnitArrivedAtTarget) do
        if id and GG.CivilianTable[id] and not GG.CivilianTable[id].retryFrame and
            spGetUnitTeam(id) == gaiaTeamID and
            doesUnitExistAlive(GG.CivilianTable[id].startID) == true and
            doesUnitExistAlive(id) == true and 
            GG.DisguiseCivilianFor[id] == nil and
            not isCivilianPassenger(id) and
            not (GG.CityParade and GG.CityParade:OwnsUnit(id)) and
            not (GG.CivilianGatherings and GG.CivilianGatherings:OwnsUnit(id)) and
            not civilianLife:IsProtected(id) and
            typeTable[GG.CivilianTable[id].defID] then
            spDestroyUnit(id, false, true)
            ----echo("Killing Unit:"..id)
            if doesUnitExistAlive(id) == false then
                GG.UnitArrivedAtTarget[id] = nil
                nrToDecimate = nrToDecimate - 1
            end
            if nrToDecimate <= 0 then return end
        end
    end
end

function gadget:GameFrame(frame)
    if frame % 12 == 0 then hotelCards.Update(frame) end
    trafficActivities:Frame(frame)
    civilianLife:Frame(frame)

    if boolInitialized == false then       
        spawnInitialPopulation(frame)
    elseif boolInitialized == true and frame > 0 and frame % 5 == 0 then
        -- Check number of Units	
        if frame % 30 == 0 and frame > startFrame then 
            checkReSpawnPopulation() 
            checkResetTemporaryStopped(frame)
        end

        if frame % 55 == 0 and frame > startFrame then checkReSpawnTraffic() end

        issueArrivedUnitsCommands()   
    end

    OpimizationFleeing.accumulatedCivilianDamage = mathMax(0, OpimizationFleeing.accumulatedCivilianDamage  - 1)
end


