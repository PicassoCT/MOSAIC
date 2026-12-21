--[[
This library is free software; you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation; either version 2 of the License, or
(at your option) any later version.

This library is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
GNU General Public License for more details.

You should have received a copy of the GNU General Public License
along with this library; if not, write to the Free Software
Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston,
MA 02110-1301, USA.

]] --
-- >Plays a Soundscape
-- > Expects: a path, a table containing :
-- a Table of openers, containing "Name"
-- Numbers and Time to play
-- a similar table for the backgrounds
-- a similar table for the single sound solos
-- a Table of closers, containing "Name"
-- Numbers and Time to play



function SetSharedOneTimeResult(key,  data)
    if not GG.SharedResult then GG.SharedResult = {} end
    if not GG.SharedResult[key] then
       GG.SharedResult[key] = data
    end 
end

function GetSharedOneTimeResult(key)
    if not GG.SharedResult then GG.SharedResult = {} end
    return GG.SharedResult[key]
end

-- >pulsates a UnitsSpeed
-- >Gets a CurveFunction, a UnitID, and a Maxtime



-- > Plays a DescriptorTable in Order reciving Signals for a global soundOrderTable	

-- This Section contains standalone functions to be executed as independent systems monitoring and handling lua-stuff
-- mini OS Threads

-- > Unit Statemachine

-- > Gadget:missionScript expects frame, the missionTable, which contains per missionstep the following functions
-- e.g. [1]= {situationFunction(frame,TABLE,nr), continuecondtion(frame,TABLE,nr,boolsuccess), continuecondtion(frame,TABLE,nr,boolsuccess)}
-- in Addition every Functions Table contains a MissionMap which consists basically of a statediagramm starting at one
-- MissionMap={[1]=> {2,5},[2] => {1,5},[3]=>{5},[4]=>{5},[5]=>{1,5}}

-- > jobfunc header jobFunction(unitID,x,y,z, Previousoutcome) --> checkFuncHeader checkFunction(unitID,x,y,z,outcome)
function getJobDone(unitID, dataTable, jobFunction, checkFunction, rest)
    local dataT = dataTable
    local spGetUnitPosition = Spring.GetUnitPosition
    x, y, z = spGetUnitPosition(unitID)
    outcome = false

    while checkFunction(unitID, dataT, x, y, z, outcome) == false do
        x, y, z = spGetUnitPosition(unitID)
        outcome = jobFunction(unitID, dataT, x, y, z, outcome)
        Sleep(rest)
    end
end

-- >pumpOS shows a circularMovingObject


