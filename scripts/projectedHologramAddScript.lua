include "lib_OS.lua"
include "lib_Animation.lua"
include "lib_UnitScript.lua"
include "lib_mosaic.lua"

local rotor = piece("Rotor")
local spGetUnitPieceMatrix = Spring.GetUnitPieceMatrix
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitDirection = Spring.GetUnitDirection
local spGetUnitHeading = Spring.GetUnitHeading
local spGetGroundHeight = Spring.GetGroundHeight
local spGetUnitTransporter = Spring.GetUnitTransporter

local GameConfig = getGameConfig()
local civilianWalkingTypeTable = getCultureUnitModelTypes(
    GameConfig.game.culture,
    "civilian",
    UnitDefs
)

-- Tuning -------------------------------------------------------------

local SCAN_RADIUS = 1024

-- Where the hologram should stop relative to the citizen.
local HOLOGRAM_HEIGHT_ABOVE_CIVILIAN = 180

-- Used when no civilian is nearby.
local RANDOM_MIN_RADIUS = 256
local RANDOM_MAX_RADIUS = 900
local RANDOM_HOLOGRAM_HEIGHT = 220

-- Projection movement.
local PROJECTOR_SPEED = 150
local PROJECTION_REFRESH_MS = 3750
-- MOSAIC's unit_script_header swaps Y and Z for its usual Z-up models.
-- These two projectors are Y-up, with travel along Recoil's +Z.
local PITCH_AXIS, YAW_AXIS, TRAVEL_AXIS = x_axis, z_axis, y_axis

-- Clamp so the projector does not aim upward or fold through the zeppelin.
local MIN_PITCH = math.rad(5)
local MAX_PITCH = math.rad(88)

local TAU = math.pi * 2
local atan2 = math.atan2 or function(y, x)
    return math.atan(y, x)
end

-----------------------------------------------------------------------

function script.HitByWeapon(x, z, weaponDefID, damage)
end

local function tableIsEmpty(t)
    return t == nil or next(t) == nil
end

local function clamp(v, low, high)
    if v < low then return low end
    if v > high then return high end
    return v
end

local function normalizeAngle(a)
    while a > math.pi do a = a - TAU end
    while a < -math.pi do a = a + TAU end
    return a
end

local function getRandomUnitID(t)
    if tableIsEmpty(t) then
        return nil
    end

    local count = 0
    for _ in pairs(t) do
        count = count + 1
    end

    local selected = math.random(1, count)
    for k, v in pairs(t) do
        selected = selected - 1

        if selected == 0 then
            -- Supports both:
            -- { [unitID] = true }
            -- and:
            -- { unitID1, unitID2, unitID3 }
            if type(v) == "number" then
                return v
            end

            if type(k) == "number" then
                return k
            end

            return nil
        end
    end

    return nil
end

local function getUnitWorldYaw(id)
    local dx, _, dz = spGetUnitDirection(id)

    if dx and dz and (dx * dx + dz * dz) > 0.0001 then
        return atan2(dx, dz)
    end

    -- Fallback. Usually not needed, but useful if GetUnitDirection fails.
    local heading = spGetUnitHeading(id) or 0
    return heading * TAU / 65536
end

local function getCivilianProjectionTarget(scanCenterID)
    local civiliansNearby = getAllOfTypeNearUnit(
        scanCenterID,
        civilianWalkingTypeTable,
        SCAN_RADIUS
    )

    if tableIsEmpty(civiliansNearby) then
        return nil
    end

    local civID = getRandomUnitID(civiliansNearby)
    if not civID then
        return nil
    end

    local x, y, z = spGetUnitPosition(civID)
    if not x then
        return nil
    end

    return x, y + HOLOGRAM_HEIGHT_ABOVE_CIVILIAN, z, civID
end

local function getRandomProjectionTarget(sourceID)
    local sx, sy, sz = spGetUnitPosition(sourceID)
    if not sx then
        return nil
    end

    local angle = math.random() * TAU
    local radius = math.random(RANDOM_MIN_RADIUS, RANDOM_MAX_RADIUS)

    local x = sx + math.sin(angle) * radius
    local z = sz + math.cos(angle) * radius
    local groundY = spGetGroundHeight(x, z) or sy

    return x, groundY + RANDOM_HOLOGRAM_HEIGHT, z, nil
end

local function aimRotorAtWorldPoint(sourceID, tx, ty, tz)
    local sx, sy, sz = spGetUnitPosition(sourceID)
    if not sx then
        return nil
    end

    local dx = tx - sx
    local dy = ty - sy
    local dz = tz - sz

    local horizontalDistance = math.sqrt(dx * dx + dz * dz)
    if horizontalDistance < 1 then
        return nil
    end

    local worldYaw = atan2(dx, dz)
    local sourceYaw = getUnitWorldYaw(sourceID)

    local localYaw = normalizeAngle(worldYaw - sourceYaw)
    -- Both model sidecars align the travel axis to +Z. Positive X rotation
    -- tips it downward in Recoil's piece transform.
    local pitch = atan2(-dy, horizontalDistance)
    pitch = clamp(pitch, MIN_PITCH, MAX_PITCH)

    Turn(rotor, YAW_AXIS, localYaw, math.rad(180))
    Turn(rotor, PITCH_AXIS, pitch, math.rad(180))

    local distance = math.sqrt(dx * dx + dy * dy + dz * dz)
    return distance
end

local function rotatedTowardsProjection(ads)
    -- MoveCtrl places the display after Create returns. There is normally
    -- no transport link, so use the display itself as the search center.
    Sleep(33)
    -- Move uses the parent piece's local units, including the DAE import scale.
    local x, y, z = spGetUnitPieceMatrix(unitID, rotor)
    local unitsPerElmo = 1 / math.sqrt(x*x + y*y + z*z)
    local previous
    local visiblePieces = {}

    while true do
        local scanCenterID = spGetUnitTransporter(unitID) or unitID
        local tx, ty, tz = getCivilianProjectionTarget(scanCenterID)

        if not tx then
            tx, ty, tz = getRandomProjectionTarget(scanCenterID)
        end

        if tx then
            if previous then Hide(previous) end
            local selectedPiece = showOnePiece(ads)
            previous = selectedPiece
            Move(selectedPiece, TRAVEL_AXIS, 0, 0)

            -- The neon renderer suppresses the engine model and tracks
            -- changes by table identity. Publish the piece before WMove yields.
            if GG.VisibleUnitPieces then
                visiblePieces[selectedPiece] = visiblePieces[selectedPiece] or {selectedPiece}
                GG.VisibleUnitPieces[unitID] = visiblePieces[selectedPiece]
            end
            local distance = aimRotorAtWorldPoint(unitID, tx, ty, tz)

            if distance then
                WMove(selectedPiece, TRAVEL_AXIS, distance * unitsPerElmo, PROJECTOR_SPEED * unitsPerElmo)
            end
        end

        Sleep(PROJECTION_REFRESH_MS)
    end
end

function script.Create()
    local ads = getPieceTableByNameGroups(false, true).Add
    hideAll(unitID)
    if ads and next(ads) then StartThread(rotatedTowardsProjection, ads) end
end
