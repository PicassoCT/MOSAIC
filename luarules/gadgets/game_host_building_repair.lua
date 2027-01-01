function gadget:GetInfo()
    return {name="Host building repair", desc="Paid repairs of occupied civilian buildings",
        author="MOSAIC contributors", license="GPL3", layer=2, enabled=true}
end
if not gadgetHandler:IsSyncedCode() then return false end
VFS.Include("luarules/configs/commandsIDs.lua")
local cfg = VFS.Include("luarules/configs/host_building_repair.lua")
local REPAIR = CMD_REPAIR_HOST
local safehouses, operatives, jobs = {}, {}, {}
for id, def in pairs(UnitDefs) do
    safehouses[id] = cfg.safehouseNames[def.name]
    operatives[id] = cfg.operativeNames[def.name]
end
local interval = Game.gameSpeed or 30
local private = {private=true}
local spValidUnitID = Spring.ValidUnitID
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitHealth = Spring.GetUnitHealth
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitRadius = Spring.GetUnitRadius
local spGetUnitIsStunned = Spring.GetUnitIsStunned
local spGetUnitTransporter = Spring.GetUnitTransporter
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetTeamResources = Spring.GetTeamResources
local spUseTeamResource = Spring.UseTeamResource
local spSetUnitHealth = Spring.SetUnitHealth
local spSetUnitMoveGoal = Spring.SetUnitMoveGoal
local spClearUnitGoal = Spring.ClearUnitGoal
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local spFindUnitCmdDesc = Spring.FindUnitCmdDesc
local spInsertUnitCmdDesc = Spring.InsertUnitCmdDesc
local spEditUnitCmdDesc = Spring.EditUnitCmdDesc
local spGetAllUnits = Spring.GetAllUnits
local tableSort, mathMin = table.sort, math.min
local tooltip = "Repair your occupied civilian host: " .. cfg.healthPerSecond ..
    " HP/second, " .. cfg.suppliesPerHealth .. " supply per HP. Pauses without supplies; ends at full health."

local function alive(id)
    return type(id)=="number" and spValidUnitID(id) and not spGetUnitIsDead(id)
end

local function complete(id)
    if not alive(id) then return false end
    local hp, _, _, _, build = spGetUnitHealth(id)
    return hp and hp>0 and build and build>=1
end

local function disabled(id)
    return GG.Counterintelligence and GG.Counterintelligence.IsProductionDisabled(id)
end

-- Resolve only our own occupancy links. Enemy or allied hidden installations
-- must not become repair targets or disclose their presence through this order.
local function resolveHost(target, team)
    local links = GG.houseHasSafeHouseTable or {}
    local occupant = links[target]
    local host = target
    if not occupant then
        for house, resident in pairs(links) do
            if resident==target then host, occupant=house, resident; break end
        end
    end
    if not occupant or not complete(occupant) or spGetUnitTeam(occupant)~=team
        or disabled(occupant) or not complete(host)
        or (GG.CityConstructionSites and GG.CityConstructionSites[host]) then return end
    return host, occupant
end

local function status(id, value)
    spSetUnitRulesParam(id, "host_repair_status", value, private)
end

local function button(id, enabled)
    local index = spFindUnitCmdDesc(id, REPAIR)
    if index then
        spEditUnitCmdDesc(id, index, {params={enabled and "1" or "0", "Repair host: Off", "Repair host: On"}})
    end
end

local function trace(job, event, reason)
    if GG.SafehouseTrace then
        GG.SafehouseTrace.Event(job.occupant, event, {repairer=job.actor, house=job.host,
            restored_hp=job.repaired, supplies_spent=job.spent, reason=reason or "ordered"})
    end
end

local function finish(id, reason)
    local job = jobs[id]
    if not job then return end
    jobs[id] = nil
    trace(job, "host_repair_finished", reason)
    if alive(id) then
        status(id, 0)
        if job.stationary then button(id, false) end
    end
end

local function begin(id, target, team, stationary, tag)
    local host, occupant = resolveHost(target, team)
    if not host or not complete(id) or disabled(id) then return end
    local hp, maximum = spGetUnitHealth(host)
    if hp>=maximum then return end
    local job = {actor=id, target=target, host=host, occupant=occupant, team=team,
        stationary=stationary, tag=tag, repaired=0, spent=0}
    jobs[id] = job
    status(id, 1)
    trace(job, "host_repair_started")
    return job
end

local function inRange(id, host)
    local x,y,z = spGetUnitPosition(id)
    local hx,hy,hz = spGetUnitPosition(host)
    if not x or not hx then return false end
    local range = cfg.operativeRange + (spGetUnitRadius(host) or 0)
    return (x-hx)^2+(y-hy)^2+(z-hz)^2<=range^2, hx,hy,hz,range
end

