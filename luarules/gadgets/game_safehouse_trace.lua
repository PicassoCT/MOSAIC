function gadget:GetInfo()
    return {name = "Safehouse lifecycle trace", desc = "Persistent safehouse and upgrade lifecycle diagnostics",
        author = "MOSAIC contributors", license = "GPL3", layer = -10000, enabled = true}
end
if not gadgetHandler:IsSyncedCode() then return false end

VFS.Include("scripts/lib_UnitScript.lua")
VFS.Include("scripts/lib_mosaic.lua")
local trackedDefs = getSafeHouseTypeTable(UnitDefs)
for def in pairs(getAllSafeHouseUpgradeTypeTable(UnitDefs)) do trackedDefs[def] = true end
local launcherDef = UnitDefNames and UnitDefNames.launcher and UnitDefNames.launcher.id
local records, removals = {}, {}
local api = {}

local function name(def)
    return def and UnitDefs[def] and UnitDefs[def].name or "unknown"
end
-- Cache API functions used by callbacks in this scope.
local spEcho = Spring.Echo
local spGetAllUnits = Spring.GetAllUnits
local spGetGameFrame = Spring.GetGameFrame
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitHealth = Spring.GetUnitHealth
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitTooltip = Spring.GetUnitTooltip
local spGetUnitLastAttacker = Spring.GetUnitLastAttacker
local stringFormat = string.format
local tableConcat = table.concat
local tableSort = table.sort

local function refresh(id, def, team)
    def = def or spGetUnitDefID(id)
    local record = records[id]
    if not record and not trackedDefs[def] then return end
    record = record or {id = id, def = def}
    record.team = team or spGetUnitTeam(id) or record.team
    local x,y,z = spGetUnitPosition(id)
    if x then record.x,record.y,record.z = x,y,z end
    local hp,_,_,_,build = spGetUnitHealth(id)
    if hp then record.hp,record.build = hp,build end
    for house, occupant in pairs(GG.houseHasSafeHouseTable or {}) do
        if occupant == id then
            record.host = house
            record.hostName = spGetUnitTooltip(house)
            break
        end
    end
    records[id] = record
    return record
