function gadget:GetInfo()
    return {name='City Area State', desc='Shared expiring danger and conflict metadata',
        author='MOSAIC', date='2026', license='GPL3', layer=100, enabled=true}
end
if not gadgetHandler:IsSyncedCode() then return false end
local config = VFS.Include('luarules/configs/city_area.lua')
local newState = VFS.Include('luarules/gadgets/include/city_area_state.lua')
local watched, lastShot = {}, {}

function gadget:Initialize()
    GG.CityAreaState = newState(config, Game.mapSizeX, Game.mapSizeZ, Spring.GetGameFrame)
    -- A LuaRules reload loses the short-lived incident history. Start a
    -- fresh quiet day rather than counting unknown frames as peaceful.
    GG.CityAreaState.peaceSince = Spring.GetGameFrame()
    GG.DamageHeatMap = GG.CityAreaState
    for id, def in pairs(WeaponDefs) do
        -- Utility weapons (raids, markers, etc.) must not keep a district at war.
        if def.damages and (def.damages[0] or def.damages.default or 0) > 1 then
            watched[id] = true
            Script.SetWatchWeapon(id, true)
        end
    end
end
-- Cache API functions used by callbacks in this scope.
local mathMax = math.max
local spGetGameFrame = Spring.GetGameFrame
local spGetUnitPosition = Spring.GetUnitPosition

function gadget:UnitDamaged(id, def, team, damage)
    if not damage or damage <= 0 then return end
    local x, _, z = spGetUnitPosition(id)
    if x then GG.CityAreaState:ReportIncident(x, z, damage) end
end
function gadget:ProjectileCreated(projectile, owner, weapon)
    if not watched[weapon] or not owner then return end
    local frame = spGetGameFrame()
    if frame < (lastShot[owner] or -1) then return end
    lastShot[owner] = frame + 15
    local x, _, z = spGetUnitPosition(owner)
    if x then GG.CityAreaState:ReportIncident(x, z, 0) end
end
function gadget:Explosion(weapon, x, y, z)
    if watched[weapon] then
        GG.CityAreaState:ReportIncident(x, z, 0, mathMax(config.dangerRadius, WeaponDefs[weapon].damageAreaOfEffect or 0))
    end
    return false
end
function gadget:UnitDestroyed(id) lastShot[id] = nil end
function gadget:GameFrame(frame)
    local area = GG.CityAreaState
    if GG.GlobalGameState ~= "normal" then area.peaceSince = frame + 1 end
    if frame % 30 == 0 then area:Update() end
end
