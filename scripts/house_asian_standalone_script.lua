include "createCorpse.lua"
include "lib_OS.lua"
include "lib_mosaic.lua"
include "lib_building_solid_shadow.lua"
include "lib_physics.lua"
include "lib_UnitScript.lua"
include "lib_radiance_emitters.lua"

local placeablePlanner = GetSetSharedOneTimeResult("house_asian_standalone_placeable_planner", function()
    return VFS.Include("scripts/lib_house_asian_placeables.lua").withCatalogue(
        VFS.Include("scripts/house_asian_standalone_placeable_catalog.lua"))
end)
local placeGroundProps = placeablePlanner:bindPlacement({
    unitID=unitID, GG=GG, Game=Game, Spring=Spring,
    Move=Move, Turn=Turn, Show=Show, Sleep=Sleep,
    SetRadiancePlaceables=SetRadiancePlaceables,
})
local TablesOfPieceGroups = {}
local boolDebug = false

local GameConfig = getGameConfig()
local factor = 35
local heightoffset = 90   
local gaiaTeamID = Spring.GetGaiaTeamID()
local pieceNr_pieceName =Spring.GetUnitPieceList(unitID) 
local pieceName_pieceNr = Spring.GetUnitPieceMap(unitID)
local pieceToShow = nil
local toShowDict = {}
local ToShowTable = {}
local buildingClearanceReady = false
function GetBuildingClearancePieces()
    return buildingClearanceReady and ToShowTable or nil
end
local ArcoT= {}
local ProjectT = {}
local Mega = {}
local isArcology = false
local arcologyFacadePiece
local function setArcologyLighting(visible)
    if arcologyFacadePiece then
        SetRadiancePiece(arcologyFacadePiece, visible, 'lamp', 'arcology_facade')
    end
end
-- UnitDefs.name is the internal name; "Project" is the display name.
local isProject = UnitDefs[unitDefID].name == "house_asian3"
local arcologyMinimum = 3
GG.StandaloneArcologyCount = GG.StandaloneArcologyCount or 0
local Icon = piece("Icon")
local cubeDim = {
    length = factor * 22,
    heigth = factor * 14.44 + heightoffset,
    roofHeigth = 50
}

local buildingShadowProfile=getBuildingRadianceShadowTypeTable(UnitDefs)[unitDefID]
local emptyBuildingShadow={columns={},cellSize=16,levelHeight=1}
local buildingShadowColumns=emptyBuildingShadow
local buildingShadowReady,buildingShadowDead=false,false
function GetBuildingShadowColumns()
    local _,_,_,_,built=Spring.GetUnitHealth(unitID)
    -- hideHouse/showHouse switches to raid presentation; the physical house
    -- remains in place, just like the existing Asian/western column providers.
    if buildingShadowReady and not buildingShadowDead and built and built>=1 then
        return buildingShadowColumns
    end
    return emptyBuildingShadow
end

