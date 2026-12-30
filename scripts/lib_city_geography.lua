-- Shared city identity for synced generation and the location widget.
-- Keep the legacy GUI hash, region slots and country arrays unchanged: those
-- choices are part of a map's procedural identity, including fictional states.
-- This module is pure. It never reads client LOCATION messages or GG.Location.
local Geography = {}

local regions = {
    "MiddleEast", "CentralAsia", "Africa", "Europe", "NorthAmerica",
    "SouthAmerica", "SouthEastAsia", "CentralAsia", "CityState",
}

local regionCountries ={
    CityState = {"Redmond","Mare Silentio Company","Singapore", "London", "Dubai", "Hong Kong", "Shanghai", "Lagos", "Falklandia", "Thielon Arcology", "Panama Inc", "Kaliningrad"},
    Africa = {"Chad","Central African Republic","Senegal","Lesotho","Congo","Ghana","Botswana","Togo","Swaziland","South Africa","Eritrea","Zimbabwe","Algeria","Malawi","Sierra Leone","Liberia","Zambia","Kenya","Ethiopia","Guinea","Djibouti","Burkina Faso","Nigeria","Uganda","Comoros","Saint Helena","Guinea-Bissau","Namibia","Gambia","Benin","Gabon","Trinidad And Tobago","Niger","Cameroon","Angola","Cabo Verde","Burundi","Somalia","Mali","Tanzania","Rwanda","Mozambique","Côte D’Ivoire","Madagascar","Saint Martin"},
    MiddleEast = {"Tunisia","Libya","Sudan","Syria","Saudi Arabia","Jordan","Kuwait","Brunei","Algeria","Turkey","Iran","Lebanon","Qatar","West Bank","United Arab Emirates","Israel","Bahrain","Gaza Strip","Armenia","Iraq","Oman","Yemen","Egypt","Morocco","Pakistan", "Western Sahara", "Mauritania"},
    CentralAsia = {"Bhutan","Tajikistan","Iran","Georgia","Nepal","Azerbaijan","Russia","Kyrgyzstan","Afghanistan","Turkmenistan","Pakistan","Uzbekistan","Mongolia","Kazakhstan"},
    Europe = {"Cyprus","Belarus","Slovakia","Greece","Hungary","Montenegro","Macedonia","Kosovo","Sweden","Luxembourg","Belgium","Slovenia","Albania","Turkey","Serbia","Ukraine","France","Liechtenstein","United Kingdom","Iceland","Italy","Czechia","Andorra","Poland","Netherlands","Croatia","Russia","Malta","Germany","Ireland","Portugal","Monaco","Norway","Vatican City","Finland","Bulgaria","Moldova","Estonia","Lithuania","Latvia", "Switzerland","Romania","San Marino","Isle Of Man","Spain","Denmark","Austria","Gibraltar","Bosnia And Herzegovina"},
    NorthAmerica = {"United States","Panama","Canada","Greenland","Jersey","Village of Islands","El Salvador","Mexico",},
    SouthAmerica = {"Belize","Jamaica","Venezuela","Guyana","Equatorial Guinea","Argentina","Brazil","Peru","Ecuador","Honduras","Nicaragua","Bermuda","Bolivia","Cuba","Puerto Rico","Cayman Islands","Chile","Uruguay","Dominican Republic","Costa Rica","French Guiana","Saint Maarten","Mauritius","Saint Lucia","New Caledonia","Paraguay","Guatemala","Barbados","Colombia","French Polynesia",},
    SouthEastAsia = {"Bangladesh","Papua New Guinea","Myanmar","Cambodia","Australia","Thailand","Korea","China","Vietnam","New Zealand","Sri Lanka","Guadeloupe","Taiwan","Malaysia","Macau", "Wallis And Futuna","Grenada","Laos","Anguilla","Christmas Island","Pitcairn Islands","Guam","Singapore","Hong Kong","Japan","Philippines","Indonesia" }
  }

