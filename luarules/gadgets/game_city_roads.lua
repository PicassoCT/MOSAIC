function gadget:GetInfo()
    return {name='City roads and addresses',desc='Deterministic plot addresses shared by map and game generation',author='MOSAIC contributors',license='GPL3',layer=10,enabled=true}
end
if not gadgetHandler:IsSyncedCode() then return false end
-- Gadgets have separate environments. Load descriptor dependencies here;
-- functions included by game_spawnCity are not globals in this gadget.
VFS.Include('scripts/lib_UnitScript.lua')
VFS.Include('scripts/lib_mosaic.lua')
VFS.Include('scripts/lib_staticstring.lua')
local roads=VFS.Include('scripts/lib_city_roads.lua')
local network, frozen, pending, addresses, mapNetwork
local config
local public={public=true}
local roadSurfaceNames={street=true,road=true,asphalt=true}
-- Cache API functions used by callbacks in this scope.
local mathCeil = math.ceil
local mathFloor = math.floor
local mathMax = math.max
local spGetGameRulesParam = Spring.GetGameRulesParam
local spGetGroundHeight = Spring.GetGroundHeight
local spGetGroundInfo = Spring.GetGroundInfo
local spGetGroundNormal = Spring.GetGroundNormal
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spSetGameRulesParam = Spring.SetGameRulesParam
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local spSetUnitTooltip = Spring.SetUnitTooltip
local spValidUnitID = Spring.ValidUnitID
local tableConcat = table.concat
local tableSort = table.sort

local function plot(id)
    local x=spGetUnitRulesParam(id,'city_plot_x')
    local z=spGetUnitRulesParam(id,'city_plot_z')
    if x and z then return x,z end
    local p=GG.BuildingTable and GG.BuildingTable[id]
    if p then return p.x,p.z end
    local x,_,z=spGetUnitPosition(id); return x,z
end
local function apply(id,a,descriptor)
    for _,k in ipairs({'plot_key','street_id','street_name','house_number','number_source','generation'}) do
        spSetUnitRulesParam(id,'city_'..k,a[k],public)
    end
    local x,z=plot(id)
    spSetUnitRulesParam(id,'city_plot_x',x,public)
    spSetUnitRulesParam(id,'city_plot_z',z,public)
    spSetUnitRulesParam(id,'city_sector',roads.sector(x,z,Game.mapSizeX,Game.mapSizeZ),public)
    spSetUnitTooltip(id,descriptor..' - '..a.street_name..' '..a.house_number..' ['..roads.sector(x,z,Game.mapSizeX,Game.mapSizeZ)..']')
    if GG.BuildingTable and GG.BuildingTable[id] then GG.BuildingTable[id].address=a end
end
local function register(id,business,title)
    local x,z=plot(id); if not x then return end
    local key=roads.key(x,z)
    local descriptor=title or (HouseDescriptor and HouseDescriptor(id,roads.hash(key),UnitDefs,business or {}) or 'House')
    local a=addresses[key] or (GG.BuildingTable and GG.BuildingTable[id] or {}).address
        or (GG.GeneratedCityAddresses or {})[key]
    if not a and spGetUnitRulesParam(id,'city_plot_key')==key then
        a={};for _,k in ipairs({'plot_key','street_id','street_name','house_number','number_source','generation'}) do a[k]=spGetUnitRulesParam(id,'city_'..k) end
        if not a.street_name or not a.house_number then a=nil end
    end
    if a then addresses[key]=a; apply(id,a,descriptor); return a end
    if frozen then
        a=roads.assign(network,{{x=x,z=z}})[key]
        -- Late new plots do not renumber established plots. Coordinate suffix
        -- prevents collisions without depending on who was built first.
        a.house_number=a.house_number..'/'..key
        addresses[key]=a; apply(id,a,descriptor); return a
    end
    pending[id]={x=x,z=z,key=key,descriptor=descriptor}
