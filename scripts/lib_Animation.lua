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
-- ================================================================================================================
-- Animation Functions
-- ================================================================================================================
-- aproximates a object having mass fand feathering after a turn to give the ilusion of physicality


-- >Move Unit to Position
function MoveUnit(id, px, py, pz, speed, ox, oy, oz)
    ox, oy, oz = ox or 0, oy or 0, oz or 0

    if not speed or speed == 0 then
        Spring.SetUnitPosition(id, px + ox, py + oy, pz + oz)
        return
    end

    Spring.MoveCtrl.Enable(id, true)
    u = {}
    p = {x = px, y = py, z = pz}
    u.x, u.y, u.z = Spring.GetUnitPosition(id)

    dist = distance(p, u)
    timeInMsSecond = dist / speed
    timeInto = 0
    while distance(p, u) > 0.1 do
        u.x, u.y, u.z = Spring.GetUnitPosition(id)
        v = mix(p, u, timeInto / timeInMsSecond)
        Spring.MoveCtrl.SetPosition(id, v.x + ox, v.y + oy, v.z + oz)
        timeInto = math.min(timeInMsSecond, timeInto + 1)
        Sleep(1)
    end

    Spring.MoveCtrl.Disable(id, true)
end

-- Call once at setup on a piece known to have non-unit bind scale in the
-- original DAE. Only the normalized export needs old parent units converted.
function normalizedMoveScale(samplePiece, originalParentScale)
    local x, y, z = Spring.GetUnitPieceMatrix(unitID, samplePiece)
    if math.abs(x*x + y*y + z*z - 1) < 0.0001 then return originalParentScale end
    return 1
end

-- >CombinedWaitForMove
function WMove(lib_piece, lib_axis, lib_distance, lib_speed)
    assert(lib_piece)
    Move(lib_piece, lib_axis, lib_distance, lib_speed)
    WaitForMove(lib_piece, lib_axis)
end

-- >Performs a Animation while a Piece Is in Turn
function whileInTurn(pname, axis, functionToPerform, ...)
    while true == Spring.UnitScript.IsInTurn(pname, axis) do
        functionToPerform(...)
        Sleep(1)
    end
end

-- >Performs a Animation while a Piece Is in Turn

function pickAndPlace(Crane, ContainerPick, Container, ContainerMover, 
                      ContainerPlace, pickRot, pickHeight, 
                      placeRot, placeHeight, speed, boolReverse)
    transportHeight = math.max( pickHeight, placeHeight) +1
    if boolReverse then
        Hide(Container)
        Show(ContainerPick)
        WTurn(Crane, y_axis, math.rad(pickRot), speed)
        Show(Container)
        Hide(ContainerPick)
        Move(ContainerMover, y_axis, pickHeight, 0)
        WMove(ContainerMover, y_axis, transportHeight, speed*3)
        WTurn(Crane, y_axis, math.rad(placeRot), speed)
        WMove(ContainerMover, y_axis, placeHeight, speed*3 )
        Hide(Container)
        reset(Container)
        Show(ContainerPlace)
    else
        Show(ContainerPlace)
        reset(Container)
        Hide(Container)
        Move(ContainerMover, y_axis, placeHeight, 0 )
        WMove(ContainerMover, y_axis, transportHeight, speed*3 )
        WTurn(Crane, y_axis, math.rad(placeRot), speed)
        WMove(ContainerMover, y_axis, pickHeight, speed*3)
        Hide(ContainerPick)
        Show(Container)
        WTurn(Crane, y_axis, math.rad(pickRot), speed)
        Show(ContainerPick)
        Hide(Container)
    end
end
-- >CombinedWaitTurn
function WTurn(lib_piece, lib_axis, lib_distance, lib_speed)
    assert(lib_piece)
    Turn(lib_piece, lib_axis, lib_distance, lib_speed)
    WaitForTurn(lib_piece, lib_axis)
end

function pack(...) return {...}, select("#", ...) end

local selectArg = select
local function waitForPieces(wait, ...)
    local pieces = arg
    if not pieces then
        -- Keep short, dense lists on the coroutine stack, including across yields.
        -- Sparse tables need Lua's original length and pairs traversal order.
        local count = selectArg("#", ...)
        local dense = count <= 8
        if dense then
            for i = 1, count do
                if selectArg(i, ...) == nil then dense = false; break end
            end
        end
        if dense then
            typeArg = "table"
            -- The old pairs loop also visited the numeric value of pieces.n last.
            for i = 1, count + 1 do
                local piece = count
                if i <= count then piece = selectArg(i, ...) end
                if type(piece) == "number" then
                    wait(piece, x_axis)
                    wait(piece, y_axis)
                    wait(piece, z_axis)
                end
            end
            return
        end
        pieces = {...}
        pieces.n = #pieces
    end

    typeArg = type(pieces)
    if typeArg == "table" then
        for _, piece in pairs(pieces) do
            if type(piece) == "number" then
                wait(piece, x_axis)
                wait(piece, y_axis)
                wait(piece, z_axis)
            end
        end
    elseif typeArg == "number" then
        wait(pieces, x_axis)
        wait(pieces, y_axis)
        wait(pieces, z_axis)
    end
end

function WaitForTurns(...)
    return waitForPieces(WaitForTurn, ...)
end

-- >Wait for a Table of Pieces to finnish theire Turns
function WaitForTurnT(T)
    for k, v in pairs(T) do
        if type(v) == "number" then
            WaitForTurn(v, x_axis)
            WaitForTurn(v, y_axis)
            WaitForTurn(v, z_axis)
        end
    end
end


function waitMoveHide(piece)
    WaitForMoves(piece)
    Hide(piece)
end

function WaitMoveHidesT(T)
 for k, v in pairs(T) do
    StartThread(waitMoveHide, v)
 end
 WaitForMoves(T)
end


function WaitForMoves(...)
    return waitForPieces(WaitForMove, ...)
end

function turnTowardsSun(unitID, piece )

    local piecesTable = {}
    if type(piece)== "table" then 
        piecesTable = piece 
    else
        table.insert(piecesTable, piece)
    end

    local turnTowardsTheSun = 
        function (pieceName, percentage, heading)
            if percentage > 0.25 and percentage < 0.70 then
                percentage = 1-((percentage - 0.25) / 0.5)
                degree = -90 + (percentage * 180) +  heading * 90
                Turn(pieceName, y_axis, math.rad(degree), math.pi / 500)
            end
        end

    local heading = Spring.GetUnitHeading(unitID)/16384
    while true do
        hours, minutes, seconds, percentage = getDayTime()
        for _, pieceId in pairs(piecesTable) do
            turnTowardsTheSun(pieceId, percentage, heading)
        end
        Sleep(100)
    end
end


-- >Waits for any Move ToComplete


-- >Turn a piece towards a random direction
function turnPieceRandDir(piecename, speed, LIMUPX, LIMLOWX, LIMUPY, LIMLOWY,
                          LIMUPZ, LIMLOWZ)
    if not LIMUPX then
        Turn(piecename, x_axis, math.rad(math.random(-360, 360)), speed)
        Turn(piecename, y_axis, math.rad(math.random(-360, 360)), speed)
        Turn(piecename, z_axis, math.rad(math.random(-360, 360)), speed)
    else

        Turn(piecename, x_axis, math.rad(math.random(LIMLOWX, LIMUPX)), speed)
        Turn(piecename, y_axis, math.rad(math.random(LIMLOWY, LIMUPY)), speed)
        Turn(piecename, z_axis, math.rad(math.random(LIMLOWZ, LIMUPZ)), speed)
    end
end


-- >Move a piece towards a random direction

-- >generic AmphibMovementThread: Threaded Creates with the given pieces and animations a Unit that auto changes its animation
-- between land and water

-- >Executes a function every n-times during a move

-- >idle Animation Loop

-- >counterturns a piece pair
function equiTurn(p1, p2, axis, degv, speed)
    Turn(p1, axis, math.rad(degv), speed)
    Turn(p2, axis, math.rad(-1 * degv), speed)
end -- >counterturns a piece pair


function breath(p1, p2, axis, degv, speed, itteration, speedreduce,
                finalfunction)
    for i = 1, itteration do
        equiTurn(p1, p2, axis, degv, speed)
        WaitForTurns(p1, p2)
        equiTurn(p1, p2, axis, degv * -1, speed)
        WaitForTurns(p1, p2)
        speed = speed - speedreduce
    end
    if finalfunction then finalfunction(p1, p2) end
end