local function register(id, def)
    if not safehouses[def] and not operatives[def] then return end
    if spFindUnitCmdDesc(id, REPAIR) then
        if safehouses[def] then button(id, false) end
        status(id, 0)
        return
    end
    spInsertUnitCmdDesc(id, {id=REPAIR,
        type=safehouses[def] and CMDTYPE.ICON_MODE or CMDTYPE.ICON_UNIT,
        name="Repair host building", action="repairhost", cursor="Repair",
        params=safehouses[def] and {"0", "Repair host: Off", "Repair host: On"} or {},
        tooltip=tooltip .. (safehouses[def] and " Works alongside production; click again to cancel."
            or " Select your safehouse/upgrade or its host building; approach to repair.")})
    status(id, 0)
end

function gadget:Initialize()
    gadgetHandler:RegisterCMDID(REPAIR)
    local ids = spGetAllUnits()
    tableSort(ids)
    for _,id in ipairs(ids) do register(id, spGetUnitDefID(id)) end
end
function gadget:UnitCreated(id, def) register(id, def) end

function gadget:AllowCommand(id, def, team, cmd, params)
    if cmd==CMD.STOP then finish(id, "stopped"); return true end
    if cmd~=REPAIR then return true end
    if safehouses[def] then
        if not params or #params~=1 or (params[1]~=0 and params[1]~=1) then return false end
        if params[1]==0 then finish(id, "cancelled"); button(id, false)
        elseif not jobs[id] and begin(id, id, team, true) then button(id, true) end
        -- An immediate state action preserves the safehouse's production queue.
        return false
    end
    return operatives[def] and params and #params==1 and not disabled(id)
        and resolveHost(params[1], team)~=nil or false
end

function gadget:CommandFallback(id, def, team, cmd, params, options, tag)
    if cmd~=REPAIR then return false end
    if not operatives[def] or not params or #params~=1 then return true,true end
    local job = jobs[id]
    if job and (job.tag~=tag or job.target~=params[1]) then finish(id, "new_order"); job=nil end
    if not job then job=begin(id, params[1], team, false, tag) end
    if not job then return true,true end
    local host = resolveHost(job.target, team)
    if host~=job.host or disabled(id) then finish(id, "target_lost"); return true,true end
    local hp, maximum = spGetUnitHealth(host)
    if hp>=maximum then finish(id, "complete"); return true,true end
    if spGetUnitIsStunned(id) or spGetUnitTransporter(id) then return true,false end
    local near, x,y,z,range = inRange(id, host)
    if near then spClearUnitGoal(id)
    elseif x then spSetUnitMoveGoal(id, x,y,z,range-8) end
    return true,false
end

function gadget:GameFrame(frame)
    if frame%interval~=0 or next(jobs)==nil then return end
    local ids, repairedHosts = {}, {}
    for id in pairs(jobs) do ids[#ids+1]=id end
    tableSort(ids) -- shared supply pools and one repair allowance per host
    for _,id in ipairs(ids) do
        local job = jobs[id]
        local host, occupant = resolveHost(job.target, job.team)
        local cmd, _, tag = spGetUnitCurrentCommand(id)
        if not complete(id) or spGetUnitTeam(id)~=job.team or disabled(id)
            or host~=job.host or occupant~=job.occupant
            or (not job.stationary and (cmd~=REPAIR or tag~=job.tag)) then
            finish(id, "interrupted")
        else
            local hp, maximum = spGetUnitHealth(host)
            if hp>=maximum then finish(id, "complete")
            elseif spGetUnitIsStunned(id) or spGetUnitTransporter(id) then status(id, 3)
            elseif job.stationary or inRange(id, host) then
                if not repairedHosts[host] then
                    local supplies = spGetTeamResources(job.team, "energy") or 0
                    local amount = mathMin(cfg.healthPerSecond, maximum-hp, supplies/cfg.suppliesPerHealth)
                    local cost = amount*cfg.suppliesPerHealth
                    if amount>0 and spUseTeamResource(job.team, "energy", cost) then
                        spSetUnitHealth(host, {health=hp+amount})
                        repairedHosts[host] = true
                        job.repaired, job.spent = job.repaired+amount, job.spent+cost
                        status(id, 1)
                        if hp+amount>=maximum then finish(id, "complete") end
                    else status(id, 2) end
                end
            end
        end
    end
end

local function invalidate(id, reason)
    local ids = {}
    for actor,job in pairs(jobs) do
        if actor==id or job.host==id or job.occupant==id then ids[#ids+1]=actor end
    end
    tableSort(ids)
    for _,actor in ipairs(ids) do finish(actor, reason) end
end
function gadget:UnitDestroyed(id) invalidate(id, "unit_destroyed") end
function gadget:UnitTaken(id) invalidate(id, "ownership_changed") end
function gadget:UnitGiven(id) invalidate(id, "ownership_changed") end
function gadget:Shutdown()
    local ids = {}
    for id in pairs(jobs) do ids[#ids+1]=id end
    tableSort(ids)
    for _,id in ipairs(ids) do finish(id, "gadget_shutdown") end
end
