function gadget:GetInfo()
    return {
        name = "Objectives",
        desc = "Spawns objectives and rewards holding their current state",
        author = "Pircossa, Mosaic contributors",
        date = "2.2.2009", license = "GPL2.1", layer = 50, enabled = true,
    }
end

if not gadgetHandler:IsSyncedCode() then return end
VFS.Include("scripts/lib_OS.lua")
VFS.Include("scripts/lib_UnitScript.lua")
VFS.Include("scripts/lib_Animation.lua")
VFS.Include("scripts/lib_mosaic.lua")

local Income = VFS.Include("luarules/gadgets/include/objective_income.lua")
local gaiaTeamID = Spring.GetGaiaTeamID()
local objectiveTypes = getObjectiveTypes(UnitDefs)
local config = getGameConfig().objectives
GG.ObjectiveSecurity = GG.ObjectiveSecurity or {}
local security = VFS.Include("luarules/gadgets/include/objective_security.lua").New(
    Spring, Game, UnitDefs, UnitDefNames, CMD, config.security, GG.ObjectiveSecurity)
local server = UnitDefNames.propagandaserver
local serverDef = server and UnitDefs[server.id]
local serverIncome = serverDef and (serverDef.metalMake or serverDef.metalmake) or 0
local sides = {protagon=getAllTeamsOfType("protagon", UnitDefs), antagon=getAllTeamsOfType("antagon", UnitDefs)}
GG.Objectives = GG.Objectives or {}
GG.DeadObjectives = GG.DeadObjectives or {}
GG.ObjectiveRestores = GG.ObjectiveRestores or {}
GG.ObjectiveIncomeClock = GG.ObjectiveIncomeClock or {frame=Spring.GetGameFrame()}
GG.ObjectiveSiteCounter = GG.ObjectiveSiteCounter or 0
for _, group in ipairs({GG.Objectives, GG.DeadObjectives, GG.ObjectiveRestores}) do
    for id, record in pairs(group) do
        record.siteID = record.siteID or id
        record.income = record.income or {pressure=0, accrued=0}
        GG.ObjectiveSiteCounter = math.max(GG.ObjectiveSiteCounter, record.siteID)
    end
end

-- Cache API functions used by callbacks in this scope.
local mathAbs = math.abs
local mathMin = math.min
local mathRad = math.rad
local mathRandom = math.random
local spCreateUnit = Spring.CreateUnit
local spDestroyUnit = Spring.DestroyUnit
local spGetGameFrame = Spring.GetGameFrame
local spGetGroundHeight = Spring.GetGroundHeight
local spGetUnitBuildFacing = Spring.GetUnitBuildFacing
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitHealth = Spring.GetUnitHealth
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitTooltip = Spring.GetUnitTooltip
local spSetUnitAlwaysVisible = Spring.SetUnitAlwaysVisible
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local spSetUnitTooltip = Spring.SetUnitTooltip
local tableSort = table.sort

