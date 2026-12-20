-- $Id: lups_manager.lua 3171 2008-11-06 09:06:29Z det $
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
-- author:  jK
--
-- Copyright (C) 2007,2008.
-- Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
function gadget:GetInfo()
    return {
        name = "Lups Cloak FX",
        desc = "",
        author = "jK",
        date = "008-2014",
        license = "GNU GPL, v2 or later",
        layer = 10,
        enabled = true
    }
end

-- LuaRules receives these events directly, including enemy units. Keep a
-- single unsynced owner for transition, hit and delayed shimmer effects.
if gadgetHandler:IsSyncedCode() then return false end

VFS.Include("scripts/lib_mosaic.lua")
local cloakIconTypes = getCloakIconTypes(UnitDefs)
assert(cloakIconTypes[UnitDefNames.antagonsafehouse.id])

local Lups
local particleIDs = {}

local CloakedHitEffect = {
    class = 'UnitJitter',
    options = {
        life = 50,
        pos = {0, 0, 0},
        enemyHit = true,
        repeatEffect = false
    }
}
local CloakEffect = {
    {class = 'UnitCloaker', options = {life = 50}},
    {class = 'UnitJitter', options = {delay = 24, life = 90}},
    {class = 'Sound', options = {file = "sounds/cloak.wav", volume = 0.9}}
}
local EnemyCloakEffect = {
    {class = 'UnitCloaker', options = {life = 20}},
    {class = 'Sound', options = {file = "sounds/cloak.wav", volume = 0.9}}
}

local DecloakEffect = {
    {class = 'UnitCloaker', options = {inverse = true, life = 50}},
    {class = 'UnitJitter', options = {life = 24}},
    {class = 'Sound', options = {file = "sounds/cloak.wav", volume = 0.9}}
}
local EnemyDecloakEffect = {
    {class = 'UnitCloaker', options = {inverse = true, life = 60}},
    {class = 'Sound', options = {file = "sounds/cloak.wav", volume = 0.9}}
}

-- Cache API functions used by callbacks in this scope.
local spGetAllUnits = Spring.GetAllUnits
local spGetGameFrame = Spring.GetGameFrame
local spGetLocalAllyTeamID = Spring.GetLocalAllyTeamID
local spGetMyPlayerID = Spring.GetMyPlayerID
local spGetSpectatingState = Spring.GetSpectatingState
local spGetUnitAllyTeam = Spring.GetUnitAllyTeam
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitIsCloaked = Spring.GetUnitIsCloaked
local spGetUnitTeam = Spring.GetUnitTeam

local function clearEffects(unitID)
    local ids = particleIDs[unitID]
    if not ids then return end
    for i = 1, #ids do Lups.RemoveParticles(ids[i]) end
    particleIDs[unitID] = nil
end

local function clearAllEffects()
    for unitID in pairs(particleIDs) do clearEffects(unitID) end
end

local function alliedView(allyTeam)
    local _, fullView = spGetSpectatingState()
    return fullView or allyTeam == spGetLocalAllyTeamID()
end

local function applyEffects(unitID, unitDefID, teamID, allyTeam, effects)
    clearEffects(unitID)
    local ids = {}
    for i = 1, #effects do
        local fx = effects[i]
        local options = fx.options
        options.unit = unitID
        options.unitDefID = unitDefID
        options.team = teamID
        options.allyTeam = allyTeam
        local id = Lups.AddParticles(fx.class, options)
        -- One-shot sounds and unsupported classes return -1. Delayed
        -- particles do have a real ID and must be cancelled on decloak.
        if id and id > 0 then ids[#ids + 1] = id end
    end
    if ids[1] then particleIDs[unitID] = ids end
end

local hitEffects = {CloakedHitEffect}
function gadget:UnitDamaged(unitID, unitDefID, teamID)
    if not Lups or cloakIconTypes[unitDefID] or not spGetUnitIsCloaked(unitID) then return end
    local allyTeam = spGetUnitAllyTeam(unitID)
    if not alliedView(allyTeam) then
        applyEffects(unitID, unitDefID, teamID, allyTeam, hitEffects)
    end
end

function gadget:UnitCloaked(unitID, unitDefID, teamID)
    if not Lups or cloakIconTypes[unitDefID] then return end
    local allyTeam = spGetUnitAllyTeam(unitID)
    applyEffects(unitID, unitDefID, teamID, allyTeam,
        alliedView(allyTeam) and CloakEffect or EnemyCloakEffect)
end

function gadget:UnitDecloaked(unitID, unitDefID, teamID)
    if not Lups or cloakIconTypes[unitDefID] then return end
    local allyTeam = spGetUnitAllyTeam(unitID)
    applyEffects(unitID, unitDefID, teamID, allyTeam,
        alliedView(allyTeam) and DecloakEffect or EnemyDecloakEffect)
end

function gadget:UnitGiven(unitID, unitDefID, teamID)
    if Lups and not cloakIconTypes[unitDefID] and spGetUnitIsCloaked(unitID) then
        gadget:UnitCloaked(unitID, unitDefID, teamID)
    end
end

function gadget:UnitDestroyed(unitID)
    clearEffects(unitID)
end

function gadget:PlayerChanged(playerID)
    if playerID == spGetMyPlayerID() then gadgetHandler:UpdateCallIn("Update") end
end

-- Recover already-cloaked units on startup, Lua reload or spectator changes.
function gadget:Update()
    if spGetGameFrame() < 1 or not GG.Lups then return end
    gadgetHandler:RemoveCallIn("Update")
    clearAllEffects()
    Lups = GG.Lups
    local units = spGetAllUnits()
    for i = 1, #units do
        local unitID = units[i]
        if spGetUnitIsCloaked(unitID) then
            local unitDefID = spGetUnitDefID(unitID)
            if unitDefID and not cloakIconTypes[unitDefID] then
                gadget:UnitCloaked(unitID, unitDefID, spGetUnitTeam(unitID))
            end
        end
    end
end

function gadget:Shutdown()
    clearAllEffects()
    Lups = nil
end
