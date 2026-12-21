include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"
include "lib_staticstring.lua"
include "lib_mosaic.lua"

local TablesOfPiecesGroups = {}
boolSafeHouseActive = false
local GameConfig = getGameConfig()
containingHouseID = nil
local gaiaTeamID = Spring.GetGaiaTeamID()
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitTeam = Spring.GetUnitTeam

local myTeamID = Spring.GetUnitTeam(unitID)
local spGetUnitPosition = Spring.GetUnitPosition
local houseTypeTable = getCultureUnitModelTypes(GameConfig.game.culture, "house", UnitDefs)
local safeHouseUpgradeTypeTable = getSafeHouseUpgradeTypeTable(UnitDefs, unitDefID)
local safeHouseTypeTable = getSafeHouseTypeTable(UnitDefs)
local operativeTypeTable = getOperativeTypeTable(UnitDefs)
function script.HitByWeapon(x, z, weaponDefID, damage) return damage;end

center = piece "center"
Icon = piece "Icon"

function preventBuildingNearPreexistingSafehouse()
    boolResult = false
    foreach(
        getAllNearUnit(unitID, 100),
        function(id)
            if spGetUnitTeam(id) == myTeamID and id ~= unitID then 
                return id
            end
        end,
        function(id)
            defID = spGetUnitDefID(id)
            if safeHouseTypeTable[defID] or safeHouseUpgradeTypeTable[defID] then
                --we already have something in this building -- abort
                boolResult=  true
            end
        end
        )
    
    return boolResult
end

function script.Create()
    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
    -- An ownership replacement is the existing safehouse, not another build in
    -- an occupied house. Keep its attachment and avoid re-running the trap.
    local replacement = GG.UnitReplacement
    local replacingID = replacement and replacement.oldID
    if replacingID then
        for houseID,occupant in pairs(GG.houseHasSafeHouseTable or {}) do
            if occupant == replacingID and isCityBuildingHabitable(houseID) then
                containingHouseID = houseID
                GG.houseHasSafeHouseTable[houseID] = unitID
                if GG.SetHouseIconHost then GG.SetHouseIconHost(unitID, houseID) end
                break
            end
        end
    end
    boolPredecessorSafehouseNearby = not replacingID and preventBuildingNearPreexistingSafehouse()
    if boolPredecessorSafehouseNearby == false then
        if not containingHouseID then StartThread(houseAttach) end
        StartThread(drawMapRoom)
        Spring.SetUnitBlocking(unitID, false, false, false)
    else
        StartThread(killDelayed)
    end
    StartThread(healAgentsNearbyCyle)
    setSafeHouseTeamName(unitID)
end

function killDelayed()
    Sleep(1)
    echo("Killing due safehouse being near a predecessor")
    if GG.SafehouseTrace then GG.SafehouseTrace.Removal(unitID, "near_existing_safehouse") end
    destroyUnitConditional(unitID, false, true)
end

function houseAttach()
    Sleep(GameConfig.espionage.safehouses.unattachedLifetimeMs)
    checkPreExistingKill(unitID, unitID)
    waitTillComplete(unitID)
    if not isUnitComplete(unitID) then return end

    foreach(getAllNearUnit(unitID, GameConfig.espionage.safehouses.buildRange),
    function(id) -- filter out all the safe houses
        if houseTypeTable[Spring.GetUnitDefID(id)] and Spring.GetUnitTeam(id) == gaiaTeamID
            and isCityBuildingHabitable(id) then return id end
        end, 
    function(houseID)
        if containingHouseID then return end

        if not GG.houseHasSafeHouseTable then GG.houseHasSafeHouseTable = {} end

        local occupant = GG.houseHasSafeHouseTable[houseID]
        local enemyTeamID, carry, money, material
        local counterintelligence
        if occupant and doesUnitExistAlive(occupant) then
            waitTillComplete(occupant)
            -- The occupant, its owner or the host can change while we wait.
            if GG.houseHasSafeHouseTable[houseID] ~= occupant or not isUnitComplete(occupant)
                or not isUnitComplete(unitID) or not isCityBuildingHabitable(houseID) then return end
            enemyTeamID = spGetUnitTeam(occupant)
            local owner = spGetUnitTeam(unitID)
            if not enemyTeamID or enemyTeamID == gaiaTeamID or owner ~= myTeamID
                or enemyTeamID == owner or Spring.AreTeamsAllied(owner, enemyTeamID) then return end

            if GG.MaterialEconomy then
                money, material = GG.MaterialEconomy.Investment(occupant)
            end
            if GG.SafehouseTrace then
                GG.SafehouseTrace.Removal(occupant, "enemy_overbuild",
                    {replacement = unitID, replacement_team = owner, host = houseID})
            end
            counterintelligence = GG.Counterintelligence
            if counterintelligence then carry = counterintelligence.BeginOverbuild(occupant) end
            Spring.DestroyUnit(occupant, true, false)
        end

        if (enemyTeamID and doesUnitExistAlive(occupant)) or not isCityBuildingHabitable(houseID)
            or not isUnitComplete(unitID) then
            if counterintelligence then counterintelligence.EndOverbuild(occupant, enemyTeamID, carry) end
            return
        end
        containingHouseID = houseID
        GG.houseHasSafeHouseTable[houseID] = unitID
        if GG.SetHouseIconHost then GG.SetHouseIconHost(unitID, houseID) end
        if counterintelligence then
            counterintelligence.EndOverbuild(occupant, enemyTeamID, carry, unitID)
        end
        if money then
            GG.MaterialEconomy.RefundOverbuild(enemyTeamID, money, material)
            if GG.SafehouseTrace then
                GG.SafehouseTrace.Event(unitID, "overbuild_refund",
                    {displaced = occupant, refunded_team = enemyTeamID, money = money, material = material})
            end
        end
        moveUnitToUnit(unitID, houseID)
        if GG.SafehouseTrace then GG.SafehouseTrace.Event(unitID, "attached", {house = houseID}) end
        return houseID
    end)
    if not containingHouseID and GG.SafehouseTrace then
        GG.SafehouseTrace.Event(unitID, "attachment_failed", {reason = "no_available_habitable_house"})
    end