local function getSites()
    local sites, ids, records = {}, {}, {}
    for _, group in ipairs({GG.Objectives, GG.DeadObjectives}) do
        for id, record in pairs(group) do
            sites[record.siteID] = record
        end
    end
    for _, record in ipairs(GG.ObjectiveRestores) do
        -- Creation calls UnitCreated synchronously, before the pending entry
        -- is removed. Count the new unit and pending restore as one site.
        if not sites[record.siteID] then sites[record.siteID] = record end
    end
    for id in pairs(sites) do ids[#ids+1] = id end
    tableSort(ids)
    for _, id in ipairs(ids) do records[#records+1] = sites[id] end
    return records
end

local income = Income.New(Spring, Game, config.income, serverIncome, sides,
    function(amount, team, id)
        -- The bank replaces its queue after processing: always use the live API.
        GG.Bank:TransferToTeam(amount, team, id, {r=0, g=0, b=255})
    end, getSites, GG.ObjectiveIncomeClock)
local initializing, restoring = false, nil
local restoration = VFS.Include('luarules/gadgets/include/objective_restoration.lua').New(
    Spring, UnitDefs, config.restoration, sides, function(id)
        local record=GG.DeadObjectives[id]
        if record then
            record.restorationComplete=true
            spDestroyUnit(id,false,true)
        end
    end)

local function describe(record, dead)
    local defender = record.boolProProtagon and "Protagon" or "Antagon"
    local attacker = record.boolProProtagon and "Antagon" or "Protagon"
    local def = UnitDefs[record.defID]
    local name = def.humanName or def.name
    -- Unit scripts run first and can supply a generated title. A destroyed
    -- site's marker has its own tooltip, so always use the original name there.
    local title = not dead and spGetUnitTooltip(record.uid)
    if title and title ~= "" and title ~= name and title ~= name .. " - " .. (def.tooltip or "") then
        name = title:gsub("%s+$", "") .. "\n"
    else
        name = name .. " "
    end
    local label=name .. (dead and "<Destroyed objective> " or "<Objective> ")
        .. defender .. " must defend / " .. attacker .. (dead and " must bring units to rebuild" or " must destroy")
    if dead then
        local cfg=config.restoration
        label=label.."; "..cfg.metalCost.." metal total, "..cfg.metalPerUnitSecond
            .." metal per nearby unit per second, within "..cfg.radius.." elmos. Pauses without funds."
        record.restorationLabel=label
        spSetUnitRulesParam(record.uid,"objective_restore_radius",cfg.radius,{public=true})
        spSetUnitRulesParam(record.uid,"objective_restore_remaining",math.max(0,cfg.metalCost-(record.restorationPaid or 0)),{public=true})
    end
    spSetUnitTooltip(record.uid,label)
    -- Public semantic state for AI/UI; this is already disclosed by the tooltip.
    spSetUnitRulesParam(record.uid, "objective_protagon", record.boolProProtagon and 1 or 0, {public=true})
    spSetUnitRulesParam(record.uid, "objective_destroyed", dead and 1 or 0, {public=true})
    spSetUnitAlwaysVisible(record.uid, true)
end

local function newRecord(id, defID, x, y, z, pro, facing, siteID)
    if not siteID then
        GG.ObjectiveSiteCounter = GG.ObjectiveSiteCounter + 1
        siteID = GG.ObjectiveSiteCounter
    end
    local record = {uid=id, siteID=siteID, defID=defID, x=x, y=y, z=z, boolProProtagon=pro, facing=facing or 0}
    income.Register(record, spGetGameFrame())
    return record
end

local function defaultInit()
    local centerX, centerZ = Game.mapSizeX / 2, Game.mapSizeZ / 2
    local oz = mathMin(Game.mapSizeX, Game.mapSizeZ) - mathRandom(500, 1000)
    local angle = mathRandom(7, 20) * randSign()
    for i = 1, 2 do
        local rx, rz = Rotate(0, oz - centerZ, mathRad(i * 180 + 90 + angle))
        rx, rz = rx + centerX, rz + centerZ
        local height = spGetGroundHeight(rx, rz)
        local medium = height > 5 and "land" or "water"
        local candidates = {}
        for id, kind in pairs(objectiveTypes) do
            if kind == medium then candidates[id] = id end
        end
        if next(candidates) then
            local _, defID = randDict(candidates)
            spCreateUnit(defID, rx, height, rz, 1, gaiaTeamID)
        end
    end
    initializing = false
end

function gadget:Initialize()
    -- Preserve tracked states on LuaRules reload instead of spawning duplicates.
    initializing = not (next(GG.Objectives) or next(GG.DeadObjectives) or next(GG.ObjectiveRestores))
    for _,record in pairs(GG.DeadObjectives) do describe(record,true) end
end

function gadget:UnitCreated(id, defID, teamID)
    defID = defID or spGetUnitDefID(id)
    teamID = teamID or spGetUnitTeam(id)
    if not objectiveTypes[defID] or teamID ~= gaiaTeamID then return end
    local x, y, z = spGetUnitPosition(id)
    local pro = count(GG.Objectives) % 2 == 0
    local facing = spGetUnitBuildFacing(id)
    local siteID
    if restoring and restoring.defID == defID and mathAbs(x-restoring.x)<1 and mathAbs(z-restoring.z)<1 then
        pro, facing = restoring.boolProProtagon, restoring.facing
        siteID = restoring.siteID
    end
    local record = newRecord(id, defID, x, y, z, pro, facing, siteID)
    GG.Objectives[id] = record
    describe(record, false)
end

function gadget:UnitDamaged(id, defID, teamID, damage, paralyzer, weaponID, projectileID, attackerID, attackerDefID, attackerTeam)
    local record = GG.Objectives[id]
    if not record then return end
    if not attackerTeam and attackerID then attackerTeam = spGetUnitTeam(attackerID) end
    local _, maxHealth = spGetUnitHealth(id)
    income.Damage(record, spGetGameFrame(), damage, maxHealth, attackerTeam, paralyzer)
    if GG.Objectives[id] then
        security.Damage(record, spGetGameFrame(), damage, attackerID, attackerTeam,
            income.Rate)
    end
end

function gadget:UnitDestroyed(id, defID, teamID)
    security.Remove(id)
    local live, dead = GG.Objectives[id], GG.DeadObjectives[id]
    local record = live or dead
    if not record then return end
    security.SiteDestroyed(record)
    -- Settle only time actually held. A flip just before a tick earns no
    -- full-interval windfall; newly captured states inherit no pressure.
    income.Pay(record, spGetGameFrame())
    GG.Objectives[id], GG.DeadObjectives[id] = nil, nil
    if live then
        local marker = spCreateUnit("destroyedobjectiveicon", record.x, record.y, record.z, 0, gaiaTeamID)
        if marker then
            local nextRecord = newRecord(marker, record.defID, record.x, record.y, record.z, not record.boolProProtagon, record.facing, record.siteID)
            GG.DeadObjectives[marker] = nextRecord
            describe(nextRecord, true)
        else
            -- Retry failed marker creation instead of losing the objective.
            GG.ObjectiveRestores[#GG.ObjectiveRestores+1] = {marker=true, defID=record.defID, x=record.x, y=record.y,
                z=record.z, facing=record.facing, boolProProtagon=not record.boolProProtagon, siteID=record.siteID}
        end
    elseif dead and record.restorationComplete then
        GG.ObjectiveRestores[#GG.ObjectiveRestores+1] = {defID=record.defID, x=record.x, y=record.y,
            z=record.z, facing=record.facing, boolProProtagon=not record.boolProProtagon, siteID=record.siteID}
    elseif dead then
        -- Scripted removal or collateral destruction cannot restore it for free.
        GG.ObjectiveRestores[#GG.ObjectiveRestores+1]={marker=true,defID=record.defID,x=record.x,y=record.y,z=record.z,
            facing=record.facing,boolProProtagon=record.boolProProtagon,siteID=record.siteID,restorationPaid=record.restorationPaid}
    end
end

function gadget:UnitPreDamaged(id,defID,teamID,damage)
    if GG.DeadObjectives[id] then return 0,0 end
    return damage,1
end

function gadget:UnitTaken(id)
    security.Remove(id)
end

function gadget:AllowWeaponTarget(id, target, weaponNum, weaponDefID, priority)
    if GG.DeadObjectives[target] then return false,priority end
    return security.AllowWeaponTarget(id, target), priority
end

local function restorePending()
    local remaining = {}
    for _, record in ipairs(GG.ObjectiveRestores) do
        restoring = record
        local id = spCreateUnit(record.marker and "destroyedobjectiveicon" or record.defID,
            record.x, record.y, record.z, record.facing or 0, gaiaTeamID)
        restoring = nil
        if not id then
            remaining[#remaining+1] = record
        elseif record.marker then
            local marker = newRecord(id, record.defID, record.x, record.y, record.z, record.boolProProtagon, record.facing, record.siteID)
            marker.restorationPaid=record.restorationPaid
            GG.DeadObjectives[id] = marker
            describe(marker, true)
        end
    end
    GG.ObjectiveRestores = remaining
end

local function payAll(records, frame)
    local ids = {}
    for id in pairs(records) do ids[#ids+1] = id end
    tableSort(ids)
    for _, id in ipairs(ids) do
        if doesUnitExistAlive(id) then
            local record = records[id]
            income.Pay(record, frame)
            spSetUnitRulesParam(id, "objective_income", income.Rate(record, frame), {public=true})
        end
    end
end

function gadget:GameFrame(frame)
    if frame % 15 == 0 then security.Update(frame, GG.Objectives) end
    if initializing then
        if getManualObjectiveSpawnMapNames(Game.mapName) then
            detectMapControlledPlacementComplete()
            initializing = not GG.MapCompletedBuildingPlacement
        else
            defaultInit()
        end
        if initializing then return end
    end
    if frame % (Game.gameSpeed or 30) == 0 then
        restoration.Update(GG.DeadObjectives)
        restorePending()
    end
    if frame % config.payoutIntervalFrames == 0 then
        payAll(GG.Objectives, frame)
        payAll(GG.DeadObjectives, frame)
    end
end