-- > Turns a piece in all 3 axis and waits for it
function tP(piecename, x_val, y_val, z_val, speed, boolWaitForIT)
    if piecename == nil then
        echo("libAnimation::tP got nil piece " .. x_val, y_val)
    end
    Turn(piecename, x_axis, math.rad(x_val), speed)
    Turn(piecename, y_axis, math.rad(y_val), speed)
    Turn(piecename, z_axis, math.rad(z_val), speed)
    if boolWaitForIT then
        WaitForTurn(piecename, x_axis)
        WaitForTurn(piecename, y_axis)
        WaitForTurn(piecename, z_axis)
    end
end

-- >Turns a piece with radiants
function tPrad(piecename, xval, yval, zval, speed)

    Turn(piecename, 1, xval, speed)
    Turn(piecename, 2, yval, speed)
    Turn(piecename, 3, zval, speed)
end

-- > synTurns a Piece to arrive at times on all axis
function syncTurn(unitID, piecename, x_val, y_val, z_val, speed)
    -- Rotation is reported in engine axis order. The logical axes can be remapped.
    local current = {Spring.UnitScript.GetPieceRotation(piecename)}
    local targets = {[x_axis]=math.rad(x_val), [y_axis]=math.rad(y_val), [z_axis]=math.rad(z_val)}
    local longest = 0
    for axis = 1, 3 do
        local delta = math.abs((targets[axis] - current[axis] + math.pi) % (2 * math.pi) - math.pi)
        current[axis] = delta
        longest = math.max(longest, delta)
    end
    local rate = longest > 0 and math.abs(speed) / longest or 0
    for axis = 1, 3 do
        Turn(piecename, axis, targets[axis], current[axis] * rate)
    end
end

function swing(Table, axis, value, reducefactor, endfactor)
    factor = 1.0
    while (factor > endfactor) do
        turnT(Table, axis, factor * value, (factor * value) / 10)
        WaitForTurnT(Table)
        value = value * reducefactor
        turnT(Table, axis, factor * value * -1, (factor * value) / 10)
        WaitForTurnT(Table)
        Sleep(1) -- Safety Sleep
    end

end
-----------------------------------------
-- >turns a Piece syncInTime working with a Table of Move Commands

function checkPiece(unitID, piecenameOrNumber)
    pieceList = Spring.GetUnitPieceList(unitID)
    return pieceList[piecenameOrNumber] ~= nil, pieceList
end

-- > move a Piece to all 3 axis at once 
function mP(piecename, x_val, y_val, z_val, speed, boolWait)
    if boolWait then
        Move(piecename, x_axis, x_val, speed)
        Move(piecename, y_axis, y_val, speed)
        Move(piecename, z_axis, z_val, speed)
        WaitForMoves(piecename)
    else
        Move(piecename, x_axis, x_val, speed)
        Move(piecename, y_axis, y_val, speed)
        Move(piecename, z_axis, z_val, speed)
    end
end

-- >Turns a Piece on all given axis, snychronously
function turnSyncInSpeed(piecename, x, y, z, speed, x_deg, y_deg, z_deg)
    if not piecename then return end
    if speed == 0 then
        tP(piecename, x, y, z, speed)
        return
    end

    tx = (absDistance(x, x_deg) + 0.01) % 180
    ty = (absDistance(y, y_deg) + 0.01) % 180
    tz = (absDistance(z, z_deg) + 0.01) % 180

    xtime = tx / speed
    ytime = ty / speed
    ztime = tz / speed
    maxtime = math.max(xtime, math.max(ytime, ztime))
    if maxtime == 0 then maxtime = 0.1 end

    Turn(piecename, x_axis, math.rad(x), (xtime / maxtime) * speed)
    Turn(piecename, y_axis, math.rad(y), (ytime / maxtime) * speed)
    Turn(piecename, z_axis, math.rad(z), (ztime / maxtime) * speed)
end

-- returns the minimum absolute Distance to traverse to get to another degree
function minimalAbsoluteDistance(goalDeg, startDeg)
    local gDeg, sDeg = goalDeg, startDeg

    modulatedGoalValue = (gDeg % 360.0) + 360.0 -- 330
    modulatedStartValue = (sDeg % 360.0) + 360.0 -- 382,5

    absDist = absDistance(modulatedGoalValue, modulatedStartValue)

    if absDist > 180 then return 360 - absDist end

    return absDist
end


-- >Turns a piece in the speed necessary to arrive after x Milliseconds 
-- > overrirdes the spring shortes path turns
function turnInTime(piecename, taxis, goalDeg, timeInMs, x_startdeg, y_startdeg,
                    z_startdeg, boolWait)
    assert(z_startdeg)

    -- Gets the absolute Biggest Rotation
    startDeg = math.ceil(selectAxisValue(taxis, x_startdeg, y_startdeg,
                                         z_startdeg))

    absoluteDeg = math.ceil(minimalAbsoluteDistance(goalDeg, startDeg))

    timeInMs = (timeInMs + 1) / 1000
    Speed = math.rad(math.abs(absoluteDeg) / (math.abs(timeInMs))) -- 9.3

    if absoluteDeg < 0.0001 then return end

    if lib_boolDebug == true then
        -- echo("turn in Time:: start Deg: " .. startDeg)
        -- echo("turn in Time:: goal Deg:" .. goalDeg)
        -- echo("turn in Time::  absolute distance:" .. absoluteDeg ..
        --          " -> in Speed " .. Speed)
    end

    if absoluteDeg <= 180 then

        Turn(piecename, taxis, math.rad(goalDeg), Speed)
        if boolWait and boolWait == true then
            WaitForTurn(piecename, taxis)
        end

    else
        OverTurnDirection(piecename, taxis, goalDeg, Speed, startDeg)
        if boolWait and boolWait == true then
            Sleep(10);
            WaitForTurn(piecename, taxis)
        end
    end
end
function selectAxisValue(taxis, x_deg, y_deg, z_deg)
    if taxis == x_axis then return x_deg end
    if taxis == y_axis then return y_deg end
    if taxis == z_axis then return z_deg end
    echo("Error: selectAxisValue - Axis not defined")
end
function proportionToSignum(start, goal)
    if goal >= start then return -1 end

    return 1
end

-- >Turns along a direction, ignoring the spring shortest way implementation
function OverTurnDirection(piecename, axis, goalDeg, speed, startDeg)
    dirSign = proportionToSignum(startDeg, goalDeg)

    asyncTurn = function()
        value = startDeg + 180 * dirSign
        Turn(piecename, axis, math.rad(value), speed)
        WaitForTurn(piecename, axis)
        -- echo("Turn 180 °")
        Turn(piecename, axis, math.rad(goalDeg), speed)
        WaitForTurn(piecename, axis)
        -- echo("Turn Final")
    end
    StartThread(asyncTurn)
end

-- > turns sync in time no matter what kind of orientation the piece currently holds
function tSyncIn(piecename, x_val, y_val, z_val, timeMS, lUnitScript)
    if not timeMS then echo(x_val .. "," .. y_val .. "," .. z_val) end
    if not UnitScript and lUnitScript then UnitScript = lUnitScript end
    x_rad, y_rad, z_rad = UnitScript.GetPieceRotation(piecename)
    syncTurnInTime(piecename, x_val, y_val, z_val, timeMS, math.deg(x_rad),
                   math.deg(y_rad), math.deg(z_rad))
end

-- >Turns a piece on every axis in times 
function syncTurnInTime(piecename, x_goaldeg, y_goaldeg, z_goaldeg, timeMS,
                        x_curdeg, y_curdeg, z_curdeg)

    if lib_boolDebug == true then
        -- Spring.Echo("times for syncTurnInTime:"..times)
    end
    timeMS = math.ceil(timeMS)

    if x_goaldeg ~= x_curdeg then
        turnInTime(piecename, 1, (x_goaldeg), timeMS, x_curdeg, y_curdeg,
                   z_curdeg, false)
    end
    if y_goaldeg ~= y_curdeg then
        turnInTime(piecename, 2, (y_goaldeg), timeMS, x_curdeg, y_curdeg,
                   z_curdeg, false)
    end
    if z_goaldeg ~= z_curdeg then
        turnInTime(piecename, 3, (z_goaldeg), timeMS, x_curdeg, y_curdeg,
                   z_curdeg, false)
    end

end

-- > shortCut for SyncMovIn
function mSyncIn(piecename, x_val, y_val, z_val, timeInMs)
    syncMoveInTime(piecename, x_val, y_val, z_val, timeInMs)
end

-- > Move a piece so that it arrives at all axis on the given times
function syncMoveInTime(piecename, x_val, y_val, z_val, timeInMs)
    times = (math.abs(timeInMs) + 1) / 1000
    mx, my, mz = UnitScript.GetPieceTranslation(piecename)
    xd, yd, zd = absDistance(mx, x_val), absDistance(my, y_val),
                 absDistance(mz, z_val)

    Move(piecename, x_axis, x_val, xd / times)
    Move(piecename, y_axis, y_val, yd / times)
    Move(piecename, z_axis, z_val, zd / times)
