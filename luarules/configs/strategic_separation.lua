-- Shared by UnitMorph and Prometheus. Distances are horizontal map units.
local M = {opposite = {warheadfactory = 'launcher', launcher = 'warheadfactory'}}
M.minimumDistance = math.min(Game.mapSizeX, Game.mapSizeZ) * 0.5
local distanceSquared = M.minimumDistance ^ 2
local upgradeTargets, strategicFactories = {}, {}
for id, def in pairs(UnitDefs) do
    if (def.customParams or {}).isupgrade then
        for name in pairs(M.opposite) do
            if def.name:match('_morph_.*_' .. name .. '$') then upgradeTargets[id] = name end
        end
    end
end
for id, def in pairs(UnitDefs) do
    for _, option in ipairs(def.buildOptions or {}) do
        if upgradeTargets[option] then strategicFactories[id] = true; break end
    end
end
local spGetTeamList = Spring.GetTeamList
local spAreTeamsAllied = Spring.AreTeamsAllied
local spGetTeamUnits = Spring.GetTeamUnits
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitPosition = Spring.GetUnitPosition
local spGetFactoryCommands = Spring.GetFactoryCommands

function M.QueuedTarget(command)
    return command and upgradeTargets[-command.id]
end

-- Include queued upgrades as well as buildings, so parallel conversions cannot
-- bypass the rule. Reservations cover orders awaiting the engine's next frame.
function M.Collect(teamID, reservations)
    local sites = {}
    for _, team in ipairs(spGetTeamList()) do
        if team == teamID or spAreTeamsAllied(teamID, team) then
            for _, id in ipairs(spGetTeamUnits(team) or {}) do
                local defID = spGetUnitDefID(id)
                local def = UnitDefs[defID]
                local x, _, z = spGetUnitPosition(id)
                if def and x then
                    local function add(name)
                        if M.opposite[name] then sites[#sites + 1] = {id=id, name=name, x=x, z=z} end
                    end
                    add(def.name)
                    add(upgradeTargets[defID])
                    add(reservations and reservations[id])
                    if strategicFactories[defID] then
                        for _, command in ipairs(spGetFactoryCommands(id, -1) or {}) do
                            add(M.QueuedTarget(command))
                        end
                    end
                end
            end
        end
    end
    return sites
end

function M.Allows(name, x, z, sites)
    local opposite = M.opposite[name]
    if not opposite then return true end
    if not x or not z then return false end
    for _, site in ipairs(sites) do
        -- Opposite conversions on the SAME safehouse are also forbidden.
        if site.name == opposite and (x-site.x)^2 + (z-site.z)^2 < distanceSquared then
            return false
        end
    end
    return true
end

function M.Description()
    return 'Strategic separation: allied warhead factories and launchers must be at least '
        .. string.format('%.0f', M.minimumDistance)
        .. ' map units apart (half the map\'s shorter side).'
end
return M
