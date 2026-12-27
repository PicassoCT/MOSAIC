local names = {"Lowest", "Low", "Medium", "High", "Ultra"}
local key, default = "MosaicWeatherQuality", 2
local function read()
    local level = Spring.GetConfigInt(key, default)
    return names[level] and level or default
end
local function save(level)
    if not names[level] then return end
    Spring.SetConfigInt(key, level)
    local weather = WG.DhubaiWeather
    if weather and weather.SetQuality then weather.SetQuality(level) end
end
return {names=names, default=default, read=read, save=save}