end

-- > Move a piece so that it arrives at all axis on the given times
function moveSyncInTimeT(T, x_val, y_val, z_val, times)
    for k, v in pairs(T) do 
      syncMoveInTime( v, x_val, y_val, z_val, times) 
    end

end

function unZero(val)
    if val == 0 then return 0.00001 end
    return val
end
-- > Move a piece so that it arrives at the same times on all axis
function syncMove(piecename, x_val, y_val, z_val, speed)
    maxs = math.max(math.abs(x_val), math.max(math.abs(z_val), math.abs(y_val)))
    if maxs < 1 then maxs = 1 end

    -- ratio = 1/(val/max)*times => max*times / val
    speedX = (maxs / unZero(x_val)) * speed
    speedY = (maxs / unZero(y_val)) * speed
    speedZ = (maxs / unZero(z_val)) * speed

    Move(piecename, x_axis, (x_val), math.abs(speedX))
    Move(piecename, y_axis, (y_val), math.abs(speedY))
    Move(piecename, z_axis, (z_val), math.abs(speedZ))
end

-- >Turns a piece in wind direction with offset
function TurnTowardsWind(piecename, speed, offset)
    offSet = offset or 0
    dx, dy, dz = Spring.GetWind()
    headRad = math.atan2(dx, dz)
    Turn(piecename, y_axis, headRad + offSet, speed)  
    return headRad
end

function spinRand(p, intervallLow, intervallUp, startspeed)
    for i = 1, 3 do
        val = math.random(intervallLow, intervallUp)
        Spin(p, i, math.rad(val), startspeed or 0)
    end
end


-- >Spins a Table
function spinT(Table, axis, rdeg, speed, degup)
    if type(Table) == "number" then
        val = math.random(rdeg, rdeg + degup);
        Spin(Table, axis, math.rad(val), speed)
    end

    if not degup then
        for k, v in pairs(Table) do
            if v then Spin(v, axis, math.rad(rdeg), speed) end
        end
    else
        for k, v in pairs(Table) do
            if v then
                val = math.random(rdeg, rdeg + degup)* randSign()
                Spin(v, axis, math.rad(val), speed)
            end
        end
    end
end

-- > Stops Spinning Table
function stopSpinT(Table, axis, speed)
    if not Table then return end
    for i = 1, #Table do if Table[i] then StopSpin(Table[i], axis, speed) end end
end

-- > Stops Spinning Table
function stopSpins(arg, speed)
    StopSpin(arg, 1, speed)
    StopSpin(arg, 2, speed)
    StopSpin(arg, 3, speed)
end

-- > Stops Spinning Table

-- > Stops Spinning Table
-- >Moves a UnitPiece to Position in Unitspace at speed
function MovePieceToPos(piecename, X, Y, Z, speed, boolWaitForIt)

    Move(piecename, x_axis, X, speed)
    Move(piecename, y_axis, Y, speed)
    Move(piecename, z_axis, Z, speed, true)

    if nil == boolWaitForIt or boolWaitForIt == true then
        WaitForMoves(piecename)
    end
end

-- >Helperfunction of recursiveAddTable -> builds a bonesubsystem
function buildBone(parent, piecetable)

    PieceInfo = Spring.GetUnitPieceInfo(unitID, parent)
    children = tableToDict(PieceInfo.children)

    SubBoneTables = {}
    if children then
        for key, piecenumber in pairs(piecetable) do

            if children[key] then
                SubSubBoneTable = {}
                SubSubBoneTable = buildBone(key, piecetable)
                SubBoneTables[key] = SubSubBoneTable
            end
        end
    end

    return SubBoneTables
end

-- >function traverses a bonetable, getting all elements in depth Steps

-- Dictionary of pieces --> with accumulated Weight in every Node
-- > Every Node also holds a bendLimits which defaults to ux=-45 x=45, uy=-180 y=180,uz=-45 z=45

-- > Ripped from Zero-k

-- >Moves a UnitPiece to a UnitPiece at speed
function AlignPieceToPiece(unitID, pieceToAlign, PieceToAlignTo, speed,
                           boolWaitForIt, boolDebug, GlowPoints)

    if not pieceToAlign or not PieceToAlignTo then return end

    -- We use existing function to move the piece to the other pieces center
    movePieceToPiece(unitID, pieceToAlign, PieceToAlignTo, speed)
    WaitForMoves(pieceToAlign)

    -- Get the Data of the Piece we want to align to

    dx, dy, dz = Spring.UnitScript.GetPieceRotation(PieceToAlignTo)

    tP(pieceToAlign, math.deg(dx), math.deg(dy), math.deg(dz), speed)
    WaitForTurns(pieceToAlign)

end

function sigN(num)
    if num < 0 then return -1 end
    return 1
end

function echoMove(name, x, y, z)
    -- Spring.Echo("Moving Piece " .. name .. " to x:" .. x .. " ,y:" .. y ..
    --                 " , z:" .. z)
end

-- >moves Piece by a exponential Decreasing or Increasing Speed to target

function relDist(pos, target)
    rDist = 0
    -- pos + target +
    if pos > 0 and target > 0 then
        -- pos > target
        rDist = math.abs(target - pos)
        if pos > target then rDist = rDist * -1 end
    end

    -- pos - target -
    if pos < 0 and target < 0 then
        -- pos > target
        rDist = math.abs(math.abs(target) - math.abs(pos))
        if pos < target then rDist = rDist * -1 end
    end

    -- pos - target +
    if pos < 0 and target > 0 then rDist = math.abs(pos) + target end

    -- pos - target +
    if pos > 0 and target < 0 then rDist = (math.abs(target) + pos) * -1 end

    return rDist
end

function getOrgPosPiece(unitID, pieceName)
    resultTable = Spring.GetUnitPieceInfo(unitID, pieceName)

    return resultTable.offset[1], resultTable.offset[2], resultTable.offset[3]
end

-- >Moves a UnitPiece to a UnitPiece at speed

-- >Moves a UnitPiece to a UnitPiece at speed
function movePieceToPiece(unitID, piecename, pieceDest, speed, offset,
                          forceUpdate, boolWaitForIT)
    reset(piecename, 0) -- last changeset

    speed = speed or 0

    if not pieceDest or not piecename then return end

    ox, oy, oz = Spring.GetUnitPiecePosition(unitID, pieceDest)
    assert(ox)
    orx, ory, orz = Spring.GetUnitPiecePosition(unitID, piecename)
    assert(orx)
    ox, oy, oz = ox - orx, oy - ory, oz - orz

    ox = ox * -1
    if offset then
        ox = ox + (offset.x)
        oy = oy + offset.y
        oz = oz + offset.z
    end

    --	echoMove(piecename, ox,oy,oz)
    Move(piecename, x_axis, ox, speed)
    Move(piecename, y_axis, oy, speed)
    Move(piecename, z_axis, oz, speed, forceUpdate or true)

    if nil == boolWaitForIT or boolWaitForIT == true then
        WaitForMove(piecename, x_axis);
        WaitForMove(piecename, z_axis);
        WaitForMove(piecename, y_axis);
    end
end

-- >Moves a UnitPiece to a UnitPiece at speed
function movePieceFromPieceToPiece(unitID, piecename, pieceDest, pieceStart,
                                   speed, offset, forceUpdate)
    reset(piecename, 0) -- last changeset

    speed = speed or 0

    if not pieceDest or not piecename then return end

    ox, oy, oz = Spring.GetUnitPiecePosition(unitID, pieceDest)
    sx, sy, sz = Spring.GetUnitPiecePosition(unitID, pieceStart)
    dx, dy, dz = ox - sx, oy - sy, oz - sz

    orx, ory, orz = Spring.GetUnitPiecePosition(unitID, piecename)

    ox, oy, oz = ox - orx, oy - ory, oz - orz

    ox = ox * -1
    if offset then
        ox = ox + (offset.x)
        oy = oy + offset.y
        oz = oz + offset.z
    end
    Move(piecename, x_axis, ox + dx, 0)
    Move(piecename, y_axis, oy - dy, 0)
    Move(piecename, z_axis, oz - dz, 0, true)
    WaitForMoves(piecename)

    --	echoMove(piecename, ox,oy,oz)
    Move(piecename, x_axis, ox, speed)
    Move(piecename, y_axis, oy, speed)
    Move(piecename, z_axis, oz, speed, forceUpdate or true)

    WaitForMove(piecename, x_axis);
    WaitForMove(piecename, z_axis);
    WaitForMove(piecename, y_axis);
end

