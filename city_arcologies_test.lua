-- Run from the repository root with Lua 5.1+.
VFS={Include=dofile}
local function loadEnv(path, env)
    setmetatable(env, {__index = _G})
    local f
    if setfenv then f = assert(loadfile(path)); setfenv(f, env)
    else f = assert(loadfile(path, 't', env)) end
    f()
    return env
end
local function noop() end
local shadowProperties=loadEnv('scripts/lib_mosaic.lua',{MOSAIC_CONFIG_ONLY=true})
local function count(t)
    local n = 0; for _ in pairs(t) do n = n + 1 end; return n
end
local function foreach(t, ...)
    local result, callbacks = {}, {...}
    for _, value in pairs(t) do
        for _, fn in ipairs(callbacks) do
            if value == nil then break end
            value = fn(value)
        end
        if value ~= nil then result[#result + 1] = value end
    end
    return result
end
local config = {city={buildings={maxMegaBuildings=12,sizeX=100,sizeY=100,sizeZ=100},alleys={sizeX=20,sizeZ=20}},game={culture='western'}}
local arcPieces, projectPieces = {10,20,30,40}, {110,120,130,140,150}
local groups = {Arcology = arcPieces, Project = projectPieces}
local pieceNames = {}
for i, id in ipairs(arcPieces) do pieceNames[id] = 'Arcology' .. i end
for i, id in ipairs(projectPieces) do pieceNames[id] = 'Project' .. i end

local function standalone(shared, id, opts)
    opts = opts or {}
    local shown, facadeLights, rules = {}, {}, {}
    local env = loadEnv('scripts/house_asian_standalone_script.lua', {
        GG = shared, unitID = id, unitDefID = 1, script = {}, Game = {},
        UnitDefs = {{name = opts.project and 'house_asian3' or 'house_asian1'}},
        include = noop, piece = function() return -1 end,
        GetSetSharedOneTimeResult = function(_, create) return create() end,
        getGameConfig = function() return config end,
        getBuildingRadianceShadowTypeTable=shadowProperties.getBuildingRadianceShadowTypeTable,
        getPieceTableByNameGroups = function() return opts.groups or groups end,
        Spring = {
            GetGaiaTeamID = function() return 0 end,
            SetUnitRulesParam = function(_,key,value) rules[key]=value end,
            GetUnitPieceList = function() return pieceNames end,
            GetUnitPieceMap = function() return {} end,
            GetUnitPosition = function() return opts.x or 99, 0, 0 end,
            GetUnitHealth = function() return 100,100,0,0,1 end,
            GetUnitPieceMatrix = function() return 1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1 end,
            GetUnitPieceInfo = function(_, piece)
                return {min={0,0,0}, max={10,10,(piece == 40 or piece == 130) and 3000 or 100}}
            end,
            SetUnitTooltip = noop,
        },
        StartThread = noop, Sleep = function(ms)
            if opts.onSleep then opts.onSleep(ms) end
        end,
        Show = noop, Hide = noop, hideAll = noop, SetRadiancePlaceables = noop,
        SetRadiancePiece=function(piece,visible,mode,preset)
            assert(mode=='lamp' and preset=='arcology_facade')
            facadeLights[piece]=visible and true or nil
        end,
        hideT=function(t) for _,piece in ipairs(t) do shown[piece]=nil end end,
        showT = function(t) for _, piece in ipairs(t) do shown[piece] = true end end,
        showTSubSubSpins = opts.selectParts or function() return {} end, maRa = opts.roll,
        showTSubSpins = function() return {} end,
        count = count, foreach = foreach, toString = tostring,
        getNthDictElement = function(t, n) return n, t[n] end,
        ViewShadowGameRelevant = function() return opts.filter or false end,
        isNearCityCenter = function() return opts.center or false end,
        isMapControlledBuildingPlacement = function() return opts.manual or false end,
        getDermenisticChance = function() return false end,
        getDeterministicStationaryUnitHash = function() return opts.x or 99 end,
        getDetermenisticMapHash = function() return 0 end,
        randChance = function() return opts.dual or false end,
    })
    loadEnv('scripts/lib_building_solid_shadow.lua',env)
    env.script.Create()
    env.buildBuilding()
    return env, shown, facadeLights, rules
end
local function containsAny(shown, pieces)
    for _, id in ipairs(pieces) do if shown[id] then return true end end
    return false
end

-- Arcology21 is landscaping until at least one of its four buildings appears.
do
    local pieces = {Arcology={210}, Project=projectPieces, Arcology21Sub={211,212,213,214}, Arcology21Spin={215}}
    pieceNames[210],pieceNames[215] = 'Arcology21','Arcology21Spin1'
    for i, id in ipairs(pieces.Arcology21Sub) do pieceNames[id]='Arcology21Sub'..i end
    local lib = loadEnv('scripts/lib_UnitScript.lua', {
        VFS={Include=noop}, GG={}, Game={mapSizeX=1000,mapSizeZ=1000}, unitID=1, Show=noop, Spin=noop,
        Spring={GetUnitPieceList=function() return pieceNames end, GetGameFrame=function() return 0 end},
    })
    for mask=0,31 do
        local bit=1
        local function roll()
            local selected=math.floor(mask/bit)%2==1
            bit=bit*2
            return selected
        end
        local house, shown, _, rules = standalone({},1,{
            groups=pieces, selectParts=lib.showTSubSubSpins, roll=roll, x=99,
        })
        assert(shown[210] and containsAny(shown,pieces.Arcology21Sub),'empty Arcology21 lot')
        local selected=count(shown)
        if mask%16==0 then
            assert(shown[215]==(mask==16 and true or nil),'spinner selection changed')
            assert(selected==(mask==16 and 3 or 2),'failed rolls need exactly one fallback')
        end
        for i,id in ipairs(pieces.Arcology21Sub) do
            if mask%16~=0 and shown[id] then assert(math.floor(mask/2^(i-1))%2==1,'extra building') end
        end
        assert(rules.mosaic_window_piece_count==selected,'missing facade geometry')
        house.hideHouse()
        assert(not next(shown),'raid left sub-buildings visible')
        house.showHouse()
        assert(count(shown)==selected and containsAny(shown,pieces.Arcology21Sub),'lost buildings after raid')
    end
end

-- Map-authored cities: all copies used to fail the same UnitDef-based chance.
local shared = {BuildingTable = {}}
for id = 1, 4 do
    shared.BuildingTable[id] = {}
    local _, shown, lights = standalone(shared, id, {manual = true})
    assert(count(lights)==(id<=3 and 1 or 0), "only selected arcologies should register uplights")
    for piece in pairs(lights) do assert(shown[piece] and pieceNames[piece]:match("^Arcology")) end
    assert(containsAny(shown, arcPieces) == (id <= 3), 'initial arcology minimum')
    assert(not shown[130], 'mega project unexpectedly selected')
end
assert(shared.StandaloneArcologyCount == 3)

-- Explicit Projects must not consume the minimum, even when center chance wins.
local projectShared = {BuildingTable = {}}
local _, projectShown = standalone(projectShared, 1, {project=true, center=true, x=1})
assert(containsAny(projectShown, projectPieces) and not containsAny(projectShown, arcPieces))
assert(projectShared.StandaloneArcologyCount == 0)

-- Additional selection varies by location for identical UnitDefs.
local _, extraArc = standalone(shared, 5, {center=true, x=1})
local _, extraProject = standalone(shared, 6, {center=true, x=99})
assert(containsAny(extraArc, arcPieces) and not containsAny(extraProject, arcPieces))

-- Shared counters may contain ineligible pieces with lower usage. Respect the
-- requested category, sparse candidate tables, filters, and suggested tie break.
local env = standalone(shared, 7, {project=true})
shared.GlobalPieceCounterArcology = {[10]=100, [20]=100, [40]=0, [110]=0}
assert(env.findLowestPieceInTableFromWithSuggestion(2, {[2]=10,[9]=20}) == 20)
assert(env.findLowestPieceInTableFromWithSuggestion(1, {[3]=10}) == 10)

-- A reserved plot stays an arcology outside the center, even after the minimum.
shared.BuildingTable[8] = {arcology=true}
local reserved, shown, facadeLights, rules = standalone(shared, 8, {filter=true, dual=true})
assert(count(facadeLights)==1,'dual Project body must not inherit the arcology accent')
local facade=next(facadeLights)
assert(pieceNames[facade]:match('^Arcology'))
local function checkWindowSources()
    assert(rules.mosaic_window_revision>0,'facade uplights disabled window capture')
    local found=false
    for i=1,rules.mosaic_window_piece_count do
        if rules['mosaic_window_piece_'..i]==facade then found=true end
    end
    assert(found,'illuminated arcology missing from independent material/window capture')
end
checkWindowSources()
reserved.hideHouse();assert(next(facadeLights)==nil,'raid hiding left architectural lights active')
assert(rules.mosaic_window_revision<0,'raid hiding left window capture active')
reserved.showHouse();assert(facadeLights[facade] and count(facadeLights)==1,'raid recovery lost the selected facade')
checkWindowSources()
assert(containsAny(shown, arcPieces) and containsAny(shown, projectPieces))
assert(not shown[40] and not shown[130], 'filtered mega model leaked back in')
local before = shared.StandaloneArcologyCount
reserved.script.Killed(1, 1)
assert(next(facadeLights)==nil,"dead arcology retained its architectural lights")
assert(shared.StandaloneArcologyCount == before - 1)

-- Another building may reach the mega cap during the staggered selection wait.
local capped = {BuildingTable = {[1]={arcology=true}}, MegaBuildingCount=11,
    GlobalPieceCounterArcology={[10]=100,[20]=100,[30]=100,[40]=0}}
local _, cappedShown = standalone(capped, 1, {onSleep=function(ms)
    if ms == 99 then capped.MegaBuildingCount = 12 end
end})
assert(not cappedShown[40] and capped.MegaBuildingCount == 12)

-- Actual city gadget with engine calls mocked. A non-Asian city gets three
-- full-size reserved plots; fillers and failed creates do not consume them.
local defs = {[1]={id=1,name='house_asian1'}, [2]={id=2,name='house_arab0'},
    [3]={id=3,name='house_ruin'}, [4]={id=4,name='house_western0'},
    [5]={id=5,name='house_asian0'}}
for a=1,4 do for b=a,4 do
    local id=#defs+1
    defs[id]={id=id,name='house_asian_split_'..a..'_'..b,
        customParams={house_asian_base='house_asian0'}}
end end
local byName = {}; for _, d in pairs(defs) do byName[d.name] = d end
local units, nextID, fail = {}, 100, false
local destroyed
local city = loadEnv('luarules/gadgets/game_spawnCity.lua', dofile('tests/fixtures/city_policy.lua')({
    GG = {}, gadget = {}, UnitDefs = defs, Game = {mapSizeX=1024,mapSizeZ=1024},
    gadgetHandler = {IsSyncedCode=function() return true end},
    VFS = {Include=function(path)
        if path == 'scripts/lib_city_ruins.lua' then return dofile(path) end
        if path == 'scripts/lib_house_asian_split.lua' then
            local env = {VFS={Include=dofile}}
            setmetatable(env, {__index=_G})
            local f
            if setfenv then f=assert(loadfile(path));setfenv(f,env)
            else f=assert(loadfile(path,'t',env)) end
            return f()
        end
    end}, include=function() return {} end,
    getGameConfig=function() return config end,
    getUnitDefNames=function() return byName end,
    getBuildingScrapHeapTypeTable=function() return {} end,
    getBuildingRuinTypeTable=function() return {} end,
    makeTable=function() return {} end,
    getCultureUnitModelTypes=function(culture)
        local houses={[4]=4};for id=5,#defs do houses[id]=id end
        -- Lifecycle asks for every culture; the western spawn lottery stays
        -- restricted to its original fixture pool.
        if culture=='international' then
            for id=1,3 do houses[id]=id end
        end
        return houses
    end,
    getHouseTypeIsInnerCityOnly=function() return {} end,
    removeDictFromDict=function(t) return t end,
    getHouseTypeLimitations=function() return {} end,
    getLoadAbleTruckTypes=noop, getRefugeeAbleTruckTypes=noop,
    getCultureDependantRandomOffsets=function() return {xRandOffset=0,zRandOffset=0} end,
    isMapControlledBuildingPlacement=function() return false end,
    isNearCityCenter=function() return false end,
    doesUnitExistAlive=function(id) return units[id] ~= nil end,
    randDict=function(pool)
        for id in pairs(pool) do
            assert(not (defs[id].customParams or {}).house_asian_base,
                'model variants changed city building-purpose probabilities')
        end
        return 4
    end,
    foreach=foreach, setHouseStreetNameTooltip=noop,
    Spring = {
        GetGaiaTeamID=function() return 0 end, GetGroundHeight=function() return 0 end,
        SetUnitAlwaysVisible=noop, SetUnitBlocking=noop,
        DestroyUnit=function(id) units[id]=nil;destroyed=id end,
        GetUnitDefID=function(id) return units[id].def end,
        GetUnitPosition=function(id) return units[id].x,0,units[id].z end,
        GetAllUnits=function() local t={};for id in pairs(units) do t[#t+1]=id end;return t end,
        CreateUnit=function(def,x,y,z)
            if fail then return nil end
            nextID=nextID+1; units[nextID]={def=def,x=x,z=z}; return nextID
        end,
    },
}))
local filler = city.spawnBuilding(4,0,0,true,true)
assert(units[filler].def == 4 and not city.GG.BuildingTable[filler].arcology)
fail = true; assert(city.spawnBuilding(4,100,100,true) == nil); fail = false
local arcIDs = {}
for i=1,3 do
    local id = city.spawnBuilding(4,100*i,100*i,true)
    arcIDs[i] = id
    assert(units[id].def == 1 and city.GG.BuildingTable[id].arcology)
end
local normal = city.spawnBuilding(4,500,500,true)
assert(units[normal].def == 4 and not city.GG.BuildingTable[normal].arcology)

-- Reconstruction no longer immediately respawns a missing BuildingTable unit.
-- tests/city_reconstruction_test.lua exercises the staged adapter and verifies
-- that the arcology reservation survives rubble, construction and completion.
assert(city.checkReSpawnHouses == nil, 'unconditional respawn bypass returned')

-- Manually placed arcologies are registered even in a non-Asian culture.
city.GG.BuildingTable = {}
assert(city.registerManuallyPlacedHouses(1) == count(units))
assert(city.GG.BuildingTable[arcIDs[2]])

-- Asian model choice is made before CreateUnit and committed only on success.
local groupCount=function() return count(city.GG.HouseAsianSplitState.used) end
fail=true
assert(city.spawnUnit(5,750,750)==nil and groupCount()==0)
fail=false
local split=city.spawnBuilding(5,750,750,true,true)
assert(defs[units[split].def].customParams.house_asian_base=='house_asian0')
assert(groupCount()==1 and city.GG.HouseAsianUnitPlans[split])
assert(city.GG.BuildingTable[split] and not city.GG.BuildingTable[split].arcology)
assert(city.registerManuallyPlacedHouses(2)==1, 'split omitted from house registration')
city.GG.houseHasSafeHouseTable={[split]=999}
units[999]={def=0}
city.gadget:UnitDestroyed(split,units[split].def,0,nil)
assert(destroyed==999 and not city.GG.houseHasSafeHouseTable[split], 'split lost safehouse occupancy cleanup')
assert(not city.GG.HouseAsianUnitPlans[split] and groupCount()==1,
    'destruction must release the per-unit plan, not the once-per-map preference')
print('PASS: arcology minimum, per-location chance, project identity, model pools, mega filters/cap, city plots and rebuilds')