-- Approximate {latitude, longitude} in degrees north and east. Each coordinate
-- is a fallback when a map omits it. Only latitude affects city ruins.
-- Based on the CIA-authored 2020 World Factbook Geographic coordinates field:
-- https://simonw.github.io/cia-world-factbook-2020/fields/277.html
-- (public-domain snapshot; the original cia.gov Factbook was retired in 2026).
-- Minutes are rounded to tenths. The two Koreas share a peninsula fallback;
-- the legacy "Congo" entry uses the Republic of the Congo. Country names retain
-- the widget's existing spelling. Overseas territories use their own coordinates.
-- Western Sahara: https://www.thefactbook.org/western-sahara/geographic-coordinates
local countryCoordinates = {
    ["Afghanistan"] = {33, 65}, ["Albania"] = {41, 20}, ["Algeria"] = {28, 3},
    ["Andorra"] = {42.5, 1.5}, ["Angola"] = {-12.5, 18.5}, ["Anguilla"] = {18.3, -63.2},
    ["Argentina"] = {-34, -64}, ["Armenia"] = {40, 45}, ["Australia"] = {-27, 133},
    ["Austria"] = {47.3, 13.3}, ["Azerbaijan"] = {40.5, 47.5}, ["Bahrain"] = {26, 50.6},
    ["Bangladesh"] = {24, 90}, ["Barbados"] = {13.2, -59.5}, ["Belarus"] = {53, 28},
    ["Belgium"] = {50.8, 4}, ["Belize"] = {17.3, -88.8}, ["Benin"] = {9.5, 2.3},
    ["Bermuda"] = {32.3, -64.8}, ["Bhutan"] = {27.5, 90.5}, ["Bolivia"] = {-17, -65},
    ["Bosnia And Herzegovina"] = {44, 18}, ["Botswana"] = {-22, 24}, ["Brazil"] = {-10, -55},
    ["Brunei"] = {4.5, 114.7}, ["Bulgaria"] = {43, 25}, ["Burkina Faso"] = {13, -2},
    ["Burundi"] = {-3.5, 30}, ["Cabo Verde"] = {16, -24}, ["Cambodia"] = {13, 105},
    ["Cameroon"] = {6, 12}, ["Canada"] = {60, -95}, ["Cayman Islands"] = {19.5, -80.5},
    ["Central African Republic"] = {7, 21}, ["Chad"] = {15, 19}, ["Chile"] = {-30, -71},
    ["China"] = {35, 105}, ["Christmas Island"] = {-10.5, 105.7}, ["Colombia"] = {4, -72},
    ["Comoros"] = {-12.2, 44.3}, ["Congo"] = {-1, 15}, ["Costa Rica"] = {10, -84},
    ["Croatia"] = {45.2, 15.5}, ["Cuba"] = {21.5, -80}, ["Cyprus"] = {35, 33},
    ["Czechia"] = {49.8, 15.5}, ["Côte D’Ivoire"] = {8, -5}, ["Denmark"] = {56, 10},
    ["Djibouti"] = {11.5, 43}, ["Dominican Republic"] = {19, -70.7}, ["Ecuador"] = {-2, -77.5},
    ["Egypt"] = {27, 30}, ["El Salvador"] = {13.8, -88.9}, ["Equatorial Guinea"] = {2, 10},
    ["Eritrea"] = {15, 39}, ["Estonia"] = {59, 26}, ["Ethiopia"] = {8, 38},
    ["Finland"] = {64, 26}, ["France"] = {46, 2}, ["French Guiana"] = {4, -53},
    ["French Polynesia"] = {-15, -140}, ["Gabon"] = {-1, 11.8}, ["Gambia"] = {13.5, -16.6},
    ["Gaza Strip"] = {31.4, 34.3}, ["Georgia"] = {42, 43.5}, ["Germany"] = {51, 9},
    ["Ghana"] = {8, -2}, ["Gibraltar"] = {36.1, -5.4}, ["Greece"] = {39, 22},
    ["Greenland"] = {72, -40}, ["Grenada"] = {12.1, -61.7}, ["Guadeloupe"] = {16.3, -61.6},
    ["Guam"] = {13.5, 144.8}, ["Guatemala"] = {15.5, -90.3}, ["Guinea"] = {11, -10},
    ["Guinea-Bissau"] = {12, -15}, ["Guyana"] = {5, -59}, ["Honduras"] = {15, -86.5},
    ["Hong Kong"] = {22.3, 114.2}, ["Hungary"] = {47, 20}, ["Iceland"] = {65, -18},
    ["Indonesia"] = {-5, 120}, ["Iran"] = {32, 53}, ["Iraq"] = {33, 44},
    ["Ireland"] = {53, -8}, ["Isle Of Man"] = {54.3, -4.5}, ["Israel"] = {31.5, 34.8},
    ["Italy"] = {42.8, 12.8}, ["Jamaica"] = {18.3, -77.5}, ["Japan"] = {36, 138},
    ["Jersey"] = {49.3, -2.2}, ["Jordan"] = {31, 36}, ["Kazakhstan"] = {48, 68},
    ["Kenya"] = {1, 38}, ["Korea"] = {38.5, 127.3}, ["Kosovo"] = {42.6, 21},
    ["Kuwait"] = {29.5, 45.8}, ["Kyrgyzstan"] = {41, 75}, ["Laos"] = {18, 105},
    ["Latvia"] = {57, 25}, ["Lebanon"] = {33.8, 35.8}, ["Lesotho"] = {-29.5, 28.5},
    ["Liberia"] = {6.5, -9.5}, ["Libya"] = {25, 17}, ["Liechtenstein"] = {47.3, 9.5},
    ["Lithuania"] = {56, 24}, ["Luxembourg"] = {49.8, 6.2}, ["Macau"] = {22.2, 113.6},
    ["Macedonia"] = {41.8, 22}, ["Madagascar"] = {-20, 47}, ["Malawi"] = {-13.5, 34},
    ["Malaysia"] = {2.5, 112.5}, ["Mali"] = {17, -4}, ["Malta"] = {35.8, 14.6},
    ["Mauritania"] = {20, -12}, ["Mauritius"] = {-20.3, 57.6}, ["Mexico"] = {23, -102},
    ["Moldova"] = {47, 29}, ["Monaco"] = {43.7, 7.4}, ["Mongolia"] = {46, 105},
    ["Montenegro"] = {42.5, 19.3}, ["Morocco"] = {32, -5}, ["Mozambique"] = {-18.3, 35},
    ["Myanmar"] = {22, 98}, ["Namibia"] = {-22, 17}, ["Nepal"] = {28, 84},
    ["Netherlands"] = {52.5, 5.8}, ["New Caledonia"] = {-21.5, 165.5}, ["New Zealand"] = {-41, 174},
    ["Nicaragua"] = {13, -85}, ["Niger"] = {16, 8}, ["Nigeria"] = {10, 8},
    ["Norway"] = {62, 10}, ["Oman"] = {21, 57}, ["Pakistan"] = {30, 70},
    ["Panama"] = {9, -80}, ["Papua New Guinea"] = {-6, 147}, ["Paraguay"] = {-23, -58},
    ["Peru"] = {-10, -76}, ["Philippines"] = {13, 122}, ["Pitcairn Islands"] = {-25.1, -130.1},
    ["Poland"] = {52, 20}, ["Portugal"] = {39.5, -8}, ["Puerto Rico"] = {18.3, -66.5},
    ["Qatar"] = {25.5, 51.3}, ["Romania"] = {46, 25}, ["Russia"] = {60, 100},
    ["Rwanda"] = {-2, 30}, ["Saint Helena"] = {-16, -5.7}, ["Saint Lucia"] = {13.9, -61},
    ["Saint Maarten"] = {18.1, -63.1}, ["Saint Martin"] = {18.1, -64}, ["San Marino"] = {43.8, 12.4},
    ["Saudi Arabia"] = {25, 45}, ["Senegal"] = {14, -14}, ["Serbia"] = {44, 21},
    ["Sierra Leone"] = {8.5, -11.5}, ["Singapore"] = {1.4, 103.8}, ["Slovakia"] = {48.7, 19.5},
    ["Slovenia"] = {46.1, 14.8}, ["Somalia"] = {10, 49}, ["South Africa"] = {-29, 24},
    ["Spain"] = {40, -4}, ["Sri Lanka"] = {7, 81}, ["Sudan"] = {15, 30},
    ["Swaziland"] = {-26.5, 31.5}, ["Sweden"] = {62, 15}, ["Switzerland"] = {47, 8},
    ["Syria"] = {35, 38}, ["Taiwan"] = {23.5, 121}, ["Tajikistan"] = {39, 71},
    ["Tanzania"] = {-6, 35}, ["Thailand"] = {15, 100}, ["Togo"] = {8, 1.2},
    ["Trinidad And Tobago"] = {11, -61}, ["Tunisia"] = {34, 9}, ["Turkey"] = {39, 35},
    ["Turkmenistan"] = {40, 60}, ["Uganda"] = {1, 32}, ["Ukraine"] = {49, 32},
    ["United Arab Emirates"] = {24, 54}, ["United Kingdom"] = {54, -2}, ["United States"] = {38, -97},
    ["Uruguay"] = {-33, -56}, ["Uzbekistan"] = {41, 64}, ["Vatican City"] = {41.9, 12.5},
    ["Venezuela"] = {8, -66}, ["Vietnam"] = {16.2, 107.8}, ["Wallis And Futuna"] = {-13.3, -176.2},
    ["West Bank"] = {32, 35.3}, ["Western Sahara"] = {24.5, -13}, ["Yemen"] = {15, 48},
    ["Zambia"] = {-15, 30}, ["Zimbabwe"] = {-20, 30},
    -- City centres from USGS GNIS 2411534 (Redmond), UNGEGN city IDs
    -- 141, 2332, 1592, 1893 and NGA GNS -2017355 (Lagos).
    ["Redmond"] = {47.7, -122.1}, ["London"] = {51.5, -0.1}, ["Shanghai"] = {31.2, 121.5},
    ["Lagos"] = {6.5, 3.4}, ["Kaliningrad"] = {54.7, 20.5}, ["Dubai"] = {25.2, 55.3},
}