-- >Moves a Piece to a Position on the Ground in UnitSpace
function moveUnitPieceToGroundPos(unitID, piecename, X, Z, speed, offset)
    if not piecename then
        error("No piecename given by " ..
                  UnitDefNames[Spring.GetUnitDefID(unitID)].name);
        return
    end
    if not X or not Z then return end
    loffset = offset or 0
    x, globalHeightUnit, z = Spring.GetUnitPosition(unitID)
    Move(piecename, x_axis, X, 0)
    Move(piecename, z_axis, Z, 0, true)
    x, y, z, _, _, _ = Spring.GetUnitPiecePosDir(unitID, piecename)
    if not x then return end
    myHeight = Spring.GetGroundHeight(x, z)
    heightdifference = math.abs(globalHeightUnit - myHeight)
    if myHeight < globalHeightUnit then heightdifference = -heightdifference end
    Move(piecename, y_axis, heightdifference + loffset, speed, true)
end

-- >Moves a Piece to WaterLevel on the Ground in UnitSpace

function stableConditon(legNr, q)
    return
        GG.MovementOS_Table ~= nil and GG.MovementOS_Table[unitID].stability >
            0.5 and
            GG.MovementOS_Table[unitID].quadrantMap[math.max(math.min(4, q), 1)] >
            0 or
            GG.MovementOS_Table[unitID].quadrantMap[math.max(
                math.min(4, legNr % 2), 1)] and
            GG.MovementOS_Table[unitID].quadrantMap[math.max(
                math.min(4, legNr % 2), 1)] > 0
end

-- Controlls One Feet- Relies on a Central Thread running and regular updates of each feet on his status
function feetThread(quadrant, degOffSet, turnDeg, nr, FirstAxisPoint, KneeT,
                    SensorPoint, Weight, Force, LiftFunction, LegMax,
                    WiggleFunc, ScriptEnviroment, SensorT)
    LMax = LegMax or 5
    oldHeading = 0
    Sleep(500)

    stabilize(quadrant, degOffSet, turnDeg, nr, FirstAxisPoint, KneeT,
              SensorPoint, Weight, Force, LiftFunction, ScriptEnviroment,
              SensorT)

    while true do
        while GG.MovementOS_Table[unitID].boolmoving == true do
            -- echo("lib_UnitScript::adaptiveAnimation::MovingTrue")
            -- while GG.MovementOS_Table[unitID].boolmoving==true and stableConditon(nr,quadrant) do

            -- feet go over knees if FeetLiftForce > totalWeight of Leg

            liftFeedForward(quadrant, degOffSet, turnDeg, nr, FirstAxisPoint,
                            KneeT, SensorPoint, Weight, Force, LiftFunction,
                            ScriptEnviroment)
            Sleep(100)
            stabilize(quadrant, degOffSet, turnDeg, nr, FirstAxisPoint, KneeT,
                      SensorPoint, Weight, Force, LiftFunction, SensorT)
            Sleep(100)
            pushBody(quadrant, degOffSet, turnDeg, nr, FirstAxisPoint, KneeT,
                     SensorPoint, Weight, Force, nr, ScriptEnviroment)

            Sleep(100)
            stabilize(quadrant, degOffSet, turnDeg, nr, FirstAxisPoint, KneeT,
                      SensorPoint, Weight, Force, LiftFunction,
                      ScriptEnviroment, SensorT)
            Sleep(100)
        end

        stabilize(quadrant, degOffSet, turnDeg, nr, FirstAxisPoint, KneeT,
                  SensorPoint, Weight, Force, LiftFunction, ScriptEnviroment,
                  SensorT)
        Sleep(100)
    end
end

-- return Feet into origin position and push body above ground
function pushBody(quadrant, degOffSet, turnDeg, nr, FirstAxisPoint, KneeT,
                  SensorPoint, Weight, Force, nr, ScriptEnviroment)
    -- if lib_boolDebug == true then Spring.Echo("lib_UnitScript::pushBody") end
    Turn(FirstAxisPoint, y_axis, math.rad(degOffSet), 0.3)
    xp, yp, zp = Spring.GetUnitPiecePosDir(unitID, SensorPoint)
    dif = yp - Spring.GetGroundHeight(xp, zp)

    Time = 0

    WaitForTurn(FirstAxisPoint, y_axis)
end