end

local safeHouseTypes = getSafeHouseTypeTable(UnitDefs)
local houseTypeTable = getHouseTypeTable(UnitDefs, GameConfig.game.culture)

function checkPreExistingKill(toKillId, notID)
 OtherUpgradeTypesAliveAtLocation =foreach(
                    getAllNearUnit(unitID, 120, myTeam),
                    function(id)
                        defID = spGetUnitDefID(id)
                            if safeHouseUpgradeTypeTable[defID] and id ~= notID then
                                return id
                            end
                        end,
                        function (id)
                            if isUnitComplete(id) == true then return id end
                        end
                        )

        if #OtherUpgradeTypesAliveAtLocation > 0 then
            echo("Safehousescript: Previous Upgrade active - killing  unit".. getUnitName(toKillId))
            if GG.SafehouseTrace then
                GG.SafehouseTrace.Removal(toKillId, "existing_upgrade",
                    {upgrades = table.concat(OtherUpgradeTypesAliveAtLocation, ",")})
            end
            Spring.DestroyUnit(toKillId, false, true)
        end
end


function script.Killed(recentDamage, _)
    return 1
end

local function open()
    Signal (SIG_BUILD)
    SetSignalMask (SIG_BUILD)
    SetUnitValue(COB.YARD_OPEN, 1)
    SetUnitValue(COB.INBUILDSTANCE, 1)
    SetUnitValue(COB.BUGGER_OFF, 1)
end

local function close()
    Signal (SIG_BUILD)
    SetSignalMask (SIG_BUILD)
    SetUnitValue(COB.YARD_OPEN, 0)
    SetUnitValue(COB.INBUILDSTANCE, 0)
    SetUnitValue(COB.BUGGER_OFF, 0)
end


function script.Activate()
    --if  boolDoneFor == true then return 0 end
    StartThread(open)
end

function script.Deactivate()
    -- if not containingHouseID then return 0 end
    StartThread(close)
end

function script.QueryBuildInfo() return center end

Spring.SetUnitNanoPieces(unitID, {center})

function script.StartBuilding()  end

function script.StopBuilding() end

boolLocalCloaked = false
function showHideIcon(boolCloaked)
    boolLocalCloaked = boolCloaked
    if boolCloaked == true then
        hideAll(unitID)
        Show(Icon)
    else
        showAll(unitID)
        Hide(Icon)
    end
end

function drawMapRoom()
    Sleep(100)
    hideT(TablesOfPiecesGroups["house"])
    hideT(TablesOfPiecesGroups["SafeHouse"])
    dictSafeHouse_Pos = {}
    dictHouses_Pos = {}

    foreach(Spring.GetAllUnits(), function(id)
        if Spring.GetUnitTeam(id) == gaiaTeamID then return id end
    end, function(id)
        if houseTypeTable[spGetUnitDefID(id)] then
            x, _, z = spGetUnitPosition(id)
            dictHouses_Pos[id] = {x = x / Game.mapSizeX, z = z / Game.mapSizeZ}
        end
    end)

    foreach(Spring.GetAllUnits(), function(id)
        if safeHouseTypes[spGetUnitDefID(id)] then
            x, _, z = spGetUnitPosition(id)
            dictSafeHouse_Pos[id] = {
                x = x / Game.mapSizeX,
                z = z / Game.mapSizeZ
            }
        end
    end)

    mapDim = {x = 500, z = -250}

    pieceIndex = 0
    for id, coords in pairs(dictHouses_Pos) do
        if math.random(0, 1) == 1 then
            pieceIndex = (pieceIndex % #TablesOfPiecesGroups["house"]) + 1
            if TablesOfPiecesGroups["house"][pieceIndex] then
                pieceInOurTime = TablesOfPiecesGroups["house"][pieceIndex]
                Show(pieceInOurTime)
                mP(pieceInOurTime, coords.x * mapDim.x, 0, coords.z * mapDim.z,
                   0)
            end
        end
    end
    pieceIndex = 0
    for id, coords in pairs(dictSafeHouse_Pos) do
        if math.random(0, 1) == 1 then
            pieceIndex = (pieceIndex % #TablesOfPiecesGroups["SafeHouse"]) + 1
            if TablesOfPiecesGroups["SafeHouse"][pieceIndex] then
                pieceInOurTime = randT(TablesOfPiecesGroups["SafeHouse"])
                Show(pieceInOurTime)
                mP(pieceInOurTime, coords.x * mapDim.x, 0, coords.z * mapDim.z,
                   0)
            end
        end
    end
end

function healAgentsNearbyCyle()
    lastTimePresent = {}
    while true do
        currentlyPresent = foreach(getAllNearUnit(unitID,120, myTeamID),
            function(id)
                if operativeTypeTable[spGetUnitDefID(id)] and lastTimePresent[id] then
                    hp = Spring.GetUnitHealth(id)
                    Spring.SetUnitHealth(id, hp + 25)
                end
            end
        )
        lastTimePresent = currentlyPresent
        Sleep(1000)
    end
end