local function buildStandaloneShadowVoxels()
    -- Main meshes define the solid body. Optional spinners, rooftop furniture,
    -- elevators and distant ground placeables keep their visuals without
    -- widening the block. Both selected bodies of a dual project are retained.
    local mainPieces,selected,seen={},{},{}
    for _,group in ipairs({TablesOfPieceGroups.Arcology or {},TablesOfPieceGroups.Project or {}}) do
        for _,id in pairs(group) do mainPieces[id]=true end
    end
    for _,id in ipairs(ToShowTable) do
        if mainPieces[id] and not seen[id] then seen[id]=true;selected[#selected+1]=id end
    end
    if Spring.SetUnitRulesParam then
        Spring.SetUnitRulesParam(unitID, "house_icon_bodies", table.concat(selected, ","), {inlos=true})
    end
    if not buildingShadowProfile then return end
    local grid,reason=BuildSolidBuildingShadowColumns(unitID,selected,buildingShadowProfile)
    buildingShadowColumns=grid or emptyBuildingShadow
    buildingShadowReady=grid~=nil
    if not grid then Spring.Echo("Standalone building shadow unavailable for unit "..unitID..": "..tostring(reason)) end
end

local function registerStandaloneShadowVoxels()
    if GG.MarkBuildingShadowVolumeDirty then GG.MarkBuildingShadowVolumeDirty(unitID) end
end

local RoofTopPieces ={}
function registerRooftopSubPieces(pieceToShow)
    name = pieceNr_pieceName[pieceToShow].."Roof"
    if TablesOfPieceGroups[name] then
        for nr,id in pairs(TablesOfPieceGroups[name]) do
            RoofTopPieces[#RoofTopPieces +1] = id
        end
    end
end

function setArcologyProjectsName(id, isArcology)
    px, py, pz = Spring.GetUnitPosition(id)

    local names = {
        "Mega Haven",
        "Skybound Complex",
        "Giga Gardens",
        " Horizon Sprawl",
        "Echelon Tower",
        "Macropolis",
        "Stratos Heights",
        "Panorama City",
        "Prime Hive",
        "Vastara",
        "Infinite Plaza",
        "Titanium Reach",
        "Grand Nexus",
        "Skyline Citadel",
        "Ultra Blocks",
        "Terra Enclave",
        "Nimbus Crown",
        "Omega District",
        "Echo City",
        "Solaris Compound",
        "Evergrove Heights",
        "Sunfield Towers",
        "Greenhollow Expanse",
        "Willow Horizon",
        "Eden Nest",
        "Cedar Reach",
        "Maple Spire",
        "Timber Path Haven",
        "Lakeview Pinnacle",
        "Rosemary Stretch",
        "Oasis Rise",
        "Briar Canopy",
        "Silverleaf Plateau",
        "Fernspire Peaks",
        "Juniper Valley",
        "Forest Haven",
        "Mistvale Ridge",
        "Heatherview Crest",
        " Riverbend Sprawl",
        "Sunbluff Terrace",
        "Kowloon 2",
        "Oz.ean. Views",
        "Arcos Sancti",
        "Arcology",
        "Withering Heights",
        "Riverside Rebuild",
        "Todos Santos"
    }
    local descriptions = {}
    boolDoneShowing = false
    boolHouseHidden = false
    Icon = piece("Icon")

    if not isArcology then
        descriptions = {
            "Breathe fresh air, indoors only",
            "Vibrant green spaces, at a distance",
            "Sunshine guaranteed, through tinted glass",
            "Nature-inspired, steel-strong and secure",
            "Experience community, in private cubicles",
            "Escape the world, forever",
            "Live freely, in designated zones",
            "Skylights for all, high above",
            "Boundless views, art in concrete",
            "Luxury living, tightly monitored",
            "Eco-friendly concrete and recycled air",
            "Embrace nature, digitally rendered",
            "Your sanctuary, under constant care",
            "Reimagined countryside, vertical and walled",
            "Feel alive, but stay indoors",
            "Green spaces, seen from windows",
            "Open-air feel, indoors and safe",
            "Privacy assured, limited daylight",
            "Thriving community, curated interactions only",
            "Rediscover nature, in holographic parks",
            "Sector "..math.random(1,10).." lockdown after rogue anti-socials",
            "Neon District curfew extended again",
            "Unlicensed clones found in Sublevel 5",
            "Black Market implants spike in sales",
            "Cyber-hack wave hits Lower Spire",
            "Gang tensions rise in Neon Alley",
            "Firefight erupts over rooftop territories",
            "Unauthorized drones swarm Market Plaza",
            "Police outnumbered in Suburb 13",
            "Data-thefts surge across Core Blocks",
            "Synthetic trade sweeps through Red Zone",
            "Augment gangs clash over power cells",
            "Spire 22 hacked by vigilante groups",
            "Rogue android sightings in Old Metro",
            "Curfew violators flood Checkpoint A",
            "Memory heist reported in Hub Sector",
            "Energy riots spread in West Hive",
            "Biotech labs breached in Sector 9",
            "Illegal VR dens raid gone wrong",
            "Corp enforcers attacked by data thieves",
            "All reports of smog are exaggerated",
            "Unauthorized lights in Sector 12 ‘harmless’",
            "Noise detected in Sublevel? Just machinery!",
            "Power outages ‘routine maintenance only’",
            "Drone sightings completely under control",
            "Safety barriers purely precautionary measures",
            "Reports of android malfunctions unfounded",
            "Spire evacuations part of safety drills",
            "Rising noise is ‘neighborhood vibrancy’",
            "Extended curfew purely ‘for residents’ comfort’",
            "Security patrols increased for community joy",
            "Lower levels’ blackout ‘a festive surprise’",
            "Market lockdown ‘merely crowd control’",
            "Unauthorized shadows ‘just lighting effects’",
            "Drone squads ‘just optimizing airspace’",
            "Heat spikes in alleys ‘routine’",
            "Enhanced surveillance ‘for residents’ safety’",
            "Hologram glitches ‘due to upgrades’",
            "Increased curfews ‘to enhance nightlife’",
            "Bio-lab quarantine ‘a wellness initiativ"
        }
    else
        descriptions = {
            "Live safely, away from the chaos",
            "True peace, beyond the city’s noise",
            "Experience harmony, shielded from disorder",
            "Your sanctuary, far from the unrest",
            "Security guaranteed, beyond urban turmoil",
            "Breathe easy, in our sealed paradise",
            "Escape the streets, live in safety",
            "Perfect harmony, free from outside threats",
            "Your safe haven, isolated and secure",
            "Enjoy life, untouched by outer dangers",
            "Where the air is safe to breathe",
            "Safety you can trust, always enclosed",
            "Your oasis, far from the city’s reach",
            "Stay protected, where chaos can’t touch",
            "The world outside fades away here",
            "Built to last, shielded from everything",
            "Luxury living, safe and sound inside",
            "The refuge you deserve from the outside",
            "An untouched world, within strong walls",
            "Find true serenity, sealed from chaos",
            "Where calm prevails, and walls protect",
            "Enjoy the calm, beyond the outer risks",
            "Feel safe, far from the unpredictable",
            "A guarded paradise amidst a stormy world",
            "Insulated luxury, against outer mayhem",
            "Protected living, away from the unknown",
            "Here, security is our highest standard",
            "Discover safety, without a worry",
            "Built to withstand, sheltering you always",
            "Your escape, fortified and serene",
            "Life uninterrupted, beyond external threats",
            "Embrace safety, with every passing day",
            "A world within a world, just for you",
            "Feel secure, where others can’t reach",
            "Peace and quiet, sealed and protected",
            "Reclaim tranquility, away from the city",
            "Enclosed comfort, outside world-free",
            "Safety-first living, beyond outer borders",
            "Stay worry-free, inside our safe zone",
            "Protected, comfortable, and free of worry"
        }
       
    end
        name = names[(math.floor(px + py)% #names) +1] 
        description = descriptions[(math.floor(px + py + pz)% #descriptions) + 1] 
        if GG.CityAddressService then
            GG.CityAddressService.SetDescriptor(id, name .. ": " .. description)
        else
            Spring.SetUnitTooltip(id, name .. ": " .. description)
        end
end

function addToShowTable(element)
    ToShowTable[#ToShowTable + 1] = element
    toShowDict[element] = true
end


function addTableToShowTable(elements)
    for i = 1, #elements do
        addToShowTable(elements[i])
    end
end

-- Arcology21 is just the grounds. Its spinners are independent of the
-- buildings, so a non-empty list of accessories can still leave a vacant lot.
local function ensureArcology21Building(hash)
    local buildings = TablesOfPieceGroups.Arcology21Sub
    for _, id in ipairs(buildings) do
        if toShowDict[id] then return end
    end
    -- Use the plot hash without consuming another synced random number.
    local id = buildings[hash % #buildings + 1]
    addToShowTable(id)
    Show(id)
end

function initilization()
    ArcoT =  TablesOfPieceGroups["Arcology"]
    ProjectT =  TablesOfPieceGroups["Project"]
end

function filterOutMegaBuilding()
    ArcoT =  foreach(TablesOfPieceGroups["Arcology"], 
                    function (id)
                        if not Mega[id] then return id end
                    end)            

    ProjectT =  foreach(TablesOfPieceGroups["Project"], 
                    function (id)
                        if not Mega[id] then return id end
                    end)

    -- Preserve the weighting without putting excluded mega models back in.
    for i = 3, 5 do
        local id = TablesOfPieceGroups["Project"][i]
        if id and not Mega[id] then ProjectT[#ProjectT + 1] = id end
    end
end

if not GG.MegaBuildingCount then GG.MegaBuildingCount = 0 end


megaHeightDefinition = 2700
function fillMegaTable()
    foreach(TablesOfPieceGroups["Arcology"],
        function(id)
            pieceInfo = Spring.GetUnitPieceInfo ( unitID, id) 
            dim = {
                x= pieceInfo.max[1] - pieceInfo.min[1],
                y= pieceInfo.max[2] - pieceInfo.min[2],
                z= pieceInfo.max[3] - pieceInfo.min[3],

            }

            if dim.z > megaHeightDefinition then
                Mega[id] = true
            end
        end
        )

    foreach(TablesOfPieceGroups["Project"],
        function(id)
            pieceInfo = Spring.GetUnitPieceInfo ( unitID, id) 
            dim = {
                x= pieceInfo.max[1] - pieceInfo.min[1],
                y= pieceInfo.max[2] - pieceInfo.min[2],
                z= pieceInfo.max[3] - pieceInfo.min[3],
            }
            if dim.z > megaHeightDefinition then
                Mega[id] = true
            end
        end
        )
end

local pieceName_pieceNr = Spring.GetUnitPieceMap (unitID)
function script.Create()
    Spring.SetUnitRulesParam(unitID, "mosaic_window_revision", 0, {inlos=true})
    TablesOfPieceGroups = getPieceTableByNameGroups(false, true)

    fillMegaTable()
    ArcoT = TablesOfPieceGroups["Arcology"]
    ProjectT = TablesOfPieceGroups["Project"]
  
    StartThread(buildBuilding)
    StartThread(addGroundPlaceables)
end

function showOneDeterministic(T, index)
    if not T then
        echo("House arcology failed with no table")
        return
    end
    dice = (index % count(T)) + 1
    c = 0
    assert(T)
    for k, v in ipairs(T) do
        if k and v then
            c = c + 1
        end
        if c == dice then
            addToShowTable(v, "showOne", k)
            return v
        end
    end
end

function showOneOrNone(T)
    if maRa() then return end
    showOne(T)
end

function showNoneOrMany(T)
    if maRa() then  return showOneOrNone(T) end
    for k, v in pairs(T) do        
        if maRa() then
            addToShowTable(v, "showOne", k)            
        end
    end
end

function showOne(T)
    if not T then
        return
    end
    dice = math.random(1, count(T))
    c = 0
    assert(T)
    for k, v in pairs(T) do
        if k and v then
            c = c + 1
        end
        if c == dice then
            addToShowTable(v, "showOne", k)
            return v
        end
    end
end


function showSubs(pieceGroupName)
    local subName = pieceGroupName .. "Sub"
  --  Spring.Echo("SubGroupName "..subName)
    if TablesOfPieceGroups[subName] then
        showNoneOrMany(TablesOfPieceGroups[subName])
    end
end
PlaceableSimPos = piece("PlaceableSimPos")
local garbageSimPlaceable =  {
    [piece("Placeable046")] = true,
    [piece("Placeable045")] = true,
    [piece("Placeable44")] = true,
    [piece("Placeable043")] = true,
    [piece("Placeable42")] = true
}

local orgPieceParams = 
{
  pieces = {
          {name="SimCan1", typ = "can", spinner = "SimCanSpinner1", rotator= "SimCanRot1", mass=1.0, drag=0.9},
          {name="SimCan2", typ = "can", spinner = "SimCanSpinner2", rotator= "SimCanRot2", mass=1.0, drag=0.9},
          {name="SimBox1", typ = "box", mass=2.5, drag=0.85},
          {name="SimPaper1", typ = "paper", mass=0.2, drag=0.95, lift=0.1}
        },
      params = 
      {
        GRAVITY = -0.15,
        FLOOR_Y = 0,
        BOUND = {minX=-500, maxX=500, minY=0, maxY=250, minZ=-500, maxZ=500}
      },
      PlaceableSimPos= piece("PlaceableSimPos")
}

function addGroundPlaceables()
    -- Selection determines the actual facade extent, including dual projects.
    while not buildingClearanceReady do Sleep(100) end
    local available = {}
    for _, id in pairs(TablesOfPieceGroups.Placeable or {}) do
        if not toShowDict[id] then available[pieceNr_pieceName[id]] = id end
    end
    local halfExtent = cubeDim.length*3 + 2/placeablePlanner.catalogue.scale
    for _, id in ipairs(ToShowTable) do
        halfExtent=math.max(halfExtent,placeablePlanner.catalogue.buildings[pieceNr_pieceName[id]] or 0)
    end
    return placeGroundProps({
        seed=getDeterministicStationaryUnitHash(unitID), cell=cubeDim.length,
        pieces=available, halfExtent=halfExtent,
        roadWidth=(GameConfig.city.alleys or {}).sizeX,
        addToShowTable=addToShowTable,
        onPlaced=function(p)
            showSubs(p.name)
            GG.SimPlaceableCounter=GG.SimPlaceableCounter or 0
            if garbageSimPlaceable[p.id] and GG.SimPlaceableCounter<1 then
                GG.SimPlaceableCounter=GG.SimPlaceableCounter+1
                -- The simulator takes negated offsets in the rotated center's
                -- x/y plane; z is height. Keep the emitter at the placed prop.
                local _,uy=Spring.GetUnitPosition(unitID)
                StartThread(runGarbageSim, orgPieceParams, -p.x, p.z,
                    (p.ground-uy)/placeablePlanner.catalogue.scale+100)
            end
        end,
    })
end

if not GG.GlobalPieceCounterArcology then GG.GlobalPieceCounterArcology = {} end

function findLowestPieceInTableFromWithSuggestion(suggestedIndex, candidates)
    -- Counters are shared, but eligibility belongs to this request. Searching
    -- the whole counter table can select a Project for an Arcology (or a mega
    -- model excluded at this location).
    local pieces = {}
    for _, id in pairs(candidates) do pieces[#pieces + 1] = id end
    table.sort(pieces)
    assert(#pieces > 0, "No eligible standalone building pieces")
    local start = ((suggestedIndex - 1) % #pieces) + 1
    local selected, lowestCount = nil, math.huge
    for offset = 0, #pieces - 1 do
        local id = pieces[((start + offset - 1) % #pieces) + 1]
        local uses = GG.GlobalPieceCounterArcology[id] or 0
        if uses < lowestCount then
            selected, lowestCount = id, uses
        end
    end
    GG.GlobalPieceCounterArcology[selected] = lowestCount + 1
    return selected
end

-- One independent beacon pair per selected tower. Project5 has the bright
-- UVs on its second mesh. The other paired roofs use the first mesh.
local roofLights, registeredLights = {}, {}
local function drawBeacon(light)
    local visible = boolDoneShowing and not boolHouseHidden
    local lit = visible and light.on
    if lit then Show(light.bright) else Hide(light.bright) end
    if visible and not light.on then Show(light.dark) else Hide(light.dark) end
    SetObjectiveGlowSlot(light.slot, lit and light.bright or nil)
end

local function refreshBeacons()
    for _,light in ipairs(roofLights) do drawBeacon(light) end
end

local function lightPost(light, blinkTime)
    while true do
        Sleep(blinkTime)
        light.on = not light.on
        if boolDoneShowing and not boolHouseHidden then drawBeacon(light) end
    end
end

function pieceToShowLightBlink(pieceToShow)
    local name = pieceNr_pieceName[pieceToShow]
    local pair = name and TablesOfPieceGroups[name.."Light"]
    if not pair or not pair[1] or not pair[2] or registeredLights[pieceToShow] then return end
    registeredLights[pieceToShow] = true
    local bright = name == "Project5" and 2 or 1
    local light = {bright=pair[bright], dark=pair[3-bright], on=bright==1,
        slot="roof_beacon_"..(#roofLights+1)}
    roofLights[#roofLights+1] = light
    StartThread(lightPost, light, math.random(2,5)*500)
end

function buildBuilding()
    hideAll(unitID)
    Show(Icon)
    StartThread(buildAnimation)
    initilization()
    Sleep(3000)
    px, py, pz = Spring.GetUnitPosition(unitID)
    boolBuildingShadowIsGameRelevant = ViewShadowGameRelevant(px, pz, boolDebug) 
    --echo("Building "..unitID.." ViewShadowGameRelevant ".. toString(ViewShadowGameRelevant(px,pz)))
    local unitHash = getDeterministicStationaryUnitHash(unitID)
    local uniqueSleepMs = unitHash % 1000
    local restSleep = 6000 - uniqueSleepMs
    Sleep(uniqueSleepMs)
    local mapHash = getDetermenisticMapHash(Game)
    local hash = math.ceil(unitHash) + math.ceil(mapHash)

    -- Check the cap after the staggered sleep, immediately before selection.
    if boolBuildingShadowIsGameRelevant or GG.MegaBuildingCount >= GameConfig.city.buildings.maxMegaBuildings then
        filterOutMegaBuilding()
    end
    assert(count(ArcoT) > 0)
    assert(count(ProjectT) > 0)

    -- Reserve the first three arcology-capable standalones even on map-authored
    -- cities or outside the center. Additional ones retain a per-location 20%
    -- chance; getDermenisticChance hashes the UnitDef, identical for every copy.
    local building = (GG.BuildingTable and GG.BuildingTable[unitID])
        or (GG.CityConstructionSites and GG.CityConstructionSites[unitID] and GG.CityConstructionSites[unitID].data)
    local reserved = building and building.arcology
    isArcology = not isProject and (reserved or GG.StandaloneArcologyCount < arcologyMinimum
        or ((isNearCityCenter(px, pz, GameConfig) or isMapControlledBuildingPlacement())
            and hash % 100 < 20))
    if isArcology then
        GG.StandaloneArcologyCount = GG.StandaloneArcologyCount + 1
        if building then building.arcology = true end
    end

    isDualProjectOrMix = randChance(10)
    if isArcology  then
        pieceToShow = findLowestPieceInTableFromWithSuggestion( (hash % count(ArcoT)) + 1, ArcoT)
        arcologyFacadePiece = pieceToShow
        if Mega[pieceToShow] then     GG.MegaBuildingCount = GG.MegaBuildingCount  +1 end
        addToShowTable(pieceToShow)
        addTableToShowTable(showTSubSubSpins(pieceToShow, TablesOfPieceGroups, maRa, math.random(2,4)))
        if pieceNr_pieceName[pieceToShow] == "Arcology21" then ensureArcology21Building(hash) end
        registerRooftopSubPieces(pieceToShow)
        pieceToShowLightBlink(pieceToShow)
    else --Project
        pieceToShow = findLowestPieceInTableFromWithSuggestion((hash % count(ProjectT)) + 1, ProjectT)
        if Mega[pieceToShow] then     GG.MegaBuildingCount = GG.MegaBuildingCount  +1 end
        addToShowTable(pieceToShow)
        addTableToShowTable(showTSubSpins(pieceToShow, TablesOfPieceGroups, maRa, 2))
        registerRooftopSubPieces(pieceToShow)
        pieceToShowLightBlink(pieceToShow)
    end
    if isDualProjectOrMix then
        pieceToShow = findLowestPieceInTableFromWithSuggestion((hash  % count(ProjectT)) + 1 , ProjectT)
        
        if not Mega[pieceToShow] then
            addTableToShowTable(showTSubSpins(pieceToShow, TablesOfPieceGroups, maRa, 1))
            registerRooftopSubPieces(pieceToShow)
            addToShowTable(pieceToShow)
            pieceToShowLightBlink(pieceToShow)
        end     
    end

    if pieceToShow == TablesOfPieceGroups["Project"][1] or pieceToShow == TablesOfPieceGroups["Project"][2] then
        blockNumber = showOne(TablesOfPieceGroups["StandAloneLights"], unitID)
        if blockNumber then
            addToShowTable(blockNumber)
        end
    end
    setArcologyProjectsName(unitID, isArcology)
    if toShowDict[TablesOfPieceGroups["Arcology"][8]] then
            StartThread(placeElevators, TablesOfPieceGroups, 200, 20, toShowDict)
    end
    buildingClearanceReady = true
    if GG.MarkBuildingClearanceDirty then GG.MarkBuildingClearanceDirty(unitID) end
    Sleep(restSleep)
    Spring.SetUnitRulesParam(unitID, "roof_beacon_count", #roofLights, {inlos=true})
    boolDoneShowing = true
    showHouse()
    Hide(Icon)
    buildStandaloneShadowVoxels()
    registerStandaloneShadowVoxels()
    return
end





boolHouseHidden = false
local windowGeometryRevision = 0
local function updateWindowGeometryRevision(hidden)
    if not hidden then
        local seen,count={},0
        for _,id in ipairs(ToShowTable) do
            local name=pieceNr_pieceName[id] or ''
            -- Distant ground furniture has its own cascade emitters. It must not
            -- enlarge the facade capture, or windows become subpixel again.
            if not seen[id] and not name:lower():find('placeable',1,true) then
                seen[id]=true;count=count+1
                Spring.SetUnitRulesParam(unitID,'mosaic_window_piece_'..count,id,{inlos=true})
            end
        end
        Spring.SetUnitRulesParam(unitID,'mosaic_window_piece_count',count,{inlos=true})
    end
    windowGeometryRevision = windowGeometryRevision + 1
    Spring.SetUnitRulesParam(unitID, "mosaic_window_revision",
        hidden and -windowGeometryRevision or windowGeometryRevision, {inlos=true})
end
function showHouse()
    boolHouseHidden = false
    showT(ToShowTable)
    refreshBeacons()
    updateWindowGeometryRevision(false)
    SetRadiancePlaceables(ToShowTable, true)
    setArcologyLighting(true)
end

function hideHouse()
    boolHouseHidden = true
    hideT(ToShowTable)
    refreshBeacons()
    updateWindowGeometryRevision(true)
    SetRadiancePlaceables(ToShowTable, false)
    setArcologyLighting(false)
end

function buildAnimation()
    while boolDoneShowing == false do Sleep(100) end
    showT(ToShowTable)
    SetRadiancePlaceables(ToShowTable, true)
    setArcologyLighting(true)
end

function script.Killed(recentDamage, _)
    setArcologyLighting(false)
    buildingShadowDead=true
    buildingShadowReady=false
    buildingShadowColumns=emptyBuildingShadow
    registerStandaloneShadowVoxels()
    if isArcology then
        GG.StandaloneArcologyCount = math.max(0, GG.StandaloneArcologyCount - 1)
    end
    return 1
end

function script.StartMoving()
end

function script.StopMoving()
end

function script.Activate()
    return 1
end

function script.Deactivate()
    return 0
end

function traceRayRooftop(  vector_position, vector_direction)
    return  GetRayIntersectPiecesPosition(unitID, RoofTopPieces, vector_position, vector_direction)
end

-- Read by the synced rooftop movement controller.
function getRooftopPieces()
    return RoofTopPieces or {}
end
