function gadget:GetInfo()
    return {
        name = "Refugee Streams and Military Gadget",
        desc = "Coordinates Refugeestreams ",
        author = "Picasso",
        date = "3rd of May 2022",
        license = "GPL3",
        layer = 4,
        version = 1,
        enabled = true
    }
end

if (not gadgetHandler:IsSyncedCode()) then return false end

VFS.Include("scripts/lib_UnitScript.lua")
VFS.Include("scripts/lib_mosaic.lua")

statistics = {}
local GameConfig = getGameConfig()
--if not Game.version then Game.version = GameConfig.game.version end
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetGroundHeight = Spring.GetGroundHeight

local spSetUnitAlwaysVisible = Spring.SetUnitAlwaysVisible
local spCreateUnit = Spring.CreateUnit
local spDestroyUnit = Spring.DestroyUnit

local UnitDefNames = getUnitDefNames(UnitDefs)
local TruckTypeTable = getCultureUnitModelTypes(GameConfig.game.culture,
                                                "truck", UnitDefs)

local loadableTruckType = getLoadAbleTruckTypes(UnitDefs, TruckTypeTable, GameConfig.game.culture)
local refugeeAbleTruckType = getRefugeeAbleTruckTypes(UnitDefs, TruckTypeTable, GameConfig.game.culture)
local gaiaTeamID = Spring.GetGaiaTeamID() 

local isFailedState = (( getDetermenisticMapHash(Game) % 2 ) == 0) or true
local MAX_STUCK_COUNTER = 3
local isPeaceTime= true
local exitGuards
local cityRefugees = {}

-- Spring.Echo("Game:Civilians: Map is a failed state ".. toString(isFailedState))

-- Cache API functions used by callbacks in this scope.
local mathFloor = math.floor
local mathMax = math.max
local mathRandom = math.random
local mathCos = math.cos
local mathSin = math.sin
local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
local spTestMoveOrder = Spring.TestMoveOrder
local spEcho = Spring.Echo
local spGetUnitEstimatedPath = Spring.GetUnitEstimatedPath
local spGetUnitPieceMap = Spring.GetUnitPieceMap
local spSetUnitMoveGoal = Spring.SetUnitMoveGoal
local spSetUnitTooltip = Spring.SetUnitTooltip
local spUnitAttach = Spring.UnitAttach

function attachPayload(payLoadID, id)
    if payLoadID then
           --echo("Attaching payload to refugee")
           spSetUnitAlwaysVisible(payLoadID,true)
           pieceMap = spGetUnitPieceMap(id)
           --assert(pieceMap["attachPoint"], "Truck has no attachpoint")
           spUnitAttach(id, payLoadID, pieceMap["attachPoint"])
           return payLoadID
    end
end

function loadTruck(id, loadType)
    if loadableTruckType[spGetUnitDefID(id)] then
        --Spring.Echo(id .. " is a loadable truck ")
--        Spring.Echo("createUnitAtUnit ".."game_refugees.lua")   
        payLoadID = createUnitAtUnit(gaiaTeamID, loadType, id)

        return attachPayload(payLoadID, id)
    end
end

function loadRefugee(id, loadType)
    if refugeeAbleTruckType[spGetUnitDefID(id)] then
     --   Spring.Echo(id .. " is a refugee loadable truck ")
        --Spring.Echo("createUnitAtUnit ".."game_refugees.lua") 
        payLoadID = createUnitAtUnit(gaiaTeamID, loadType, id)
        return attachPayload(payLoadID, id)
    end
end

function getCultureDependentDiretion(culture)
    if culture == "arabic" then return 0 end
    
    return mathMax(1, mathFloor(mathRandom(1, 3)))
 end

function spawnUnit(defID, x, z)
    if not x then
        echo("Spawning unit of typ " .. UnitDefs[defID].name ..
                 " with no coords")
    end
    
    dir = getCultureDependentDiretion(GameConfig.game.culture)
    h = spGetGroundHeight(x, z)
    id = spCreateUnit(defID, x, h, z, dir, gaiaTeamID)

    if id then
        spSetUnitAlwaysVisible(id, true)
        return id
    end
end



function gadget:Initialize()
    for i=1,4 do
        setUpRefugeeWayPoints(i)
    end
    exitGuards = VFS.Include("luarules/gadgets/include/refugee_exit_guards.lua").New(
        Spring, Game, UnitDefs, UnitDefNames, CMD, getRefugeePoint,
        function(id) return GG.RefugeeEvacuation and GG.RefugeeEvacuation.IsProtected(id) end)
    GG.RefugeeExitGuards = exitGuards
