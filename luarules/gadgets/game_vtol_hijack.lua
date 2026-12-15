function gadget:GetInfo()
    return {name = "ECM flight control", desc = "Trade one ECM for permanent control of a neutral civilian air taxi",
        author = "MOSAIC", license = "GPL3", layer = 0, enabled = true}
end
if not gadgetHandler:IsSyncedCode() then
    -- Do not change groups or interrupt a player who has selected something else.
    local function takeControl(_, source, plane, team)
        if Spring.GetSpectatingState() or team ~= Spring.GetMyTeamID() then return end
        local selected = Spring.GetSelectedUnits()
        if #selected == 1 and selected[1] == source and Spring.GetUnitTeam(plane) == team then
            Spring.SelectUnitArray({plane})
        end
    end
    function gadget:Initialize() gadgetHandler:AddSyncAction("ecmFlightControl", takeControl) end
    function gadget:Shutdown() gadgetHandler:RemoveSyncAction("ecmFlightControl") end
    return
end

VFS.Include("scripts/lib_UnitScript.lua")
VFS.Include("scripts/lib_mosaic.lua")
VFS.Include("luarules/configs/commandsIDs.lua")
local cfg = VFS.Include("luarules/configs/electronic_warfare.lua")
local MANUAL, IMPACT = CMD.MANUALFIRE or CMD.DGUN, CMD_VTOL_IMPACT
local hackSlot = 2
local gaia = Spring.GetGaiaTeamID()
local ecmDef = UnitDefNames.icon_emc.id
local civilian = getCivilianVTOLTypes(UnitDefs)
local houses = getCivilianHouseTypeTable(UnitDefs)
local ready = {name = "Hack VTOL", type = CMDTYPE.ICON_UNIT_OR_MAP,
    tooltip = "Manual Fire on a visible civilian air taxi within " .. cfg.hijackRadius ..
        " elmos or the ground beneath it. Hold range and sight for " .. cfg.lockSeconds ..
        "s. Success consumes the ECM and gives you permanent control."}
local inLos = {inlos = true}
local lockFrames = cfg.lockSeconds * Game.gameSpeed
local step = cfg.impactSpeed / Game.gameSpeed
-- An ECM only exists in locks until it fails or is spent. The aircraft's
-- permanent ownership and any active dive are independent of that unit ID.
local locks, flights, dives = {}, {}, {}
local completedLocks = {}
local move = Spring.MoveCtrl
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitNeutral = Spring.GetUnitNeutral
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetUnitWeaponTarget = Spring.GetUnitWeaponTarget
local spSetUnitWeaponState = Spring.SetUnitWeaponState
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitAllyTeam = Spring.GetUnitAllyTeam
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitLosState = Spring.GetUnitLosState
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitIsStunned = Spring.GetUnitIsStunned
local spGetUnitIsTransporting = Spring.GetUnitIsTransporting
local spGetUnitTransporter = Spring.GetUnitTransporter
local spGetUnitSelfDTime = Spring.GetUnitSelfDTime
local spGetGroundHeight = Spring.GetGroundHeight
local spSetUnitNeutral = Spring.SetUnitNeutral
local spSetUnitNoSelect = Spring.SetUnitNoSelect
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local spGetGameFrame = Spring.GetGameFrame
local spAreTeamsAllied = Spring.AreTeamsAllied
local spFindUnitCmdDesc = Spring.FindUnitCmdDesc
local spEditUnitCmdDesc = Spring.EditUnitCmdDesc
local spInsertUnitCmdDesc = Spring.InsertUnitCmdDesc
local spDestroyUnit = Spring.DestroyUnit
local spTransferUnit = Spring.TransferUnit
local spValidUnitID = Spring.ValidUnitID
local spSpawnCEG = Spring.SpawnCEG
local mathSqrt, mathAtan2, mathMax = math.sqrt, math.atan2, math.max

local function alive(id)
    return type(id) == "number" and id >= 0 and id % 1 == 0 and spValidUnitID(id) and not spGetUnitIsDead(id)
end

local function visible(id, target)
    local los = spGetUnitLosState(target, spGetUnitAllyTeam(id))
    return los and los.los
end

local function button(id, state)
    local index = spFindUnitCmdDesc(id, MANUAL)
    if index then
        -- The order menu hides disabled buttons. Use a status tile while busy.
        state.type = state.type or CMDTYPE.ICON
        spEditUnitCmdDesc(id, index, state)
    end
end

function gadget:UnitCreated(id, def)
    if def ~= ecmDef then return end
    -- Only edit the native Manual Fire command. Keep its action and keybinding.
    button(id, ready)
end

local function eligible(id, plane)
    if not alive(plane) or flights[plane] then return false end
    if not civilian[spGetUnitDefID(plane)] or spGetUnitTeam(plane) ~= gaia
        or not spGetUnitNeutral(plane) then return false end
    local x, _, z = spGetUnitPosition(id)
    local tx, _, tz = spGetUnitPosition(plane)
    if not x or not tx or (x-tx)^2 + (z-tz)^2 > cfg.hijackRadius^2 then return false end
    if not visible(id, plane) or spGetUnitIsStunned(plane) or spGetUnitTransporter(plane)
        or move.GetTag(plane) or spGetUnitRulesParam(plane, "aircraft_crash_deadline")
        or (spGetUnitSelfDTime(plane) or 0) > 0 then return false end
    local passengers = spGetUnitIsTransporting(plane)
    return not passengers or #passengers == 0