-- These fictional entities have no established physical coordinates in the
-- map data. Do not infer a continent from their names or procedural provinces.
-- A moderate 45-degree fallback is explicit until a map supplies its latitude.
local unknownLatitude = 45
local fictionalCountries = {
    ["Mare Silentio Company"] = true, ["Falklandia"] = true,
    ["Thielon Arcology"] = true, ["Panama Inc"] = true,
    ["Village of Islands"] = true,
}

local aliases = {
    ["uae"] = "United Arab Emirates", ["dhubay"] = "Dubai",
    ["dhubai"] = "Dubai", ["united states of america"] = "United States",
    ["usa"] = "United States", ["uk"] = "United Kingdom",
    ["north macedonia"] = "Macedonia", ["eswatini"] = "Swaziland",
    ["burma"] = "Myanmar", ["cote d'ivoire"] = "Côte D’Ivoire",
    ["ivory coast"] = "Côte D’Ivoire", ["sint maarten"] = "Saint Maarten",
}
local countryRegions = {}
-- Use the legacy region-slot order when a country occurs in several lists.
-- Procedurally selected regions are retained verbatim; this lookup is only for
-- explicit country metadata, which otherwise has no region of its own.
for i = 1, #regions do
    local region = regions[i]
    for _, country in ipairs(regionCountries[region]) do
        aliases[country:lower()] = country
        if not countryRegions[country] then countryRegions[country] = region end
    end
