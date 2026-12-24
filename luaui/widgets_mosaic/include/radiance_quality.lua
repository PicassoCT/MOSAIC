-- Indices match the graphics presets. Probe counts must divide evenly
-- through three halvings so every direction tile has the same extent.
local names = {"Lowest", "Low", "Medium", "High", "Ultra"}
local probes = {96, 128, 160, 192, 256}
local default = 2
local key = "MosaicRadianceQuality"
local spGetConfigInt = Spring.GetConfigInt
local spSetConfigInt = Spring.SetConfigInt

local function read()
    local level = spGetConfigInt and spGetConfigInt(key, default)
    return probes[level] and level or default
end

local function save(level)
    if probes[level] then spSetConfigInt(key, level) end
end

return {names = names, probes = probes, default = default, read = read, save = save}
