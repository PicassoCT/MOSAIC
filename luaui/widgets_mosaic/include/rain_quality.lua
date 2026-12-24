-- Indices match the built-in graphics presets. The rain setting can also
-- be changed independently and saved as part of a custom preset.
local names = {"Lowest", "Low", "Medium", "High", "Ultra"}
local default = 2
local key = "MosaicRainQuality"
local spGetConfigInt = Spring.GetConfigInt
local spSetConfigInt = Spring.SetConfigInt

local function read()
    local level = spGetConfigInt(key, default)
    return names[level] and level or default
end

local function save(level)
    if names[level] then spSetConfigInt(key, level) end
end

-- Omit the airborne code altogether on the two lightest presets.
local function fragment(level, path)
    local source = VFS.LoadFile(path .. "rainShader.frag")
    if not source or not names[level] then return nil end
    local function include(marker, file)
        local body = VFS.LoadFile(path .. file)
        if not body then return false end
        local count
        source, count = source:gsub("// " .. marker, function() return body end, 1)
        return count == 1
    end
    if not include("RAIN_LIGHT_GLITTER", "rainLightGlitter.glsl")
        or not include("WORLD_RAIN", "worldRain.glsl")
        or not include("SURFACE_WATER", "surfaceWater.glsl")
        or not include("RAIN_SPLASHBACK", "rainSplashback.glsl")
        or (level >= 3 and not include("RAIN_AIRBORNE", "rainAirborne.glsl")) then
        return nil
    end
    source = source:gsub("// RAIN_QUALITY_PRESET", "#define RAIN_QUALITY " .. level, 1)
    return source
end

return {names = names, default = default, read = read, save = save, fragment = fragment}