end

-- Ground clicks can pick a taxi near the cursor. An explicit unit click
-- never substitutes a different aircraft.
local function pick(id, p)
    if #p == 1 then
        if eligible(id, p[1]) then return p[1] end
    elseif #p == 3 then
        local x, _, z = spGetUnitPosition(id)
        if not x or (x-p[1])^2 + (z-p[3])^2 > cfg.hijackRadius^2 then return end
        local best, distance = nil, 80^2
        for _, plane in ipairs(Spring.GetUnitsInCylinder(p[1], p[3], 80)) do
            if civilian[spGetUnitDefID(plane)] and eligible(id, plane) then
                local x, _, z = spGetUnitPosition(plane)
                local d = (x-p[1])^2 + (z-p[3])^2
                if d < distance or (d == distance and (not best or plane < best)) then
                    best, distance = plane, d
                end
            end
        end
        return best
    end
end

local function groundTarget(s, id)
    if not alive(id) then return false end
    local def = spGetUnitDefID(id)
    local d = UnitDefs[def]
    local category = d.modCategories or {}
    if d.canFly or category.orbit or category.abstract or category.notarget
        or (d.customParams or {}).baseclass == "Abstract" then return false end
    local team = spGetUnitTeam(id)
    if team == gaia then
        if not houses[def] then return false end
    elseif spAreTeamsAllied(s.team, team) then return false end
    return not spGetUnitTransporter(id) and visible(s.plane, id)
end

local function canTarget(id, params)
    if locks[id] or spGetUnitIsStunned(id) or spGetUnitTeam(id) == gaia then return end
    return pick(id, params)
end

-- Orders can sit in a queue. Only the native weapon firing starts a lock,
-- and its user target must still match the active Manual Fire order.
local function shot(id, fired)
    if spGetUnitDefID(id) ~= ecmDef then return false end
    local cmd, _, _, a, b, c = spGetUnitCurrentCommand(id)
    if cmd ~= MANUAL then return false end
    local kind, user, target = spGetUnitWeaponTarget(id, hackSlot)
    if not user then return false end
    if kind == 1 then
        if b or target ~= a then return false end
    elseif kind == 2 then
        if not c or target[1] ~= a or target[3] ~= c then return false end
    else
        return false
    end
    local plane = canTarget(id, {a, b, c})
    if not plane then return false end
    if fired then
        locks[id] = {plane = plane, team = spGetUnitTeam(id),
            lock = spGetGameFrame() + lockFrames}
        button(id, {name = "Locking", tooltip = "Stay within range and sight. Stop cancels."})
    end
    return true
end

local function attachControls(plane, team)
    flights[plane] = {plane = plane, team = team}
    if not spFindUnitCmdDesc(plane, IMPACT) then
        spInsertUnitCmdDesc(plane, {id = IMPACT, type = CMDTYPE.ICON_UNIT, name = "Impact",
            action = "vtolimpact", cursor = "Attack", tooltip = "Fly into a visible enemy ground unit or house for " ..
            cfg.impactDamage .. " damage. Consumes this flight. Move or stop to break off."})
    end
end

function gadget:Initialize()
    gadgetHandler:RegisterCMDID(IMPACT)
    GG.ECMVtol = {CanTarget = canTarget, Shot = shot}
    for _, team in ipairs(Spring.GetTeamList()) do
        for _, id in ipairs(Spring.GetTeamUnitsByDefs(team, ecmDef) or {}) do
            self:UnitCreated(id, ecmDef)
        end
        -- Restore the controls of captured aircraft after a LuaRules reload.
        if team ~= gaia then
            for def in pairs(civilian) do
                for _, plane in ipairs(Spring.GetTeamUnitsByDefs(team, def) or {}) do
                    if spGetUnitRulesParam(plane, "vtol_hijacked") == 1
                        and not spGetUnitRulesParam(plane, "aircraft_crash_deadline") then
                        attachControls(plane, team)
                    end
                end
            end
        end
    end
end

local function cancelLock(id)
    locks[id] = nil
    spSetUnitWeaponState(id, hackSlot, {reloadState = spGetGameFrame()})
    button(id, ready)
end

function gadget:AllowCommand(id, def, team, cmd, p)
    if def == ecmDef then
        if cmd == MANUAL then return canTarget(id, p) ~= nil end
        if cmd == CMD.INSERT and p[2] == MANUAL then return false end
        if cmd == CMD.STOP and locks[id] then cancelLock(id) end
    end
    local s = flights[id]
    if not s then return cmd ~= IMPACT end
    if spGetUnitRulesParam(id, "aircraft_crash_deadline") then return false end
    if cmd == IMPACT or cmd == CMD.ATTACK then
        if #p == 1 and groundTarget(s, p[1]) then
            s.target = p[1]
            dives[id] = s
        end
        return false
    end
    if cmd ~= CMD.MOVE and cmd ~= CMD.STOP then return false end
    s.target = nil
    return true