end

function gadget:UnitDestroyed(id)
    cityRefugees[id] = nil
    if exitGuards then exitGuards.UnitDestroyed(id) end
end

function gadget:Shutdown()
    if exitGuards then exitGuards.StandDown() end
    if GG.RefugeeExitGuards == exitGuards then GG.RefugeeExitGuards = nil end
end

local militaryExitPointType = getMilitarySpawnExitTypes(UnitDefs)
function getMilitaryObjectiveEntryPoint()
    local result = {}
    local objectives = GG.Objectives
    for unitID, objective in pairs(objectives) do 
        if militaryExitPointType[objective.defID] then
            result[#result+1] = unitID
        end 
    end
    return result
end

local refugeeEntryExitPointType = getRefugeeSpawnExitTypes(UnitDefs)
function getRefugeeObjectiveEntryPoint()
    local result = {}
    local objectives = GG.Objectives
    for unitID, objective in pairs(objectives) do 
        if refugeeEntryExitPointType[objective.defID] then
            result[#result+1] = unitID
        end 
    end
    return result
end

function getMilitarySpawnPoint(index, boolIgnoreObjectives)
    if not boolIgnoreObjectives then
        militaryEntryPoints = getMilitaryObjectiveEntryPoint()
        if #militaryEntryPoints > 0 then
            mine = militaryEntryPoints[(index % #militaryEntryPoints) +1]
            if mine then
                x,y,z = spGetUnitPosition(mine)
                return x, z
            end 
        end 
    end
    return getMilitaryPoint(index)
end

function getMilitaryExitPoint(index, boolIgnoreObjectives)
    return getMilitaryPoint(index)
end


function getRefugeeExitPoint(index, boolIgnoreObjectives)
    if not boolIgnoreObjectives and isPeaceTime then
        refugeeEntryPoints = getRefugeeObjectiveEntryPoint()
        if #refugeeEntryPoints > 0 then
            mine = refugeeEntryPoints[(index % #refugeeEntryPoints) +1]
            if mine then
                x,y,z = spGetUnitPosition(mine)
                return x, z
            end 
        end 
    end
    return getRefugeePoint(index)
end

function getRefugeeEntryPoint(index, boolIgnoreObjectives)
    if not isPeaceTime then
        unitId, pos =  randDict(GG.BuildingTable)
        if unitId then
            return pos.x, pos.z, true
        end
    end

    if not boolIgnoreObjectives then
        refugeeEntryPoints = getRefugeeObjectiveEntryPoint()
        if #refugeeEntryPoints > 0 then
            mine = getSafeRandom(refugeeEntryPoints, 1)
            if mine then
                x,y,z = spGetUnitPosition(mine)
                return x, z
            end 
        end 
    end
    return getRefugeePoint(index)
end

indexOffset = 0


function getMilitaryPoint(index)
    if index == 1 then return 25,  GG.CivilianEscapePointTable[index] * Game.mapSizeZ end
    if index == 2 then return Game.mapSizeX,  GG.CivilianEscapePointTable[index] * Game.mapSizeZ end
    if index == 3 then return GG.CivilianEscapePointTable[index] * Game.mapSizeX, 25 end
    if index == 4 then return GG.CivilianEscapePointTable[index] * Game.mapSizeX, Game.mapSizeZ end
    spEcho("Unknown EscapePoint")
end

function setUpRefugeeWayPoints(index)
    if not GG.CivilianEscapePointTable then GG.CivilianEscapePointTable = {} end
     GG.CivilianEscapePointTable[index] = mathRandom(1,1000)/1000
end


local escapeeHash = getDetermenisticMapHash(Game)
local rStuck = {}
local refugeeTable = {}
function refugeeStream(frame)
    ex,ez = getRefugeeExitPoint(((escapeeHash + 1 + indexOffset)%4)+1)
    ey = spGetGroundHeight(ex,ez)
    if ey < 0 then
        indexOffset = indexOffset +1
    end

  
    boolAtLeastOnePath = false
         foreach(refugeeTable,
            function(id)
                if  id and  not spGetUnitIsDead(id) then return id else   refugeeTable[id] = nil end
            end,
             function(id) --stuckdetection
                    if not rStuck[id] then 
                        rStuck[id] = {counter = 0, pos = {}}
                        rStuck[id].pos.x,rStuck[id].pos.y,rStuck[id].pos.z = 0,0,0
                    end

                    x,y,z = spGetUnitPosition(id)
                    if x then 
                        dist = distance(x,y,z, rStuck[id].pos.x,rStuck[id].pos.y,rStuck[id].pos.z )
                            if dist < 30 then
                               rStuck[id].counter = rStuck[id].counter + 1 
                            else
                                rStuck[id].counter = mathMax(0, rStuck[id].counter -1)
                            end
                        rStuck[id].pos.x,rStuck[id].pos.y,rStuck[id].pos.z = x,y,z
                        return id
                    end
                end,
            function(id)
                local evacuation = GG.RefugeeEvacuation
                local anarchy = evacuation and evacuation.Active()
                if not isPeaceTime and (cityRefugees[id] or anarchy) then
                    exitGuards.Register(id, ((escapeeHash + 1 + indexOffset)%4)+1)
                end
                if anarchy and evacuation.Route(id,frame) then
                    rStuck[id].counter=0
                    return
                end
                if not anarchy and (distanceUnitToPoint(id, ex,ey,ez) < 150 or rStuck[id].counter > MAX_STUCK_COUNTER) then
                    spDestroyUnit(id, false, true)
                    refugeeTable[id] = nil
                    if rStuck[id].counter > MAX_STUCK_COUNTER then
                       setUpRefugeeWayPoints(((escapeeHash + 1 + indexOffset)%4)+1)
                       rStuck[id] = nil
                    end
                else
  
                     ex,ez = getRefugeeExitPoint(((escapeeHash + 1+ indexOffset)%4)+1)
                     ey = spGetGroundHeight(ex,ez)
                     if ey < 0 then
                        indexOffset = indexOffset +1
                     end
                     offx, offz = mathRandom(25, 50) , mathRandom(25, 50)
                     Command(id, "go", {x = ex + offx,y = ey,z = ez + offz }, {"shift"})
                     Command(id, "go", {x = ex + offx,y = ey,z = ez + offz }, {})
                     path = spGetUnitEstimatedPath(id)
                     if path then
                        boolAtLeastOnePath = true
                    end
                end
            end
        )
    if not boolAtLeastOnePath then
        setUpRefugeeWayPoints(((escapeeHash + 1 + indexOffset)%4)+1)
    end

    if count(refugeeTable) < mathRandom(3,5) then
       local sx,sz,fromCity = getRefugeeEntryPoint(((escapeeHash+ indexOffset) % 4) + 1, maRa())
       if spGetGroundHeight(sx,sz) < 0 then
            indexOffset = indexOffset +1
            return
       end
       local id =  spawnUnit("truck_arab"..math.random(1,8), sx, sz)
       if not id then return end
--       echo("Start Loading refugee")
       payloadID = loadRefugee(id, "truckpayloadrefugee")
       --assert(payloadID)

       refugeeTable[id]= id   
       if fromCity then
           cityRefugees[id] = true
           exitGuards.Register(id, ((escapeeHash + 1 + indexOffset)%4)+1)
       end
       spSetUnitTooltip(id, "Refugee from ".. getCountryByCulture(GameConfig.game.culture , escapeeHash + mathRandom(0,1)*randSign()))

       if GG.RefugeeEvacuation and GG.RefugeeEvacuation.Active() then
           exitGuards.Register(id, ((escapeeHash + 1 + indexOffset)%4)+1)
           if GG.RefugeeEvacuation.Route(id,frame) then return end
       end

        offx, offz = mathRandom(25, 50) * randSign(), mathRandom(25, 50) * randSign()
        spSetUnitMoveGoal(id, ex, ey, ez)
        Command(id, "go", {x = ex + offx,y = ey,z = ez + offz }, {})
    end   
end

local militaryTable = {}
local mStuck = {}
local militaryUnitTypesTable = getSpawnedMilitaryUnitTypeTable()
local militarySpawnSpacing = 96
local function militarySpawnPosition(name, sx, sz)
    local defID = UnitDefNames[name].id
    local def = UnitDefs[defID]
    local halfSize = mathMax((def.xsize or 4)*4, (def.zsize or 4)*4)
    local clearance = mathMax(militarySpawnSpacing, halfSize*2+32)
    -- Search nearby rings instead of placing the whole patrol on one point.
    -- Earlier units in this batch already appear in the occupancy query.
    for ring=0,5 do
        for side=0,(ring==0 and 0 or 15) do
            local angle = side*math.pi/8
            local x,z = sx+mathCos(angle)*ring*clearance, sz+mathSin(angle)*ring*clearance
            if x>=halfSize and z>=halfSize and x<=Game.mapSizeX-halfSize and z<=Game.mapSizeZ-halfSize then
                local y = spGetGroundHeight(x,z)
                if (def.canFly or y>=0)
                    and spTestMoveOrder(defID,x,y,z,0,0,0,true,true,false)
                    and #spGetUnitsInCylinder(x,z,clearance)==0 then
                    return x,z
                end
            end
        end
    end
    -- A blocked entrance gets another attempt next batch, never an overlapping spawn.
end

function militaryStream(frame)
    local ex,ez = getMilitaryExitPoint(((escapeeHash + indexOffset)%4)+1)
    local ey = spGetGroundHeight(ex,ez)
    if ey < 0 then
        indexOffset = indexOffset +1
        return
    end

    if not isPeaceTime then        
        aex,aez =  GG.CityAreaState:getHighestDangerLocation()
        if aex then
            ex, ez = aex, aez
            ey = spGetGroundHeight(ex,ez)
        end
    end

    boolAtLeastOnePath = false
         foreach(militaryTable,           
            function(id)
                if  id and not spGetUnitIsDead(id) then return id else  militaryTable[id] = nil end 
            end,
             function(id) --stuckdetection
                    if not mStuck[id] then 
                        mStuck[id] = {counter = 0, pos = {}}
                        mStuck[id].pos.x,mStuck[id].pos.y,mStuck[id].pos.z = 0,0,0
                    end

                    x,y,z = spGetUnitPosition(id)
                    if not x then return end
                    dist = distance(x,y,z, mStuck[id].pos.x,mStuck[id].pos.y,mStuck[id].pos.z )
          
                        if dist < 30 then
                           mStuck[id].counter = mStuck[id].counter + 1 
                        else
                            mStuck[id].counter = mathMax(0, mStuck[id].counter -1)
                        end

                    mStuck[id].pos.x,mStuck[id].pos.y,mStuck[id].pos.z= x,y,z        
                    return id
                end,
            function(id)
                if distanceUnitToPoint(id, ex,ey,ez) < 150 or mStuck[id].counter > MAX_STUCK_COUNTER then
                    spDestroyUnit(id, false, true)
                    militaryTable[id] = nil
                    if mStuck[id].counter > MAX_STUCK_COUNTER then
                        setUpRefugeeWayPoints(((escapeeHash + indexOffset)%4)+1)
                    end
                    mStuck[id] = nil              
                else                    
                     offx, offz = mathRandom(25, 50) , mathRandom(25, 50)
                     Command(id, "go", {x = ex + offx,y = ey,z = ez + offz }, {"shift"})
                     Command(id, "go", {x = ex + offx,y = ey,z = ez + offz }, {})
                     path = spGetUnitEstimatedPath(id)
                     if path then
                        boolAtLeastOnePath = true
                    end
                end
            end
        )
    if not boolAtLeastOnePath then
        setUpRefugeeWayPoints(((escapeeHash + indexOffset)%4)+1)
    end

    target =  mathMax(0,mathRandom(3,5) - count(militaryTable))
    for i= 1, target, 1 do
       local sx,sz = getMilitarySpawnPoint(((escapeeHash + indexOffset + 1)%4)+1)
       local name = militaryUnitTypesTable[mathRandom(1,#militaryUnitTypesTable)]
       sx,sz = militarySpawnPosition(name,sx,sz)
       local id = sx and spawnUnit(name,sx,sz)
       if id then
            militaryTable[id]=id
            offx, offz = mathRandom(25, 50) * randSign(), mathRandom(25, 50) * randSign()
            spSetUnitMoveGoal(id, ex, ey, ez)
            Command(id, "go", {x = ex + offx,y = ey,z = ez + offz }, {})
       end
    end   
end

function gadget:GameFrame(frame)
    if frame % 60 == 0 then
        isPeaceTime = GG.GlobalGameState == GameConfig.game.states.normal

        if isFailedState or not isPeaceTime  then
            refugeeStream(frame)
        end
        exitGuards.Step(isPeaceTime, ((escapeeHash + 1 + indexOffset)%4)+1)
    end

    if (isFailedState or not isPeaceTime) and frame % 600 == 0 then
        militaryStream(frame)
    end
end