-- >Uses the LiftAnimation Function to Lift the Feed
function liftFeedForward(quadrant, degOffSet, turnDeg, nr, FirstAxisPoint,
                         KneeT, SensorPoint, Weight, Force, LiftFunction)
    if lib_boolDebug == true then
        -- Spring.Echo("lib_UnitScript::liftFeedForward")
    end
    GG.MovementOS_Table[unitID].quadrantMap[quadrant % 4 + 1] =
        GG.MovementOS_Table[unitID].quadrantMap[quadrant % 4 + 1] - 1
    speed = clamp(Force / (#KneeT * Weight), 0.15, 0.25)
    withOffset = sanitizeRandom(0, turnDeg)
    if withOffset > 180 then withOffset = withOffset * -1 end
    Turn(FirstAxisPoint, y_axis, math.rad(degOffSet + withOffset), speed)
    -- lifts Feed from the ground 	
    LiftFunction(KneeT, Force / (#KneeT * Weight))

    -- Turn foot forward and upward
    WaitForTurn(FirstAxisPoint, y_axis)
    Sleep(500)
    Turn(FirstAxisPoint, y_axis, math.rad(degOffSet), speed)
    for i = 1, #KneeT, 1 do Turn(KneeT[i], x_axis, math.rad(-2), speed) end
    WaitForTurn(FirstAxisPoint, y_axis)
end

function convertToNeg(val)
    if val < 0 then return 360 - (360 + val) end
    return val
end

-- >Stabilizes the Feet above ground and rest
function stabilize(quadrant, degOffSet, turnDeg, nr, FirstAxisPoint, KneeT,
                   SensorPoint, Weight, Force, LiftFunction, ScriptEnviroment,
                   SensorT)

    xp, yp, zp = Spring.GetUnitPiecePosDir(unitID, SensorPoint)
    dif = yp - Spring.GetGroundHeight(xp, zp)
    degToGo = 0
    counter = 0
    olddif = 0
    WaitForTurn(FirstAxisPoint, y_axis)
    Turn(FirstAxisPoint, y_axis, math.rad(degOffSet), 0.15)
    assert(ScriptEnviroment.GetPieceRotation)
    assert(SensorT)

    unitHeigth = GG.MovementOS_Table[unitID].stability * Height
    propagatedCounterChange = 0

    for i = #KneeT, 1, -1 do
        measureIndex = clamp(i, 1, #KneeT)
        boolUnderground = true

        x, y, z = Spring.GetUnitPiecePosDir(unitID, SensorT[measureIndex])
        xdeg, y_deg, z_deg = ScriptEnviroment.GetPieceRotation(KneeT[i])
        tDeg = math.deg(xdeg)

        GroundHeight = Spring.GetGroundHeight(x, z)
        --	if lib_boolDebug == true then	Spring.Echo("lib_UnitScript::stabilize::PieceHeigth".. ( y -35 -unitHeigth ).." < "..GroundHeight.." ::GroundHeight") end

        if y - GroundHeight > 20 then -- Go down		
            if y - GroundHeight < 5 then break end

            tDeg = clamp(tDeg + 0.25 + propagatedCounterChange, -75,
                         math.max((1 / i) * 75, 25))
            tDeg = convertToNeg(tDeg)
            propagatedCounterChange = propagatedCounterChange - 0.25
            Turn(KneeT[i], x_axis, math.rad(tDeg), 0.0175)
        else -- Go up	faster					
            boolUnderground = true

            tDeg = clamp(tDeg - 1.15 + propagatedCounterChange, -75,
                         math.max((1 / i) * 75, 25))
            tDeg = convertToNeg(tDeg)
            propagatedCounterChange = propagatedCounterChange + 1.15
            Turn(KneeT[i], x_axis, math.rad(tDeg), 0.135)
        end
    end
    WaitForTurns(KneeT)
end

-- >Paint a Piece Pattern 

-- >Detects a Turning
function turnDetector(resolutinInMs)
    if not resolutinInMs then resolutinInMs = 500 end
    local spGetUnitHeading = Spring.GetUnitHeading
    oldHeading = spGetUnitHeading(unitID)
    Sleep(resolutinInMs)
    newHeading = oldHeading

    while true do
        newHeading = spGetUnitHeading(unitID)

        if math.abs(newHeading - oldHeading) > 1400 then
            boolTurning = true
            if newHeading - oldHeading < 0 then
                boolTurnLeft = true
            else
                boolTurnLeft = false
            end
        else
            boolTurning = false
        end
        Sleep(resolutinInMs)
        oldHeading = newHeading
    end
end

-- >Moves a Piece to a Position on the Ground in Worldspace

-- > Move with a speed Curve


-- > Drops a piece to the ground
function DropPieceToGround(unitID, piecename, speed, boolWait, boolHide,
                           ExplodeFunction, SFXCOMBO)
    x, y, z = Spring.GetUnitPiecePosition(unitID, piecename)
    moveUnitPieceToGroundPos(unitID, piecename, x, z, speed, 5)

    if boolWait then WaitForMove(piecename, y_axis) end

    if boolHide then Hide(piecename) end

    if ExplodeFunction then ExplodeFunction(piecename, SFXCOMBO) end
end

function generateSknakeOnAPlaneDefaults(cPceDescLst)
    for iNumerated, arm in pairs(PceDescLst) do

        if not arm.Piece then
            echo("libAnimation::snakeOnAPlane - No Valid Piece in Arm");
            return
        end

        armTcX, _, armTcZ, armTdX, _, armTdZ =
            Spring.GetUnitPiecePosDir(unitID, arm.Piece)
        -- initialise the arm direction
        if not arm.cx then arm.cX, arm.cZ = armTcX, armTcZ; end
        if not arm.dirX then arm.dirX, arm.dirZ = armTdX, armTdZ end

        -- length of the piece
        successorPiece = FirstSensor
        if PceDescLst[iNumerated + 1] and PceDescLst[iNumerated + 1].Piece then
            successorPiece = PceDescLst[iNumerated + 1].Piece
        end

        sucTcX, _, sucTcZ = Spring.GetUnitPiecePosDir(unitID, successorPiece)

        -- default arm length per piece
        if not arm.lx then
            arm.lx, arm.lz = absDistance(armTcX, sucTcX),
                             absDistance(armTcX, sucTcZ)
        end

        -- set default axis
        if not arm.ax then
            if iNumerated ~= 1 then
                arm.ax, arm.az = true, false
            else
                arm.ax, arm.az = false, true
            end
        end

        if not arm.piecelength then
            if arm.ax == true then arm.piecelength = arm.lx end
            if arm.az == true then arm.piecelength = arm.lz end
        end

        if not arm.lastPointIndex then arm.lastPointIndex = 0 end
    end
    return cPceDescLst
end
-- >Takes a List of Pieces forming a kinematik System and guides them through points on a Plane
-- ListPiece={
-- ArmCenterOffset={ox = 0, oy=0}
-- [1]={ 
-- Piece = pieceName,			
-- CenterPoint - used for a Offset of the Arm to UnitCenter
-- cX=0, 
-- cY=0,
-- cZ=0, 		
-- current setting allowed
-- length of piece 
-- lX = 25,
-- lY = 25,

-- dirX,
-- dirY,

-- active axis
-- ax =false, 
-- ay=true,
-- az=true, 
-- lastPointIndex
-- piecelength

-- } --Active Axis for this piece

-- }

-- Window={ x,y -- Worldspace Coordinates
-- vx,vy --VoluminaCube

-- }
-- > solves a kinetic 2D system snaking through goal windows of limited size
function snakeOnAPlane(unitID, cPceDescLst, FirstSensor, WindowDescriptorList,
                       axis, speed, tolerance, boolPartStepExecution, boolWait)
    local PceDescLst = cPceDescLst -- {Piece_Pos_Deg_Length_PointIndex_boolGateCrossed_}List

    -- early error out
    if not PceDescLst then
        echo("libAnimation::snakeOnAPlane - No Valid PieceCegTable");
        return
    end

    if WindowDescriptorList == nil then
        echo("libAnimation::snakeOnAPlane - No Valid Goals to move");
        return
    end

    -- Working Defaults
    -- if not defined ArmCenter - define Arm as centered in UnitSpace
    if not PceDescLst.ArmCenterOffset then
        PceDescLst.ArmCenterOffset = {ox = 0, oz = 0}
    end

    for iNumerated, arm in pairs(PceDescLst) do
        -- TODO
    end
    -- total Length arm
    -- Preparations and Default Initialisations
    PceDescLst = generateSknakeOnAPlaneDefaults(PceDescLst)

    -- local copy of the ArmTable
    local ArmTable = {}
    for i = 1, #PceDescLst do ArmTable[i] = PceDescLst[i].Piece end

    -- get StartPosition and Move First Piece Into the Cube
    boolResolved = false
    if not WindowDescriptorList then
        echo("snakeOnAPlane:: Not WindowDescriptorList delivered");
        return
    end

    LastInsertedPoint = WindowDescriptorList[1]
    Sensor = FirstSensor

    vOrg = {};
    vOrg.x, vOrg.y, vOrg.z = WindowDescriptorList[1].vx, 0,
                             WindowDescriptorList[1].vz
    echoT(PceDescLst)

    for i = 1, #WindowDescriptorList do end
    -- func

    -- Preparations Completed

    -- Turn the axis towards the goal
    -- getPointPlane(point, -degAroundAxis)

    TurnPieceTowardsPoint(cPceDescLst[1].Piece, vOrg.x, vOrg.y, vOrg.z, 0.5)
    WaitForTurns(cPceDescLst[1].Piece)

    while boolResolved == false do

        boolAlgoRun = false
        while boolAlgoRun == false do
            hypoModel = PceDescLst
            GlobalIndex = #PceDescLst

            for Index = #PceDescLst, 1, -1 do

                local nextGoal = PceDescLst[Index].PointIndex
                x, y, z, dx, dy, dz = Spring.GetUnitPiecePosDir(unitID,
                                                                PceDescLst[Index]
                                                                    .Piece)

                local PieceStartPoint = makeVector(x, y, z)
                px, py, pz, pdx, pdy, pdz =
                    Spring.GetUnitPiecePosDir(unitID, PceDescLst[math.min(
                                                  Index + 1, #PceDescLst)].Piece)
                local PieceEndPoint = makeVector(px, py, pz)

                ppx, ppy, ppz, ppdx, ppdy, ppdz =
                    Spring.GetUnitPiecePosDir(unitID, PceDescLst[math.min(
                                                  Index + 1, #PceDescLst)].Piece)
                local PrevGatePoint = makeVector(ppx, ppy, ppz)

                -- CheckCenterPastPoint_PointIndex 
                boolPastCenterPoint = checkCenterPastPoint(
                                          midVector(PieceStartPoint,
                                                    PieceEndPoint),
                                          WindowDescriptorList[nextGoal],
                                          PrevGatePoint)

                -- >if pointIndex is beyond Last Point this piece is far beyond 
                if nextGoal > #SnakePoint then
                    -- align yourself counterVectorwise from the last Point you crossed
                end

                -- >True && boolGateCrossed =false
                if boolPastCenterPoint == true and
                    PceDescLst[Index].boolGateCrossed == false then

                    -- TurnPieceTowardstNextPoint(PrevPieceIndex) hypoModel
                    -- WaitForTurns(ArmTable)
                    counterTurnDeg = 0
                    for BackTrackIndex = Index, #PceDescLst, 1 do
                        -- ReAlign Piece Goal
                    end
                    --
                    PceDescLst[Index].boolGateCrossed =
                        checkCenterPastPoint(
                            midVector(PieceStartPoint, PieceEndPoint),
                            WindowDescriptorList[nextGoal], PrevGatePoint)

                    if PceDescLst[Index].boolGateCrossed == true then
                        PceDescLst[Index].PointIndex =
                            PceDescLst[Index].PointIndex + 1
                    end
                    -- boolGateCrossed=True 
                    -- IncPointIndex
                    -- CheckCenterPastPoint_PrevPiece() && boolGateCrossed != true
                    -- > True
                    -- Index =PrevPointIndex

                    -- SubIndex

                    -- >True && boolGateCrossed =true
                elseif boolPastCenterPoint == true and
                    PceDescLst[Index].boolGateCrossed == true then

                    if boolPartStepExecution == true then
                        -- Execute from top down to index, moves in order
                        -- +-boolWait
                    else
                    end
                    -- SubIndex

                elseif boolPastCenterPoint == false then
                    -- >False
                    -- TurnPieceTowardstPoint(PieceIndex) hypoModel
                    -- WaitForTurns(ArmTable)
                    -- CounterTurnPrevPiece hypoModel
                end

                if Index == 1 then
                    boolAlgoRun = true;
                    break
                end
            end
        end
        applyChangesAsTurns(PceDescLst)
        -- WaitForTurns(ArmTable)
        boolResolved = isSnakeAtMax(PceDescLst)
    end
    -- ]]
end

function isSnakeAtMax(PceDescLst, SnakePoints)
    -- if every point from the base point out is aligned towards its next goal
    for i = 1, #PceDescLst do
        px, py, pz, dx, dy, dz = Spring.GetUnitPiecePosDir(unitID,
                                                           PceDescLst[i].Piece)
        pgx, pgy, pgz, dgx, dgy, dgz = Spring.GetUnitPiecePosDir(unitID,
                                                                 SnakePoints[PceDescLst[Index]
                                                                     .PointIndex])
        vec = norm2Vector(makeVector(px - pgx, py - pgy, pz - pgz))
        if eqVec(makeVector(dx, dy, dz), vec) == false then return false end
    end

    return true
end


-- >hangs a Piece towards gravity + offset
function hang(pieceName, offSetVec, speed)
    diVec = makeVector(0, 0, 0)
    mat = {}
    hx, hy = Spring.GetUnitPosition(unitID)
    dx, dy, dz = Spring.GetGroundNormal(hx, hy)
    dv = makeVector(dx, dy, dz)
    upv = makeVector(0, 1, 0)
    dv = subVector(upv, dv)

    tPVector(pieceName, dv, speed)
end


-- > Turn a Table towards local T
function moveT(t, axis, dist, speed, boolInstantUpdate, start, endindex)
    start = start or 1
    if (not type(t) == "table") then echo("Not a table"); return end
    endindex = endindex or #t
    speed = speed or 0
    boolInstantUpdate = boolInstantUpdate or false

    for i = start, endindex, 1 do
        Move(t[i], axis, dist, speed, boolInstantUpdate)
    end

end



-- >Drops a unitpiece towards the ground

-- > Move all Elements of a Table to Zero

-- > Turn a Table towards local T
function turnT(t, axis, degs, speed, boolInstantUpdate, boolWait)
    if boolInstantUpdate then
        for i = 1, #t, 1 do Turn(t[i], axis, math.rad(degs), 0, true) end
        return
    end

    if not speed or speed == 0 then
        for i = 1, #t, 1 do Turn(t[i], axis, math.rad(degs), 0) end

    else
        for i = 1, #t, 1 do Turn(t[i], axis, math.rad(degs), speed) end
        if boolWait then for i = 1, #t, 1 do WaitForTurn(t[i], axis) end end
    end
    return
end

-- > compares Heading

function wiggle(piecename, xval, yval, zval, timetotal, timeMin, timeMax,
                overshootfactor)

    timeSnippet = math.random(timeMin, timeMax)
    x, y, z = math.random(0, xval) * randSign(),
              math.random(0, yval) * randSign(),
              math.random(0, zval) * randSign()
    tSyncIn(piecename, x, y, z, timeSnippet)
    WaitForTurns(piecename)
    timetotal = timetotal - timeSnippet

    copy = overshootfactor
    sigN = 1
    for i = 1, 4 do
        tSyncIn(piecename, x + x * copy, y + y * copy, z + z * copy,
                math.ceil(math.abs(timeSnippet)))
        timetotal = timetotal - math.ceil(math.abs(timeSnippet))
        WaitForTurns(piecename)
        copy = math.abs(copy * copy) * sigN
        sigN = sigN * -1
    end

end

-- unitID,centerNode,centerNodes, nrofLegs, FeetTable={firstAxisTable, KneeTable[nrOfLegs]},SensorTable,frameRate, FeetLiftForce
-- > Trys to create a animation using every piece there is as Legs.. 
function adaptiveAnimation(configTable, inPeace, id, ScriptEnviroment)
    local spGetUnitPosition = Spring.GetUnitPosition
    local infoT = configTable
    pieceMap = {}
    oldHeading = (Spring.GetUnitHeading(unitID) / 32768) * 3.14159
    pieceMap[infoT.centerNode] = {}
    pieceMap = recursiveAddTable(pieceMap, infoT.centerNode, infoT.centerNode,
                                 inPeace)

    if not GG.MovementOS_Table then GG.MovementOS_Table = {} end
    quadrantMap = {[1] = 0, [2] = 0, [3] = 0, [4] = 0}
    tx, ty, tz = spGetUnitPosition(unitID)
    GG.MovementOS_Table[unitID] = {
        quadrantMap = quadrantMap,
        boolmoving = false,
        stability = 1,
        tx = tx,
        ty = ty,
        tz = tz,
        ForwardVector = {x = 0, z = 0}
    }

    maxDeg = math.random(12, 32)
    turnOffset = 360 / #infoT.feetTable.Knees

    for i = 1, infoT.nr do

        StartThread(feetThread, math.floor(
                        math.min(math.max(0, (i * turnOffset) / 360), 1) * 4),
                    (-190 + (85) * i), maxDeg, i, infoT.feetTable.firstAxis[i],
                    infoT.feetTable.Knees[i], infoT.sensorTable[i],
                    infoT.ElementWeight or 10, infoT.FeetLiftForce or 2,
                    infoT.LiftFunction, infoT.Height, infoT.WiggleFunc,
                    ScriptEnviroment, infoT.tipTable[i])
    end

    local MotionDetect = function(ox, oz)
        x, y, z = Spring.GetUnitPosition(unitID)
        return math.abs(ox - x) + math.abs(oz - z) < 15, x, z
    end

    Sleep(100)

    ox, oy, oz = spGetUnitPosition(unitID)
    boolMoving = false
    Height = infoT.Height
    while true do
        -- find out whether we are moving
        ux, uz = ox, oz
        boolMoving, ox, oz = MotionDetect(ox, oz)
        GG.MovementOS_Table[unitID].tx = ox
        GG.MovementOS_Table[unitID].tz = oz

        GG.MovementOS_Table[unitID].ForwardVector = {x = ox - ux, z = oz - uz}

        local one, three = GG.MovementOS_Table[unitID].quadrantMap[1],
                           GG.MovementOS_Table[unitID].quadrantMap[3]
        local two, four = GG.MovementOS_Table[unitID].quadrantMap[2],
                          GG.MovementOS_Table[unitID].quadrantMap[4]
        total = one + two + three + four
        one, two, three, four = one > 0, two > 0, three > 0, four > 0
        --		//stabilityfactor
        BoolStable = ((one and two and (three or four))) or
                         ((two and four) and (three or one)) or
                         ((four and three) and (one or two)) or
                         ((three and one) and (four or two))

        if BoolStable == false then
            GG.MovementOS_Table[unitID].stability =
                math.min(1, (1 / total) * GG.MovementOS_Table[unitID].stability)
        else
            GG.MovementOS_Table[unitID].stability = 1
        end

        Move(infoT.centerNode, y_axis,
             GG.MovementOS_Table[unitID].stability * Height, 3)

        Heading = (Spring.GetUnitHeading(unitID) / 32768) * 3.14159
        boolTurning = math.abs(Heading - oldHeading) > 1

        for i = 1, infoT.nr, 1 do
            degOffSet = (-190 + (85) * i)
            RelHeading = (((degOffSet + 360) - (Heading + 360)) - 360) % 360
            if (RelHeading < 0) then
                RelHeading = (RelHeading + 360) * -1
            end

            if boolTurning == true then
                speed = math.random(5, 15) / 100
                Turn(infoT.feetTable.firstAxis[i], y_axis,
                     math.rad(degOffSet + clamp(RelHeading, -25, 25) * -1),
                     speed)
                turnT(infoT.feetTable.Knees[i], y_axis,
                      clamp(RelHeading, -10, 10) * -1, speed, false, true)
            else
                infoT.WiggleFunc(infoT.feetTable.firstAxis[i], degOffSet)
            end
        end
        Sleep(400)
    end
end

-- >Moves a UnitPiece to a UnitPiece at speed
function MovePieceToPiece(unitID, piecename, piecenameB, speed, waitForIt)

    if not piecenameB or not piecename then return end
    bx, by, bz = Spring.GetUnitPiecePosition(unitID, piecenameB)
    bx = -1 * bx

    Move(piecename, x_axis, bx, speed)
    Move(piecename, y_axis, by, speed)
    Move(piecename, z_axis, bz, speed, true)
    if waitForIt == true then
        WaitForMove(piecename, x_axis)
        WaitForMove(piecename, y_axis)
        WaitForTurn(piecename, y_axis)
    end
end

-- >Turns a Piece towards a position in unitspace 
function TurnPieceTowards(piecename, x, y, z, speed)

    Turn(piecename, x_axis, math.rad(x), speed)
    Turn(piecename, y_axis, math.rad(y), speed)
    Turn(piecename, z_axis, math.rad(z), speed, true)
end

-- >Turn a Piece towards another Piece 
function TurnPieceTowardsPiece(piecename, pieceB, speed)
    ax, ay, az = Spring.GetUnitPiecePosition(unitID, piecename)
    assert(ax)
    px, py, pz = Spring.GetUnitPiecePosition(unitID, pieceB)
    assert(px)
    px, py, pz = ax - px, ay - py, az - pz
    dx = math.deg(math.atan2(px, pz))
    dy = math.deg(math.atan2(px, pz))
    dz = math.deg(math.atan2(py, px))

    -- echo("Turntoards point")
    TurnPieceTowards(piecename, dx, dy, dz, speed)
end


-- > movePiece to Vector


-- > Turns a Piece into the Direction of the coords given (can take allready existing piececoords for a speedup
function TurnPieceTowardsPoint(piecename, x, y, z, Speed, lox, loy, loz, limVec)
    pvec = {x = 0, y = 0, z = 0}
    lox = lox or 0
    loy = loy or 0
    loz = loz or 0
    ox, oy, oz = math.rad(loy), math.rad(lox), math.rad(loz)
    limVec = limVec or {x = 1, y = 1, z = 1} -- limit or identity

    px, py, pz, pvec.x, pvec.y, pvec.z =
        Spring.GetUnitPiecePosDir(unitID, piecename)
    if not px or (x == px and y == py and z == pz) then return end
    pvec = normVector(pvec)

    vec = {}
    vec.x, vec.y, vec.z = x - px, y - py, z - pz
    vec = normVector(vec)
    vec = subVector(vec, pvec)
    if vec.x == 0 and vec.y == 0 and vec.z == 0 then return end
    vec = normVector(vec)

    tPrad(piecename, limVec.x * (math.atan2(vec.y, vec.z) + ox),
          limVec.y * (math.atan2(vec.x, vec.z) + oy),
          limVec.z * (math.atan2(vec.x, vec.y) + oz), Speed)
end

function tPVector(piece, vec, speed)
    x = math.atan2(vec.y, vec.z)
    y = math.atan2(vec.x, vec.z)
    z = math.atan2(vec.x, vec.y)
    tPrad(piece, x, y, z, speed)
end

-- > Moves a Piece to a WorldPosition relative to the Units Position
function MovePieceToRelativeWorldPos(id, piecename, relX, relY, relZ, speed)
    x, y, z = Spring.GetUnitPosition(id)
    x, y, z = relX - x, y - relY, relZ - z
    Move(piecename, x_axis, x, speed)
    Move(piecename, y_axis, y, speed)
    Move(piecename, z_axis, z, speed, true)
end


-- > calcSpeedThroughDegByTime


function resetAll(unitID)
    pieceMap = Spring.GetUnitPieceMap(unitID)
    for k, v in pairs(pieceMap) do

        reset(v)
        WaitForTurns(v)
        WaitForMoves(v)
    end
end

-- Sign glyphs are optional on some models. Their numeric suffixes are
-- slots, not piece IDs (for example Exclam001 and Exclam004).
local function clearSignGlyphs(group)
    if not group then return end
    for _, pieceID in pairs(group) do
        reset(pieceID, 0)
        Hide(pieceID)
    end
end

function clearProtestSign(groups, sign)
    for i = 65, 90 do clearSignGlyphs(groups[string.char(i)]) end
    clearSignGlyphs(groups.Quest)
    clearSignGlyphs(groups.Exclam)
    if sign then Hide(sign) end
end

-- >Reset a Table of Pieces at speed
function resetT(tableName, speed, boolShowAll, boolWait, boolIstantUpdate,
                interValStart, interValEnd)
    lboolWait = boolWait or false
    lspeed = speed or 0

    assert(tableName, "libAnimation::resetT: No valid Table")
    if interValStart and interValEnd then
        for i = interValStart, interValEnd do

            reset(tableName[i], lspeed, false, boolIstantUpdate or true)
            if boolShowAll and tableName[i] then Show(tableName[i]) end
        end
    else
        for k, v in pairs(tableName) do
            reset(k, lspeed, false, boolIstantUpdate or true)
            if boolShowAll and v then Show(v) end
        end
    end

    if lboolWait == true then WaitForTurns(tableName) end
end

-- > applys a physics function to a detached  Piece from a Unit @EventStreamFunction
-- riplpling show and Hide effect

-- >Recursively Resets Tables

-- > Resets a piece
function reset(piecename, speed, boolWaitForIT, boolIstantUpdate)
    if not piecename then return end
    if type(piecename) ~= "number" then
        Spring.Echo("libAnimation::reset:Invalid piecename-got " .. piecename ..
                        " of type " .. type(piecename) .. " instead");
        assert(true == false);
    end
    bIstantUpdate = boolIstantUpdate or true
    StopSpin(piecename, x_axis, 0, speed)
    StopSpin(piecename, y_axis, 0, speed)
    StopSpin(piecename, z_axis, 0, speed)

    Turn(piecename, x_axis, 0, speed)
    Turn(piecename, y_axis, 0, speed)
    Turn(piecename, z_axis, 0, speed)

    Move(piecename, x_axis, 0, speed)
    Move(piecename, y_axis, 0, speed)
    Move(piecename, z_axis, 0, speed, bIstantUpdate)
    if boolWaitForIT then
        WaitForTurn(piecename, 1)
        WaitForTurn(piecename, 2)
        WaitForTurn(piecename, 3)
    end
end




-- > Turns a Pieces table according to a function provided

-- > creates a table of Accessors 

-- > get a Piece to follow a Path made of Pieces 

-- > Keeps a piece system hovering upright at a HoverPoint
function hoverSegway(SystemPiece, PivotPiece, PowerPiece, HoverPiece,
                     Resolution, rotOffsetPivotPiece, rotOffsetPowerPiece, axis,
                     rotationValueFunction, activeFunction, speed, restoreSpeed)

    rotOffsetPivotPiece = math.rad(rotOffsetPivotPiece)
    rotOffsetPowerPiece = math.rad(rotOffsetPowerPiece)

    PivotPos = getPiecePosDir(unitID, PivotPiece)
    PowerPos = getPiecePosDir(unitID, PowerPiece)
    HoverPos = getPiecePosDir(unitID, HoverPiece)

    speedPerMs = (speed / 1000)
    restoreSpeedPerMs = (restoreSpeed / 1000)
    cx, cy, cz = Spring.UnitScript.GetPieceRotation(PivotPiece)
    -- update PiecePosition (asuming )
    Diff = {
        x = PivotPos.x - PowerPos.x,
        y = PivotPos.y - PowerPos.y,
        z = PivotPos.z - PowerPos.z
    }
    -- echo("PowerPos",PowerPos.x)
    -- echo("PivotPos",PivotPos.y)
    -- echo("Diff",Diff)
    if Diff.y > 1 then

        Turn(PivotPiece, axis, select(axis, cx, cy, cz) + 3, speed / 2)
        Turn(PowerPiece, axis,
             -rotOffsetPivotPiece - rotOffsetPowerPiece - math.random(5, 12),
             speed / 3)
        -- movePieceToPiece(SystemPiece,HoverPiece,speed)
    else
        Turn(PivotPiece, axis, select(axis, cx, cy, cz) - 3, speed / 2)
        Turn(PowerPiece, axis,
             -rotOffsetPivotPiece - rotOffsetPowerPiece + math.random(5, 12),
             speed / 3)
        -- mP(SystemPiece,0,0,0,speed)
    end

    Sleep(Resolution)

end

-- ================================================================================================================
-- ====================================Little Flying Cars  Clockworkanimation======================================

------------------------------------------------------------------------------------------------------------------------------------------------
function stillMoving(personNr, dramatisPersona3d)
    assert(dramatisPersona3d)
    if (true ==
        Spring.UnitScript.IsInMove(dramatisPersona3d[personNr][2], z_axis) or
        true ==
        Spring.UnitScript.IsInTurn(dramatisPersona3d[personNr][1], y_axis)) then
        return true

    else
        return false
    end
end

function typeDependedDriveAnimation(personNr, dramatisPersona3d)
    -- Enum: Woman(NoSkirt)=1, woman(Skirt)=2, woman(halfSkirt)=3, advisor=4, thinman=5, man=6, womanwithfuckdoll= 7, testbrick=8

    while stillMoving(personNr, dramatisPersona3d) == true do
        Turn(dramatisPersona3d[personNr][2], x_axis, math.rad(0.5), 0.02)
        WaitForTurn(dramatisPersona3d[personNr][2], x_axis)
        Turn(dramatisPersona3d[personNr][2], x_axis, math.rad(-0.25), 0.02)
        WaitForTurn(dramatisPersona3d[personNr][2], x_axis)
    end
    Turn(dramatisPersona3d[personNr][2], x_axis, math.rad(0), 2)

end

function carSenderJobFunc(dramatisPersona3d, personNr)

    targetDist = 500
    NtargetDist = -500
    targetdegree = 90
    Ntargetdegree = 0
    targetHeight = 120
    luckOne = 0
    if math.random(0, 1) == 1 then luckOne = math.random(12, 50) / 10 end
    tempDirAction = 1
    tempSpeed = dramatisPersona3d[personNr][10]
    -- if car views inside
    if dramatisPersona3d[personNr][6] == 1 then
        -- move it through the center move along center axis -lower Axis
        Turn(dramatisPersona3d[personNr][2], y_axis, math.rad(0), 4)
        WaitForTurn(dramatisPersona3d[personNr][2], y_axis)

        dramatisPersona3d[personNr][5] = targetDist

        Move(dramatisPersona3d[personNr][2], z_axis, targetDist,
             (tempSpeed * 6) + luckOne)
        tempDirAction = 8

    elseif dramatisPersona3d[personNr][6] == 2 then
        -- if car views outside beeing high, turn right, turn along radiant via SwingCenter - +down

        Turn(dramatisPersona3d[personNr][2], y_axis, math.rad(270), 4) -- FixMe90
        WaitForTurn(dramatisPersona3d[personNr][2], y_axis)

        dramatisPersona3d[personNr][4] = targetdegree
        Move(dramatisPersona3d[personNr][2], y_axis, 0, tempSpeed * 1.4)
        dramatisPersona3d[personNr][13] = 0
        Turn(dramatisPersona3d[personNr][1], y_axis, math.rad(targetdegree),
             ((dramatisPersona3d[personNr][10]) / 100) + 0.1) -- 0.3
        tempDirAction = 1

    elseif dramatisPersona3d[personNr][6] == 4 then

        -- if car turned right nach innen drehen, move along the uper axis

        Turn(dramatisPersona3d[personNr][2], y_axis, math.rad(180), 4)
        WaitForTurn(dramatisPersona3d[personNr][2], y_axis)
        dramatisPersona3d[personNr][5] = NtargetDist
        Move(dramatisPersona3d[personNr][2], z_axis, NtargetDist,
             (tempSpeed * 6) + luckOne)
        tempDirAction = 2
    elseif dramatisPersona3d[personNr][6] == 8 then

        Turn(dramatisPersona3d[personNr][2], y_axis, math.rad(-90), 4) -- FixMe270
        WaitForTurn(dramatisPersona3d[personNr][2], y_axis)
        dramatisPersona3d[personNr][4] = Ntargetdegree
        Move(dramatisPersona3d[personNr][2], y_axis, targetHeight,
             tempSpeed * 1.4)
        dramatisPersona3d[personNr][13] = targetHeight
        Turn(dramatisPersona3d[personNr][1], y_axis, math.rad(Ntargetdegree),
             ((dramatisPersona3d[personNr][10]) / 100) + 0.1) -- 0.3
        tempDirAction = 4
    end

    dramatisPersona3d[personNr][6] = tempDirAction
    Sleep(1000)
    -- if car views outside beeing beeing low turn turn left

    -- Enum: inside is 1,
    --		outside is 2,
    --		clockwise is 4,
    -- counterclockwise its 8
    -- Person turned into the direction it is going to walk

    -- send the person on its way.
    typeDependedDriveAnimation(personNr, dramatisPersona3d)

    -- now we update the current position

    if personNr ~= 11 and personNr ~= 1 and personNr ~= 2 and personNr ~= 3 then
        dramatisPersona3d[personNr][10] = math.random(7.9, 22)
    end

    -- we turn the persona into a random direction
    -- randomTurn=math.random(0,360)
    -- Turn(dramatisPersona3d[personNr][1],y_axis,math.rad(randomTurn),dramatisPersona3d[personNr][10])

    -- now we need a Time, and a idleanimation so the person arriving at the ways end, doesent just stands around

    -- we return the random direction

    -- finally we set the unit back into jobless mode, so the partymanager can grab it again, and send it on its way
    dramatisPersona3d[personNr][9] = false
end

function carStarterKid(dramatisPersona3d)
    for i = 1, #dramatisPersona3d, 1 do
        dramatisPersona3d[i][9] = false
        sleeper = math.random(2000, 25000)
        Sleep(sleeper)
        Show((dramatisPersona3d[i][2]))
    end
end

-- This is the PartyManager - this function decides were everyone goes

function initFlyingCars(numberOfActors)
    dramatisPersona3d = {}

    for i = 1, numberOfActors do
        -- personObjects
        person = {}

        -- traditional pieces hiearchy, swingCenter beeing the Center
        centerString = "swingCenter" .. i
        person[1] = piece(centerString) -- swingCenter always atfirstPlace 1
        pieceString = "car" .. i

        person[2] = piece(pieceString)
        -- a person is defined by the following values: 
        -- its position in degree and distance 

        person[4] = 0 -- degree
        person[5] = 0 -- dist
        person[6] = 2

        person[7] = false

        -- the type of char (a intvalue that represents the diffrent purposes 
        -- Enum: Woman(NoSkirt)=1, woman(Skirt)=2, woman(halfSkirt)=3, advisor=4, thinman=5, man=6, aircar= 7, airtruck=8
        person[8] = 7
        -- boolean on its way (has a thread, even if it is just to idle 
        person[9] = false
        -- speedvalue of the the person

        person[10] = math.random(1.9, 8)
        -- numberOfPieces
        person[11] = 1
        person[12] = 1
        -- its height in the 3dmatrixgrid
        person[13] = 0

        dramatisPersona3d[#dramatisPersona3d + 1] = person

    end
    return dramatisPersona3d
end

-- ================================================================================================================

function cyclicBlink(pieceID, signal, arg)

    timeInMs = arg[1]

        Hide(pieceID)
        Sleep(timeInMs)
        Show(pieceID)
        Sleep(timeInMs)
end

function cyclicMove(pieceID, signal, arg)
    axis, distanceUp, distanceDown, speed = arg[1], arg[2],arg[3], arg[4]
    Show(pieceID)
        Move(pieceID, axis, distanceUp, speed)
        Sleep(restTime)
        Move(pieceID, axis, distanceDown, speed)
        Sleep(restTime)
end

function cyclicWaitMove(pieceID, signal, arg)
    axis, distanceUp, distanceDown, speed = arg[1], arg[2],arg[3], arg[4]
    Show(pieceID)
        WMove(pieceID, axis, distanceDown, speed)
        Sleep(1)
        WMove(pieceID, axis, distanceUp, speed)
        Sleep(1)
end

function cyclicMoveInTime(pieceID, signal, arg)
    axis, distanceUp, distanceDown, speed = arg[1], arg[2],arg[3], arg[4]
    velocityUp = distanceUp/(timeToMove/1000)
    velocityDown = distanceDown/(timeToMove/1000)
        Show(pieceID)
        WMove(pieceID, axis, distanceDown, velocityDown)
        Sleep(1)
        WMove(pieceID, axis, distanceUp, velocityUp)
        Sleep(1)
end

function cyclicTurn(pieceID, signal,  arg)

    axis, distanceUp, distanceDown, speed = arg[1], arg[2],arg[3], arg[4]
        WTurn(pieceID, axis, math.rad(distanceUp), speed)
        Sleep(1)
        WTurn(pieceID, axis, math.rad(distanceDown), speed)
        Sleep(1)
end

function cyclicExecuteFunction(pieceID, Signal, arg)
    SetSignalMask(Signal)
    while true do
        arg.method(arg)
		if arg.boolRestAtNight and isNight() then
			Sleep(1000)
		end
        Sleep(1)
    end
end

local cyclicLoopFunctions = {
    blink = cyclicBlink,
    move = cyclicMove,
    wmove = cyclicWaitMove,
    moveInTime = cyclicMoveInTime,
    wturn = cyclicTurn,
    func = cyclicExecuteFunction
}


function startPieceOS(pieceName, Signal, setOfLoopTasks)
    pieceID = piece(pieceName)
    Show(pieceID)
	for i=1, #setOfLoopTasks do
		task = setOfLoopTasks[i]
		StartThread(cyclicLoopFunctions[task.func], pieceID, Signal, task.arg)	
	end
end



-- ================================================================================================================

function LightChain(elementGroup, modMax, restTimeMs)
    LightChainIndex = 1
    while true do
        element = elementGroup[LightChainIndex]
        if element then  Show(element) end
        Sleep(restTimeMs)
        if element then  Hide(element)  end
        LightChainIndex = (LightChainIndex % modMax) + 1
    end
end

function GenericElevatorOS(Elevator, ElevatorParent, totalHeigth, allLayers, speed)
    heightLayer = totalHeight /allLayers
    while true do
        WMove(Elevator, y_axis, 0, speed)
        Sleep(5000)
        while maRa() do
            destination = getSafeRandom(allLayers,1 )
            WMove(Elevator, y_axis, destination * heightLayer, speed) 
            restTime = math.random(5,10)*1000
            Sleep(restTime)
        end
        Sleep(1000)
    end   
end



function animateSequence(Sequence)
    for k,v in pairs(Sequence) do
        if v then
            animationFunction = v[1]
            if type(animationFunction) == "function" then
                animationFunction(unpack(v, 2))
            end
        end
    end
end
