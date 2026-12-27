function gadget:GetInfo()
    return {name='Safehouse Building Limitator', desc='Limit safehouses to completed houses and smuggler outposts to map borders',
        author='MOSAIC', date='2026', license='GPL3', layer=0, enabled=true}
end
if not gadgetHandler:IsSyncedCode() then return false end
VFS.Include('scripts/lib_UnitScript.lua')
VFS.Include('scripts/lib_mosaic.lua')
local config = getGameConfig()
local safehouses = getSafeHouseTypeTable(UnitDefs)
local houses = getCultureUnitModelNames_Dict_DefIDName(config.game.culture, 'house', UnitDefs)
houses[UnitDefNames.house_asian1.id] = houses[UnitDefNames.house_asian1.id] or 'house_asian1'
local tower = UnitDefNames.masssurveillance
local hosts = {}
local maxX, maxZ = math.floor(Game.mapSizeX/16)-1, math.floor(Game.mapSizeZ/16)-1

-- Cache API functions used by callbacks in this scope.
local mathAbs = math.abs
local mathFloor = math.floor
local mathMax = math.max
local mathMin = math.min
local spGetAllUnits = Spring.GetAllUnits
local spGetGaiaTeamID = Spring.GetGaiaTeamID
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
local spSetSquareBuildingMask = Spring.SetSquareBuildingMask

-- Spring checks every 16-unit mask tile under the square outpost. Extend
-- the strip by half its footprint so the limit applies to the build centre.
local outpost = UnitDefNames.armsdealersmuggleroutpost
local borderTiles, borderBit = 0, 0
if outpost then
    local cfg = VFS.Include('luarules/configs/material_economy.lua').smuggler
    borderTiles = mathFloor((cfg.borderDistance + outpost.xsize * Game.squareSize / 2) / 16)
    borderBit = cfg.buildingMask
end

local function baseMask(x,z)
    if x < borderTiles or z < borderTiles or x > maxX-borderTiles or z > maxZ-borderTiles then
        return 1 + borderBit
    end
    return 1
end

local function refreshArea(host)
    -- Recompute affected engine squares so removing one house does not erase
    -- a neighbouring completed house's allowance. No duplicate Lua mask map.
    for x=mathMax(0,host.x-4), mathMin(maxX,host.x+4) do
        for z=mathMax(0,host.z-4), mathMin(maxZ,host.z+4) do
            local mask = baseMask(x,z)
            for _, other in pairs(hosts) do
                if other.ready and mathAbs(other.x-x)<=4 and mathAbs(other.z-z)<=4 then mask=mask+8; break end
            end
            spSetSquareBuildingMask(x,z,mask)
        end
    end
end
local function refresh(id)
    local host = hosts[id]
    if not host then return end
    host.ready = isCityBuildingHabitable(id)
    refreshArea(host)
end
function gadget:Initialize()
    for x=0,maxX do for z=0,maxZ do spSetSquareBuildingMask(x,z,baseMask(x,z)) end end
    GG.RefreshCityBuildingMask = refresh
    for _, id in ipairs(spGetAllUnits()) do self:UnitCreated(id,spGetUnitDefID(id)) end
end
function gadget:UnitCreated(id, def)
    if not houses[def] then return end
    local x, _, z = spGetUnitPosition(id)
    if x then hosts[id]={x=mathFloor(x/16),z=mathFloor(z/16)}; refresh(id) end
end
function gadget:UnitFinished(id) refresh(id) end
function gadget:UnitDestroyed(id)
    if hosts[id] then
        local old=hosts[id]
        hosts[id]=nil
        refreshArea(old)
    end
end
function gadget:AllowUnitCreation(def, builder, team, x, y, z)
    if tower and def==tower.id then
        if not GG.MaterialEconomy or GG.MaterialEconomy.Side(team)~="protagon"
            or not builder or spGetUnitTeam(builder)~=team
            or spGetUnitDefID(builder)~=UnitDefNames.operativeinvestigator.id then return false end
    elseif not safehouses[def] then return true end
    if not x or not z then return false end
    for _, id in ipairs(spGetUnitsInCylinder(x,z,config.espionage.safehouses.buildRange) or {}) do
        if houses[spGetUnitDefID(id)] and spGetUnitTeam(id)==spGetGaiaTeamID()
            and isCityBuildingHabitable(id) then return true end
    end
    return false
end
function gadget:Shutdown()
    if GG.RefreshCityBuildingMask == refresh then GG.RefreshCityBuildingMask=nil end
end
