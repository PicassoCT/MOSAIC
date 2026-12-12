-- Deterministic city destination and ballistic-looking trajectory. No payload.
return function(Spring, GG, Game, cfg)
    local spGetGroundHeight = Spring.GetGroundHeight
    local spValidUnitID = Spring.ValidUnitID
    local spGetUnitIsDead = Spring.GetUnitIsDead
    local mathMin, mathMax = math.min, math.max
    local mathSqrt, mathCeil = math.sqrt, math.ceil
    local mathSin, mathCos = math.sin, math.cos
    local function clamp(value, size)
        local margin = mathMin(32, size / 4)
        return mathMax(margin, mathMin(size - margin, value))
    end
    local function destination(unitID, frame)
        local buildings = {}
        for id, plot in pairs(GG.BuildingTable or {}) do
            if plot.x and plot.z and spValidUnitID(id) and not spGetUnitIsDead(id)
                and spGetGroundHeight(plot.x, plot.z) >= 0 then buildings[#buildings + 1] = id end
        end
        table.sort(buildings)
        local seed = unitID * 97 + frame
        local anchor = GG.innerCityCenter or {}
        if #buildings > 0 then anchor = GG.BuildingTable[buildings[seed % #buildings + 1]] end
        local x = clamp(anchor.x or Game.mapSizeX / 2, Game.mapSizeX)
        local z = clamp(anchor.z or Game.mapSizeZ / 2, Game.mapSizeZ)
        -- Land near a city building rather than on the launch pad. Shoreline
        -- candidates are checked before accepting an offset onto water.
        for index = 0, 7 do
            local angle = ((seed + index) % 8) * math.pi / 4
            local tx = clamp(x + mathCos(angle) * 64, Game.mapSizeX)
            local tz = clamp(z + mathSin(angle) * 64, Game.mapSizeZ)
            if spGetGroundHeight(tx, tz) >= 0 then return tx, tz end
        end
        return x, z
    end
    local api = {}
    function api.Plan(unitID, frame, x, y, z)
        local tx, tz = destination(unitID, frame)
        local ty = spGetGroundHeight(tx, tz)
        local dx, dz = tx - x, tz - z
        local distance = mathSqrt(dx * dx + dz * dz)
        local duration = mathMax(cfg.crashMinFrames,
            mathMin(cfg.crashMaxFrames, mathCeil(distance / cfg.crashSpeed * 30)))
        local arc = cfg.crashArcHeight
        -- Raise the arc over intervening terrain; actual terrain contact is
        -- still checked during flight in case the ground changes afterward.
        for sample = 1, 15 do
            local t = sample / 16
            local terrain = spGetGroundHeight(x + dx * t, z + dz * t)
            arc = mathMax(arc, (terrain + 16 - (y + (ty - y) * t)) / (4 * t * (1 - t)))
        end
        return {frame=frame, x=x, y=y, z=z, tx=tx, ty=ty, tz=tz, duration=duration, arc=arc}
    end
    function api.Sample(route, frame)
        local t = mathMax(0, mathMin(1, (frame - route.frame) / route.duration))
        local dx, dz = route.tx - route.x, route.tz - route.z
        local x, z = route.x + dx * t, route.z + dz * t
        local y = route.y + (route.ty - route.y) * t + 4 * route.arc * t * (1 - t)
        local vertical = route.ty - route.y + 4 * route.arc * (1 - 2 * t)
        return x, y, z, t, dx, vertical, dz
    end
    return api
end
