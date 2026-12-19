-- Tactical decisions use the strategy's LOS-filtered contacts. The synced
-- tool still validates range, disguise, ownership and cooldown on execution.
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetUnitIsCloaked = Spring.GetUnitIsCloaked
local spGetUnitTransporter = Spring.GetUnitTransporter
local spGetUnitLosState = Spring.GetUnitLosState
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitDefID = Spring.GetUnitDefID
local spAreTeamsAllied = Spring.AreTeamsAllied
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitCommands = Spring.GetUnitCommands
local sqrt, min, abs = math.sqrt, math.min, math.abs
local escapeTurns = {0,1,-1}

return function(policy,team,ally,gaia,distance,position)
    local M = {}
    local machines, operatives = policy.machines, policy.operatives
    local candidates, exposed, claimed
    local range = policy.range

    function M.Begin()
        candidates, exposed, claimed = {}, {}, {}
    end

    function M.Disabled(id)
        return spGetUnitRulesParam(id,policy.deathParam) ~= nil
    end

    function M.Observe(t)
        if machines[t.def.id] then
            candidates[#candidates+1] = t
        elseif operatives[t.def.id] and not spGetUnitTransporter(t.id) then
            exposed[#exposed+1] = t
        end
    end

    -- Reserve a machine across strategy ticks while another operative
    -- walks up to it. Reading the queue also handles cancelled approaches.
    function M.Approach(id)
        local queue = spGetUnitCommands(id,1)
        local head = type(queue)=="table" and queue[1]
        if head and head.id==policy.command and head.params and head.params[1] then
            return head.params[1]
        end
    end

    function M.Claim(target)
        claimed[target] = true
    end

    function M.Sabotage(id,p,frame,send,risk,inRangeOnly)
        if #candidates==0 or not spGetUnitIsCloaked(id)
            or (spGetUnitRulesParam(id,policy.readyParam) or 0)>frame
            or spGetUnitRulesParam(id,"raid_active")==1
            or (spGetUnitRulesParam(id,"human_shield_hostage") or 0)>0 then return false end
        local best,score
        for _,t in ipairs(candidates) do
            local cost = t.def.metalCost or 0
            local turret = t.def.name:find("^ground_turret_")
            local walker = t.def.name:find("^ground_walker_")
            local armed = #(t.def.weapons or {})>0
            local dy = t.pos.y-p.y
            local d = distance(p,t.pos)+dy*dy
            -- Do not chase aircraft or spend a long reload on a scout.
            if not claimed[t.id] and (turret or walker or armed or cost>=500)
                and t.def.name~="air_copter_scoutlett" and dy*dy<range*range
                and d<=((inRangeOnly or t.def.canFly) and range or 2*range)^2 and not spGetUnitTransporter(t.id)
                and (d<=range*range or risk(t.pos,range*2)<=3) then
                local value = (min(cost,3000)+(turret and 900 or walker and 700 or 350))
                    / (1+d/(range*range))
                if not score or value>score or (value==score and t.id<best.id) then
                    best,score = t,value
                end
            end
        end
        if best and send(id,policy.command,{best.id},"covert sabotage",true) then
            M.Claim(best.id)
            return true
        end
    end

    -- Back mobile hardware out of reach, without reading an enemy's
    -- private reload state. Leave assigned escorts and static guns in place.
    function M.Evade(id,def,p,move)
        if not machines[def.id] or (def.metalCost or 0)<500 then return false end
        local nearest,d = nil,(range+64)^2
        for _,op in ipairs(exposed) do
            local separation = distance(p,op.pos)
            if separation<d and abs(p.y-op.pos.y)<range then nearest,d=op.pos,separation end
        end
        if not nearest then return false end
        local dx,dz = 1,0
        if d>0 then dx,dz=(p.x-nearest.x)/sqrt(d),(p.z-nearest.z)/sqrt(d) end
        for _,turn in ipairs(escapeTurns) do
            local x = nearest.x+(dx-turn*dz)*(range+140)
            local z = nearest.z+(dz+turn*dx)*(range+140)
            if x>=16 and x<=Game.mapSizeX-16 and z>=16 and z<=Game.mapSizeZ-16 then
                local destination = {x=x,z=z}
                local clear = true
                for _,op in ipairs(exposed) do
                    if distance(destination,op.pos)<(range+64)^2 then clear=false;break end
                end
                if clear and move(id,destination,"defend outside zapper range") then return true end
            end
        end
        return false
    end

    function M.VisibleEnemy(t)
        local los = spGetUnitLosState(t.id,ally)
        if not (los==true or (type(los)=="table" and los.los)) then return false end
        local other = spGetUnitTeam(t.id)
        return other and other~=gaia and not spAreTeamsAllied(team,other)
            and spGetUnitDefID(t.id)==t.def.id and not spGetUnitIsDead(t.id)
            and not spGetUnitIsCloaked(t.id)
    end

    -- A contact notification is only a wakeup. Ignore its coordinates and
    -- recheck known machines against this team's current vision.
    function M.Breaches()
        local hits
        for _,t in ipairs(candidates) do
            if not t.disabled and M.VisibleEnemy(t) and M.Disabled(t.id) then
                local p = position(t.id)
                if p then
                    t.disabled = true
                    hits = hits or {}
                    hits[t.id] = p
                end
            end
        end
        return hits
    end

    return M
end
