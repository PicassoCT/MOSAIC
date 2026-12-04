function gadget:GetInfo()
    return {
        name = "Procedural building block damage",
        desc = "Dispatches actual health damage to generated building supports",
        author = "MOSAIC contributors",
        layer = 0,
        enabled = true,
    }
end

if not gadgetHandler:IsSyncedCode() then return false end

VFS.Include('scripts/lib_mosaic.lua')
local blockDamageableHouseTypeTable = getStructuralBuildingTypeTable(UnitDefs)
local damageHealthFraction = getBuildingDamageConfig().healthThreshold
local active = {}
local UPDATE_FRAMES = 6 -- 0.2 seconds at the simulation's 30 Hz
local MAX_IMPACTS = 8
local fxInterval, dustLeft = -1, 0
local blockDestroyableHouseTypes = getBlockDestroyableHouseTypes(UnitDefs)
-- Cache API functions used by callbacks in this scope.
local mathFloor = math.floor
local mathMin = math.min
local spGetGameFrameCached = Spring.GetGameFrame
local spGetUnitIsDead = Spring.GetUnitIsDead
local tableSort = table.sort

local function allowEffect(kind)
    local interval = mathFloor(spGetGameFrameCached() / UPDATE_FRAMES)
    if interval ~= fxInterval then
        fxInterval, dustLeft = interval, 16
    end
    if kind == "dust" and dustLeft > 0 then
        dustLeft = dustLeft - 1
        return true
    end
    return false
end

function gadget:Initialize()
    GG.AllowBuildingBlockDamageEffect = allowEffect
end

function gadget:Shutdown()
    if GG.AllowBuildingBlockDamageEffect == allowEffect then
        GG.AllowBuildingBlockDamageEffect = nil
    end
end


local spGetUnitHealth = Spring.GetUnitHealth
local spGetGameFrame = Spring.GetGameFrame
local spGetUnitLastAttackedPiece = Spring.GetUnitLastAttackedPiece
local spGetProjectilePosition = Spring.GetProjectilePosition
local spGetUnitPosition = Spring.GetUnitPosition
function gadget:UnitDamaged(id, defID, team, damage, paralyzer, weaponID, projectileID, attackerID)
    if not blockDamageableHouseTypeTable[defID] or paralyzer or damage <= 0 then return end

    local hp, maxHP = spGetUnitHealth(id)
    if not hp or not maxHP or hp <= 0 or hp >= maxHP * damageHealthFraction then return end
    local hitPiece, frame = spGetUnitLastAttackedPiece(id)
    if frame ~= spGetGameFrame() then hitPiece = nil end
    local x, y, z
    if projectileID and projectileID >= 0 then x, y, z = spGetProjectilePosition(projectileID) end
    -- Most houses use a whole-unit collision box, so an exact piece hit is not
    -- available. Prefer the impact projectile, then the attacker-facing facade.
    if not x and attackerID then x, y, z = spGetUnitPosition(attackerID) end
    local hits = active[id]
    if not hits then hits = {}; active[id] = hits end
    -- Bound queue size even for rapid-fire area damage. Nearby impacts merge;
    -- overflow merges into the nearest existing impact, preserving damage.
    local bucket, bestDistance
    for _, hit in ipairs(hits) do
        local d = x and hit.x and ((x-hit.x)^2 + (y-hit.y)^2 + (z-hit.z)^2) or math.huge
        if hitPiece then
            d = hit.piece == hitPiece and 0 or math.huge
        elseif not x and not hit.x then d = 0 end
        if not bestDistance or d < bestDistance then bucket, bestDistance = hit, d end
    end
    if not bucket or (#hits < MAX_IMPACTS and bestDistance > 64) then
        bucket = {damage = 0, piece = hitPiece, x = x, y = y, z = z}
        hits[#hits + 1] = bucket
    end
    bucket.damage = bucket.damage + mathMin(damage, maxHP * damageHealthFraction - hp)
end

function gadget:GameFrame(frame)
    if frame % UPDATE_FRAMES ~= 0 or not next(active) then return end
    local ids = {}
    for id in pairs(active) do ids[#ids + 1] = id end
    tableSort(ids)
    for _, id in ipairs(ids) do
        local hits = active[id]
        active[id] = nil
        local env = Spring.UnitScript.GetScriptEnv(id)
        if env and env.BuildingBlockDamaged and not spGetUnitIsDead(id) then
            local waiting = Spring.UnitScript.CallAsUnit(id, env.BuildingBlockDamaged, hits, frame)
            if waiting then active[id] = {} end
        end
    end
end

function gadget:UnitDestroyed(id)
    active[id] = nil
    if GG.BuildingDamageAnchor then GG.BuildingDamageAnchor[id] = nil end
    if GG.BuildingDamageEffects then GG.BuildingDamageEffects[id] = nil end
end
