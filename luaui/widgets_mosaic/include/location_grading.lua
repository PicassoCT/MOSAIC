-- Art direction, independent of synced gameplay. Tints are additive RGB offsets
-- at full strength. Each point controls a look, never a country's membership.
local daylight = {
    name = "Daylight", shadows = {-0.015, 0.000, 0.020}, highlights = {0.034, 0.015, -0.015},
    contrast = 1.04, saturation = 1.02,
}
local ochre = {
    name = "Ochre", shadows = {0.070, 0.043, -0.055}, highlights = {0.165, 0.105, -0.145},
    contrast = 0.93, saturation = 0.84,
}
local amber = {
    name = "Amber", shadows = {0.055, -0.010, -0.038}, highlights = {0.195, 0.065, -0.110},
    contrast = 1.22, saturation = 0.91,
}
local steel = {
    name = "Steel", shadows = {-0.085, -0.017, 0.070}, highlights = {-0.058, 0.014, 0.084},
    contrast = 1.07, saturation = 0.60,
}
local jade = {
    name = "Jade", shadows = {-0.060, 0.055, 0.018}, highlights = {0.065, 0.105, -0.088},
    contrast = 0.94, saturation = 1.08,
}
local sunlit = {
    name = "Sunlit", shadows = {0.004, 0.005, -0.006}, highlights = {0.090, 0.045, -0.025},
    contrast = 1.08, saturation = 1.22,
}
local profiles = {daylight, ochre, amber, steel, jade, sunlit}

-- Ordered {latitude, longitude, profile} reference points for the palette.
-- Daylight anchors keep distant looks from spilling across entire oceans.
local anchors = {
    {23, -102, ochre}, {38, -97, sunlit}, {49, -123, daylight}, {58, -75, daylight},
    {4, -65, jade}, {-24, -48, sunlit}, {-37, -71, daylight},
    {54, -2, daylight}, {42, 12, sunlit}, {49, 32, steel}, {59, 26, steel},
    {25, 45, amber}, {27, 30, amber}, {28, -5, ochre}, {1, 21, jade}, {-31, 23, daylight},
    {60, 100, steel}, {38, 74, daylight}, {15, 100, jade}, {0, 115, jade},
    {36, 138, daylight}, {-25, 133, sunlit}, {-41, 174, daylight}, {8, -154, daylight},
}

-- Only used when a map provides a region without a usable country location.
-- These are palette sampling points, not coordinates assigned to the city.
local regionSamples = {
    NorthAmerica = {38, -97}, SouthAmerica = {-13, -60}, Europe = {49, 14},
    MiddleEast = {30, 44}, Africa = {9, 20}, CentralAsia = {44, 71}, SouthEastAsia = {10, 106},
}

local function blend(weights)
    local result = {shadows = {0, 0, 0}, highlights = {0, 0, 0}, contrast = 0, saturation = 0}
    local total, first, second = 0, nil, nil
    -- Fixed accumulation order also breaks ties for the menu description.
    for i = 1, #profiles do
        local profile = profiles[i]
        local weight = weights[profile] or 0
        total = total + weight
        if not first or weight > (weights[first] or 0) then
            second, first = first, profile
        elseif not second or weight > (weights[second] or 0) then
            second = profile
        end
    end
    for i = 1, #profiles do
        local profile = profiles[i]
        local amount = (weights[profile] or 0) / total
        for channel = 1, 3 do
            result.shadows[channel] = result.shadows[channel] + amount * profile.shadows[channel]
            result.highlights[channel] = result.highlights[channel] + amount * profile.highlights[channel]
        end
        result.contrast = result.contrast + amount * profile.contrast
        result.saturation = result.saturation + amount * profile.saturation
    end
    result.name = first.name
    if (weights[second] or 0) >= 0.1 * total then
        result.name = first.name .. " / " .. second.name
    end
    return result
end

local function sample(latitude, longitude)
    local rad, sin, cos = math.rad, math.sin, math.cos
    local lat = rad(latitude)
    local sinLat, cosLat = sin(lat), cos(lat)
    local weights = {}
    for i = 1, #anchors do
        local point = anchors[i]
        local otherLat, delta, profile = rad(point[1]), rad(longitude - point[2]), point[3]
        -- Half the squared chord on a unit sphere. No seam at the date line.
        local d2 = 1 - (sinLat * sin(otherLat) + cosLat * cos(otherLat) * cos(delta))
        if d2 <= 1e-12 then return profile end
        weights[profile] = (weights[profile] or 0) + 1 / (d2 * d2)
    end
    return blend(weights)
end

local function resolve(location)
    local latitude, longitude = location.latitude, location.longitude
    if location.source == "fictional-country-fallback" or location.source == "unknown-country-fallback" then
        latitude = nil -- The 45-degree placeholder is for gameplay only.
    end
    if location.mapRegion and not location.isDubai and (not location.mapCountry or not longitude or not latitude) then
        local point = regionSamples[location.mapRegion]
        latitude = location.source == "map-metadata" and latitude or (point and point[1])
        longitude = location.mapLongitude or (point and point[2])
    end
    if latitude and longitude then return sample(latitude, longitude) end
    if not latitude then return daylight end
    -- A custom city with just a latitude gets a soft latitude-dependent mix.
    local poleward = math.min(1, math.abs(latitude) / 65)
    return blend({[daylight] = 1, [sunlit] = 1 - poleward, [steel] = poleward})
end

return {Resolve = resolve}