end

local function finiteNumber(value)
    if type(value) ~= "number" and type(value) ~= "string" then return nil end
    local number = tonumber(value)
    if number and number == number and number > -math.huge and number < math.huge then
        return number
    end
end

function Geography.Latitude(value)
    local latitude = finiteNumber(value)
    if latitude and latitude >= -90 and latitude <= 90 then return latitude end
end

function Geography.Longitude(value)
    local longitude = finiteNumber(value)
    if longitude and longitude >= -180 and longitude <= 180 then return longitude end
end

local function countryName(value)
    if type(value) ~= "string" then return nil end
    local name = value:match("^%s*(.-)%s*$")
    if name == "" then return nil end
    return aliases[name:lower()] or name
end

function Geography.Hash(game)
    game = game or {}
    local name = type(game.mapName) == "string" and game.mapName or ""
    local hash = 0
    for i = 1, #name do hash = hash + name:byte(i) end
    return hash + (finiteNumber(game.mapSizeX) or 0) + (finiteNumber(game.mapSizeZ) or 0)
end

function Geography.RegionByHash(hash)
    return regions[((finiteNumber(hash) or 0) % #regions) + 1]
end

function Geography.CountryByRegion(region, hash)
    local countries = regionCountries[region] or regionCountries.CityState
    return countries[(((finiteNumber(hash) or 0) * 69) % #countries) + 1]
end

function Geography.CountryLatitude(country)
    local name = countryName(country)
    if name and countryCoordinates[name] then
        return countryCoordinates[name][1], "country-fallback"
    end
    if name and fictionalCountries[name] then
        return unknownLatitude, "fictional-country-fallback"
    end
    return unknownLatitude, "unknown-country-fallback"
end

function Geography.IsDubaiMap(mapName)
    local name = type(mapName) == "string" and mapName:lower():gsub("[^a-z]", "") or ""
    return name:find("lastdayofdubai", 1, true) ~= nil
        or name:find("lastdayofdhubai", 1, true) ~= nil
end

-- metadata comes from the map archive (mosaic/location.lua), not a LuaUI
-- message. Explicit city latitude wins, then a known named map, then a country
-- representative latitude. A country-only override intentionally re-localizes
-- a reused map and therefore does not inherit the original named city's latitude.
function Geography.Resolve(game, metadata)
    game = game or {}
    metadata = type(metadata) == "table" and metadata or {}
    local hash = Geography.Hash(game)
    local region = Geography.RegionByHash(hash)
    local explicitCountry = countryName(metadata.country)
    local isDubaiMap = Geography.IsDubaiMap(game.mapName)
    local isDubai = isDubaiMap
        and (not explicitCountry or explicitCountry == "United Arab Emirates" or explicitCountry == "Dubai")
    local country = explicitCountry
        or (isDubai and "United Arab Emirates")
        or Geography.CountryByRegion(region, hash)
    if isDubai then
        region = "MiddleEast"
    elseif explicitCountry then
        region = countryRegions[country] or "Unknown"
    end
    local mapRegion = type(metadata.region) == "string" and regionCountries[metadata.region] and metadata.region or nil
    if mapRegion then region = mapRegion end
    local latitude = Geography.Latitude(metadata.latitude)
    local source = "map-metadata"
    if latitude == nil then
        if isDubai then
            -- Dubai: 25.252222 N (NGA GNS / UNGEGN), rounded for gameplay.
            -- https://ungegn.un.org/dashboard/cities/details?id=1893
            latitude, source = 25.2, "named-map"
        else
            latitude, source = Geography.CountryLatitude(country)
        end
    end
    -- Keep authored coordinates distinguishable from the legacy country pick.
    -- A region-only map can have a procedural country on another continent.
    local mapLongitude = Geography.Longitude(metadata.longitude)
    local coordinates = countryCoordinates[isDubai and "Dubai" or country]
    return {
        hash = hash, region = region, country = country, latitude = latitude,
        longitude = mapLongitude or (coordinates and coordinates[2]),
        source = source, isDubai = isDubai, isDubaiMap = isDubaiMap,
        mapCountry = explicitCountry, mapRegion = mapRegion, mapLongitude = mapLongitude,
        mapCity = type(metadata.city) == "string" and metadata.city or nil,
        mapProvince = type(metadata.province) == "string" and metadata.province or nil,
        mapDistrict = type(metadata.district) == "string" and metadata.district or nil,
    }
end

Geography.RegionCountries = regionCountries
Geography.UnknownLatitude = unknownLatitude
return Geography
