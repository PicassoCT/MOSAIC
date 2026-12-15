function gadget:GetInfo()
    return {name = "Honeypot", desc = "Opposing traps cancel before surviving traps consume ECMs",
        author = "MOSAIC", license = "GPL3", layer = -10, enabled = true}
end

local config = VFS.Include("luarules/configs/electronic_warfare.lua")
local trapDef, ecmDef = UnitDefNames.icon_honeypot.id, UnitDefNames.icon_emc.id
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitTeam = Spring.GetUnitTeam
local spGetTeamUnitsByDefs = Spring.GetTeamUnitsByDefs
local spGetTeamList = Spring.GetTeamList
local spGetUnitIsBeingBuilt = Spring.GetUnitIsBeingBuilt

if not gadgetHandler:IsSyncedCode() then
    -- Only query traps while the player is using electronic warfare. Recheck
    -- LOS on draw so leaving sight never leaves a tracking ring behind.
    local selected, visibleTraps = {}, {}
    local spGetSelectedUnits = Spring.GetSelectedUnits
    local spIsUnitInLos = Spring.IsUnitInLos
    local spIsUnitInView = Spring.IsUnitInView
    local spGetMyAllyTeamID = Spring.GetMyAllyTeamID
    local spGetSpectatingState = Spring.GetSpectatingState
    local glColor, glDrawGroundCircle = gl.Color, gl.DrawGroundCircle

    function gadget:GameFrame(frame)
        if frame % 6 ~= 0 then return end
        selected, visibleTraps = {}, {}
        local active = false
        for _, id in ipairs(spGetSelectedUnits()) do
            local def = spGetUnitDefID(id)
            if def == ecmDef then selected[#selected+1] = id end
            if def == trapDef then active = true end
        end
        if not active and #selected == 0 then return end
        for _, team in ipairs(spGetTeamList()) do
            for _, id in ipairs(spGetTeamUnitsByDefs(team, trapDef) or {}) do
                visibleTraps[#visibleTraps+1] = id
            end
        end
    end

    local function ring(id, radius)
        if not spIsUnitInView(id) or spGetUnitIsBeingBuilt(id) then return end
        local x,y,z = spGetUnitPosition(id)
        if x then glDrawGroundCircle(x,y,z,radius,48) end
    end

    function gadget:DrawWorldPreUnit()
        if #selected == 0 and #visibleTraps == 0 then return end
        local _, fullView = spGetSpectatingState()
        local ally = spGetMyAllyTeamID()
        glColor(0.35, 0.9, 1, 0.75)
        for _, id in ipairs(selected) do
            if spGetUnitDefID(id) == ecmDef then ring(id, config.hijackRadius) end
        end
        glColor(1, 0.65, 0.15, 0.9)
        for _, id in ipairs(visibleTraps) do
            if (fullView or spIsUnitInLos(id, ally)) and spGetUnitDefID(id) == trapDef then
                ring(id, config.honeypotRadius)
            end
        end
        glColor(1,1,1,1)
    end
    return
end

local traps, ecms, ordered = {}, {}, {}
local radiusSq = config.honeypotRadius ^ 2
local spAreTeamsAllied = Spring.AreTeamsAllied
local spDestroyUnit = Spring.DestroyUnit
local spSpawnCEG = Spring.SpawnCEG
local mathMin, mathMax = math.min, math.max
local tableSort, tableRemove = table.sort, table.remove

local function sample(id, s)
    local x,y,z = spGetUnitPosition(id)
    s.prevX, s.prevZ = s.x or x, s.z or z
    s.x, s.y, s.z, s.team = x, y, z, spGetUnitTeam(id)
end

function gadget:UnitFinished(id, def)
    if def == trapDef and not traps[id] then
        traps[id] = {}
        sample(id, traps[id])
        ordered[#ordered+1] = id
        tableSort(ordered)
        -- Do not sweep the first trap against an old, unobserved charge.
        if #ordered == 1 then
            for ecm, s in pairs(ecms) do sample(ecm, s) end
        end
    elseif def == ecmDef then
        ecms[id] = {}
        sample(id, ecms[id])
    end
end

function gadget:UnitGiven(id, def)
    if def == trapDef then Spring.SetUnitNeutral(id, true) end
end

function gadget:UnitDestroyed(id, def)
    if def == ecmDef then ecms[id] = nil end
    if def == trapDef and traps[id] then
        traps[id] = nil
        for i = 1, #ordered do
            if ordered[i] == id then tableRemove(ordered, i); break end
        end
    end
end

function gadget:Initialize()
    for _, team in ipairs(spGetTeamList()) do
        for _, id in ipairs(spGetTeamUnitsByDefs(team, {trapDef, ecmDef}) or {}) do
            if not spGetUnitIsBeingBuilt(id) then self:UnitFinished(id, spGetUnitDefID(id)) end
        end
    end
end

function gadget:UnitPreDamaged(id, def, team, damage)
    if def == trapDef then return 0, 0 end
    return damage, 1
end

function gadget:AllowCommand(id, def, team, cmd, params)
    return def ~= trapDef or (cmd ~= CMD.SELFD and not (cmd == CMD.INSERT and params[2] == CMD.SELFD))
end

function gadget:AllowUnitTransfer(id, def, oldTeam, newTeam, capture)
    return def ~= trapDef or not capture
end

-- Sweep the relative motion between game frames. A charging ECM moves 60
-- elmos per frame and can clip the edge with both endpoints outside.
local function contact(a, b)
    if not a.x or not b.x or a.team == b.team then return false end
    local x, z = a.prevX - b.prevX, a.prevZ - b.prevZ
    local dx, dz = a.x - b.x - x, a.z - b.z - z
    local lenSq = dx*dx + dz*dz
    if lenSq > 0 then
        local t = mathMax(0, mathMin(1, -(x*dx + z*dz) / lenSq))
        x, z = x + dx*t, z + dz*t
    end
    return x*x + z*z <= radiusSq and not spAreTeamsAllied(a.team, b.team)
end

local function consume(id, s)
    spSpawnCEG("orangematrix", s.x, s.y, s.z, 0, 1, 0)
    spDestroyUnit(id, false, true)
end

function gadget:GameFrame()
    if #ordered == 0 then return end
    for i = 1, #ordered do
        local id = ordered[i]
        sample(id, traps[id])
    end
    -- Match once per trap in stable ID order. Defer destruction until all
    -- pairs are reserved: UnitDestroyed also removes entries from ordered.
    for i = 1, #ordered - 1 do
        local a = traps[ordered[i]]
        if not a.paired then
            for j = i+1, #ordered do
                local b = traps[ordered[j]]
                if not b.paired and contact(a,b) then
                    a.paired, b.paired = true, true
                    break
                end
            end
        end
    end
    for i = #ordered, 1, -1 do
        local id = ordered[i]
        if traps[id].paired then consume(id, traps[id]) end
    end
    if #ordered == 0 then return end
    for id, s in pairs(ecms) do
        sample(id, s)
        for i = 1, #ordered do
            local trap = traps[ordered[i]]
            if not trap.paired and contact(trap, s) then
                consume(id, s)
                break
            end
        end
    end
end
