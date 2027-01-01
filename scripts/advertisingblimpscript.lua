include "createCorpse.lua"
include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"
include "lib_mosaic.lua"

local TablesOfPiecesGroups = {}

local myTeamID = Spring.GetUnitTeam(unitID)
local gaiaTeamID = Spring.GetGaiaTeamID()
local GameConfig = getGameConfig()
local transit = include('lib_civilian_crisis.lua')(unitID)
local withdrawing = false
local holoID
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local inLos = {inlos = true}
local function unlinkDisplay()
    if holoID then spSetUnitRulesParam(unitID, "blimp_display", -1, inLos) end
end

local function removeHologram()
    local id = holoID
    unlinkDisplay()
    holoID = nil
    if id and doesUnitExistAlive(id) then Spring.DestroyUnit(id, false, true) end
end
local advertisingFilePath = "sounds/advertising/"
-- Playback preferences belong to each listener, never the synced schedule.
local function playAdvertisement(file, volume)
    SendToUnsynced("blimp_advertisement_audio", file, volume)
end
local civilianWalkingTypeTable = getCultureUnitModelTypes(  GameConfig.game.culture,
                                                            "civilian", UnitDefs)
local maxSoundFiles = 65
HoloCenter = piece("HoloCenter")

function defineMaxSoundFiles() 
    fileList = VFS.DirList(advertisingFilePath, "advertisement*.ogg")
    maxSoundFiles = math.max(maxSoundFiles,  #fileList)
--    Spring.Echo("maxSoundFiles: "..maxSoundFiles)
end

function showOne(T, bNotDelayd)
    if not T then return end
    dice = math.random(1, count(T))
    c = 0
    for k, v in pairs(T) do
        if k and v then c = c + 1 end
        if c == dice then            
            Show(v)            
            return v
        end
    end
end

function showOneOrNone(T)
    if not T then return end
    if math.random(1, 100) > 50 then
        return showOne(T, true)
    else
        return
    end
end

function setUnitActive(boolWantActive)
    if boolWantActive == true then
        Spring.UnitScript.SetUnitValue(COB.ACTIVATION, 1)
    else
        Spring.UnitScript.SetUnitValue(COB.ACTIVATION, 0)
    end
end

function delayedAlwaysVisble()
    Sleep(9000)
    Spring.SetUnitAlwaysVisible(unitID, true)
end

function script.Create()
    defineMaxSoundFiles()
    --echo(UnitDefs[unitDefID].name.."has placeholder script called")
    StartThread(delayedAlwaysVisble)
    setUnitActive(unitID, false)
    setUnitActive(unitID, true)
     --Spring.SetUnitNoSelect(unitID, true)
     TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
     hideT(TablesOfPiecesGroups["Blimp"])
     showOne(TablesOfPiecesGroups["Blimp"])
     StartThread(Advertising)
     StartThread(LightsBlink)
     StartThread(flyTowardsPerson)
     StartThread(advertisingLoop)
     StartThread(limitToMapLimits)
     StartThread(controlDirectionRotors)
end

function advertiseTimeOfDay(hour)
    if hour > 2 and hour < 7 then
        return false
    end
   return true
end


local specials = {
    buildRunDeterministicAdvertisement,
    buildRunCandleSpot,
    buildRunProGenicsSpot,
    buildRunDeterministicAdvertisement,
    buildRunDeterministicAdvertisement,
    buildRunDeterministicAdvertisement,
    buildRunWeaterForeCast,
    buildRunLostAndFound,
    buildRunMostWanted
}

function advertisingLoop()
    rest= (math.random(2,5)+(unitID%3))*10000
    Sleep(rest)
    while withdrawing or not transit.Safe() do Sleep(1000) end
    StartThread(attachHologram)


    while true do
        while withdrawing or not transit.Safe()
            or (GG.CityPSAUntil and Spring.GetGameFrame() < GG.CityPSAUntil) do Sleep(1000) end
        local soundFile = advertisingFilePath.."advertisement"..math.random(1,maxSoundFiles)..".ogg"
        local loudness = 1.0
        hours, minutes, seconds, percent = getDayTime()
        if maRa() == maRa() and advertiseTimeOfDay(hours) then
            soundFile = "sounds/advertising/blimp.ogg"
            loudness = math.random(5,9)/10
        end
        StartThread(PlaySoundByUnitDefID, unitDefID, soundFile, loudness, 30000, 1, 0, playAdvertisement)
        minimum, maximum = 5*60*1000, 10*60*1000
        restTime = math.random(minimum, maximum)
        halfRestTime = math.ceil(restTime/2)

        Sleep(halfRestTime)
        if not withdrawing and transit.Safe() and randChance(12.5)
            and (not GG.CityPSAUntil or Spring.GetGameFrame() >= GG.CityPSAUntil) then
            specials[math.random(1,#specials)](unitID, playAdvertisement)
        end
        Sleep(halfRestTime)

    end
end

function limitToMapLimits()
    Sleep(3000)
    if withdrawing or not transit.Safe() then return end
    Spring.AddUnitImpulse(unitID, 0.0, 1.0, 0.0)
    Spring.SetUnitMoveGoal(unitID, math.random(1,Game.mapSizeX), 150, math.random(1,Game.mapSizeZ))                 
    while true do
        Sleep(1000)
        if withdrawing or not transit.Safe() then return end
        local x, y, z = Spring.GetUnitPosition(unitID)
        if not x then return end
        local cx = clamp(x, 1, Game.mapSizeX-1)
        local cz = clamp(z, 1, Game.mapSizeZ-1)
        if cx ~= x or cz ~= z then
            Spring.MoveCtrl.Enable(unitID)
            Spring.MoveCtrl.SetPosition(unitID, cx, y, cz)
            Spring.MoveCtrl.Disable(unitID) 
            Spring.AddUnitImpulse(unitID, 0.0, 1.0, 0.0)
            Spring.SetUnitMoveGoal(unitID, math.random(1,Game.mapSizeX), y, math.random(1,Game.mapSizeZ))                 
        end
    end
end

hologramTypes = {
"advertising_blimp_pornorama",
"advertising_blimp_hologram",
"advertising_blimp_hologram",
"advertising_blimp_hologram",
"advertising_blimp_asian_hologram1",
"advertising_blimp_asian_hologram2",
}


function attachHologram()

    holoID = moveCtrlHologramToUnitPiece(unitID, hologramTypes[math.random(1,#hologramTypes)], HoloCenter, 0)
    
    isblocking= false
    isSolidObjectCollidable=false
    isProjectileCollidable= false
    isRaySegmentCollidable = false
    crushable = false
    blockEnemyPushing= false
    blockHeightChanges = false
    Spring.SetUnitBlocking(unitID, isblocking, isSolidObjectCollidable, isProjectileCollidable, isRaySegmentCollidable, crushable, blockEnemyPushing, blockHeightChanges ) 
    
    -- Creation can fail, and withdrawal can remove the display during Sleep.
    local display = holoID
    if not display then return end
    -- MoveCtrl follows the carrier without creating a transport relationship.
    if not withdrawing then
        spSetUnitRulesParam(display, "blimp_carrier", unitID, inLos)
        spSetUnitRulesParam(unitID, "blimp_display", display, inLos)
    end
    while true do
        Sleep(45)
        if holoID ~= display then return end
        if not doesUnitExistAlive(display) then
            unlinkDisplay()
            holoID = nil
            return
        end
        local px, py, pz = Spring.GetUnitPosition(unitID)
        if not px then
            removeHologram()
            return
        end
        Spring.MoveCtrl.SetPosition(display, px+1, py-1, pz+1)
    end
end

boolTurnLeft= false
boolTurning = false
boolMoving = false
function headingChangeDetector(unitID)
    assert(unitID)
    TurnCount = 0
    headingOfOld = Spring.GetUnitHeading(unitID)
    while true do
        Sleep(250)
 
        tempHead = Spring.GetUnitHeading(unitID)
        if tempHead ~= headingOfOld then
            TurnCount = TurnCount + 1
            if TurnCount > 3 then
                boolTurning = true
            end
        else
            TurnCount = 0
            boolTurning = false
        end
        if tempHead ~= nil then
            boolTurnLeft = headingOfOld > tempHead
            headingOfOld = tempHead
        end
    end
end

function controlDirectionRotors()
    boolTurnLeft = false
    boolTurning = false
    StartThread(headingChangeDetector, unitID)
    while true do
        if boolTurning then
            for i=1,#TablesOfPiecesGroups["Control"] do
                if i % 2 == 0 then
                    Turn(TablesOfPiecesGroups["Control"][i],y_axis, math.rad(10), 10)
                else
                    Turn(TablesOfPiecesGroups["Control"][i],y_axis, math.rad(-10), 10)
                end
            end
        else
            if boolMoving then
                turnT(TablesOfPiecesGroups["Control"][i],y_axis, 10, 10)
            else
                resetT(TablesOfPiecesGroups["Control"], 0.5)
            end
        end
        WaitForTurns(TablesOfPiecesGroups["Control"])
        Sleep(500)
    end
end


function script.HitByWeapon(x, z, weaponDefID, damage)
    return transit.Hit(weaponDefID, damage)
end


function flyTowardsPerson()
    Sleep(10)
    local nextPatrol = 0
    local exitX,exitY,exitZ
    while true do  
        if withdrawing or not transit.Safe() then
            if not withdrawing then unlinkDisplay() end
            withdrawing = true
            local x,y,z = Spring.GetUnitPosition(unitID)
            if not x then return end
            if not exitX then
                exitX,exitY,exitZ = transit.Exit(x,y,z)
                Spring.GiveOrderToUnit(unitID,CMD.MOVE,{exitX,exitY,exitZ},{})
            end
            if (x-exitX)^2+(z-exitZ)^2 < 96^2 then
                removeHologram()
                transit.Shutdown()
                Spring.DestroyUnit(unitID,false,true)
                return
            end
        elseif Spring.GetGameFrame() >= nextPatrol then
            nextPatrol = Spring.GetGameFrame()+25*(Game.gameSpeed or 30)
            T= foreach(Spring.GetTeamUnits(gaiaTeamID),
                function(id)
                    defID = Spring.GetUnitDefID(id)
                    if civilianWalkingTypeTable[defID] then
                        return id
                    end
                end
             )
            if #T > 1 then
                id = T[math.random(1,#T)]
                px,py,pz = Spring.GetUnitPosition(id)
                if maRa() then
                    Spring.SetUnitMoveGoal(unitID, px,py,pz)
                    Spring.GiveOrderToUnit(unitID, CMD.PATROL, { px, py , pz }, { })     
                else
                    Spring.GiveOrderToUnit(unitID, CMD.PATROL, { px, py , pz }, { "shift"})     
                end                          
            end
        end
        Sleep(1000)
    end
end

function LightsBlink()
    while true do
        hideT(TablesOfPiecesGroups["LightOn"])
        showT(TablesOfPiecesGroups["LightOff"])
        spSetUnitRulesParam(unitID, "blimp_signal_lit", 0, inLos)
        Sleep(3000)
        hideT(TablesOfPiecesGroups["LightOff"])
        showT(TablesOfPiecesGroups["LightOn"])
        spSetUnitRulesParam(unitID, "blimp_signal_lit", 1, inLos)
        Sleep(6000)
    end
end

function Advertising()
    local screens = TablesOfPiecesGroups["Screen"]
    local pairOffset = 19
    while true do
        hideT(screens)
        local index = math.random(1, pairOffset)
        local first, second = screens[index], screens[pairOffset + index]
        Show(first)
        if second then Show(second) end
        -- Explicit piece IDs preserve the model's mixed numeric padding.
        spSetUnitRulesParam(unitID, "blimp_screen_a", first, inLos)
        spSetUnitRulesParam(unitID, "blimp_screen_b", second or -1, inLos)
        hideT(TablesOfPiecesGroups["Deco"])
        showOneOrNone(TablesOfPiecesGroups["Deco"])
        showOneOrNone(TablesOfPiecesGroups["Deco"])
        Sleep(10000)
    end
end

--Avenge me by plasting the block with a 5 Minute continous add with the hoard
function script.Killed(recentDamage, _)
    transit.Shutdown()
    removeHologram()
    Spring.PlaySoundFile("sounds/advertising/media/GunnedDown.ogg",1.0)
    return 1
end


function script.StartMoving() 
    boolMoving = true
end

function script.StopMoving()
    boolMoving = false
 end

function script.Activate() return 1 end

function script.Deactivate() return 0 end
