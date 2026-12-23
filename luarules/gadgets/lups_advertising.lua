function gadget:GetInfo()
    return {name="LUPS advertising panels", desc="Close-up glow on signs and blimp lights",
        author="MOSAIC contributors", license="GPL3", layer=1001, enabled=true}
end
if gadgetHandler:IsSyncedCode() then return false end

local spGetUnitPieceMap = Spring.GetUnitPieceMap
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetGameFrame = Spring.GetGameFrame
local spGetTeamUnitsByDefs = Spring.GetTeamUnitsByDefs
local spGetUnitDefID = Spring.GetUnitDefID
local spValidUnitID = Spring.ValidUnitID
local spGetSpectatingState = Spring.GetSpectatingState

local function polePanels(id)
    local map = spGetUnitPieceMap(id)
    if map then return {map.Add1, map.Add2} end
end

local function treePanels(id)
    local selected = spGetUnitRulesParam(id, "skytree_ad_panels")
    if not selected then return end
    local panels = {}
    for piece in selected:gmatch("%d+") do panels[#panels+1] = tonumber(piece) end
    return panels
end

local function billboardPanels(id)
    local map = spGetUnitPieceMap(id)
    if map then return {map.Panel} end
end

local function signpostPanels(id)
    local vertical = spGetUnitRulesParam(id, "advert_vertical")
    if vertical == nil then return end
    local map = spGetUnitPieceMap(id)
    if map then return {map.Backboard, vertical == 1 and map.Vertical or map.Stack} end
end

local function blimpLights(id)
    local map = spGetUnitPieceMap(id)
    if not map then return end
    local lights = {}
    for name, piece in pairs(map) do
        if name:match("^LightOn%d+$") then lights[#lights+1] = piece end
    end
    -- All beacons blink together. Read their shared state once per frame.
    local lastFrame, lit
    local function signalPiece(unit, piece)
        local frame = spGetGameFrame()
        if lastFrame ~= frame then
            lastFrame = frame
            lit = spGetUnitRulesParam(unit, "blimp_signal_lit") == 1
        end
        if lit then return piece end
    end
    return lights, signalPiece
end

local profiles = {
    [UnitDefNames.advert_billboard.id] = {panels=billboardPanels, strength=0.65},
    [UnitDefNames.advert_signpost.id] = {panels=signpostPanels, strength=0.65},
    [UnitDefNames.innercitydeco_inter1.id] = {panels=polePanels, strength=0.54},
    [UnitDefNames.innercitydeco_inter5.id] = {panels=treePanels, strength=0.52},
}
if UnitDefNames.advertising_blimp then
    profiles[UnitDefNames.advertising_blimp.id] = {
        panels=blimpLights, strength=1.0, screenStrength=0.65,
        screens={
            function(id) return spGetUnitRulesParam(id, "blimp_screen_a") end,
            function(id) return spGetUnitRulesParam(id, "blimp_screen_b") end,
        },
    }
end
local pending, effects = {}, {}
local lups, fullView

local function attach(handles, id, artwork, piece, strength, pieceSource)
    local fx = lups.AddParticles("UnitPieceLight", {
        unit=id, piecenum=piece, artwork=artwork,
        pieceSource=pieceSource, colormap={{1,1,1,strength}},
    })
    if fx and fx >= 0 then handles[#handles+1] = fx end
end

local function remove(id)
    pending[id] = nil
    if not effects[id] then return end
    for _,fx in ipairs(effects[id]) do lups.RemoveParticles(fx) end
    effects[id] = nil
end

local function register(id,defID)
    if profiles[defID] and not effects[id] then pending[id] = defID end
end

function gadget:UnitCreated(id,defID) register(id,defID) end
function gadget:UnitEnteredLos(id,team,ally,defID) register(id,defID or spGetUnitDefID(id)) end
function gadget:UnitLeftLos(id)
    if not (effects[id] or pending[id]) then return end
    -- A full-view spectator receives LOS events from both AIs. One team
    -- losing sight of a panel must not detach the spectator's light.
    if fullView then return end
    remove(id)
end
function gadget:UnitDestroyed(id) remove(id) end

-- UnitCreated can precede script.Create and the Skytree's visibility roll.
-- Once attached, LUPS handles projection, LOS, depth and the zoom fade.
function gadget:Update()
    local _, currentView
    if spGetSpectatingState then _, currentView = spGetSpectatingState() end
    if lups ~= GG.Lups or currentView ~= fullView then
        fullView = currentView
        self:Shutdown()
        lups = GG.Lups
        if lups and lups.HasParticleClass("UnitPieceLight") then
            for _,team in ipairs(Spring.GetTeamList()) do
                for defID in pairs(profiles) do
                    for _,id in ipairs(spGetTeamUnitsByDefs(team,defID) or {}) do register(id,defID) end
                end
            end
        end
    end
    if not next(pending) or not lups or not lups.HasParticleClass("UnitPieceLight") then return end
    for id,defID in pairs(pending) do
        if not spValidUnitID(id) then
            pending[id] = nil
        else
            local profile = profiles[defID]
            local panels, source = profile.panels(id)
            if panels then
                local handles = {}
                local artwork = "%"..defID..":0"
                for _,piece in pairs(panels) do
                    attach(handles, id, artwork, piece, profile.strength, source)
                end
                if profile.screens then
                    for _,screen in ipairs(profile.screens) do
                        attach(handles, id, artwork, nil, profile.screenStrength, screen)
                    end
                end
                effects[id], pending[id] = handles, nil
            end
        end
    end
end

function gadget:Shutdown()
    for id in pairs(effects) do remove(id) end
end
