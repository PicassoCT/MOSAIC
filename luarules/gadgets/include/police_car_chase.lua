-- One city-wide roll per eligible calendar day. Traffic keeps its own route,
-- turn decisions and junction queues. Only the pursuing car gets move orders.
local Calendar = VFS.Include("scripts/lib_city_calendar.lua")
local M = {}
local random, sqrt, floor, sort, abs = math.random, math.sqrt, math.floor, table.sort, math.abs
local spGetUnitTeam, spGetUnitVelocity = Spring.GetUnitTeam, Spring.GetUnitVelocity
local spGetUnitTransporter, spGetUnitIsTransporting = Spring.GetUnitTransporter, Spring.GetUnitIsTransporting
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetGroundHeight, spTestMoveOrder = Spring.GetGroundHeight, Spring.TestMoveOrder
local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
local spCreateUnit, spGiveOrderToUnit = Spring.CreateUnit, Spring.GiveOrderToUnit
local spSetGroundMoveTypeData = Spring.MoveCtrl.SetGroundMoveTypeData
local spSetGameRulesParam, spGetGameRulesParam = Spring.SetGameRulesParam, Spring.GetGameRulesParam
local private = {private=true}

function M.New(config, officers, position, move)
    local cfg, dayLength = config.police.carChase, config.game.dayLengthFrames
    local gaia, police = Spring.GetGaiaTeamID(), UnitDefNames.policetruck
    local cars = {}
    for name in pairs(cfg.carNames) do
        local def = UnitDefNames[name]
        if def then cars[def.id] = true end
    end

    local rolledDay = spGetGameRulesParam("police_chase_day") or 0
    local due = spGetGameRulesParam("police_chase_due") or 0
    local nextCheck, active = 0, nil
    local api = {}

    local function available(id, record)
        if not record or record.retryFrame or record.stranded or
            (GG.DisguiseCivilianFor and GG.DisguiseCivilianFor[id]) or
            (GG.AerosolAffectedCivilians and GG.AerosolAffectedCivilians[id]) or
            (GG.CityParade and GG.CityParade:OwnsUnit(id)) or
            (GG.CivilianGatherings and GG.CivilianGatherings:OwnsUnit(id)) then return false end
        if spGetUnitTeam(id) ~= gaia or spGetUnitTransporter(id) then return false end
        local cargo = spGetUnitIsTransporting(id)
        return not cargo or not cargo[1]
    end

    local function startBehind(id, record, frame)
        if GG.CivilianVehicles and GG.CivilianVehicles.HasPoliceSpeed(id) then return end
        if not available(id, record) or (GG.UnitArrivedAtTarget and GG.UnitArrivedAtTarget[id]) then return end
        local activity = spGetUnitRulesParam(id, "traffic_activity")
        if activity and activity ~= "driving" then return end
        if (spGetUnitRulesParam(id, "vehicle_speed_factor") or 1) ~= 1 then return end
        local vx, _, vz = spGetUnitVelocity(id)
        if not vx or vx*vx + vz*vz < 1 then return end
        local target = position(id)
        if not target then return end
        local scale = cfg.leadDistance / sqrt(vx*vx + vz*vz)
        local x, z = target.x - vx*scale, target.z - vz*scale
        if x < 48 or z < 48 or x > Game.mapSizeX-48 or z > Game.mapSizeZ-48 then return end
        local y = spGetGroundHeight(x,z)
        if y < 0 or not spTestMoveOrder(police.id,x,y,z) or #(spGetUnitsInCylinder(x,z,70) or {}) > 0 then return end

        -- Unit script creation can run synchronously inside CreateUnit.
        local facing = vz >= 0 and 0 or 2
        if abs(vx) > abs(vz) then facing = vx >= 0 and 1 or 3 end
        GG.PoliceChaseSpawn = true
        local car = spCreateUnit("policetruck",x,y,z,facing,gaia)
        GG.PoliceChaseSpawn = nil
        if not car then return end
        local state = officers[car]
        state.chase = true
        GG.PoliceChaseCar, GG.PoliceInPursuit[car] = car, id
        spGiveOrderToUnit(car,CMD.FIRE_STATE,{0},{})
        spGiveOrderToUnit(car,CMD.MOVE_STATE,{0},{})
        spSetGroundMoveTypeData(car,{maxSpeed=police.speed*cfg.policeSpeedFactor})
        local boosted = GG.CivilianVehicles and GG.CivilianVehicles.SetPoliceSpeed(id,record,cfg.civilianSpeedFactor)
        active = {car=car, id=id, record=record, boosted=boosted, lastMove=frame, expires=frame+cfg.durationFrames, goal=target}
        move(car,target)
        return true
    end

    local function tryStart(frame)
        if GG.GlobalGameState ~= config.game.states.normal or not GG.CivilianTable then return end
        local count = 0
        for _,state in pairs(officers) do
            if not state.patrol then count = count + 1 end
        end
        if count >= config.police.population.maxOfficers then return end

        local candidates = {}
        for id,record in pairs(GG.CivilianTable) do
            if cars[record.defID] then candidates[#candidates+1] = id end
        end
        if #candidates == 0 then return end
        sort(candidates)
        local first = random(#candidates)
        for i=0,#candidates-1 do
            local id = candidates[(first-1+i) % #candidates + 1]
            if startBehind(id, GG.CivilianTable[id], frame) then return true end
        end
    end

    local function finish(destroyed)
        local car, id = active.car, active.id
        if active.boosted and id ~= destroyed and GG.CivilianVehicles then
            GG.CivilianVehicles.SetPoliceSpeed(id,active.record,nil)
        end
        GG.PoliceInPursuit[car], GG.PoliceChaseCar = nil, nil
        active = nil
        if officers[car] then officers[car].chase = nil end
        if car ~= destroyed and position(car) and spGetUnitTeam(car) == gaia then
            spSetGroundMoveTypeData(car,{maxSpeed=police.speed})
            spGiveOrderToUnit(car,CMD.FIRE_STATE,{2},{})
            spGiveOrderToUnit(car,CMD.MOVE_STATE,{2},{})
            if not GG.PoliceBribes[car] then spGiveOrderToUnit(car,CMD.STOP,{},{}) end
        end
    end

    local function follow(frame)
        local car, id = active.car, active.id
        if frame >= active.expires or GG.GlobalGameState ~= config.game.states.normal or
            not officers[car] or GG.PoliceBribes[car] or not GG.CivilianTable or
            GG.CivilianTable[id] ~= active.record or not available(id,active.record) then
            return finish()
        end
        local p, target = position(car), position(id)
        if not p or not target then return finish() end
        local gapSq = (target.x-p.x)^2 + (target.z-p.z)^2
        if gapSq > cfg.escapeDistance^2 then return finish() end
        -- Back off behind a braking car. Separate thresholds prevent oscillation.
        if gapSq < 145^2 and not active.trailing then
            active.trailing = true
            spSetGroundMoveTypeData(car,{maxSpeed=police.speed*0.7})
        elseif gapSq > cfg.leadDistance^2 and active.trailing then
            active.trailing = nil
            spSetGroundMoveTypeData(car,{maxSpeed=police.speed*cfg.policeSpeedFactor})
        end
        -- Leave the current path alone for small changes and short traffic stops.
        local goal = active.goal
        if (target.x-goal.x)^2+(target.z-goal.z)^2 >= 48^2 then
            active.goal = target
            active.lastMove = frame
            if gapSq > 90^2 then move(car,target) end
        elseif frame - active.lastMove >= 5*30 then
            finish()
        end
    end

    function api.Update(frame)
        if frame < nextCheck then return end
        if active then
            nextCheck = frame + 30
            return follow(frame)
        end
        local day = Calendar.Clock(frame,dayLength)
        local interval = cfg.intervalDays
        nextCheck = Calendar.AtHour((floor(day/interval)+1)*interval,0,dayLength)
        if day % interval ~= 0 then return end
        if rolledDay ~= day then
            rolledDay = day
            due = 0
            if random(100) <= cfg.chancePercent then
                due = Calendar.AtHour(day,random(1,22),dayLength)
            end
            spSetGameRulesParam("police_chase_day",day,private)
            spSetGameRulesParam("police_chase_due",due,private)
        end
        if due == 0 then return end
        if frame < due then nextCheck = due; return end
        if tryStart(frame) then
            due = 0
            spSetGameRulesParam("police_chase_due",0,private)
            nextCheck = frame + 30
        else
            -- Retry placement only, never the probability roll or on another day.
            nextCheck = frame + cfg.retryFrames
        end
    end

    function api.Removed(id, destroyed)
        if active and (id == active.car or id == active.id) then finish(destroyed and id or nil) end
    end
    function api.Shutdown()
        if active then finish() end
    end
    return api
end
return M
