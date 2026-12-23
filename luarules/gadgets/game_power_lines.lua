function gadget:GetInfo()
    return {
        name = "Neighbourhood distribution lines",
        desc = "Roadside pole runs and service connections to nearby homes",
        author = "MOSAIC contributors", license = "GNU GPL, v2 or later",
        layer = 15, enabled = true,
    }
end

local changed = "CityPowerLinesChanged"
local poleTypes = {}
for id, def in pairs(FeatureDefs) do
    if def.customParams and def.customParams.utility_pole then poleTypes[id] = true end
end
if not next(poleTypes) then return false end

if not gadgetHandler:IsSyncedCode() then
    if not gl or not gl.CreateList or (Platform and Platform.isHeadless) then return false end
    return VFS.Include("scripts/lib_power_line_render.lua", nil, VFS.ZIP)(gadget, poleTypes, changed)
end

local config = VFS.Include("scripts/lib_mosaic.lua",
    setmetatable({MOSAIC_CONFIG_ONLY=true}, {__index=getfenv(1)}))
local houses = config.getCivilianHouseTypeTable(UnitDefs)
local planner = VFS.Include("scripts/lib_power_lines.lua")
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitPiecePosDir = Spring.GetUnitPiecePosDir
local spGetUnitDefID = Spring.GetUnitDefID
local spGetGroundNormal = Spring.GetGroundNormal
local spCreateFeature = Spring.CreateFeature
local spGetFeaturePosition = Spring.GetFeaturePosition
local spSetFeatureRulesParam = Spring.SetFeatureRulesParam
local spGetFeatureRulesParam = Spring.GetFeatureRulesParam
local spGetHeadingFromVector = Spring.GetHeadingFromVector
local spGetFeatureDefID = Spring.GetFeatureDefID
local spSetFeatureAlwaysVisible = Spring.SetFeatureAlwaysVisible
local spDestroyFeature = Spring.DestroyFeature
local spGetGameFrame = Spring.GetGameFrame
local min, max, floor, sort = math.min, math.max, math.floor, table.sort
local terrain = {
    x=Game.mapSizeX, z=Game.mapSizeZ, seed=Game.mapName, ground=Spring.GetGroundHeight,
    level=function(x,z)
        local _, ny = spGetGroundNormal(x,z)
        return ny and ny > .91
    end,
}
local public = {public=true}
local maskPath = "mapconfig/border_city/roads.lua"
if VFS.FileExists(maskPath,VFS.MAP) then
    local mask = VFS.Include(maskPath,nil,VFS.MAP)
    if mask and mask.rows and mask.cell and mask.size == terrain.x and mask.size == terrain.z then
        terrain.asphalt = function(x,z)
            local left,right = floor((x-3)/mask.cell),floor((x+3)/mask.cell)
            for row=floor((z-3)/mask.cell)+1,floor((z+3)/mask.cell)+1 do
                local spans = mask.rows[row]
                if not spans then return true end
                for i=1,#spans,2 do
                    if spans[i] > right then break end
                    if spans[i+1] >= left then return true end
                end
            end
            return false
        end
    end
end
local state = planner.new()
local pending, drops, incoming = {}, {}, {}
local ready, due = false, nil

-- Attach the service to a real roof nearest the terminal. Some standalone
-- structures have no roof sockets, so use their central facade instead.
local function socket(h,p)
    -- unit_script installs these accessors after gadget files are loaded.
    local env = Spring.UnitScript.GetScriptEnv(h.id)
    local roofs
    if env and env.getRooftopPieces then
        Spring.UnitScript.CallAsUnit(h.id,function() roofs = env.getRooftopPieces() end)
    end
    local x,y,z, best, chosen
    if roofs then
        for _, piece in pairs(roofs) do
            if type(piece) == "number" and (not env.IsBuildingPieceVisible or env.IsBuildingPieceVisible(piece)) then
                local px,py,pz = spGetUnitPiecePosDir(h.id,piece)
                if px and py > h.y+10 then
                    local d = (p.x-px)^2+(p.z-pz)^2
                    if not best or d < best or (d == best and piece < chosen) then
                        x,y,z,best,chosen = px,py,pz,d,piece
                    end
                end
            end
        end
    end
    if x then return x,y,z end
    return h.x, h.y+min(28,max(13,(Spring.GetUnitHeight(h.id) or 34)*.6)), h.z
