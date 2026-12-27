function gadget:GetInfo()
    return {name = "Eye for an Eye", desc = "Public warhead standoff, withdrawal and delayed retaliation",
        author = "MOSAIC", license = "GPL3", layer = 10, enabled = true}
end
if not gadgetHandler:IsSyncedCode() then
    local masked = {}
    local function mask(_, id, hidden)
        if not Spring.ValidUnitID(id) then masked[id] = nil; return end
        if hidden == 1 then
            if not masked[id] then
                masked[id] = {Spring.GetUnitNoDraw(id), Spring.GetUnitNoMinimap(id), Spring.GetUnitNoSelect(id)}
            end
            Spring.SetUnitNoDraw(id, true)
            Spring.SetUnitNoMinimap(id, true)
            Spring.SetUnitNoSelect(id, true)
        elseif masked[id] then
            Spring.SetUnitNoDraw(id, masked[id][1])
            Spring.SetUnitNoMinimap(id, masked[id][2])
            Spring.SetUnitNoSelect(id, masked[id][3])
            masked[id] = nil
        end
    end
    function gadget:Initialize()
        gadgetHandler:AddSyncAction("standoff_reserve", mask)
        for _, id in ipairs(Spring.GetAllUnits()) do
            if Spring.GetUnitRulesParam(id, "standoff_parked") == 1 then mask(nil,id,1) end
        end
    end
    function gadget:Shutdown()
        gadgetHandler:RemoveSyncAction("standoff_reserve")
        for id in pairs(masked) do mask(nil,id,0) end
    end
    function gadget:UnitDestroyed(id) masked[id] = nil end
    return
end

VFS.Include("luarules/configs/commandsIDs.lua")
local policy = VFS.Include("luarules/configs/eye_for_an_eye.lua")
local INSTALL = CMD_INSTALL_STANDOFF
local public = {public = true}
local gaia = Spring.GetGaiaTeamID()
local max, min = math.max, math.min
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitTransporter = Spring.GetUnitTransporter
local spGetUnitIsTransporting = Spring.GetUnitIsTransporting
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local spGetGameFrame = Spring.GetGameFrame
local spGetGroundHeight = Spring.GetGroundHeight
local spSetUnitWeaponState = Spring.SetUnitWeaponState
local spGiveOrderToUnit = Spring.GiveOrderToUnit
local spGetUnitHealth = Spring.GetUnitHealth
local spGetUnitSensorRadius = Spring.GetUnitSensorRadius
local spSetUnitSensorRadius = Spring.SetUnitSensorRadius
local spSetGameRulesParam = Spring.SetGameRulesParam
local move = Spring.MoveCtrl
local sensors = {"los", "airLos", "radar", "sonar", "seismic", "radarJammer", "sonarJammer"}
local function ids(names)
    local result = {}
    for name in pairs(names) do
        if UnitDefNames[name] then result[UnitDefNames[name].id] = true end
    end
    return result
end
local payloads, hosts = ids(policy.payloads), ids(policy.hosts)
local military, carriedWeapons = ids(policy.mobileMilitary), ids(policy.carriedWeapons)
local exceptions = ids(policy.defensiveExceptions)
for defID in pairs(exceptions) do military[defID] = nil end
local investigator = UnitDefNames.operativeinvestigator.id
local propagator = UnitDefNames.operativepropagator.id
local godrod = WeaponDefNames.godrod.id
-- GG survives a LuaRules gadget reload. Keep live identities and immutable
-- provenance, including the original site after its factory is destroyed.
GG.EyeForAnEyeState = GG.EyeForAnEyeState or {origins = {}, withdrawn = {}, strikes = {}, serial = 0}
local state = GG.EyeForAnEyeState
local internalOrder = false
local function alive(id)
    return id and Spring.ValidUnitID(id) and not Spring.GetUnitIsDead(id)
