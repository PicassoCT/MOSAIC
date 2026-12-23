local settings = VFS.Include('luarules/configs/truck_shove.lua')
local locator = VFS.Include('scripts/lib_truck_close_defense.lua')

local spGetUnitStates = Spring.GetUnitStates
local function getFireState(id)
    -- Older engines can still return a table when scalar results are requested.
    local state = spGetUnitStates(id, false)
    if type(state) == "table" then return state.firestate end
    return state
end

return function(id, defID)
    local mount = locator.hide(id, Spring, Hide)
    if mount == nil then return nil end -- Compatible with older model exports.
    local def = UnitDefs[defID]
    local model = (def.modelname or ''):lower():match('([^/\\]+)%.%w+$')
    local radius = settings.modelRadius[model] or settings.defaultRadius
    local fps = Game.gameSpeed or 30
    local reloadFrames = math.ceil(settings.reloadTimeMs * fps / 1000)
    local targetReloadFrames = math.ceil(settings.targetReloadTimeMs * fps / 1000)
    local gaia = Spring.GetGaiaTeamID()
    local driving, session, armToken = false, 0, 0
    local warming, armed, travel = false, false, 0
    local nextShot, targetReady = 0, {}
    local lastForwardFrame, lastForwardTeam = -math.huge, nil
    local contactFrames = math.ceil(settings.contactGraceMs * fps / 1000)

    local function alive(target)
        return Spring.ValidUnitID(target) and not Spring.GetUnitIsDead(target)
    end

    local function disarm()
        armToken = armToken + 1
        warming, armed, travel = false, false, 0
    end

    local function warmUp(token)
        Sleep(settings.armTimeMs)
        if driving and token == armToken and alive(id) then
            armed = true
        end
    end

    local function eligible(target, team, frame)
        if target == id or not alive(target) or (targetReady[target] or 0) > frame
            or Spring.GetUnitTransporter(target) then
            return false
        end
        -- The deployed engine predates GetUnitIsBeingBuilt. GetUnitHealth's
        -- fifth result exposes build progress on both old and current engines.
        local _, _, _, _, buildProgress = Spring.GetUnitHealth(target)
        if not buildProgress or buildProgress < 1 then return false end
        local targetDef = UnitDefs[Spring.GetUnitDefID(target)]
        if not targetDef or targetDef.isImmobile or targetDef.canFly then return false end
        local targetTeam = Spring.GetUnitTeam(target)
        if targetTeam == nil or Spring.AreTeamsAllied(team, targetTeam) then return false end
        if targetTeam == gaia or Spring.GetUnitNeutral(target) then
            local params = targetDef.customParams or {}
            return settings.hitNeutralCivilians and params.baseclass == 'Civilian'
        end
        return true
    end

    local function pulse(frame, team, x, z, fx, fz)
        if frame < nextShot then return end
        local px, py, pz = Spring.GetUnitPiecePosDir(id, mount)
        if not px then return end
        for target, ready in pairs(targetReady) do
            if frame >= ready then targetReady[target] = nil end
        end
        -- The engine's sphere query tests midPos, not the body. A tall enemy
        -- can touch the bumper while its midpoint lies above the entire sphere.
        -- Keep the same small horizontal reach, then check vertical body overlap.
        local targets = Spring.GetUnitsInCylinder(px, pz, radius) or {}
        table.sort(targets)
        local hit = false
        local mass, topSpeed
        for _, target in ipairs(targets) do
            if eligible(target, team, frame) then
                local tx, ty, tz = Spring.GetUnitPosition(target)
                local height = Spring.GetUnitHeight(target) or 0
                local vertical = ty and math.max(ty-py, py-(ty+height), 0)
                if tx and (tx-px)^2+(tz-pz)^2+vertical^2 <= radius^2 then
                    if not mass then
                        -- Read live cargo weight and speed only for a real hit,
                        -- once per pulse. Do not retain them across pulses.
                        local moveData = Spring.GetUnitMoveTypeData(id)
                        topSpeed = (moveData and moveData.maxSpeed) or def.speed or 0
                        mass = Spring.GetUnitRulesParam(id, 'vehicle_total_mass')
                            or Spring.GetUnitMass(id) or def.mass
                        if not mass or mass <= 0 or topSpeed <= 0 then return end
                    end
                    local dx, dz = tx - x, tz - z
                    local length = math.sqrt(dx * dx + dz * dz)
                    if length > 0.001 then dx, dz = dx / length, dz / length
                    else dx, dz = fx, fz end
                    local targetMass = Spring.GetUnitMass(target) or UnitDefs[Spring.GetUnitDefID(target)].mass
                    local shove = settings.ImpulseSpeed(mass, topSpeed, targetMass or 100)
                    Spring.AddUnitImpulse(target, dx * shove, math.min(0.25, shove * 0.08), dz * shove)
                    targetReady[target] = frame + targetReloadFrames
                    hit = true
                end
            end
        end
        if hit then
            nextShot = frame + reloadFrames
            local vx, vy, vz = Spring.GetUnitVelocity(id)
            -- Lose a little speed immediately, then recover through the normal
            -- acceleration model. No temporary max-speed override to restore.
            if vx then Spring.SetUnitVelocity(id, vx * settings.retainedSpeed, vy, vz * settings.retainedSpeed) end
        end
    end

    local function run(token)
        local oldX, _, oldZ = Spring.GetUnitPosition(id)
        local oldTeam = Spring.GetUnitTeam(id)
        while driving and session == token and alive(id) do
            local x, _, z = Spring.GetUnitPosition(id)
            local vx, _, vz = Spring.GetUnitVelocity(id)
            local fx, _, fz = Spring.GetUnitDirection(id)
            if not x or not vx or not fx then disarm(); return end
            local facingLength = math.sqrt(fx * fx + fz * fz)
            if facingLength > 0 then fx, fz = fx / facingLength, fz / facingLength end
            local team = Spring.GetUnitTeam(id)
            if team ~= oldTeam then disarm(); oldTeam = team end
            local distance = (x - oldX) * fx + (z - oldZ) * fz
            oldX, oldZ = x, z
            local fireState = getFireState(id)
            local forwardSpeed = vx * fx + vz * fz
            local permitted = not (GG and GG.EyeForAnEye and GG.EyeForAnEye.IsRestricted(id))
                and not Spring.GetUnitIsStunned(id) and not Spring.GetUnitTransporter(id)
                and fireState ~= 0
            local frame = Spring.GetGameFrame()
            local moving = permitted and forwardSpeed > settings.minimumForwardSpeed and distance > 0
            if not moving then
                -- Contact itself can zero velocity before this sample. Consume
                -- one already-armed impact, then disarm: no stationary damage loop.
                if permitted and armed and travel >= settings.minimumTravel
                    and forwardSpeed >= 0 and distance >= 0
                    and frame-lastForwardFrame <= contactFrames then
                    pulse(frame, team, x, z, fx, fz)
                end
                disarm()
            else
                lastForwardFrame, lastForwardTeam = frame, team
                travel = travel + distance
                if not warming then
                    warming = true
                    StartThread(warmUp, armToken)
                end
                if armed and travel >= settings.minimumTravel and frame >= nextShot then
                    pulse(frame, team, x, z, fx, fz)
                end
            end
            Sleep(settings.sampleTimeMs)
        end
    end

    return {
        Start = function()
            if driving then return end
            driving = true
            session = session + 1
            disarm()
            StartThread(run, session)
        end,
        Stop = function()
            -- StopMoving may be delivered by the collision before the sampler.
            if driving and armed and travel >= settings.minimumTravel and alive(id)
                and Spring.GetUnitTeam(id) == lastForwardTeam
                and Spring.GetGameFrame()-lastForwardFrame <= contactFrames
                and not Spring.GetUnitIsStunned(id) and not Spring.GetUnitTransporter(id)
                and not (GG and GG.EyeForAnEye and GG.EyeForAnEye.IsRestricted(id)) then
                local fireState = getFireState(id)
                local x, _, z = Spring.GetUnitPosition(id)
                local fx, _, fz = Spring.GetUnitDirection(id)
                local vx, _, vz = Spring.GetUnitVelocity(id)
                if x and fx and vx and vx*fx+vz*fz >= 0 and fireState ~= 0 then
                    pulse(Spring.GetGameFrame(), Spring.GetUnitTeam(id), x, z, fx, fz)
                end
            end
            driving = false
            session = session + 1
            disarm()
        end,
    }
end
