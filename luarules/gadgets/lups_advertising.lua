function gadget:GetInfo()
    return {name="LUPS advertising panels", desc="Close-up glow on signs, lights, objectives, standalone icons and hot tank wrecks",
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
local spIsUnitInView = Spring.IsUnitInView
local spGetUnitIsCloaked = Spring.GetUnitIsCloaked
local spGetUnitNoDraw = Spring.GetUnitNoDraw
local spGetUnitTransporter = Spring.GetUnitTransporter
local cloudConfig

local function polePanels(id)
    local map = spGetUnitPieceMap(id)
    if map then return {map.Add1, map.Add2} end
end

local function treePanels(id)
    local selected = spGetUnitRulesParam(id, "skytree_ad_panels")
    if not selected then return end
    local panels = {}
    for piece in selected:gmatch("%d+") do panels[tonumber(piece)] = 1 end
    return function() return panels end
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
        if name:match("^LightOn%d+$") then lights[piece] = 1 end
    end
    -- Every beacon follows the same switch. The two ads still change independently.
    return function(unit)
        if spGetUnitRulesParam(unit, "blimp_signal_lit") == 1 then return lights end
    end
end

local profiles = {
    [UnitDefNames.advert_billboard.id] = {panels=billboardPanels, strength=0.65},
    [UnitDefNames.advert_signpost.id] = {panels=signpostPanels, strength=0.65},
    [UnitDefNames.innercitydeco_inter1.id] = {panels=polePanels, strength=0.54},
    [UnitDefNames.innercitydeco_inter5.id] = {panelSet=treePanels, strength=0.52},
}
if UnitDefNames.advertising_blimp then
    profiles[UnitDefNames.advertising_blimp.id] = {
        panelSet=blimpLights, strength=1.0, screenStrength=0.65,
        screens={
            function(id) return spGetUnitRulesParam(id, "blimp_screen_a") end,
            function(id) return spGetUnitRulesParam(id, "blimp_screen_b") end,
        },
    }
end
-- Only dedicated luminous meshes belong here. Whole buildings, smoke, the
-- cold side of signal pairs and the final cooled ship hull never bloom.
local objectiveGlows = {
    objective_airport = {pieces={SwitchLight=1.0}, slots={airport_navigation=1.0}},
    objective_geoengineering = {pieces={BlinkyLight=1.0}},
    objective_refugeecamp = {pieces={SigLightOn=1.0}},
    objective_artificialglacier = {pieces={Logo=0.6}},
    objective_pumpstation = {
        pieces={Igniter=0.35, FireRotor=0.22, Flame=0.24, Flames=0.25,
            FlameA=0.28, FlameB=0.28, FlameC=0.28, Explosion=0.12},
        slots={pump_signal=1.0, pump_night=0.55},
    },
    objective_industrialcomplex = {
        pieces={Lava=0.42, Weld=0.8, ArcWeld=0.85, Spark=0.85, CoolDown=0.25},
        slots={lava_stream_a=0.5, lava_stream_b=0.5},
    },
    objective_printerdock = {
        pieces={WeldSpot=0.9, Arm1Drop=0.8, Arm2Drop=0.8, Arm3Drop=0.8, Arm4Drop=0.8,
            Slice=0.35, Slice1Sub=0.35, CoolDown=0.2},
    },
    objective_spaceport = {
        pieces={turbineHot=0.5, LaunchCone=0.16, LandCone=0.16, RocketFusionPlume=0.24,
            GroundHeatedGasRing=0.15, FireFlower=0.14, CrawlerBoosterGasRing=0.12,
            RocketThrustPillar=0.2, RocketPlume=0.14, RocketPlumeA=0.14},
    },
}
for name, profile in pairs(objectiveGlows) do
    local def = UnitDefNames[name]
    if def then profiles[def.id] = profile end
end
-- Keep the shared raid board, its markers and linked sleeper network out of
-- the mask. Only light persistent details, never progress segments, blinking
-- meshes, flying data or large area-of-effect circles. gl.UnitPiece ignores Hide.
local standaloneIcons = {
    deaddropicon = {Rotor1=0.24, Rotor2=0.22, Rotor5=0.26, Rotor9=0.28},
    destroyedobjectiveicon = {Text1=0.20, Text2=0.20},
    interrogationicon = {Ring1=0.26, Ring2=0.26, Ring3=0.20},
    icon_investigation = {Ring1=0.26, Ring2=0.26, Ring3=0.20},
    recruitcivilian = {civbodyup=0.25, civbodydown=0.25},
    stealvehicleicon = {Rotor=0.28},
    icon_bribe = {DollarSign=0.25, PercentCircle=0.20},
    icon_socialengineering = {Rotor=0.20, PercentRing=0.24},
    icon_blackout = {Spinner=0.28, PercentRing=0.24},
    icon_cybercrime = {center=0.32},
    icon_hijacksatellite = {center_ncl1_1=0.16},
    icon_emc = {center=0.18},
    icon_cameradeception = {center=0.22},
    icon_honeypot = {rim=0.26, core=0.22},
}
local iconVersion = (Engine and Engine.version) or "0"
local rawIcons = (tonumber(iconVersion:match("^(%d+%.?%d*)")) or 0) > 105
for name, pieces in pairs(standaloneIcons) do
    local def = UnitDefNames[name]
    if def then
        profiles[def.id] = {
            icon=pieces, shading="%"..def.id..":1",
            translateOnly=rawIcons and name ~= "icon_emc",
        }
    end
end
local waitingForFire = {}
local pending, effects = {}, {}
local lups, fullView

-- Generous world-space reach from the unit origin, including tower height
-- and panel animation. Leave free-moving objective pieces and raw icons unbounded.
local function mountedLights()
    return {maxPieceOffset=1024}
end

local function add(handles, options)
    options.maxPieceOffset = handles.maxPieceOffset
    local fx = lups.AddParticles("UnitPieceLight", options)
    if fx and fx >= 0 then handles[#handles+1] = fx end
end

local function attach(handles, id, artwork, piece, strength, pieceSource)
    add(handles, {
        unit=id, piecenum=piece, artwork=artwork,
        pieceSource=pieceSource, colormap={{1,1,1,strength}},
    })
end

local function objectivePieces(unit)
    if GG.GetObjectiveRadiancePieces then return GG.GetObjectiveRadiancePieces(unit) end
end

local function objectiveStyle(profile, map)
    local strengths = {}
    for name, piece in pairs(map) do
        local family = name:match("^(.-)%d+$") or name
        strengths[piece] = profile.pieces[family]
    end
    -- The volume renderer hides its source mesh. Draw it only into the bloom
    -- mask, tinted by the preset, and let the heat die away with the volume.
    cloudConfig = cloudConfig or VFS.Include("luarules/gadgets/include/cloud_volume_config.lua")
    local presets, curve = cloudConfig.presets, cloudConfig.Curve
    local gameSpeed = Game.gameSpeed
    return function(piece, record, frame)
        local strength = strengths[piece]
        if not strength or record.mode ~= "cloud" then return strength end
        local preset = presets[record.preset]
        if not preset or preset.emission <= 0 then return end
        local age = (frame - record.born) / gameSpeed
        local heat = curve(preset.emissionCurve, age, 1)
        if heat > 0 then return strength * heat * curve(preset.opacityCurve, age, 1), preset.hot end
    end
end

local function attachObjective(id, artwork, profile)
    -- All instances of a unit definition have the same piece indices.
    if not profile.style then
        local map = spGetUnitPieceMap(id)
        if not map then return end
        profile.style = objectiveStyle(profile, map)
    end
    local handles = {}
    add(handles, {
        unit=id, artwork=artwork, colormap={{1,1,1,1}},
        pieceSetSource=objectivePieces, pieceStyle=profile.style,
    })
    if profile.slots then
        for slot, strength in pairs(profile.slots) do
            attach(handles, id, artwork, nil, strength, function(unit)
                return spGetUnitRulesParam(unit, slot)
            end)
        end
    end
    return handles
end

local function pieceStrength(_, strength) return strength end

local function attachIcon(id, artwork, profile)
    if not profile.source then
        local map = spGetUnitPieceMap(id)
        if not map then return end
        local lit = {}
        for name, strength in pairs(profile.icon) do
            if map[name] then lit[map[name]] = strength end
        end
        if not next(lit) then return {} end
        -- Recoil's transparent renderer sets NoDraw deliberately. Mirror its
        -- visibility gates here, with LOS and strategic zoom handled by LUPS.
        profile.source = function(unit)
            if spIsUnitInView(unit) and not spGetUnitIsCloaked(unit)
                and spGetUnitRulesParam(unit, "raid_interior_hidden") ~= 1 then
                return lit
            end
        end
    end
    local handles = {}
    add(handles, {
        unit=id, artwork=artwork, shading=profile.shading, translateOnly=profile.translateOnly,
        colormap={{1,1,1,1}}, pieceSetSource=profile.source, pieceStyle=pieceStrength,
    })
    return handles
end

local function attachPanels(id, artwork, profile)
    local handles = mountedLights()
    if profile.panelSet then
        -- One handle per set, with the original mesh, artwork and fade per panel.
        local source = profile.panelSet(id)
        if not source then return end
        add(handles, {
            unit=id, artwork=artwork, colormap={{1,1,1,profile.strength}},
            pieceSetSource=source, pieceStyle=pieceStrength,
        })
    else
        local panels = profile.panels(id)
        if not panels then return end
        for _, piece in pairs(panels) do
            attach(handles, id, artwork, piece, profile.strength)
        end
    end
    if profile.screens then
        for _,screen in ipairs(profile.screens) do
            attach(handles, id, artwork, nil, profile.screenStrength, screen)
        end
    end
    return handles
end

-- Each base can be at a different point in the chase. Cache the eight
-- active sets by mask across all bases, including spectators joining mid-cycle.
local function attachBase(id, _, profile)
    if not profile.source then
        local map = spGetUnitPieceMap(id)
        if not map then return end
        local signals, runners, phases = {}, {}, {}
        for name, piece in pairs(map) do
            local index = name:match("^LightOn(%d+)$")
            if index then
                signals[piece] = 2 ^ (tonumber(index) - 1)
            elseif name:match("^Race%d+$") then
                runners[piece] = 0.55
            end
        end
        profile.source = function(unit)
            if spGetUnitNoDraw(unit) then return end
            local mask = spGetUnitRulesParam(unit, "armybase_signal_mask")
            if not mask then return end
            if phases[mask] then return phases[mask] end
            local lit = {}
            for piece, strength in pairs(runners) do lit[piece] = strength end
            for piece, flag in pairs(signals) do
                if mask % (2 * flag) >= flag then lit[piece] = 1 end
            end
            phases[mask] = lit
            return lit
        end
    end
    local handles = mountedLights()
    add(handles, {
        unit=id, colormap={{1,0.09,0.045,1}},
        pieceSetSource=profile.source, pieceStyle=pieceStrength,
    })
    return handles
end

local function litLens(unit, piece)
    if spGetUnitRulesParam(unit, "helion_lens_lit") == 1 and not spGetUnitNoDraw(unit) then
        return piece
    end
end

local function attachHelion(id)
    local map = spGetUnitPieceMap(id)
    if not map then return end
    local handles = mountedLights()
    if map.Lens then
        -- Match the beam. The hidden Emitor is only a firing origin.
        add(handles, {
            unit=id, piecenum=map.Lens, pieceSource=litLens, colormap={{0.2,0.8,1,1}},
        })
    end
    return handles
end

-- These models swap their body for an engine-drawn, translucent Icon mesh
-- on cloak. Allied vision is essential: a glow must never betray a hideout.
local spGetUnitAllyTeam,spGetMyAllyTeamID=Spring.GetUnitAllyTeam,Spring.GetMyAllyTeamID
local function attachCloakIcon(id,_,profile)
    if not profile.source then
        local map=spGetUnitPieceMap(id)
        if not map then return end
        local pieces={}
        for name,piece in pairs(map) do
            if name=="Icon" or (profile.multi and name:match("^Icon%d+$")) then
                pieces[piece]=0.22
            end
        end
        if not next(pieces) then return {} end
        profile.source=function(unit)
            if not spGetUnitIsCloaked(unit) or not spIsUnitInView(unit) or spGetUnitNoDraw(unit)
                or spGetUnitRulesParam(unit,"raid_interior_hidden")==1
                or (profile.multi and spGetUnitRulesParam(unit,"nimrod_fired")==1) then return end
            if spGetUnitAllyTeam(unit)~=spGetMyAllyTeamID() then
                local spectator,full=spGetSpectatingState()
                if not spectator or not full then return end
            end
            return pieces
        end
    end
    local handles = mountedLights()
    add(handles,{unit=id,teamTint=true,colormap={{1,1,1,1}},
        pieceSetSource=profile.source,pieceStyle=pieceStrength})
    return handles
end
for _,name in ipairs({"protagonassembly","antagonassembly","protagonsafehouse","antagonsafehouse",
        "aicore","hivemind","propagandaserver","launcher","nimrod","warheadfactory",
        "blacksite"}) do
    if UnitDefNames[name] then
        profiles[UnitDefNames[name].id]={create=attachCloakIcon,multi=name=="nimrod"}
    end
end

local function attachRoofBeacons(id)
    local count = spGetUnitRulesParam(id, "roof_beacon_count")
    if not count then return end -- still choosing the towers
    local handles = mountedLights()
    for i=1,count do
        local key = "roof_beacon_"..i
        add(handles, {
            unit=id, colormap={{1,0.07,0.035,0.65}},
            pieceSource=function(unit)
                if spGetUnitNoDraw(unit) or spGetUnitIsCloaked(unit)
                    or spGetUnitRulesParam(unit, "raid_interior_hidden")==1 then return end
                local piece=spGetUnitRulesParam(unit,key)
                if piece and piece>=0 then return piece end
            end,
        })
    end
    return handles
end
for _,name in ipairs({"house_asian1","house_asian3"}) do
    if UnitDefNames[name] then profiles[UnitDefNames[name].id]={create=attachRoofBeacons} end
end

if UnitDefNames.armybase then profiles[UnitDefNames.armybase.id] = {create=attachBase} end
if UnitDefNames.helion then profiles[UnitDefNames.helion.id] = {create=attachHelion} end

local hotSteel = {1, 0.21, 0.035}
local function attachTank(id, _, profile)
    local frame = spGetGameFrame()
    local expires = spGetUnitRulesParam(id, "mosaic_fire_until")
    if not expires then
        -- The tank script sleeps through three explosions before publishing.
        -- Underwater wrecks never ignite. Stop waiting after one second.
        local deadline = waitingForFire[id] or frame + Game.gameSpeed
        if frame < deadline then
            waitingForFire[id] = deadline
            return
        end
    end
    waitingForFire[id] = nil
    if not expires or expires <= frame then return {} end
    local start = spGetUnitRulesParam(id, "mosaic_fire_cookoff_until")
    if not start or start >= expires then return {} end
    if not profile.lit then
        local map = spGetUnitPieceMap(id)
        if not map then return end
        local lit = {}
        for name, strength in pairs(profile.steel) do
            if map[name] then lit[map[name]] = strength end
        end
        profile.lit = lit
    end
    local duration = expires - start
    local rise = math.min(Game.gameSpeed * 0.25, duration * 0.2)
    local heat
    local function burningPieces(unit)
        local age = spGetGameFrame() - start
        if age <= 0 or age >= duration or spGetUnitNoDraw(unit)
            or spGetUnitIsCloaked(unit) or spGetUnitTransporter(unit) then return end
        heat = math.min(1, age / rise) * (1 - age / duration)
        return profile.lit
    end
    local function steelStyle(_, strength) return strength * heat, hotSteel end
    local handles = mountedLights()
    add(handles, {
        unit=id, colormap={{1,1,1,1}}, life=expires-frame, repeatEffect=false,
        pieceSetSource=burningPieces, pieceStyle=steelStyle,
    })
    return handles
end

if UnitDefNames.tankcorpse then
    profiles[UnitDefNames.tankcorpse.id] = {
        create=attachTank, steel={Turret1=0.41, Body1=0.19, Cannon1=0.12},
    }
end

local function remove(id)
    waitingForFire[id] = nil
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
            remove(id)
        else
            local profile = profiles[defID]
            local create = profile.create or (profile.icon and attachIcon) or (profile.pieces and attachObjective) or attachPanels
            local handles = create(id, "%"..defID..":0", profile)
            if handles then effects[id], pending[id] = handles, nil end
        end
    end
end

function gadget:Shutdown()
    for id in pairs(effects) do remove(id) end
end