end
local function publish()
    GG.CityRoadNetwork=network
    local wire=roads.encode(network);local count=mathCeil(#wire/1024)
    for i=1,count do spSetGameRulesParam('city_roads_chunk_'..i,wire:sub((i-1)*1024+1,i*1024),public) end
    spSetGameRulesParam('city_roads_chunks',count,public)
    spSetGameRulesParam('city_roads_revision',(spGetGameRulesParam('city_roads_revision') or 0)+1,public)
    GG.UsedStreetNameCounterDict={}
    for _,r in ipairs(network.roads) do GG.UsedStreetNameCounterDict[r.name]=0 end
end
local function finalize()
    local plots,seen={},{}
    for _,p in pairs(pending) do
        if not seen[p.key] then seen[p.key]=true; plots[#plots+1]=p end
    end
    if not mapNetwork then
        local connectRegions=VFS.Include('scripts/lib_regional_roads.lua')
        local function blocked(x,z)
            local height=spGetGroundHeight and spGetGroundHeight(x,z)
            if height and height<=0 then return true end
            local slope
            if spGetGroundNormal then
                local _,_,_,s=spGetGroundNormal(x,z)
                slope=s
            end
            return (slope or 0)>0.2,slope,height
        end
        -- Reserve the central 75% of a lot while leaving room for streets
        -- between plots and diagonal approaches near their corners.
        network=roads.infer(plots,Game.mapSizeX,Game.mapSizeZ,blocked,config.game.culture,Game.mapName,
            mathMax(config.city.buildings.sizeX,config.city.buildings.sizeZ)*3/8,connectRegions)
        publish()
    end
    local assigned=roads.assign(network,plots)
    for key,a in pairs(assigned) do if not addresses[key] then addresses[key]=a end end
    for id,p in pairs(pending) do
        if spValidUnitID(id) and not spGetUnitIsDead(id) then apply(id,addresses[p.key],p.descriptor) end
    end
    pending={}; frozen=true
    GG.CityRoadNetworkFrozen=true
    spSetGameRulesParam('city_roads_frozen',1)
end
function gadget:Initialize()
    addresses=GG.CityPlotAddresses or {}; GG.CityPlotAddresses=addresses; pending={}; frozen=false
    config=getGameConfig();mapNetwork=false
    local retained=GG.CityRoadNetwork
    local ready=GG.CityRoadNetworkFrozen or spGetGameRulesParam('city_roads_frozen')==1
    if not retained and ready then
        local chunks={}
        for i=1,(spGetGameRulesParam('city_roads_chunks') or 0) do
            chunks[i]=spGetGameRulesParam('city_roads_chunk_'..i) or ''
        end
        if #chunks>0 then retained=roads.decode(tableConcat(chunks)) end
    end
    if retained and ready then
        network=retained;mapNetwork=true;frozen=true
    elseif VFS.FileExists('mosaic/roads.lua',VFS.MAP) then
        network=roads.normalize(VFS.Include('mosaic/roads.lua',nil,VFS.MAP));mapNetwork=true
    elseif Game.mapSizeX==8192 and Game.mapSizeZ==8192 and Game.mapName:lower():find('lastdayofdh?ubai') then
        network=roads.normalize(VFS.Include('scripts/city_roads/dhubai.lua'));mapNetwork=true
    else
        network=roads.normalize({schema=1,generation='game',roads={}})
        -- Maps that explicitly mark asphalt can provide authoritative terrain
        -- streets without a separate roads.lua. Old engines use a different
        -- return ordering, so locate the type name rather than an index.
        if Spring.GetGroundInfo and Spring.GetGroundHeight then
            local step=32;local nx,nz=mathFloor(Game.mapSizeX/step),mathFloor(Game.mapSizeZ/step);local mask,count={},0
            for z=1,nz do for x=1,nx do
                local px,pz=(x-0.5)*step,(z-0.5)*step
                local values={spGetGroundInfo(px,pz)};local name
                for _,v in ipairs(values) do if type(v)=='string' then name=v:lower();break end end
                if name and roadSurfaceNames[name] and spGetGroundHeight(px,pz)>0 then
                    mask[(z-1)*nx+x]=true;count=count+1
                end
            end end
            if count>0 then network=roads.trace(mask,nx,nz,step,config.game.culture,Game.mapName);mapNetwork=#network.roads>0 end
        end
    end
    local function reconcile()
        local ids={};for id in pairs(GG.BuildingTable or {}) do ids[#ids+1]=id end;tableSort(ids)
        for _,id in ipairs(ids) do
            if spValidUnitID(id) and not spGetUnitIsDead(id) then register(id) end
        end
        if not frozen and GG.CitySpawnComplete then finalize() end
    end
    GG.CityAddressService={Register=register,SetDescriptor=function(id,title) return register(id,nil,title) end,
        Reconcile=reconcile,NearestRoad=function(x,z) return roads.nearest(network,x,z) end}
    if not (retained and ready) then publish() else
        GG.CityRoadNetwork=network
        GG.UsedStreetNameCounterDict=GG.UsedStreetNameCounterDict or {}
        for _,road in ipairs(network.roads) do
            GG.UsedStreetNameCounterDict[road.name]=GG.UsedStreetNameCounterDict[road.name] or 0
        end
    end
    reconcile()
end
function gadget:GameFrame(frame)
    if not frozen and GG.CitySpawnComplete then finalize() end
end
function gadget:Shutdown()
    GG.CityAddressService=nil
end
