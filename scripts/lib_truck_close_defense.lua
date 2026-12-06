-- One closeDefense piece is shared by the five truck_western3 variants.
-- Absolute origins in the authored center piece's coordinate system (NOT
-- model/world coordinates). In this model, parent Y runs rearward and Z up.
-- Measured from Truck1..Truck5: horizontally centered, 25% of body height,
-- with the existing 3.872261-unit cube's front face flush with the nose.
-- Source: validated truck-close-defense-46c6a9cb-70a2-4c01-81a6-d5c75c8a6dbe.
local M = {
    longBodyOrigins = {
        [1] = {-21.435394, -1117.304934,  -90.708575}, -- tractor
        [2] = {-52.934589, -1158.247086,  115.931256}, -- second tractor
        [3] = {-21.810684, -2472.453965,  -66.616439}, -- bus
        [4] = {-21.810684, -2473.101792,  -70.165390}, -- second bus
        [5] = {-39.738253, -2250.186996, -138.122758}, -- limousine
    },
}

-- Resolve once during setup; tolerate export capitalization without disabling
-- the collision locator. Piece zero is valid in test/legacy integrations.
function M.find(unitID, spring)
    local map = spring.GetUnitPieceMap(unitID) or {}
    if map.closeDefense ~= nil then return map.closeDefense, map end
    for name, id in pairs(map) do
        if name:lower() == 'closedefense' then return id, map end
    end
    return nil, map
end

function M.hide(unitID, spring, hide)
    local mount, map = M.find(unitID, spring)
    if mount == nil then return end
    local visited = {}
    local function hideBranch(id)
        if id == nil or visited[id] then return end
        visited[id] = true
        hide(id)
        -- Hide is not recursive: an exporter can put the cube mesh in a child.
        local info = spring.GetUnitPieceInfo(unitID, id)
        for _, name in ipairs(info and info.children or {}) do
            hideBranch(map[name] or (type(name) == 'number' and name or nil))
        end
    end
    hideBranch(mount)
    return mount
end

function M.positionLongBody(unitID, variant, spring, move)
    local origin = M.longBodyOrigins[variant]
    if not origin then return false end
    local mount = M.find(unitID, spring)
    -- Older installed models have no housing yet. Preserve their behavior.
    if mount == nil then return false end
    local info = spring.GetUnitPieceInfo(unitID, mount)
    if not info or info.parent ~= "center" or not info.offset then return false end
    -- Move uses a translation relative to the original piece offset, not its
    -- current translation. Repeated placement/variant changes cannot accumulate.
    for axis = 1, 3 do
        move(mount, axis, origin[axis] - info.offset[axis], 0)
    end
    return true
end

return M
