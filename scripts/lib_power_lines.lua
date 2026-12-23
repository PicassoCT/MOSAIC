-- Plan short distribution runs on the same road polylines as city addresses.
-- All rolls use the plot, so a rebuild cannot reroll the infrastructure.
local roads = VFS.Include("scripts/lib_city_roads.lua")
local abs, floor, sqrt, min, max = math.abs, math.floor, math.sqrt, math.min, math.max
local sort = table.sort
local M = {}
local gap, bucket = 108, 192

-- Recoil Lua uses single precision. Keep even the intermediate multiply
-- below 2^24, otherwise the low bits collapse and every pole can be wood.
local function roll(key, seed)
    for i=1,#key do seed = (seed*131 + key:byte(i)) % 65521 end
    return seed
end

local function distance2(a, b)
    return (a.x-b.x)^2 + (a.z-b.z)^2
end

local function distanceToSpan(p, a, b)
    local dx, dz = b.x-a.x, b.z-a.z
    local t = min(1, max(0, ((p.x-a.x)*dx + (p.z-a.z)*dz) / max(1, dx*dx+dz*dz)))
    return (p.x-a.x-dx*t)^2 + (p.z-a.z-dz*t)^2
end

-- The grid contains just building footprints and already reserved poles.
local function insert(grid, p)
    local key = floor(p.x/bucket)*65536 + floor(p.z/bucket)
    local cell = grid[key] or {}
    cell[#cell+1] = p
    grid[key] = cell
end

local function nearby(grid, p, radius)
    local result = {}
    for x = floor((p.x-radius)/bucket), floor((p.x+radius)/bucket) do
        for z = floor((p.z-radius)/bucket), floor((p.z+radius)/bucket) do
            local cell = grid[x*65536+z]
            if cell then
                for _, other in ipairs(cell) do result[#result+1] = other end
            end
        end
    end
    return result
end

-- Arc length sampling lets the line turn with the street, including on maps
-- with many very short authored segments.
local function shoulder(road, along, side, terrain)
    if along < 0 then return end
    for i = 2, #road.points do
        local a, b = road.points[i-1], road.points[i]
        local dx, dz = b[1]-a[1], b[2]-a[2]
        local len = sqrt(dx*dx+dz*dz)
        if along <= len and len > 0 then
            -- Authored asphalt can be wider than its vector guide. Step
            -- out to the actual edge and leave junctions clear.
            for extra = 0, 64, 8 do
                local offset = side * (road.width * .5 + 9 + extra)
                local x = a[1] + (dx*along-dz*offset)/len
                local z = a[2] + (dz*along+dx*offset)/len
                if not terrain.asphalt or not terrain.asphalt(x,z) then
                    return {x=x, z=z, pole=true}
                end
            end
            return
        end
        along = along-len
    end
end

local function clear(grid, a, b, target)
    local radius = sqrt(distance2(a,b)) + 95
    for _, p in ipairs(nearby(grid, a, radius)) do
        if p ~= target and p ~= a and p ~= b then
            local r = p.pole and 36 or p.radius
            if distanceToSpan(p,a,b) < r*r then return false end
        end
    end
    return true
end

local function terrainClear(ground, a, b, heightA, heightB, sag)
    for i=1,5 do
        local t = i/6
        local h = ground(a.x+(b.x-a.x)*t, a.z+(b.z-a.z)*t)
        if h <= 0 or h+9 > heightA+(heightB-heightA)*t - sag*4*t*(1-t) then return false end
    end
    return true
end

local function run(grid, road, start, step, side, count, terrain)
    local line = {}
    for i = 0, count-1 do
        local p = shoulder(road, start+step*i, side, terrain)
        if not p or p.x < 10 or p.z < 10 or p.x > terrain.x-10 or p.z > terrain.z-10 then break end
        p.y = terrain.ground(p.x,p.z)
        if p.y <= 0 or not terrain.level(p.x,p.z) then break end
        local prev = line[i]
        if prev then
            local d = distance2(p,prev)
            if d < 65^2 or d > 147^2 or abs(p.y-prev.y) > 30 then break end
            local before = line[i-1]
            if before and (prev.x-before.x)*(p.x-prev.x)+(prev.z-before.z)*(p.z-prev.z) < .55*sqrt(d*distance2(prev,before)) then break end
            if not terrainClear(terrain.ground, prev, p, prev.y+38, p.y+38, 6) then break end
        end
        if not clear(grid, prev or p, p) then break end
        line[i+1] = p
    end
    return line
end

local function services(grid, pole, terrain)
    local options = {}
    for _, h in ipairs(nearby(grid, pole, 245)) do
        if not h.pole and h.id and not h.served and distance2(h,pole) <= 245^2 and clear(grid,pole,h,h) then
            options[#options+1] = h
        end
    end
    sort(options, function(a,b)
        local da, db = distance2(a,pole), distance2(b,pole)
        if da == db then return a.key < b.key end
        return da < db
    end)
    local result = {}
    for _, h in ipairs(options) do
        local fits = true
        for _, other in ipairs(result) do
            local dot = (h.x-pole.x)*(other.x-pole.x)+(h.z-pole.z)*(other.z-pole.z)
            if dot > .88*sqrt(distance2(h,pole)*distance2(other,pole)) then fits=false; break end
        end
        if fits and terrainClear(terrain.ground,pole,h,pole.y+31,h.y+24,4) then
            result[#result+1] = h
            if #result == 3 then break end
        end
    end
    return result
end

function M.new()
    return {grid={}, plots={}, byID={}, poles={}}
end

function M.add(state, h)
    h.key = roads.key(h.x,h.z)
    local existing = state.plots[h.key]
    if existing then
        if existing.id then state.byID[existing.id] = nil end
        existing.id = h.id
        state.byID[h.id] = existing
        return
    end
    state.byID[h.id] = h
    state.plots[h.key] = h
    insert(state.grid, h)
    return h
end

function M.plan(state, h, network, terrain)
    local key = terrain.seed .. "/" .. h.key
    if roll(key, 73) % 100 >= 14 then return end
    local near = roads.nearest(network,h.x,h.z)
    if not near or near.distance > 350^2 then return end
    local side = near.side == 1 and 1 or -1
    local detail = roll(key, 151)
    local dir = detail%2 == 0 and gap or -gap
    local count = 3 + floor(detail/2)%3
    local best = {}
    -- Try both verges and both directions, favouring the longest clear run.
    for _, offset in ipairs({side,-side}) do
        for _, step in ipairs({dir,-dir}) do
            local line = run(state.grid, near.road, near.along, step, offset, count, terrain)
            if #line > #best then best = line end
            if #best == count then break end
        end
        if #best == count then break end
    end
    if #best < 2 then return end
    local design = detail < 32761 and "utility_pole_wood" or "utility_pole_relay"
    return best, design
end

function M.reserve(state, pole)
    if pole.id then state.poles[pole.id] = true end
    insert(state.grid, pole)
end

function M.connect(state, line, terrain)
    for _,p in ipairs(line) do M.reserve(state,p) end
    local a,b = services(state.grid,line[1],terrain),services(state.grid,line[#line],terrain)
    local terminal, homes = line[#line], b
    if #a > #b then terminal, homes = line[1], a end
    for _,h in ipairs(homes) do h.served = true end
    return terminal, homes
end
return M
