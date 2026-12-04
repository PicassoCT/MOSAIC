function gadget:GetInfo()
    return {
        name = "Mortar fragmentation",
        desc = "Throws short-lived ballistic shrapnel from mortar impacts",
        author = "MOSAIC contributors",
        license = "GPL3",
        layer = 0,
        enabled = true,
    }
end

if not gadgetHandler:IsSyncedCode() then return end

local fragmentWeapons, wanted = {}, {}
local projectileTeams = {}
local fps = Game.gameSpeed or 30
local count = 16
for id, def in pairs(WeaponDefs) do
    local name = (def.customParams or {}).mortar_fragment_weapon
    local fragment = name and WeaponDefNames[name]
    if fragment then
        fragmentWeapons[id] = fragment.id
        wanted[#wanted + 1] = id
    end
end
table.sort(wanted)

function gadget:Initialize()
    for _, id in ipairs(wanted) do Script.SetWatchWeapon(id, true) end
end

function gadget:Explosion_GetWantedWeaponDef() return wanted end

-- Cache API functions used by callbacks in this scope.
local mathCos = math.cos
local mathRandom = math.random
local mathSin = math.sin
local spGetGaiaTeamID = Spring.GetGaiaTeamID
local spGetProjectileTeamID = Spring.GetProjectileTeamID
local spGetUnitTeam = Spring.GetUnitTeam
local spSpawnProjectile = Spring.SpawnProjectile

function gadget:ProjectileCreated(id, ownerID, weaponID)
    if fragmentWeapons[weaponID] then
        -- Keep allegiance even if the launcher dies or changes team in flight.
        projectileTeams[id] = spGetProjectileTeamID(id)
    end
end

function gadget:ProjectileDestroyed(id)
    projectileTeams[id] = nil
end

function gadget:Explosion(weaponID, x, y, z, ownerID, projectileID)
    local fragment = fragmentWeapons[weaponID]
    if not fragment then return end
    local team = projectileID and projectileTeams[projectileID]
    if team == nil and projectileID then team = spGetProjectileTeamID(projectileID) end
    if team == nil and ownerID and ownerID >= 0 then team = spGetUnitTeam(ownerID) end
    team = team or spGetGaiaTeamID()

    -- Speeds and gravity passed to SpawnProjectile are in units per frame.
    -- A jittered radial fan makes each burst different without leaving large
    -- accidental gaps. Low fragments sweep outward; higher ones visibly arc.
    local phase = mathRandom() * 2 * math.pi
    for i = 1, count do
        local angle = phase + (i - 1 + mathRandom() * 0.7) * 2 * math.pi / count
        local elevation = 0.12 + mathRandom() * 0.55
        local speed = (120 + mathRandom() * 60) / fps
        local horizontal = mathCos(elevation) * speed
        spSpawnProjectile(fragment, {
            pos = {x, y + 2, z},
            speed = {mathCos(angle) * horizontal, mathSin(elevation) * speed,
                mathSin(angle) * horizontal},
            owner = ownerID or -1,
            team = team,
            ttl = fps,
            gravity = -Game.gravity / (fps * fps),
        })
    end
    -- Do not suppress the parent explosion's CEG or normal area damage.
    return false
end