end

local function setDrop(h, terminal, slot)
    local x,y,z = socket(h,terminal)
    local id = terminal.id
    drops[h.id] = {pole=id,slot=slot}
    spSetFeatureRulesParam(id,"drop_home"..slot,h.id,public)
    spSetFeatureRulesParam(id,"drop_x"..slot,x,public)
    spSetFeatureRulesParam(id,"drop_y"..slot,y,public)
    spSetFeatureRulesParam(id,"drop_z"..slot,z,public)
end

local function place(h)
    local line, model = planner.plan(state,h,GG.CityRoadNetwork,terrain)
    if not line then return end
    for i,p in ipairs(line) do
        local a, b = line[max(1,i-1)], line[min(#line,i+1)]
        local heading = spGetHeadingFromVector(b.x-a.x,b.z-a.z)
        p.id = spCreateFeature(model,p.x,p.y,p.z,heading,-1)
        if not p.id then
            for j=1,i-1 do spDestroyFeature(line[j].id) end
            return
        end
        spSetFeatureAlwaysVisible(p.id,true)
    end
    for i=1,#line-1 do
        local a, b = line[i].id, line[i+1].id
        spSetFeatureRulesParam(a,"power_next",b,public)
        incoming[b] = a
    end
    local terminal, homes = planner.connect(state,line,terrain)
    for i,home in ipairs(homes) do setDrop(home,terminal,i) end
    return true
end

function gadget:UnitCreated(id, defID)
    if not houses[defID] then return end
    pending[id] = true
    if ready and not due then due = spGetGameFrame()+120 end
end

function gadget:UnitDestroyed(id,defID)
    if not houses[defID] then return end
    pending[id] = nil
    local plot = state.byID[id]
    if plot then
        plot.id = nil
        state.byID[id] = nil
    end
    local link = drops[id]
    if not link then return end
    drops[id] = nil
    if poleTypes[spGetFeatureDefID(link.pole)] then
        spSetFeatureRulesParam(link.pole,"drop_home"..link.slot,0,public)
        SendToUnsynced(changed)
    end
end

function gadget:FeatureDestroyed(id)
    local previous = incoming[id]
    if previous and poleTypes[spGetFeatureDefID(previous)] then
        spSetFeatureRulesParam(previous,"power_next",0,public)
    end
    incoming[id] = nil
    if state.poles[id] then
        state.poles[id] = nil
        SendToUnsynced(changed)
    end
end

local function assemble()
    local batch = {}
    for id in pairs(pending) do
        local x,y,z = spGetUnitPosition(id)
        if x and houses[spGetUnitDefID(id)] then
            batch[#batch+1] = {x=x,y=y,z=z,id=id,radius=66}
        end
    end
    pending, due = {}, nil
    sort(batch,function(a,b)
        if a.x ~= b.x then return a.x < b.x end
        if a.z ~= b.z then return a.z < b.z end
        return a.id < b.id
    end)
    local candidates = {}
    for _,h in ipairs(batch) do
        if planner.add(state,h) and not state.restoring then candidates[#candidates+1] = h end
    end
    state.restoring = false
    local newLines = false
    for _,h in ipairs(candidates) do
        if place(h) then newLines = true end
    end
    if newLines then SendToUnsynced(changed) end
end

function gadget:Initialize()
    for _,id in ipairs(Spring.GetAllUnits()) do self:UnitCreated(id,spGetUnitDefID(id)) end
    -- Restore occupancy and link ownership after a LuaRules reload.
    for _,id in ipairs(Spring.GetAllFeatures()) do
        if poleTypes[spGetFeatureDefID(id)] then
            state.restoring = true
            local x,y,z = spGetFeaturePosition(id)
            planner.reserve(state,{x=x,y=y,z=z,id=id,pole=true})
            local successor = spGetFeatureRulesParam(id,"power_next")
            if successor and successor > 0 then incoming[successor] = id end
            for i=1,3 do
                local home = spGetFeatureRulesParam(id,"drop_home"..i)
                if home and home > 0 then drops[home] = {pole=id,slot=i} end
            end
        end
    end
end

function gadget:GameFrame(frame)
    if not ready then
        if not GG.CityRoadNetworkFrozen or not GG.CityRoadNetwork then return end
        ready, due = true, frame+300
    end
    if due and frame >= due then assemble() end
end
