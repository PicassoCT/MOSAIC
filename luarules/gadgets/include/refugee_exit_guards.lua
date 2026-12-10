-- Wartime checkpoints share Gaia with the civilians. Explicit user targets
-- allow the guards to engage refugees without changing any team alliances.
local M = {}
local guardProfile = {
    unitName = "ground_tank_day",
    inland = 240,
    clearance = 96,
    arrivalRadius = 48,
}

function M.New(Spring, Game, UnitDefs, UnitDefNames, CMD, getExit, isProtected)
    local api = {}
    local gaia = Spring.GetGaiaTeamID()
    local ally = Spring.GetTeamAllyTeamID(gaia)
    local guardDefID = UnitDefNames[guardProfile.unitName].id
    local range = UnitDefs[guardDefID].maxWeaponRange * 0.9
    local refugees, guards = {}, {}

    local function prepareWeapon(id)
        local original = Spring.GetUnitWeaponState(id, 1, "avoidFlags")
        local flags = original
        -- Engine Collision::NOFRIENDLIES (2) and NONEUTRALS (8). Otherwise
        -- the cannon's safety cone rejects the Gaia refugee itself. Retain
        -- the ordinary terrain and feature obstruction checks.
        for _, flag in ipairs({2, 8}) do
            if math.floor(flags / flag) % 2 == 0 then flags = flags + flag end
        end
        Spring.SetUnitWeaponState(id, 1, {avoidFlags = flags})
        return original
    end

    local function restoreWeapon(guard)
        if Spring.ValidUnitID(guard.id) and not Spring.GetUnitIsDead(guard.id) then
            Spring.SetUnitWeaponState(guard.id, 1, {avoidFlags = guard.originalAvoidFlags})
        end
    end

    local function ownedAlive(id)
        return id and Spring.ValidUnitID(id) and not Spring.GetUnitIsDead(id)
            and Spring.GetUnitTeam(id) == gaia
    end

    function api.Register(id, exitIndex)
        if id and exitIndex then refugees[id] = exitIndex end
    end
    function api.IsBorderGuarded()
        for _,guard in pairs(guards) do
            if ownedAlive(guard.id) then return true end
        end
        return false
    end
    function api.IsGuard(id)
        if not id then return false end
        for _,guard in pairs(guards) do if guard.id==id and ownedAlive(id) then return true end end
        return false
    end

    function api.UnitDestroyed(id)
        refugees[id] = nil
        for index = 1, 4 do
            if guards[index] and guards[index].id == id then guards[index] = nil end
        end
    end

    local function release(index)
        local guard = guards[index]
        guards[index] = nil
        if guard then restoreWeapon(guard) end
        if guard and ownedAlive(guard.id) then
            Spring.SetUnitTarget(guard.id, nil)
            Spring.DestroyUnit(guard.id, false, true)
        end
    end

    function api.StandDown()
        for index = 1, 4 do release(index) end
        refugees = {}
    end

    local function station(index, ex, ez)
        -- Search inland beside the exit, outside the refugees' 150-elmo
        -- arrival radius. Never spawn a ground guard in water or an obstacle.
        local margin = guardProfile.clearance
        for depth = guardProfile.inland, guardProfile.inland + 192, 96 do
            for side = -1, 1 do
                local x, z = ex, ez
                if index <= 2 then
                    x = ex + (index == 1 and depth or -depth)
                    z = ez + side * margin
                else
                    x = ex + side * margin
                    z = ez + (index == 3 and depth or -depth)
                end
                x = math.max(margin, math.min(Game.mapSizeX - margin, x))
                z = math.max(margin, math.min(Game.mapSizeZ - margin, z))
                local y = Spring.GetGroundHeight(x, z)
                if y >= 0 and Spring.TestMoveOrder(guardDefID, x, y, z, 0, 0, 0, true, true, false) then
                    return x, y, z
                end
            end
        end
    end

    local function targetAtExit(index, guard, ex, ez)
        local gx, _, gz = Spring.GetUnitPosition(guard.id)
        if not gx then return end
        local best, bestDistance = nil, range * range
        for id, refugeeExit in pairs(refugees) do
            if refugeeExit == index and not Spring.GetUnitIsCloaked(id)
                and not (isProtected and isProtected(id)) then
                local los = Spring.GetUnitLosState(id, ally)
                if los and los.los then
                    local x, _, z = Spring.GetUnitPosition(id)
                    if x and (x-ex)^2 + (z-ez)^2 <= range * range then
                        local distance = (x-gx)^2 + (z-gz)^2
                        if distance < bestDistance or (distance == bestDistance and (not best or id < best)) then
                            best, bestDistance = id, distance
                        end
                    end
                end
            end
        end
        return best
    end

    function api.Step(peacetime, streamExit)
        if peacetime then api.StandDown(); return end
        local active = {[streamExit] = true}
        for id, index in pairs(refugees) do
            if ownedAlive(id) then active[index] = true else refugees[id] = nil end
        end
        for index = 1, 4 do
            if not active[index] then
                release(index)
            else
                local ex, ez = getExit(index)
                local guard = guards[index]
                if guard and not ownedAlive(guard.id) then
                    restoreWeapon(guard)
                    guards[index], guard = nil, nil
                end
                if not guard or guard.ex ~= ex or guard.ez ~= ez then
                    local x, y, z = station(index, ex, ez)
                    if guard then Spring.SetUnitTarget(guard.id, nil) end
                    if x then
                        if not guard then
                            local id = Spring.CreateUnit(guardProfile.unitName, x, y, z, 0, gaia)
                            if id then
                                guard = {id = id, originalAvoidFlags = prepareWeapon(id)}
                                guards[index] = guard
                                Spring.SetUnitAlwaysVisible(id, true)
                            end
                        end
                        if guard then
                            guard.x, guard.y, guard.z, guard.ex, guard.ez = x, y, z, ex, ez
                            Spring.GiveOrderToUnit(guard.id, CMD.MOVE, {x, y, z}, {})
                        end
                    else
                        -- Retry on the next update if the exit has no usable shore.
                        if guard then Spring.GiveOrderToUnit(guard.id, CMD.STOP, {}, {}) end
                    end
                end
                if guard then
                    -- Do not chase refugees into the city or acquire other Gaia
                    -- traffic automatically. Explicit targets still fire on hold-fire.
                    Spring.GiveOrderToUnit(guard.id, CMD.MOVE_STATE, {0}, {})
                    Spring.GiveOrderToUnit(guard.id, CMD.FIRE_STATE, {0}, {})
                    local x, _, z = Spring.GetUnitPosition(guard.id)
                    if x and (x-guard.x)^2 + (z-guard.z)^2 <= guardProfile.arrivalRadius^2
                        and guard.ex == ex and guard.ez == ez then
                        local target = targetAtExit(index, guard, ex, ez)
                        if target then Spring.SetUnitTarget(guard.id, target, false, true)
                        else Spring.SetUnitTarget(guard.id, nil) end
                    else
                        Spring.SetUnitTarget(guard.id, nil)
                        if guard.ex == ex and guard.ez == ez then
                            Spring.GiveOrderToUnit(guard.id, CMD.MOVE, {guard.x, guard.y, guard.z}, {})
                        end
                    end
                end
            end
        end
    end

    return api
end

return M