-- > genericOS 
function genericOS(unitID, dataTable, jobFunctionTable, checkFunctionTable, rest)
    local checkFunctionT = checkFunctionTable
    local jobFunctionT = jobFunctionTable
    local dataT = dataTable
    local spGetUnitPosition = Spring.GetUnitPosition

    x, y, z = spGetUnitPosition(unitID)

    outcomeTable = makeTable(false, #jobFunctionT)
    boolAtLeastOneNotDone = true
    while boolAtLeastOneNotDone == true do
        x, y, z = spGetUnitPosition(unitID)
        for i = 1, #jobFunctionT do
            outcomeTable[i] = jobFunctionT[i](unitID, x, y, z, outcomeTable[i],
                                              dataT)
            Sleep(rest)
        end
        boolAtLeastOneNotDone = true
        for i = 1, #checkFunctionT do
            boolAtLeastOneNotDone = checkFunction(unitID, x, y, z,
                                                  outcomeTable[i]) and
                                        boolAtLeastOneNotDone
            Sleep(rest)
        end
    end
end

-- >encapsulates a function, stores arguments given, chooses upon returned nil, 
--	the most often chosen argument



function hoverAboveGround(unitID, distanceToHover, step, boolTurnTowardsGoal, boolInMove)
if not step then step = 0.1 end
local spGetGroundHeight = Spring.GetGroundHeight
local spGetUnitPosition = Spring.GetUnitPosition
Spring.MoveCtrl.Enable(unitID, true)
Spring.MoveCtrl.SetRotation(unitID, 0,0,0)

	while true do
		x,y,z = spGetUnitPosition(unitID)
        boolInMove = false
        orgx, orgz = x,z
        CommandTable = Spring.GetUnitCommands(unitID, 1)
        if CommandTable and CommandTable[1] and CommandTable[1].id ==  CMD.MOVE then
            cmd = CommandTable[1]
              if math.abs(cmd.params[1] - x) > 10 then
                        if cmd.params[1] < x then
                            x = x -step
                        elseif cmd.params[1] > x then
                             x = x +step
                        end
                        boolInMove= true
              end
              if math.abs(cmd.params[3] - z) > 10 then
                        if cmd.params[3] < z then
                            z = z -step
                        elseif cmd.params[3] > z then
                             z = z +step
                        end
                        boolInMove= true
              end
        end

        if boolTurnTowardsGoal then
            _,orgRot,_ = Spring.GetUnitRotation(unitID) 
            rot = math.atan2(orgx-x, -(orgz-z))
            rot = mix(rot, orgRot, 0.95)
            Spring.MoveCtrl.SetRotation(unitID, 0,rot,0)
        end
        if x then
		  gh = spGetGroundHeight(x,z)
		  Spring.MoveCtrl.SetPosition(unitID, x, math.max(0,gh) + distanceToHover, z)
        end
		Sleep(29)
	end
end


-- ==============================================Eventstream Jobs
-- action(id,frame, StreamUnits[id].persPack)

-- >Expects in the Package {updaterate, Pos, DefID, hitpoints, assignedSubAI, buildid}

-- >Expects in the Package {updaterate, Pos, DefID, hitpoints, assignedSubAI, guardid}

-- >Expects in the Package {updaterate, Pos, DefID, hitpoints, assignedSubAI, teamMembers}

-- >Turn Piece into various diretions within range



-- > breath 

function mortallyDependant(id, LiveGiver, checkTime, boolSelfDestruct,
                           boolReclaimed)

    if not GG.mortallyDependant then GG.mortallyDependant = {} end
    if not GG.mortallyDependant[LiveGiver] then 
        GG.mortallyDependant[LiveGiver] = {} 
    end

    GG.mortallyDependant[LiveGiver][#GG.mortallyDependant[LiveGiver] +1] = {id = id, boolSelfDestruct, boolReclaimed}

end

-- >plays the sounds handed over in a table 
function playSoundByUnitTypOS(unitID, loudness, SoundNameTimeT)
    local SoundNameTimeTable = SoundNameTimeT
    unitdef = Spring.GetUnitDefID(unitID)

    while true do
        dice = 1
        if #SoundNameTimeTable > 1 then
            dice = math.random(1, #SoundNameTimeTable)
        end

        PlaySoundByUnitDefID(unitdef, SoundNameTimeTable[dice].name, loudness,
                             SoundNameTimeTable[dice].Time, 1)
        Sleep(1000)
    end
end

-- >partOfShipPartOfCrew binds a creature to a piece
function partOfShipPartOfCrew(point, VaryFooID, motherID)
    Spring.SetUnitNeutral(VaryFooID, true)
    Spring.UnitScript.UnitAttach(point, VaryFooID)
    Spring.MoveCtrl.Enable(VaryFooID, true)

    while GG.BuildCompleteAvatara[motherID] == false do
        tx, ty, tz = spGetUnitPiecePosDir(unitID, VaryFooID)
        roX, roY, roZ = roX + math.random(-100, 100) / 1000,
                        roY + math.random(-100, 100) / 1000,
                        roZ + math.random(-100, 100) / 1000
        Spring.MoveCtrl.SetRotation(VaryFooID, roX, roY, roZ)
        Sleep(500)
    end

    if GG.BuildCompleteAvatara[motherID] == true then
        Spring.SetUnitAlwaysVisible(VaryFooID, false)
        Spring.DestroyUnit(VaryFooID, false, true)
    else
        Spring.UnitScript.DropUnit(VaryFooID)
        Spring.MoveCtrl.Disable(VaryFooID)
    end
end

function lifeTime(unitID, timeToRest, boolReclaimed, boolSelfdestroyed,
                  finalizeFunction)
    boolReclaimed, boolSelfdestroyed = boolReclaimed or false,
                                       boolSelfdestroyed or false
    Sleep(timeToRest)
    if finalizeFunction then finalizeFunction() end
    Spring.DestroyUnit(unitID, boolReclaimed, boolSelfdestroyed)
end


-- ================================================================================================================
-- OS Support Functionality

-- > Sorts Pieces By Height in Model
function sortPiecesByHeight(listOfPieces)
    local bucketSortList = {}
    pieceHeigthMap = {}
    lowestValue = math.huge
    heighestValue = -math.huge

    for num, pieceNum in ipairs(listOfPieces) do
        px, py, pz = Spring.GetUnitPiecePosition(unitID, pieceNum)
        pieceHeigthMap[pieceNum] = math.ceil(py)
        bucketSortList[math.ceil(py)] = {}
        if py < lowestValue then lowestValue = math.ceil(py) end
        if py > heighestValue then heighestValue = math.ceil(py) end
    end

    for pieceNum, Heigth in pairs(pieceHeigthMap) do
        bucketSortList[Heigth][#bucketSortList[Heigth] + 1] = pieceNum
    end

    return bucketSortList, lowestValue, heighestValue
end

-- >Transformer OS: Assembles from SubUnits in Team a bigger Unit
function assemble(center, unitid, udefSub, CubeLenghtSub, nrNeeded, range,
                  AttachPoints)
    -- Move UnderGround

    createGlobalTableFromAcessString("InfoTable[" .. unitid "].boolBuildEnded",
                                     true)

    piecesTable = Spring.GetUnitPieceList(unitid)
    for i = 1, #piecesTable do piecesTable[i] = piece(piecesTable[i]) end
    hideT(piecesTable)
    if AttachPoints then
        AttachPoints = sortPiecesByHeight(AttachPoints)
    else
        AttachPoints = sortPiecesByHeight(piecesTable)
    end
    indexP = 1
    hx, hy, hz = spGetUnitPiecePosDir(untid, AttachPoints[indexP])
    base = Spring.GetGroundHeight(hx, hz)
    DistanceDown = base - hy
    Move(center, y_axis, DistanceDown, 0)

    createGlobalTableFromAcessString("BoundToThee")

    oldHP = Spring.GetUnitHealth(unitid)
    newHP = oldHP

    while nrAdded < nrNeeded and Spring.GetUnitIsDead(unitid) == false do
        Move(center, y_axis, DistanceDown * (nrAdded / nrNeeded), 1.5)
        -- check VaryFoos around you
        allSub = {}
        -- check wether we are under Siege and send the Underlings not allready buildin
        newHP = Spring.GetUnitHealth(unitid)
        boolUnderAttack = oldHP > newHP
        oldHP = newHP
        if GG.InfoTable[unitid].boolUnderAttack == true then
            -- defend moma
            ax, ay, az = Spring.GetUnitNearestEnemy(untid)
            for i = 1, #allSub do
                if not GG.BoundToThee[allSub[i]] then
                    Spring.SetUnitMoveGoal(allSub[i], ax, ay, az)
                end
            end

        else -- build on
            -- get nextPiece above ground
            attachP = AttachPoints[math.min(indexP, #AttachPoints)]
            indexP = indexP + 1

            x, y, z = Spring.GetUnitPiecePosDir(untid, attachP)
            for i = 1, #allSub do

                ux, uy, uz = Spring.GetUnitPosition(allSub[i])
                if (ux - x) * (uy - y) * (uz - z) < 50 then -- integrate it into the Avatara
                    if not GG.BoundToThee[allSub[i]] then
                        StartThread(partOfShipPartOfCrew, attachP, allSub[i],
                                    unitid)
                    end
                else
                    Spring.SetUnitMoveGoal(allSub[i], x, y, z)
                end
            end
        end
    end

    GG.BoundToThee[unitid] = nil
    MoveCtrl.Enable(unitID, false)
    GG.InfoTable[unitid].boolBuildEnded = true
    boolComplete = true
    Move(center, y_axis, 0, 12)
    showT(piecesTable)
    return true
end

function GetSetSharedOneTimeResult(key, calcDataFunction)
 if not GG.SharedResult then SetSharedOneTimeResult(key, calcDataFunction()) end
 if not GG.SharedResult[key] then SetSharedOneTimeResult(key, calcDataFunction()) end
 return GG.SharedResult[key]
end
-- > shared Computation
function sharedComputationResult(key, func, data, frameInterval, GameConfig)
    if not GG.SharedComputationResult then GG.SharedComputationResult = {} end
    if not GG.SharedComputationResult[key] then
        GG.SharedComputationResult[key] =
            {frame = Spring.GetGameFrame(), result = func(data, GameConfig)}
    end

    currentFrame = Spring.GetGameFrame()

    -- recomputate sharedResults
    if GG.SharedComputationResult[key].frame + frameInterval < currentFrame then
        GG.SharedComputationResult[key].result = func(data, GameConfig)
        GG.SharedComputationResult[key].frame = currentFrame
    end

    return GG.SharedComputationResult[key].result
end



function vtolLoop(unitID, plane, restTimeMs, timeBetweenFlightsMs, factor)
    local transit = VFS.Include('scripts/lib_civilian_crisis.lua')(unitID)
    -- The parked aircraft piece is the authored pad anchor. Its world position
    -- includes the roof's procedural placement, model scale and building heading.
    local function padPosition(pad)
        if not pad or not doesUnitExistAlive(pad.unitID) then return end
        if (GG.VTOLPadReservations or {})[pad.unitID..":"..pad.plane] then return end
        local x,y,z = Spring.GetUnitPiecePosDir(pad.unitID, pad.plane)
        if x then return {x=x, y=y, z=z} end
    end
    local pads = GG.VTOLFlightPads or {}
    GG.VTOLFlightPads = pads
    local mine = {unitID=unitID, plane=plane}
    if not padPosition(mine) then return end
    -- Registration does not yield: several airport pads can start safely in
    -- separate threads without sharing loop variables or aircraft IDs.
    local myPosition = #pads+1
    pads[myPosition] = mine
    local function destination()
        local candidates = {}
        for index,pad in ipairs(pads) do
            if index~=myPosition and transit.Safe(pad.unitID) and padPosition(pad) then
                candidates[#candidates+1]=index
            end
        end
        if #candidates>0 then return candidates[math.random(1,#candidates)] end
    end
    local gaia = Spring.GetGaiaTeamID()
    local getTeam, getRulesParam = Spring.GetUnitTeam, Spring.GetUnitRulesParam
    local function crashing(id) return getRulesParam(id, "aircraft_crash_deadline") end
    -- A successful hack ends this route. Never issue another pad or
    -- evacuation order to a converted aircraft, even after a long flight.
    local function onCivilianRoute(planeID)
        return doesUnitExistAlive(planeID) and getTeam(planeID) == gaia and not crashing(planeID)
    end
    local function evacuate(planeID)
        if not onCivilianRoute(planeID) then return false end
        local x,y,z = Spring.GetUnitPosition(planeID)
        local ex,ey,ez = transit.Exit(x,y,z)
        Command(planeID,'go',{x=ex,y=ey,z=ez})
        while true do
            Sleep(1000)
            if not onCivilianRoute(planeID) then return false end
            x,y,z = Spring.GetUnitPosition(planeID)
            if x and (x-ex)^2+(z-ez)^2<128^2 then
                Spring.DestroyUnit(planeID,false,true)
                break
            end
        end
        return false
    end
    local function flyToPad(planeID, index)
        while onCivilianRoute(planeID) do
            local location = padPosition(pads[index])
            if not location or not transit.Safe(pads[index].unitID) then return evacuate(planeID) end
            Command(planeID, "go", location)
            local x,y,z = Spring.GetUnitPosition(planeID)
            -- Native aircraft movement does not reliably honor a roof's Y.
            -- Take over above the pad before the aircraft descends into it.
            if x and (x-location.x)^2+(z-location.z)^2 < 200^2 then
                Spring.MoveCtrl.Enable(planeID)
                local approachY = math.max(y,location.y+120)
                local function leg(steps,descending)
                    local sx,sy,sz = Spring.GetUnitPosition(planeID)
                    for i=1,steps do
                        location = padPosition(pads[index])
                        if not onCivilianRoute(planeID) or not location
                            or not transit.Safe(pads[index].unitID) then return false end
                        local t = i/steps
                        t = t*t*(3-2*t)
                        local targetY = descending and location.y or math.max(approachY,location.y+120)
                        Spring.MoveCtrl.SetPosition(planeID, sx+(location.x-sx)*t,
                            sy+(targetY-sy)*t, sz+(location.z-sz)*t)
                        Sleep(30)
                    end
                    return true
                end
                -- Align over the roof, then descend vertically to the exact
                -- anchor. The final sample is t=1, with no center fallback.
                local landed = leg(60,false) and leg(140,true)
                if onCivilianRoute(planeID) then
                    Spring.MoveCtrl.Disable(planeID)
                    if landed and transit.Safe(pads[index].unitID) then
                        Spring.DestroyUnit(planeID,false,true)
                    else
                        return evacuate(planeID)
                    end
                end
                return landed
            end
            Sleep(1000)
        end
        return false
    end
    local config = getGameConfig()
    local vtolTypes = getCivilianVTOLTypes(UnitDefs)
    local vtolDefs = {}
    for defID in pairs(vtolTypes) do vtolDefs[#vtolDefs+1]=defID end
    table.sort(vtolDefs)
    local function activeFlights()
        -- A building's threads disappear when it dies. Count actual aircraft
        -- so that losing a departure building cannot permanently consume a slot.
        -- Captures leave civilian traffic and free their slots.
        GG.VTOLCounter = #(Spring.GetTeamUnitsByDefs(gaia,vtolDefs) or {})
        return GG.VTOLCounter
    end
    local startRemote = maRa()
    local evacuationSent = startRemote
    if startRemote then Hide(plane) end
    Turn(plane,y_axis,math.rad(math.random(-180,180)),0)
    Sleep(15000)
    while doesUnitExistAlive(unitID) do
        if transit.Safe() then evacuationSent=false end
        local target = destination()
        local evacuating = not transit.Safe()
        if (evacuating and evacuationSent) or (not target and not evacuating) then
            Sleep(1000)
        else
            Sleep(math.random(1,5)*1000+restTimeMs)
            reset(plane,0)
            Turn(plane,y_axis,math.rad(math.random(0,90)*randSign()),0)
            Sleep(200)
            while activeFlights() >= config.military.aircraft.maxVtolInAir do Sleep(1000) end
            local origin = padPosition(mine)
            if origin and ((target and padPosition(pads[target])) or not transit.Safe()) then
                Hide(plane)
                local planeID = Spring.CreateUnit(randDict(vtolTypes),origin.x,origin.y,origin.z,1,gaia)
                if planeID then
                    GG.VTOLCounter = GG.VTOLCounter+1
                    Spring.SetUnitAlwaysVisible(planeID,true)
                    Spring.SetUnitNeutral(planeID,true)
                    -- NoSelect makes Recoil's Manual Fire cursor pass through the
                    -- taxi. Gaia ownership still prevents direct player orders.
                    Spring.SetUnitNoSelect(planeID,false)
                    if not transit.Safe() then evacuationSent=true end
                    if target then flyToPad(planeID,target) else evacuate(planeID) end
                    activeFlights()
                end
            end
            Hide(plane)
            Sleep(math.random(1,5)*1000+timeBetweenFlightsMs)
        end
    end
end

function headingChangeDetector(unitID,  boolTurnLeft, boolTurning, boolDebugPrintDiff)
    assert(unitID)
    TurnCount = 0
    headingOfOld = Spring.GetUnitHeading(unitID)
    while true do
        Sleep(250)
 
        tempHead = Spring.GetUnitHeading(unitID)
        --if boolDebugPrintDiff then Spring.Echo("Current Heading"..tempHead) end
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






function hidePercentages(TableOfPieces, timeToCountUp)
    showT(TableOfPieces)
    totalNrOfPieces = #TableOfPieces
    timeSliceMs = math.ceil(timeToCountUp/math.max(1,totalNrOfPieces))
    accumulated = 0
    index= 1
    while accumulated <= timeToCountUp do
        Sleep(timeSliceMs)
        hideT(TableOfPieces,1,index)
        index = index + 1
        accumulated = accumulated + timeSliceMs
    end
end