end
local function emit(record, event, details)
    if not record then return end
    local fields = {"[MOSAIC safehouse]", "event="..event,
        "frame="..spGetGameFrame(), "unit="..record.id, "type="..name(record.def),
        "team="..tostring(record.team), "host="..tostring(record.host or "none"),
        "host_name="..stringFormat("%q", record.hostName or "unknown"),
        stringFormat("pos=(%.1f,%.1f,%.1f)", record.x or 0,record.y or 0,record.z or 0),
        "hp="..tostring(record.hp), "build="..tostring(record.build)}
    local keys = {}
    for key in pairs(details or {}) do keys[#keys+1] = key end
    tableSort(keys)
    for _,key in ipairs(keys) do
        fields[#fields+1] = key.."="..stringFormat("%q", tostring(details[key]))
    end
    spEcho(tableConcat(fields, " "))
end
function api.Event(id, event, details)
    if id then emit(refresh(id), event, details) end
end
function api.Removal(id, reason, details)
    local record = id and refresh(id)
    if not record then return end
    local fields = {reason = reason}
    for key,value in pairs(details or {}) do fields[key] = value end
    -- Launch cleanup can destroy the host first, which recursively removes
    -- the launcher. Keep the initiating reason alongside the host event.
    if reason == "host_destroyed" and removals[id] then
        removals[id].host_destroyed = true
        for key,value in pairs(details or {}) do removals[id][key] = value end
    else
        removals[id] = fields
    end
    emit(record, "removal_requested", fields)
end
function api.BeginTransform(id, newDef, newTeam, reason)
    local record = refresh(id)
    if not record then return end
    local context = {record = {}, newDef = newDef, newTeam = newTeam, reason = reason}
    -- Retain the old identity even when the engine recycles its unit ID.
    for key,value in pairs(record) do context.record[key] = value end
    emit(record, "transform_begin", {new_type = name(newDef), new_team = newTeam, reason = reason})
    return context
end
function api.EndTransform(context, newID)
    if not context then return end
    emit(context.record, newID and "transform_complete" or "transform_failed", {
        new_unit = newID or "none", new_type = name(context.newDef),
        new_team = context.newTeam, reason = context.reason})
end

function gadget:Initialize()
    GG.SafehouseTrace = api
    for _,id in ipairs(spGetAllUnits()) do api.Event(id, "existing") end
end
function gadget:UnitCreated(id, def, team, builder)
    if trackedDefs[def] then
        records[id],removals[id] = nil,nil
        emit(refresh(id,def,team), "created", {builder = builder or "none"})
    end
end
function gadget:UnitFinished(id, def, team)
    if trackedDefs[def] then emit(refresh(id,def,team), "finished") end
end
function gadget:UnitCloaked(id, def, team)
    if trackedDefs[def] then emit(refresh(id,def,team), "cloaked") end
end
function gadget:UnitDecloaked(id, def, team)
    if trackedDefs[def] then emit(refresh(id,def,team), "decloaked") end
end
function gadget:UnitTaken(id, def, oldTeam, newTeam)
    if trackedDefs[def] then
        emit(refresh(id,def,oldTeam), "ownership_taken", {old_team = oldTeam, new_team = newTeam})
    end
end
function gadget:UnitGiven(id, def, newTeam, oldTeam)
    if trackedDefs[def] then
        emit(refresh(id,def,newTeam), "ownership_given", {old_team = oldTeam, new_team = newTeam})
    end
end
function gadget:UnitDamaged(id, def, team, damage, paralyzer, weapon, projectile, attacker, attackerDef, attackerTeam)
    if not trackedDefs[def] or damage <= 0 or paralyzer then return end
    local record = refresh(id,def,team)
    record.lastHit = {last_damage_frame = spGetGameFrame(), last_damage = damage,
        last_attacker = attacker or "none", last_attacker_type = name(attackerDef),
        last_attacker_team = attackerTeam or "none", last_weapon = weapon or "none",
        last_projectile = projectile or "none"}
end

-- A reclaim order can be cancelled. Record the builder actually attempting
-- the work, including area reclaim, without attributing later deaths to it.
function gadget:AllowUnitBuildStep(builder, team, id, def, part)
    if def == launcherDef and part < 0 then
        local record = records[id] or refresh(id,def)
        record.reclaimFrame = spGetGameFrame()
        record.reclaimer = builder
        record.reclaimerTeam = team
    end
    return true
end
function gadget:UnitCommand(id, def, team, cmd, params)
    if trackedDefs[def] then
        emit(refresh(id,def,team), "command", {command = cmd, params = tableConcat(params or {}, ",")})
    elseif cmd == CMD.RECLAIM and params and #params == 1 then
        api.Event(params[1], "reclaim_order", {builder = id, builder_team = team})
    end
end
function gadget:UnitDestroyed(id, def, team, attacker, attackerDef, attackerTeam)
    -- This early-layer observer runs before city/dependency cleanup clears the
    -- host link and recursively destroys the occupant.
    local occupant = GG.houseHasSafeHouseTable and GG.houseHasSafeHouseTable[id]
    if occupant then
        api.Removal(occupant, "host_destroyed", {host_attacker = attacker or "none",
            host_attacker_type = name(attackerDef), host_attacker_team = attackerTeam or "none"})
    end
    if trackedDefs[def] or records[id] then
        local record = refresh(id,def,team)
        local fields = {reason = attacker and "combat" or "unattributed_engine_destruction",
            attacker = attacker or "none", attacker_type = name(attackerDef),
            attacker_team = attackerTeam or "none"}
        -- Carry the actual removal context (raider, host attacker, debt, etc.)
        -- into the final line, even when Spring.DestroyUnit supplies no attacker.
        for key,value in pairs(removals[id] or {}) do fields[key] = value end
        -- Factory upgrades retain the safehouse definition until completion.
        local upgrade = _G.upgradeUnits and _G.upgradeUnits[id]
        if upgrade then
            fields.upgrade_target = name(upgrade.def.into)
            fields.upgrade_progress = upgrade.progress
        end
        local frame = spGetGameFrame()
        if record.lastHit then
            for key,value in pairs(record.lastHit) do fields[key] = value end
            local weaponDef = WeaponDefs and WeaponDefs[fields.last_weapon]
            fields.last_weapon_name = weaponDef and weaponDef.name or "unknown"
            fields.last_hit_age_frames = frame - record.lastHit.last_damage_frame
        end
        if def == launcherDef or fields.upgrade_target == "launcher" then
            if not record.lastHit and not attacker and spGetUnitLastAttacker then
                fields.engine_last_attacker = spGetUnitLastAttacker(id) or "none"
            end
            if record.reclaimFrame == frame then
                fields.reclaim_builder = record.reclaimer
                fields.reclaim_team = record.reclaimerTeam
                fields.reclaim_type = name(spGetUnitDefID(record.reclaimer))
            end
            if not attacker and not removals[id] and debug and debug.traceback then
                fields.lua_stack = debug.traceback("", 2):gsub("[%c]+", " ")
            end
        end
        emit(record, "destroyed", fields)
    end
    records[id],removals[id] = nil,nil
end
function gadget:Shutdown()
    if GG.SafehouseTrace == api then GG.SafehouseTrace = nil end
end
