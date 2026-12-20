function gadget:GetInfo()
    return {
        name = "House piece instances", desc = "Batch selected modular house pieces by mesh",
        author = "MOSAIC contributors", license = "GPL3", layer = 0, enabled = true,
    }
end

if gadgetHandler:IsSyncedCode() then return end
local setInstancing = gl and gl.SetUnitDefPieceInstancing
if not setInstancing or Spring.GetConfigInt("MosaicHouseInstancing", 1) == 0 then return false end

local environment = setmetatable({MOSAIC_CONFIG_ONLY = true}, {__index = getfenv(1)})
local properties = VFS.Include("scripts/lib_mosaic.lua", environment, VFS.ZIP)
local houses = properties.getStructuralBuildingTypeTable(UnitDefs)
local getPieces, getInfo = Spring.GetUnitPieceList, Spring.GetUnitPieceInfo
local getDef = Spring.GetUnitDefID
local registered = {}
-- Thresholds are fractions of viewport height per world unit. A 100-unit
-- span fades from roughly 5.5% to 11.5% of the screen, with a small stagger.
local fadeStart, fadeWidth = 0.00055, 0.00060

-- These three Asian pieces are prominent silhouettes, also marked as
-- largeRoofPieceDecoPieces in house_asian_script.lua.
local largeDecorations = {
    Office_Industrial_Pod_BaseDeco4 = true,
    Office_Industrial_Pod_BaseDeco6 = true,
    Office_Industrial_Pod_BaseDeco7 = true,
}

-- Use only authored decoration groups. Unknown geometry stays structural.
-- Follow the parent chain so animated children fade with their mount.
local function classify(id, pieces)
    local names, shifts, roof = {}, {}, {}
    for i, name in ipairs(pieces) do names[name] = i end
    local function shift(i)
        if shifts[i] then return shifts[i] end
        local name = pieces[i]:lower()
        local parent = names[getInfo(id, i).parent]
        local value = parent and shift(parent) or 0
        roof[i] = name:find("roof") or roof[parent] or largeDecorations[pieces[i]]
        if roof[i] or name:find("block") or name:find("ruin") then
            value = 0
        elseif value == 0 and (name:find("deco") or name:find("^placeable%d") or name:find("^graphiti_")) then
            -- Slightly stagger separate props. Every child inherits the same threshold.
            value = fadeStart + (1 + i % 13) * 0.000007
        end
        shifts[i] = value
        return value
    end
    for i = 1, #pieces do shift(i) end
    return shifts
end

-- Wait until a live instance supplies the model's actual piece order.
-- The engine tracks changes to script visibility and owns all transforms.
local function register(id, def)
    if not houses[def] or registered[def] then return end
    local pieces = getPieces(id)
    if not pieces or #pieces == 0 then return end
    if setInstancing(def, classify(id, pieces), fadeWidth) then
        registered[def] = true
    end
end

function gadget:Initialize()
    for _, id in ipairs(Spring.GetAllUnits()) do register(id, getDef(id)) end
end

function gadget:UnitCreated(id, def) register(id, def) end
function gadget:UnitEnteredLos(id) register(id, getDef(id)) end

function gadget:Shutdown()
    for def in pairs(registered) do setInstancing(def, nil) end
end
