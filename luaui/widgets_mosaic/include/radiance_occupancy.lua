-- Retain projected building prisms by height band. Each atlas tile is binary:
-- after clearing a rectangle we must redraw every overlapping blocker.
local abs, floor, ceil = math.abs, math.floor, math.ceil
local min, max = math.min, math.max
local MAX_PATCHES = 12

local function overlaps(a, b)
    return a.x0 <= b.x1 and a.x1 >= b.x0 and a.z0 <= b.z1 and a.z1 >= b.z0
end

local function expand(a, x0, z0, x1, z1)
    a.x0, a.z0 = min(a.x0, x0), min(a.z0, z0)
    a.x1, a.z1 = max(a.x1, x1), max(a.z1, z1)
end

-- Merge touching patches, keeping distant changes separate. Bound the number
-- of render passes on mass destruction by falling back to one full band.
local function queue(target, bounds)
    if target.full then return end
    local sx, sz = target.size / target.width, target.size / target.depth
    local x0 = max(0, floor((bounds.x0 - target.x) * sx) - 1)
    local z0 = max(0, floor((bounds.z0 - target.z) * sz) - 1)
    local x1 = min(target.size, ceil((bounds.x1 - target.x) * sx) + 1)
    local z1 = min(target.size, ceil((bounds.z1 - target.z) * sz) + 1)
    if x0 >= x1 or z0 >= z1 then return end
    local rect = {x0=x0, z0=z0, x1=x1, z1=z1}
    local patches = target.patches
    local i = 1
    while i <= #patches do
        local other = patches[i]
        if overlaps(rect, other) then
            expand(rect, other.x0, other.z0, other.x1, other.z1)
            patches[i] = patches[#patches]
            patches[#patches] = nil
            i = 1
        else
            i = i + 1
        end
    end
    if #patches >= MAX_PATCHES then
        target.full = true
    else
        patches[#patches+1] = rect
    end
end

local function newTarget(x, z, width, depth, size)
    return {x=x, z=z, width=width, depth=depth, size=size, patches={}}
end

-- Keep the selection bounds aligned with the actual pixels being cleared.
local function draw(target, texture, render, capture, layer, domain)
    if target.full then
        render(texture, capture, layer-1, domain)
        target.full = false
    else
        local dx, dz = target.width / target.size, target.depth / target.size
        for _, rect in ipairs(target.patches) do
            rect.world = {
                x0=target.x + rect.x0 * dx, z0=target.z + rect.z0 * dz,
                x1=target.x + rect.x1 * dx, z1=target.z + rect.z1 * dz,
            }
            render(texture, capture, layer-1, domain, rect)
        end
    end
    target.patches = {}
end

-- Use the same inclusive height test as the original prism renderer, including
-- slabs touching a layer boundary. The projected extents also cover tilted units.
local function indexRun(building, x0, y0, z0, x1, y1, z1, bands, atlas)
    local r, u, f = building.right, building.up, building.front
    local mx, my, mz = (x0+x1)*0.5, (y0+y1)*0.5, (z0+z1)*0.5
    local hx, hy, hz = (x1-x0)*0.5, (y1-y0)*0.5, (z1-z0)*0.5
    local cy = building.uy - r[2]*mx + u[2]*my + f[2]*mz
    local ey = abs(r[2])*hx + abs(u[2])*hy + abs(f[2])*hz
    local first = max(1, ceil((cy-ey) / atlas.height))
    local last = min(#atlas.layers, floor((cy+ey) / atlas.height)+1)
    local cx = building.ux - r[1]*mx + u[1]*my + f[1]*mz
    local cz = building.uz - r[3]*mx + u[3]*my + f[3]*mz
    local ex = abs(r[1])*hx + abs(u[1])*hy + abs(f[1])*hz
    local ez = abs(r[3])*hx + abs(u[3])*hy + abs(f[3])*hz
    for layer = first, last do
        local band = bands[layer]
        if not band then
            band = {building=building, x0=cx-ex, z0=cz-ez, x1=cx+ex, z1=cz+ez}
            bands[layer] = band
        else
            expand(band, cx-ex, cz-ez, cx+ex, cz+ez)
        end
        local n = #band
        band[n+1], band[n+2], band[n+3] = x0, y0, z0
        band[n+4], band[n+5], band[n+6] = x1, y1, z1
    end
end

local function sameProjection(a, b)
    if not a or not b then return a == b end
    if #a ~= #b then return false end
    local old, new = a.building, b.building
    if old.ux ~= new.ux or old.uz ~= new.uz then return false end
    for axis = 1, 3, 2 do
        if old.right[axis] ~= new.right[axis] or old.up[axis] ~= new.up[axis]
            or old.front[axis] ~= new.front[axis] then return false end
    end
    -- Upright prisms covering the same floor plan cast the same binary mask
    -- even if another floor above this band disappeared.
    local tilted = new.up[1] ~= 0 or new.up[3] ~= 0
    for i = 1, #a, 3 do
        if a[i] ~= b[i] or a[i+2] ~= b[i+2] or (tilted and a[i+1] ~= b[i+1]) then return false end
    end
    return true
end

local M = {Draw=draw, Overlaps=overlaps}
function M.New(width, depth, size, count, height)
    local self = {layers={}, height=height/count}
    for i = 1, count do
        local layer = newTarget(0, 0, width, depth, size)
        layer.full, layer.buildings = true, {}
        self.layers[i] = layer
    end

    function self:Replace(id, building, eachRun, detail)
        local bands = {}
        if building then eachRun(building, indexRun, bands, self) end
        local changed = false
        for i, layer in ipairs(self.layers) do
            local old, new = layer.buildings[id], bands[i]
            layer.buildings[id] = new
            if not sameProjection(old, new) then
                changed = true
                if old then queue(layer, old) end
                if new then queue(layer, new) end
                local domain = detail and detail.occupancyDomain
                if domain and detail.occupancyLayer == i then
                    -- Parent connectors can leave the local patch and read
                    -- this band of the coarse mask. Even an off-patch edit
                    -- invalidates visibility, without forcing a local redraw.
                    detail.visibilityDirty = true
                    local patch = detail.occupancyUpdates or
                        newTarget(domain.x, domain.z, domain.span, domain.span, detail.occupancySize)
                    if old then queue(patch, old) end
                    if new then queue(patch, new) end
                    if patch.full or #patch.patches > 0 then detail.occupancyUpdates = patch end
                end
            end
        end
        return changed
    end
    return self
end
return M