end

function gadget:AllowUnitTransfer(id)
    return not flights[id]
end

function gadget:AllowUnitBuildStep(builder, team, id, def, part)
    return not flights[id] or part >= 0
end

local function acquire(id, s)
    local plane = s.plane
    -- ChangeTeam can fail (e.g. at the unit limit). A rejected transfer
    -- costs nothing. Commit ownership before spending the winning ECM.
    spTransferUnit(plane, s.team, false)
    if spGetUnitTeam(plane) ~= s.team then return false end
    locks[id] = nil
    spSetUnitRulesParam(plane, "vtol_hijacked", 1, inLos)
    -- Keep the taxi's normal citywide visibility so opponents can follow it.
    spSetUnitNeutral(plane, false)
    spSetUnitNoSelect(plane, false)
    attachControls(plane, s.team)
    local x,y,z = spGetUnitPosition(plane)
    spSpawnCEG("orangematrix", x,y,z, 0,1,0)
    -- Selection must follow the taxi before the source is removed.
    SendToUnsynced("ecmFlightControl", id, plane, s.team)
    spDestroyUnit(id, false, true)
    return true
end

local function stopDive(s)
    if s.diving and move.GetTag(s.plane) == IMPACT then move.Disable(s.plane) end
    s.target, s.diving, dives[s.plane] = nil, nil, nil
end

local function guide(s)
    local plane, target = s.plane, s.target
    if not target or spGetUnitRulesParam(plane, "aircraft_crash_deadline")
        or not groundTarget(s, target) or spGetUnitIsStunned(plane) then
        stopDive(s)
        return
    end
    if not s.diving then
        if move.GetTag(plane) then return end
        move.Enable(plane)
        move.SetTag(plane, IMPACT)
        move.SetVelocity(plane, 0, 0, 0)
        s.diving = true
    end
    if move.GetTag(plane) ~= IMPACT then
        stopDive(s)
        return
    end
    local x,y,z = spGetUnitPosition(plane)
    local tx,ty,tz = spGetUnitPosition(target)
    local dx, dy, dz = tx-x, ty-y, tz-z
    local horizontal = mathSqrt(dx*dx + dz*dz)
    local distance = mathSqrt(horizontal*horizontal + dy*dy)
    if distance <= step + 6 then
        spSpawnCEG("bigbulletimpact", tx,ty,tz, 0,1,0)
        Spring.AddUnitDamage(target, cfg.impactDamage, 0, plane)
        spDestroyUnit(plane, false, true)
        return
    end
    local factor = step / distance
    local nx, ny, nz = x+dx*factor, y+dy*factor, z+dz*factor
    move.SetRotation(plane, mathAtan2(dy, horizontal), mathAtan2(-dx, dz), 0)
    move.SetPosition(plane, nx, mathMax(ny, spGetGroundHeight(nx,nz)+2), nz)
end

function gadget:UnitDestroyed(id)
    locks[id], flights[id], dives[id] = nil, nil, nil
    -- Unit IDs can be recycled before the next update.
    for source, s in pairs(locks) do
        if s.plane == id then cancelLock(source) end
    end
    for _, s in pairs(dives) do
        if s.target == id then s.target = nil end
    end
end

function gadget:GameFrame(frame)
    -- Idle captured aircraft use normal movement and need no per-frame work.
    if next(dives) then
        for _, s in pairs(dives) do guide(s) end
    end
    if not next(locks) then return end
    local count = 0
    for id, s in pairs(locks) do
        if spGetUnitTeam(id) ~= s.team or not eligible(id, s.plane) then
            cancelLock(id)
        elseif spGetUnitIsStunned(id) then
            s.lock = frame + lockFrames
        elseif frame >= s.lock then
            count = count + 1
            completedLocks[count] = id
        end
    end
    -- Only the first successful transfer on a contested aircraft spends an ECM.
    if count > 1 then table.sort(completedLocks) end
    for i = 1, count do
        local id = completedLocks[i]
        completedLocks[i] = nil
        local s = locks[id]
        if s and (flights[s.plane] or not acquire(id, s)) then cancelLock(id) end
    end
end

function gadget:Shutdown()
    for _, s in pairs(dives) do stopDive(s) end
    for plane in pairs(flights) do
        local index = spFindUnitCmdDesc(plane, IMPACT)
        if index then Spring.RemoveUnitCmdDesc(plane, index) end
    end
    for id in pairs(locks) do cancelLock(id) end
    for _, team in ipairs(Spring.GetTeamList()) do
        for _, id in ipairs(Spring.GetTeamUnitsByDefs(team, ecmDef) or {}) do
            button(id, {name = "ManualFire", type = CMDTYPE.ICON_MAP,
                tooltip = "Manual Fire with the selected weapon."})
        end
    end
    GG.ECMVtol = nil
end
