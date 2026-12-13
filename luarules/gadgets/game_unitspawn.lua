function gadget:GetInfo()
    return {
        name = "Spawn A Unit API",
        desc = "Its not easy to Workaround ",
        author = "jk - cause everyone else was either to lazy, to dumb or busy bitching",
        date = "3rd of May 2010",
        license = "Free",
        layer = 0,
        version = 1,
        enabled = true
    }
end

if (not gadgetHandler:IsSyncedCode()) then return end

local pendingKills = {}
local spGetUnitIsDead = Spring.GetUnitIsDead
local function PushKillUnit(self, id, ...)
    if not id or pendingKills[id] or spGetUnitIsDead(id) ~= false then return end
    local entry = {id, ...}
    pendingKills[id] = entry
    self[#self + 1] = entry
end

function gadget:UnitDestroyed(id)
    local entry = pendingKills[id]
    if entry then
        pendingKills[id] = nil
        entry[1] = nil
    end
end

local function PushCreateUnit(self, ...) self[#self + 1] = {...} end

if GG.UnitsToSpawn == nil then
    GG.UnitsToSpawn = {PushCreateUnit = PushCreateUnit}
end
if GG.UnitsToKill == nil then GG.UnitsToKill = {PushKillUnit = PushKillUnit} end

-- Cache API functions used by callbacks in this scope.
local spCreateUnit = Spring.CreateUnit
local spDestroyUnit = Spring.DestroyUnit
local spGetTeamInfo = Spring.GetTeamInfo

function gadget:GameFrame(frame)
    if (frame > 1 and frame % 10 == 0) then
        if GG.UnitsToSpawn and GG.UnitsToSpawn[1] then
            local cur = GG.UnitsToSpawn
            GG.UnitsToSpawn = {PushCreateUnit = PushCreateUnit}
--            Spring.Echo("Spawn Units")
            for i = 1, #cur, 1 do
                --	Spring.Echo(unpack(cur[i]))
                assert(cur[i][4], "Z missing in PushCreateUnit " .. cur[i][1])
                assert(cur[i][5],
                       "teamID missing in PushCreateUnit " .. cur[i][1])
                teamID, leader, isDead, isAiTeam, side, allyTeam, customTeamKeys, incomeMultiplier = spGetTeamInfo(cur[i][6])

                if teamID and isDead == false then
                    spCreateUnit(unpack(cur[i]))
                end
            end
        end

        if GG.UnitsToKill and GG.UnitsToKill[1] then
            local cur = GG.UnitsToKill
            GG.UnitsToKill = {PushKillUnit = PushKillUnit}

            for i = 1, #cur do
                local entry = cur[i]
                local id = entry[1]
                if id and pendingKills[id] == entry then
                    pendingKills[id] = nil
                    spDestroyUnit(unpack(entry))
                end
            end
        end
    end
end