end
local function sortedKeys(t)
    local keys = {}; for id in pairs(t) do keys[#keys + 1] = id end
    table.sort(keys); return keys
end
local function faction(team)
    if not team or team == gaia then return end
    local _, _, dead, _, side = Spring.GetTeamInfo(team, false)
    if dead then return end
    if side and side ~= "" then return side:lower() end
    if #(Spring.GetTeamUnitsByDefs(team, investigator) or {}) > 0 then return "protagon" end
    if #(Spring.GetTeamUnitsByDefs(team, propagator) or {}) > 0 then return "antagon" end
end
local function blockedProduction(defID, team)
    return state.active ~= nil and military[defID] == true and faction(team) == "protagon"
end
local function restricted(id)
    if state.withdrawn[id] then return true end
    if not state.active or not alive(id) then return false end
    if blockedProduction(spGetUnitDefID(id), spGetUnitTeam(id)) then return true end
    local parent = spGetUnitTransporter(id)
    return parent and (state.withdrawn[parent] ~= nil
        or blockedProduction(spGetUnitDefID(parent), spGetUnitTeam(parent))) or false
end
local function order(id, cmd, params)
    internalOrder = true
    spGiveOrderToUnit(id, cmd, params or {}, {})
    internalOrder = false
end
local function announce(kind)
    state.serial = state.serial + 1
    spSetGameRulesParam("standoff_announcement", kind, public)
    spSetGameRulesParam("standoff_announcement_serial", state.serial, public)
    -- Ambient city broadcasts yield their next slot to this urgent PSA.
    GG.CityPSAUntil = spGetGameFrame() + 20 * 30
end
local function rememberOrigin(id, builder)
    if state.origins[id] then return end
    local parent = builder or (GG.PayloadParents or {})[id]
    local x, y, z = spGetUnitPosition(alive(parent) and parent or id)
    if not x then return end
    state.origins[id] = {x = x, y = y, z = z, building = parent}
    if parent then
        GG.PayloadParents = GG.PayloadParents or {}
        GG.PayloadParents[id] = parent
    end
end
local function suppress(id, frame)
    local def = UnitDefs[spGetUnitDefID(id)]
    if not def then return end
    for slot = 1, #(def.weapons or {}) do
        spSetUnitWeaponState(id, slot, {reloadState = frame + 90, salvoLeft = 0})
    end
end
local function edgePoint(id)
    local x, _, z = spGetUnitPosition(id)
    local defID = spGetUnitDefID(id)
    local def = UnitDefs[defID]
    local candidates = {}
    local exits = GG.CivilianEscapePointTable or {.5, .5, .5, .5}
    local function add(px, pz)
        px, pz = max(64, min(Game.mapSizeX - 64, px)), max(64, min(Game.mapSizeZ - 64, pz))
        local y = spGetGroundHeight(px, pz)
        if def.canFly or Spring.TestMoveOrder(defID, px, y, pz, 0, 0, 0, true, true, false) then
            candidates[#candidates + 1] = {x = px, y = y, z = pz, distance = (x-px)^2+(z-pz)^2}
        end
    end
    add(64, (exits[1] or .5)*Game.mapSizeZ)
    add(Game.mapSizeX-64, (exits[2] or .5)*Game.mapSizeZ)
    add((exits[3] or .5)*Game.mapSizeX, 64)
    add((exits[4] or .5)*Game.mapSizeX, Game.mapSizeZ-64)
    if #candidates == 0 then
        for i = 1, 15 do
            add(64, Game.mapSizeZ*i/16); add(Game.mapSizeX-64, Game.mapSizeZ*i/16)
            add(Game.mapSizeX*i/16, 64); add(Game.mapSizeX*i/16, Game.mapSizeZ-64)
        end
    end
    table.sort(candidates, function(a,b)
        if a.distance ~= b.distance then return a.distance < b.distance end
        if a.x ~= b.x then return a.x < b.x end
        return a.z < b.z
    end)
    -- An isolated terrain pocket still evacuates after the announced grace
    -- period; its original reachable location is retained for safe re-entry.
    return candidates[1] or {x = x, y = spGetGroundHeight(x,z), z = z}
end
local function withdraw(id, parent)
    if state.withdrawn[id] or not alive(id) then return end
    -- Released Icarus bodies are spent projectile-effect owners, not reserves.
    if spGetUnitRulesParam(id, "icarus_released") == 1 then return end
    local x, y, z = spGetUnitPosition(id)
    local frame = spGetGameFrame()
    local states = Spring.GetUnitStates(id) or {}
    local record = {parent = parent, x = x, y = y, z = z, team = spGetUnitTeam(id),
        firestate = states.firestate or 0, reload = {}, sensors = {}, moveControlled = move.IsEnabled(id),
        deadline = frame + policy.evacuationFrames}
    for slot = 1, #(UnitDefs[spGetUnitDefID(id)].weapons or {}) do
        record.reload[slot] = max(0, (Spring.GetUnitWeaponState(id, slot, "reloadState") or frame) - frame)
    end
    state.withdrawn[id] = record
    spSetUnitRulesParam(id, "standoff_withdrawing", 1, public)
    order(id, CMD.STOP)
    order(id, CMD.FIRE_STATE, {0})
    suppress(id, frame)
    if not parent then
        local transporter = spGetUnitTransporter(id)
        if transporter then Spring.UnitDetach(id) end
        record.exit = edgePoint(id)
        order(id, CMD.MOVE, {record.exit.x, record.exit.y, record.exit.z})
    end
end
local function collectCargo(id)
    for _, child in ipairs(spGetUnitIsTransporting(id) or {}) do
        local defID = spGetUnitDefID(child)
        if carriedWeapons[defID] or military[defID] then
            withdraw(child, id)
        else
            -- Covert operatives and civilians stay in the city, not in reserve.
            Spring.UnitDetach(child)
        end
    end
end
local function park(id, record)
    if record.parked then return end
    record.parked = true
    if record.parent and state.withdrawn[record.parent] then
        record.exit = state.withdrawn[record.parent].exit
    end
    record.blocking = {Spring.GetUnitBlocking(id)}
    for _, sensor in ipairs(sensors) do
        record.sensors[sensor] = spGetUnitSensorRadius(id, sensor) or 0
        spSetUnitSensorRadius(id, sensor, 0)
    end
    Spring.SetUnitBlocking(id, false, false, false, false, false, false, false)
    if not record.parent then
        order(id, CMD.STOP)
        move.Enable(id)
        move.SetVelocity(id, 0, 0, 0)
        move.SetPosition(id, record.exit.x, -10000, record.exit.z)
    end
    spSetUnitRulesParam(id, "standoff_parked", 1, public)
    SendToUnsynced("standoff_reserve", id, 1)
end
local function returnPosition(id, record)
    local defID = spGetUnitDefID(id)
    local exit = record.exit
    for ring = 0, 8 do
        for step = 0, max(0, ring*8-1) do
            local angle = step*math.pi*2/max(1, ring*8)
            local x = max(64, min(Game.mapSizeX-64, exit.x + math.cos(angle)*ring*policy.returnSpacing))
            local z = max(64, min(Game.mapSizeZ-64, exit.z + math.sin(angle)*ring*policy.returnSpacing))
            local y = spGetGroundHeight(x,z)
            if UnitDefs[defID].canFly or Spring.TestMoveOrder(defID,x,y,z,0,0,0,true,true,false) then
                return x, y + (UnitDefs[defID].canFly and
                    max(100, record.y-spGetGroundHeight(record.x,record.z)) or 0), z
            end
        end
    end
    return record.x, record.y, record.z
end
local function restore(id, record)
    state.withdrawn[id] = nil
    if not alive(id) then return end
    if record.parked then
        if record.parent and not spGetUnitTransporter(id) then
            -- A transport can die while its released cargo survives. Bring that
            -- cargo back itself instead of leaving it below the reserve point.
            record.parent = nil
            record.exit = record.exit or {x=record.x,y=record.y,z=record.z}
            move.Enable(id)
        end
        if not record.parent then
            local x,y,z = returnPosition(id, record)
            move.SetPosition(id,x,y,z)
            if not record.moveControlled then move.Disable(id) end
        end
        for sensor, radius in pairs(record.sensors) do spSetUnitSensorRadius(id,sensor,radius) end
        Spring.SetUnitBlocking(id, unpack(record.blocking))
    end
    spSetUnitRulesParam(id, "standoff_parked", 0, public)
    SendToUnsynced("standoff_reserve", id, 0)
    spSetUnitRulesParam(id, "standoff_withdrawing", 0, public)
    order(id, CMD.STOP)
    order(id, CMD.FIRE_STATE, {record.firestate})
    for slot, remaining in ipairs(record.reload) do
        spSetUnitWeaponState(id, slot, {reloadState = spGetGameFrame() + remaining})
    end
end
local function finish(defused)
    local active = state.active
    if not active then return end
    state.active = nil -- release production before returning units
    spSetGameRulesParam("standoff_active", 0, public)
    for _, id in ipairs(sortedKeys(state.withdrawn)) do restore(id, state.withdrawn[id]) end
    if alive(active.warhead) then
        spSetUnitRulesParam(active.warhead, "standoff_mounted", 0, public)
        move.Disable(active.warhead)
        Spring.SetUnitPosition(active.warhead, active.x, active.z)
        Spring.SetUnitBlocking(active.warhead, unpack(active.blocking))
    end
    if alive(active.host) then spSetUnitRulesParam(active.host, "standoff_host", 0, public) end
    announce(defused and 2 or 3)
end
local function defused(id, defuser)
    local active = state.active
    if not active or active.warhead ~= id or not alive(defuser)
        or faction(spGetUnitTeam(defuser)) ~= "protagon" then return false end
    local origin = state.origins[id]
    local deadline = spGetGameFrame() + policy.retaliationFrames
    state.strikes = {
        {x = active.x, y = active.y, z = active.z, building = active.host, deadline = deadline},
        {x = origin.x, y = origin.y, z = origin.z, building = origin.building, deadline = deadline},
    }
    spSetGameRulesParam("standoff_strike_frame", deadline, public)
    for index, strike in ipairs(state.strikes) do
        spSetGameRulesParam("standoff_strike_"..index.."_x", strike.x, public)
        spSetGameRulesParam("standoff_strike_"..index.."_z", strike.z, public)
    end
    finish(true)
    return true
end
local function payloadFor(id)
    if payloads[spGetUnitDefID(id)] then return id end
    for _, child in ipairs(spGetUnitIsTransporting(id) or {}) do
        if payloads[spGetUnitDefID(child)] then return child end
    end
end
local function validInstallation(id, host)
    if state.active or #state.strikes > 0 or not alive(id) or not alive(host)
        or not hosts[spGetUnitDefID(host)] or faction(spGetUnitTeam(id)) ~= "antagon" then return end
    local team, hostTeam = spGetUnitTeam(id), spGetUnitTeam(host)
    if hostTeam ~= gaia and not Spring.AreTeamsAllied(team, hostTeam) then return end
    local payload = payloadFor(id)
    if not payload or spGetUnitTeam(payload) ~= team
        or (GG.WarHeadState or {})[payload] ~= "dormant" then return end
    local _, _, _, _, built = spGetUnitHealth(payload)
    local _, _, _, _, hostBuilt = spGetUnitHealth(host)
    if (built or 0) < 1 or (hostBuilt or 0) < 1 then return end
    return payload
end
local function install(payload, host)
    rememberOrigin(payload)
    local x,y,z = spGetUnitPosition(host)
    state.active = {warhead = payload, host = host, team = spGetUnitTeam(payload),
        hostTeam = spGetUnitTeam(host), x = x, y = y, z = z,
        blocking = {Spring.GetUnitBlocking(payload)}}
    if spGetUnitTransporter(payload) then Spring.UnitDetach(payload) end
    move.Enable(payload)
    -- Engine model height is independent of the objectives' deliberately tall
    -- collision volumes. Do not mount on their 9,000-elmo collision box.
    local dimensions = Spring.GetUnitDefDimensions(spGetUnitDefID(host))
    move.SetPosition(payload, x, y + (dimensions and dimensions.maxy or Spring.GetUnitHeight(host)) + 12, z)
    Spring.SetUnitBlocking(payload, false, false, false)
    Spring.SetUnitAlwaysVisible(payload, true)
    Spring.SetUnitAlwaysVisible(host, true)
    Spring.SetUnitCloak(host, false)
    if spGetUnitDefID(host) == UnitDefNames.nimrod.id and GG.RevealNimrodOnFire then
        GG.RevealNimrodOnFire(host)
    end
    spSetUnitRulesParam(payload, "standoff_mounted", 1, public)
    spSetUnitRulesParam(host, "standoff_host", 1, public)
    spSetGameRulesParam("standoff_active", 1, public)
    spSetGameRulesParam("standoff_warhead", payload, public)
    spSetGameRulesParam("standoff_host", host, public)
    announce(1)
    for _, id in ipairs(Spring.GetAllUnits()) do
        local _, _, _, _, built = spGetUnitHealth(id)
        if (built or 0) >= 1 and blockedProduction(spGetUnitDefID(id), spGetUnitTeam(id)) then
            local parent = spGetUnitTransporter(id)
            if parent and blockedProduction(spGetUnitDefID(parent), spGetUnitTeam(parent)) then
                withdraw(id, parent)
            else withdraw(id) end
        end
    end
    for _, id in ipairs(sortedKeys(state.withdrawn)) do collectCargo(id) end
end
local function addCommand(id, defID)
    if not payloads[defID] and (UnitDefs[defID].transportCapacity or 0) <= 0 then return end
    if Spring.FindUnitCmdDesc(id, INSTALL) then return end
    Spring.InsertUnitCmdDesc(id, {id = INSTALL, type = CMDTYPE.ICON_UNIT,
        name = "Standoff", action = "installstandoff", cursor = "Load units",
        tooltip = "Install a carried warhead on an allied Nimrod or neutral/allied airport/spaceport. "..
            "Mobile Protagon forces withdraw; fixed and orbital missile defences remain. "..
            "Defusal triggers two strikes after 45 seconds: this host and the original warhead factory."})
end
function gadget:Initialize()
    GG.EyeForAnEye = {Defused = defused, IsRestricted = restricted, BlocksProduction = blockedProduction,
        CanDefuse = function(warhead, operator)
            if not state.active or state.active.warhead ~= warhead then return true end
            return Spring.AreTeamsAllied(spGetUnitTeam(warhead), spGetUnitTeam(operator))
                or faction(spGetUnitTeam(operator)) == "protagon"
        end}
    Script.SetWatchWeapon(godrod, true)
    for _, id in ipairs(Spring.GetAllUnits()) do
        local defID = spGetUnitDefID(id)
        addCommand(id, defID)
        if payloads[defID] then rememberOrigin(id) end
    end
end
function gadget:UnitCreated(id, defID, team, builder)
    addCommand(id, defID)
    if payloads[defID] then rememberOrigin(id, builder) end
end
function gadget:UnitFinished(id, defID, team)
    if blockedProduction(defID, team) then withdraw(id) end
end
function gadget:AllowCommand(id, defID, team, cmd, params)
    if internalOrder then return true end
    if restricted(id) then return false end
    if cmd == CMD.INSERT then
        cmd = params[2]
        if cmd == INSTALL then return false end -- use the visible target command
    end
    if cmd and cmd < 0 and blockedProduction(-cmd, team) then return false end
    if spGetUnitRulesParam(id, "standoff_mounted") == 1 then return false end
    if cmd == INSTALL then return validInstallation(id, params[1]) ~= nil end
    return true
end
function gadget:CommandFallback(id, defID, team, cmd, params)
    if cmd ~= INSTALL then return false end
    local host = params[1]
    local payload = validInstallation(id, host)
    if not payload then return true, true end
    local x, _, z = spGetUnitPosition(id)
    local hx, hy, hz = spGetUnitPosition(host)
    if (x-hx)^2 + (z-hz)^2 <= policy.installRange^2 then
        install(payload, host)
        return true, true
    end
    if (UnitDefs[defID].speed or 0) <= 0 then return true, true end
    Spring.SetUnitMoveGoal(id, hx, hy, hz, policy.installRange*.8)
    return true, false
end
function gadget:AllowUnitCreation(defID, builder, team)
    return not blockedProduction(defID, team)
end
function gadget:AllowUnitBuildStep(builder, team, id, defID, part)
    return part <= 0 or not blockedProduction(defID, spGetUnitTeam(id))
end
function gadget:AllowUnitTransport(transporter, transporterDefID, transporterTeam, passenger)
    return not restricted(transporter) and not restricted(passenger)
        and spGetUnitRulesParam(passenger, "standoff_mounted") ~= 1
end
function gadget:AllowUnitCloak(id)
    return not state.active or (state.active.host ~= id and state.active.warhead ~= id)
end
function gadget:AllowWeaponTarget(attacker, target, weaponNum, weaponDefID, priority)
    return not restricted(attacker), priority
end
function gadget:UnitPreDamaged(id, defID, team, damage, paralyzer, weapon, projectile, attacker)
    local record = state.withdrawn[id]
    if (record and record.parked) or (attacker and restricted(attacker)) then return 0, 0 end
    return damage, 1
end
function gadget:UnitDestroyed(id)
    if state.active and (id == state.active.host or id == state.active.warhead) then finish(false) end
    state.withdrawn[id] = nil
    state.origins[id] = nil
    if GG.PayloadParents then GG.PayloadParents[id] = nil end
    -- IDs may be reused before retaliation. Keep coordinates, drop dead handles.
    for _, origin in pairs(state.origins) do if origin.building == id then origin.building = nil end end
    for _, strike in ipairs(state.strikes) do if strike.building == id then strike.building = nil end end
end
function gadget:UnitGiven(id, defID, team)
    if state.active and ((id == state.active.warhead and team ~= state.active.team)
        or (id == state.active.host and team ~= state.active.hostTeam)) then finish(false) end
    if state.withdrawn[id] and faction(team) ~= "protagon" then restore(id, state.withdrawn[id]) end
    if blockedProduction(defID, team) then withdraw(id) end
end
local function impact(strike)
    if strike.impacted then return end
    strike.impacted = true
    -- Godrod's ordinary 5,000 damage does not kill a 15,000 HP airport. A
    -- doctrine strike explicitly condemns its participating building as well.
    if alive(strike.building) then
        if GG.StrikeAftermath then GG.StrikeAftermath.Mark(strike.building) end
        Spring.DestroyUnit(strike.building, false, false)
    end
end
function gadget:ProjectileDestroyed(projectile)
    for _, strike in ipairs(state.strikes) do
        if strike.projectile == projectile then impact(strike) end
    end
end
function gadget:GameFrame(frame)
    local active = state.active
    if active and (not alive(active.warhead) or not alive(active.host)
        or faction(active.team) ~= "antagon") then finish(false) end
    if frame % 15 == 0 and state.active then
        for _, id in ipairs(sortedKeys(state.withdrawn)) do
            local record = state.withdrawn[id]
            if alive(id) then
                suppress(id, frame)
                if not record.parent then
                    collectCargo(id)
                    local x, _, z = spGetUnitPosition(id)
                    if not record.parked and ((x-record.exit.x)^2+(z-record.exit.z)^2 < 150^2
                        or frame >= record.deadline) then park(id, record) end
                    if not record.parked and frame % 90 == 0 then
                        order(id, CMD.MOVE, {record.exit.x, record.exit.y, record.exit.z})
                    end
                elseif state.withdrawn[record.parent] and state.withdrawn[record.parent].parked then
                    park(id, record)
                end
            end
        end
    end
    local pending = false
    for _, strike in ipairs(state.strikes) do
        if not strike.projectile and not strike.launched and frame >= strike.deadline then
            strike.launched = true
            strike.projectile = Spring.SpawnProjectile(godrod, {
                pos = {strike.x, spGetGroundHeight(strike.x,strike.z)+2000, strike.z},
                ["end"] = {strike.x, spGetGroundHeight(strike.x,strike.z), strike.z},
                speed = {0,-150,0}, team = gaia, owner = -1, ttl = 120,
                gravity = 0, tracking = 0,
            })
        end
        -- Bounded fallback if the engine removes a projectile without a callback.
        if not strike.impacted and frame >= strike.deadline + 120 then impact(strike) end
        if not strike.impacted then pending = true end
    end
    if #state.strikes > 0 and not pending then
        state.strikes = {}
        spSetGameRulesParam("standoff_strike_frame", 0, public)
    end
end
function gadget:Shutdown()
    GG.EyeForAnEye = nil
end
