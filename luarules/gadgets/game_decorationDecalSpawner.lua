function gadget:GetInfo()
    return {
        name = "Decal spawner",
        desc = "Coordinates Traffic ",
        author = "Picasso",
        date = "3rd of May 2010",
        license = "GPL3",
        layer = 3,
        version = 1,
        enabled = true
    }
end

if (gadgetHandler:IsSyncedCode()) then
    VFS.Include("scripts/lib_UnitScript.lua")
    VFS.Include("scripts/lib_mosaic.lua")
    local GameConfig = getGameConfig()
    local Type_BaseTypeMap = getUnitType_BaseTypeMap(UnitDefs,
                                               GameConfig.game.culture)

    local defIDDecalNameMap = getDecalMap(GameConfig.game.culture)
    local gaiaTeamID = Spring.GetGaiaTeamID()
    local houseTypeTable = getCultureUnitModelTypes(GameConfig.game.culture,
                                              "house", UnitDefs)
    local objectiveTypeTable = getObjectiveTypes(UnitDefs)

    function gadget:GameFrame(n) frameDelayedAction(n) end

    local SpawnedUnits = {}

    -- Cache API functions used by callbacks in this scope.
    local mathRandom = math.random
    local spGetGameFrame = Spring.GetGameFrame
    local spGetUnitDefID = Spring.GetUnitDefID
    local spGetUnitPosition = Spring.GetUnitPosition
    local spGetUnitTeam = Spring.GetUnitTeam
    local spGetUnitIsDead = Spring.GetUnitIsDead
    local spGetUnitRulesParam = Spring.GetUnitRulesParam
    local tableInsert = table.insert

    function frameDelayedAction(frame)
        if SpawnedUnits[frame] then

            for i = 1, #SpawnedUnits[frame] do

                local unitID = SpawnedUnits[frame][i].id
                local unitDefID = SpawnedUnits[frame][i].defID
                local teamID = SpawnedUnits[frame][i].teamID
                local baseType = Type_BaseTypeMap[UnitDefs[unitDefID].name]

                if objectiveTypeTable[unitDefID] and objectiveTypeTable[unitDefID] == "land" then
                    baseType = "house"
                end

                if baseType and defIDDecalNameMap[baseType] and teamID == gaiaTeamID
                    and spGetUnitDefID(unitID)==unitDefID and not spGetUnitIsDead(unitID) then

                    x, y, z = spGetUnitPosition(unitID)

                    local rural = spGetUnitRulesParam(unitID,'city_rural_plot')==1
                    local nearby
                    if not rural then
                        nearby = foreach(getAllNearUnit(unitID, 725), function(id)
                            local defID = spGetUnitDefID(id)
                            if spGetUnitTeam(id) == gaiaTeamID and
                                houseTypeTable[defID] or objectiveTypeTable[defID] then
                                return id
                            end
                        end)
                    end

                    ID = 0
                    if nearby and count(nearby) > 2 then
                        nrElement = mathRandom(1, #defIDDecalNameMap[baseType].urban)
                        ID = defIDDecalNameMap[baseType].urban[nrElement]
                    else
                        nrElement = mathRandom(1, #defIDDecalNameMap[baseType].rural)
                        ID = defIDDecalNameMap[baseType].rural[nrElement]
                    end

                    if  isNotNearOcean(x,z, 200) then
                        GG.UnitsToSpawn:PushCreateUnit(ID, x, y, z, mathRandom(1, 4), gaiaTeamID)
                    end
                end
            end
        end
        SpawnedUnits[frame] = nil
    end

    function isNotNearOcean(x,z, Size)
        min, avg, max = getGroundHeigthGrid(x,z, Size)
        return not(min <= 0)
    end

    function gadget:UnitCreated(unitID, unitDefID, teamID)
        frame = spGetGameFrame() + 1
        if not SpawnedUnits[frame] then SpawnedUnits[frame] = {} end
        set = {id = unitID, defID = unitDefID, teamID = teamID}
        tableInsert(SpawnedUnits[frame], set)
    end
end
