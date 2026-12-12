--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
--
--  file:    ico_customicons.lua
--  author:  Dave Rodgers
--
--  Copyright (C) 2007.
--  Licensed under the terms of the GNU GPL, v2 or later.
--
--------------------------------------------------------------------------------
-- Scale native icons and apply optional local unit overrides. The engine
-- remains responsible for team tint, radar contacts, selection and fog.
function gadget:GetInfo()
    return {
        name = "CustomIcons",
        desc = "Sets custom unit icons",
        author = "trepan,BD,TheFatController,Floris",
        date = "Jan 8, 2007",
        license = "GNU GPL, v2 or later",
        layer = -100,
        enabled = true
    }
end

--------------------------------------------------------------------------------

if (gadgetHandler:IsSyncedCode()) then return false end

--------------------------------------------------------------------------------

local profiles = VFS.Include("gamedata/IconTypes.lua")
local iconScale = Spring.GetConfigFloat and Spring.GetConfigFloat("UnitIconScale", 1.05) or 1.05
local myPlayerID = Spring.GetMyPlayerID()
local spAddUnitIcon = Spring.AddUnitIcon
local spSetUnitDefIcon = Spring.SetUnitDefIcon
local iconTypes, bindings = {}, {}

-- Recoil replaces the previous icon data with a default dot on AddUnitIcon.
-- Record the bindings first, then rebind every user, including shared types.
local function indexUnits()
    for name, def in pairs(UnitDefNames) do
        local icon = def.iconType
        if profiles[icon] and icon ~= "default" and icon ~= "house" and icon ~= "residential_house" then
            bindings[def.id] = icon
        end
    end
    -- User files use <unit_name>_<scale>.png. Match the entire suffix so
    -- regular names with underscores cannot be mistaken for numeric scales.
    for _, directory in ipairs({"icons", "icons/inverted"}) do
        for _, file in ipairs(VFS.DirList(directory, "*.png")) do
            local name, suffix = file:lower():match("([^/\\]+)_([%d%.]+)%.png$")
            local size = tonumber(suffix)
            local def = size and size > 0 and UnitDefNames[name]
            if def then
                local icon = name .. ".user"
                profiles[icon] = {bitmap=file, size=size, distance=1, radiusadjust=false}
                bindings[def.id] = icon
            end
        end
    end
end

local function loadUnitIcons()
    for name, profile in pairs(profiles) do
        local file = profile.bitmap
        if file and name ~= "house" and name ~= "residential_house" then
            local sized = file:gsub("%.png$", tostring(profile.size) .. ".png")
            if VFS.FileExists(sized) then file = sized end
            if spAddUnitIcon(name, file, profile.size * iconScale, profile.distance, profile.radiusadjust) ~= false then
                iconTypes[name] = file
            end
        end
    end
    for defID, name in pairs(bindings) do
        if iconTypes[name] then spSetUnitDefIcon(defID, name) end
    end
end

function gadget:GotChatMsg(msg, playerID)
    if playerID ~= myPlayerID then return end
    local scale = tonumber(msg:match("^uniticonscale%s+([%d%.]+)%s*$"))
    if not scale or scale <= 0 or scale == iconScale then return end
    iconScale = scale
    Spring.SetConfigFloat("UnitIconScale", scale)
    loadUnitIcons()
end

function gadget:Initialize()
    gadgetHandler:RegisterGlobal("GetIconTypes", function() return iconTypes end)
    indexUnits()
    loadUnitIcons()
end

-- The printer dock's departing ship is an animated piece, not a unit.
-- Only this marker needs a separate draw. Query the Gaia dock index once
-- per second and follow the piece while both it and its parent are visible.
local dock = UnitDefNames.objective_printerdock
if not dock then return end
local spGetGameFrame = Spring.GetGameFrame
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetUnitPiecePosDir = Spring.GetUnitPiecePosDir
local spGetUnitPosition = Spring.GetUnitPosition
local spIsPosInLos = Spring.IsPosInLos
local spGetMiniMapRotation = Spring.GetMiniMapRotation
local gaia = Spring.GetGaiaTeamID()
local docks, nextRefresh, boatSize = {}, 0, 0

function gadget:DrawInMiniMap(width, height)
    local frame = spGetGameFrame()
    if frame >= nextRefresh then
        nextRefresh = frame + 30
        docks = Spring.GetTeamUnitsByDefs(gaia, dock.id) or {}
        boatSize = Spring.GetConfigFloat("MinimapIconScale", 3.5) * 1.5
    end
    for _, id in ipairs(docks) do
        local piece = spGetUnitRulesParam(id, "dock_boat_piece")
        if piece and piece >= 0 then
            local x,y,z = spGetUnitPiecePosDir(id, piece)
            local _, fullView = Spring.GetSpectatingState()
            local ally = Spring.GetMyAllyTeamID()
            if x and x >= 0 and z >= 0 and x <= Game.mapSizeX and z <= Game.mapSizeZ
                and (fullView or spIsPosInLos(x,y,z,ally)) then
                local dx,_,dz = spGetUnitPosition(id)
                local sx, sy = width/Game.mapSizeX, height/Game.mapSizeZ
                local r = boatSize * iconScale * (width*height/40000)^0.25
                -- Keep the anchor readable while the hull is still in port.
                if dx and ((x-dx)*sx)^2 + ((z-dz)*sy)^2 > (2*r)^2 then
                    local px, py = x*sx, height-z*sy
                    if spGetMiniMapRotation and math.cos(spGetMiniMapRotation() or 0) < 0 then
                        px, py = width-px, height-py
                    end
                    gl.Color(Spring.GetTeamColor(gaia))
                    gl.Texture("icons/minimap/boat.png")
                    gl.TexRect(px-r,py-r,px+r,py+r)
                    gl.Texture(false)
                    gl.Color(1,1,1,1)
                end
            end
        end
    end
end
