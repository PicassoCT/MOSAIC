function widget:GetInfo()
    return {
        name = "NeonLight Radiance Cascade",
        desc = "Propagates neon radiance through compact building occlusion",
        author = "Picasso",
        date = "2023",
        license = "GNU GPL, v2 or later",
        layer = -9,
        enabled = true,
        hidden = false,
    }
end

-- Height-band radiance propagation with the original direct-light diagnostics.
local ATLAS_SIZE = 1024
local ATLAS_REFRESH_SECONDS = 0.20
local DAYLENGTH = 28800
local MORNING_OFFSET = DAYLENGTH * 0.5
local DEBUG_VIEW = true
local OCCLUSION_ATLAS_SIZE = 512
local OCCLUSION_LAYER_COUNT = 16
local OCCLUSION_WORLD_HEIGHT = 2048
local DIRECT_LIGHT_SIZE = 512
local DIRECT_LIGHT_RANGE = 1800
local DIRECT_LIGHT_STEPS = 48

local neonUnitTables = {}
local objectiveRadianceUnitTables = {}
local mapLights
local CloudConfig = VFS.Include('luarules/gadgets/include/cloud_volume_config.lua')
local ObjectiveSources = VFS.Include('luaui/widgets_mosaic/include/radiance_objective_sources.lua')
local RadianceTime = VFS.Include('luaui/widgets_mosaic/include/radiance_time.lua')
local paradeScene = VFS.Include('luaui/widgets_mosaic/include/parade_radiance_scene.lua')(
    Spring, gl, VFS.Include('scripts/lib_parade_scene_draw.lua'))
local neonLightPercent = 0.0
local neonUnitCount = 0
local neonPieceCount = 0
local topDownTex
local occlusionTex = {}
local occlusionBuildings = {}
local pendingBuildingColumns = {}
local occlusionDirty = true
local Occupancy = VFS.Include("luaui/widgets_mosaic/include/radiance_occupancy.lua")
local function newOccupancy()
    return Occupancy.New(Game.mapSizeX, Game.mapSizeZ, OCCLUSION_ATLAS_SIZE,
        OCCLUSION_LAYER_COUNT, OCCLUSION_WORLD_HEIGHT)
end
local occupancy = newOccupancy()
local occlusionBuildingCount = 0
local directLightTex
local unoccludedTex, firstHitTex
local debugModeLoc, clearanceLoc
local lockedUnit, lockedPiece
local emitterU, emitterV, emitterY
local diagnosticClearance = 0
local debugVoxelUnit
local debugVoxelSummary = ""
local directLightShader
local directEmitterUVLoc
local directEmitterHeightLoc
local directMapSizeLoc
local directRangeLoc
local directLightReady = false
local refreshAccumulator = ATLAS_REFRESH_SECONDS
local vsx, vsy = gl.GetViewSizes()
local radianceQuality = VFS.Include("luaui/widgets_mosaic/include/radiance_quality.lua")
local qualityLevel = radianceQuality.read()
local propagation, newPropagation
local propagationView = true
local propagationLayer = 1
local previewSpan = 0 -- world elmos; zero shows the whole map
local scene
local localDetail
local liveHeadlights
local mobileShadows
local mobileShadowFailure
local windowLighting
local sceneEnabled, sceneTest = true, false
local sceneStrength, sceneLayer = 2, 1
local sceneRadiance, sceneReady
local previewVisible = false
local previewExposure = 4
local fogHeights, fogSourceUnits
local fogClock, fogRequestedUntil = 0, -1
local fogLighting = {version=1}

local function restoreWorldState()
    -- Optional renderer failures must not leave a program or capture transform
    -- active when ordinary scene lighting continues in the same call-in.
    gl.UseShader(0)
    if gl.ResetState then gl.ResetState() end
    if gl.ResetMatrices then gl.ResetMatrices() end
end
local function disableMobileShadows(stage,reason)
    local failed=mobileShadows
    mobileShadows=nil
    mobileShadowFailure=tostring(reason)
    if failed then pcall(failed.Shutdown,failed) end
    restoreWorldState()
    Spring.Echo("Mobile radiance shadows disabled after "..stage..": "..mobileShadowFailure.."; ordinary lighting retained")
end
local function refreshLocalDetail(...)
    if not localDetail then return end
    local ok,reason=pcall(localDetail.Refresh,localDetail,...)
    if not ok then
        local failed=localDetail;localDetail=nil
        pcall(failed.Shutdown,failed)
        restoreWorldState()
        Spring.Echo("Neon local detail disabled after capture failure: "..tostring(reason).."; global lighting retained")
    end
end

-- Collapse consecutive occupied floors to prisms without allocating geometry.
local function forEachColumnRun(building, emit, arg1, arg2)
    local c, half, height = building.columns, building.cellSize * 0.5, building.levelHeight
    for i = 1, #c, 4 do
        local x, z, base, mask = c[i], c[i + 1], c[i + 2], c[i + 3]
        local level = 0
        while mask > 0 do
            if mask % 2 == 0 then
                mask, level = math.floor(mask / 2), level + 1
            else
                local first = level
                repeat
                    mask, level = math.floor(mask / 2), level + 1
                until mask % 2 == 0
                emit(building, x - half, base + first * height, z - half,
                    x + half, base + level * height, z + half, arg1, arg2)
            end
        end
    end
end

local function replaceBuilding(unitID, building)
    if not building and not occlusionBuildings[unitID] then return end
    if not occlusionBuildings[unitID] then occlusionBuildingCount = occlusionBuildingCount + 1
    elseif not building then occlusionBuildingCount = occlusionBuildingCount - 1 end
    occlusionBuildings[unitID] = building
    if occupancy:Replace(unitID, building, forEachColumnRun, localDetail) then occlusionDirty = true end
end

-- Flat x/z/base/mask values: four numbers per occupied column.
local function receiveBuildingShadowBegin(unitID, unitDefID, cellSize, levelHeight)
    pendingBuildingColumns[unitID] = {
        unitDefID = unitDefID, cellSize = cellSize, levelHeight = levelHeight,
        columns = {},
    }
end

local function receiveBuildingShadowColumn(unitID, x, z, base, mask)
    local building = pendingBuildingColumns[unitID]
    if not building then return end
    local c = building.columns
    local n = #c
    c[n + 1], c[n + 2], c[n + 3], c[n + 4] = x, z, base, mask
end

local function receiveBuildingShadowEnd(unitID)
    local building = pendingBuildingColumns[unitID]
    pendingBuildingColumns[unitID] = nil
    if not building then return end
    if #building.columns == 0 or not Spring.ValidUnitID(unitID) or Spring.GetUnitIsDead(unitID) then
        return replaceBuilding(unitID, nil)
    end
    local ux, uy, uz = Spring.GetUnitBasePosition(unitID)
    local front, up, right = Spring.GetUnitVectors(unitID)
    if not ux or not front or not up or not right then return replaceBuilding(unitID, nil) end
    building.ux, building.uy, building.uz = ux, uy, uz
    building.front, building.up, building.right = front, up, right
    building.columnCount = #building.columns / 4
    local roof = uy
    for i=1,#building.columns,4 do
        local x,z,base,mask=building.columns[i],building.columns[i+1],building.columns[i+2],building.columns[i+3]
        local levels=0
        while mask>0 do mask=math.floor(mask/2);levels=levels+1 end
        local top=base+levels*building.levelHeight
        roof=math.max(roof,uy-right[2]*x+up[2]*top+front[2]*z
            +(math.abs(right[2])+math.abs(front[2]))*building.cellSize*.5)
    end
    building.roofHeight=roof
    replaceBuilding(unitID, building)
end

local function getParadeRoofHeight(x,z,radius)
    local highest
    for _,building in pairs(occlusionBuildings) do
        if (building.ux-x)^2+(building.uz-z)^2<=radius*radius then
            highest=math.max(highest or -math.huge,building.roofHeight)
        end
    end
    return highest
end

local function receiveBuildingShadowRemove(unitID)
    pendingBuildingColumns[unitID] = nil
    -- The gadget reports every destroyed unit, including civilians and icons.
    -- Only an existing blocker changes the atlas; no-op removals otherwise keep
    -- restarting the incremental window bake before it can finish.
    replaceBuilding(unitID, nil)
    if debugVoxelUnit == unitID then
        debugVoxelUnit = nil
        debugVoxelSummary = ""
    end
end

-- Extend the lighting window by one in-game hour at dawn and dusk.
-- Fade from full intensity at midnight to zero at 07:00, then back from 17:00.
local function dayPercentToNeonPercent(percent)
    return RadianceTime.Intensity(percent)
end

local function getDayPercent()
    return ((Spring.GetGameFrame() + MORNING_OFFSET) % DAYLENGTH) / DAYLENGTH
end

-- Keep the misspelled public name for compatibility with gfx_neonHolograms.lua.
local function recieveNeonHoloLightPiecesByUnit(unitPiecesTable)
    neonUnitTables = unitPiecesTable or {}
    neonUnitCount = 0
    neonPieceCount = 0

    for _, pieces in pairs(neonUnitTables) do
        neonUnitCount = neonUnitCount + 1
        neonPieceCount = neonPieceCount + #pieces
    end
end

local function receiveObjectiveRadiancePieces(unitPiecesTable)
    objectiveRadianceUnitTables = unitPiecesTable or {}
end

local function removeSelf(message)
    Spring.Echo("NeonLight Radiance Cascade: " .. message)
    widgetHandler:RemoveWidget(widget)
end

local function emitBoxFaces(vertex, building, x0, y0, z0, x1, y1, z1)

    vertex(building, x0, y0, z0); vertex(building, x1, y0, z0); vertex(building, x1, y1, z0); vertex(building, x0, y1, z0)
    vertex(building, x1, y0, z1); vertex(building, x0, y0, z1); vertex(building, x0, y1, z1); vertex(building, x1, y1, z1)
    vertex(building, x0, y0, z1); vertex(building, x0, y0, z0); vertex(building, x0, y1, z0); vertex(building, x0, y1, z1)
    vertex(building, x1, y0, z0); vertex(building, x1, y0, z1); vertex(building, x1, y1, z1); vertex(building, x1, y1, z0)
    vertex(building, x0, y1, z0); vertex(building, x1, y1, z0); vertex(building, x1, y1, z1); vertex(building, x0, y1, z1)
    vertex(building, x0, y0, z1); vertex(building, x1, y0, z1); vertex(building, x1, y0, z0); vertex(building, x0, y0, z0)
end

local function emitBoxLines(vertex, building, x0, y0, z0, x1, y1, z1)

    vertex(building, x0, y0, z0); vertex(building, x1, y0, z0)
    vertex(building, x1, y0, z0); vertex(building, x1, y0, z1)
    vertex(building, x1, y0, z1); vertex(building, x0, y0, z1)
    vertex(building, x0, y0, z1); vertex(building, x0, y0, z0)
    vertex(building, x0, y1, z0); vertex(building, x1, y1, z0)
    vertex(building, x1, y1, z0); vertex(building, x1, y1, z1)
    vertex(building, x1, y1, z1); vertex(building, x0, y1, z1)
    vertex(building, x0, y1, z1); vertex(building, x0, y1, z0)
    vertex(building, x0, y0, z0); vertex(building, x0, y1, z0)
    vertex(building, x1, y0, z0); vertex(building, x1, y1, z0)
    vertex(building, x1, y0, z1); vertex(building, x1, y1, z1)
    vertex(building, x0, y0, z1); vertex(building, x0, y1, z1)
end

local function projectedVertex(building, x, y, z)
    local r, u, f = building.right, building.up, building.front
    gl.Vertex(building.ux - r[1] * x + u[1] * y + f[1] * z,
        building.uz - r[3] * x + u[3] * y + f[3] * z, 0)
end

local function emitOcclusionColumns(layerIndex, region)
    for _, band in pairs(occupancy.layers[layerIndex+1].buildings) do
        if not region or Occupancy.Overlaps(band, region) then
            for i = 1, #band, 6 do
                emitBoxFaces(projectedVertex, band.building, band[i], band[i+1], band[i+2],
                    band[i+3], band[i+4], band[i+5])
            end
        end
    end
end

local function drawOcclusionLayer(layerIndex, domain, rect)
    local region
    if rect then
        -- Recoil adds the screen view offset even for a texture-bound FBO.
        local _, _, vx, vy = Spring.GetViewGeometry()
        gl.PushAttrib(GL.SCISSOR_BIT or 0x00080000)
        gl.Scissor(rect.x0 - (vx or 0), rect.z0 - (vy or 0), rect.x1-rect.x0, rect.z1-rect.z0)
        region = rect.world
    elseif domain then
        region = {x0=domain.x, z0=domain.z, x1=domain.x+domain.span, z1=domain.z+domain.span}
    end
    gl.Clear(GL.COLOR_BUFFER_BIT, 0, 0, 0, 0)
    gl.DepthTest(false)
    gl.DepthMask(false)
    gl.Blending(false)
    gl.Culling(false)
    gl.Texture(false)
    gl.Color(1, 1, 1, 1)

    gl.MatrixMode(GL.PROJECTION)
    gl.PushMatrix()
    gl.LoadIdentity()
    gl.Ortho(domain and domain.x or 0, domain and domain.x+domain.span or Game.mapSizeX,
        domain and domain.z or 0, domain and domain.z+domain.span or Game.mapSizeZ, -1, 1)

    gl.MatrixMode(GL.MODELVIEW)
    gl.PushMatrix()
    gl.LoadIdentity()

    gl.BeginEnd(GL.QUADS, emitOcclusionColumns, layerIndex, region)

    gl.PopMatrix()
    gl.MatrixMode(GL.PROJECTION)
    gl.PopMatrix()
    gl.MatrixMode(GL.MODELVIEW)
    gl.Color(1, 1, 1, 1)
    if rect then gl.PopAttrib() end
end

local function rebuildOcclusionAtlas()
    for i, layer in ipairs(occupancy.layers) do
        if layer.full or #layer.patches > 0 then
            Occupancy.Draw(layer, occlusionTex[i], gl.RenderToTexture, drawOcclusionLayer, i)
        end
    end
    occlusionDirty = false
end

local DIRECT_LIGHT_SHADER_PATH =
    "luaui/widgets_mosaic/shaders/radiancecascade/direct_light_occlusion.frag"

local function loadDirectLightFragmentShader()
    local source = VFS.LoadFile(DIRECT_LIGHT_SHADER_PATH)
    if not source then
        return nil
    end

    local defines = string.format(
        "#define DIRECT_LIGHT_STEPS %d\n" ..
        "#define OCCLUSION_LAYER_COUNT %.1f\n" ..
        "#define OCCLUSION_WORLD_HEIGHT %.1f\n",
        DIRECT_LIGHT_STEPS,
        OCCLUSION_LAYER_COUNT,
        OCCLUSION_WORLD_HEIGHT
    )
    return source:gsub("#version 150 compatibility", "#version 150 compatibility\n" .. defines, 1)
end

local function getDebugEmitter()
    local function position(unitID, pieceID)
        if unitID and Spring.ValidUnitID(unitID) and not Spring.GetUnitIsDead(unitID) then
            local x, y, z = Spring.GetUnitPiecePosDir(unitID, pieceID)
            if x then return x / Game.mapSizeX, z / Game.mapSizeZ, y end
        end
    end

    if lockedUnit then
        for _, pieceID in ipairs(neonUnitTables[lockedUnit] or {}) do
            if pieceID == lockedPiece then
                local u, v, y = position(lockedUnit, lockedPiece)
                if u then return u, v, y end
            end
        end
    end

    lockedUnit, lockedPiece = nil, nil
    local ids = {}
    for id in pairs(neonUnitTables) do ids[#ids + 1] = id end
    table.sort(ids)

    for _, id in ipairs(ids) do
        for _, pieceID in ipairs(neonUnitTables[id]) do
            local u, v, y = position(id, pieceID)
            if u then
                lockedUnit, lockedPiece = id, pieceID
                Spring.Echo("Radiance debug: locked unit " .. id .. " piece " .. pieceID)
                return u, v, y
            end
        end
    end
end

local function focusPreview(unitID, pieceID)
    local pieces = unitID and neonUnitTables[unitID]
    if pieces then
        local found = false
        for _, id in ipairs(pieces) do
            if not pieceID or id == pieceID then lockedUnit, lockedPiece = unitID, id; found = true; break end
        end
        if not found then return false end
    elseif unitID then
        return false
    end
    emitterU, emitterV, emitterY = getDebugEmitter()
    if not emitterU then return false end
    propagationLayer = math.max(1, math.min(OCCLUSION_LAYER_COUNT,
        math.floor(emitterY * OCCLUSION_LAYER_COUNT / OCCLUSION_WORLD_HEIGHT) + 1))
    refreshAccumulator = ATLAS_REFRESH_SECONDS
    if propagation then propagation.ready = false end
    return true
end

function widget:TextCommand(command)
    if command == "radiancelight shadows on" or command == "radiancelight shadows off" then
        if mobileShadows then
            mobileShadows.enabled=command == "radiancelight shadows on"
            mobileShadows.ready=false;mobileShadows:Invalidate()
        end
        return true
    end
    if command == "radiancelight shadows stats" then
        if mobileShadows then
            local s=mobileShadows.stats
            Spring.Echo(string.format("Mobile radiance shadows: %s | %d/128 casters | %d over budget | %d grid overflow | %d occupied cells | height %.1f..%.1f",
                mobileShadows.enabled and "height-aware" or "off",mobileShadows.count,
                s.overBudget or 0,s.gridOverflow or 0,s.occupiedCells or 0,
                mobileShadows.minY or 0,mobileShadows.maxY or 0))
        else Spring.Echo("Mobile radiance shadows unavailable: "..tostring(mobileShadowFailure or (scene and scene.mobileFailure) or "not initialized")) end
        return true
    end
    if windowLighting and windowLighting:TextCommand(command) then
        refreshAccumulator=ATLAS_REFRESH_SECONDS
        return true
    end
    if command == "headlights motion on" or command == "headlights motion off" then
        if liveHeadlights then
            liveHeadlights.enabled=command == "headlights motion on"
            liveHeadlights.ready=false;liveHeadlights.localReady=false;liveHeadlights.age=1
            refreshAccumulator=ATLAS_REFRESH_SECONDS
        end
        return true
    end
    if command == "radiancelight detail off" or command == "radiancelight detail on" then
        if localDetail then
            localDetail.enabled=command == "radiancelight detail on"
            localDetail.ready=false
        end
        refreshAccumulator=ATLAS_REFRESH_SECONDS
        return true
    end
    if command == "radiancelight smooth off" or command == "radiancelight smooth on" then
        if scene then scene.smoothing=command == "radiancelight smooth on" end
        return true
    end
    if command == "radiancelight on" or command == "radiancelight off" then
        sceneEnabled = command == "radiancelight on"
        sceneReady = false; refreshAccumulator = ATLAS_REFRESH_SECONDS
        return true
    end
    if command == "radiancelight test on" or command == "radiancelight test off" then
        sceneTest = command == "radiancelight test on"
        Spring.Echo("Neon scene: full-intensity daytime test " .. (sceneTest and "ON" or "OFF"))
        return true
    end
    local strength = command:match("^radiancelight strength ([%d%.]+)$")
    if strength and tonumber(strength) then
        sceneStrength = math.max(0,math.min(8,tonumber(strength))); return true
    end
    local sceneHeight = command:match("^radiancelight height (%d+)$")
    if sceneHeight then
        sceneLayer = math.max(1,math.min(OCCLUSION_LAYER_COUNT,
            math.floor(tonumber(sceneHeight)*OCCLUSION_LAYER_COUNT/OCCLUSION_WORLD_HEIGHT)+1))
        sceneReady = false; refreshAccumulator = ATLAS_REFRESH_SECONDS; return true
    end
    if command == "radiancedebug off" or command == "radiancedebug on" then
        previewVisible = command == "radiancedebug on"; return true
    end
    if command == "radiancedebug zoom off" then previewSpan = 0; return true end
    local span = command:match("^radiancedebug zoom (%d+)$")
    if command == "radiancedebug zoom" or span then
        local selected = (Spring.GetSelectedUnits() or {})[1]
        if focusPreview(selected) then
            previewSpan = math.max(128, math.min(tonumber(span) or 1024, math.min(Game.mapSizeX,Game.mapSizeZ)))
            propagationView = true
        else
            Spring.Echo("Radiance preview: select a registered neon building, or deselect to use the current emitter")
        end
        return true
    end
    local unit, piece = command:match("^radiancedebug emitter (%d+) (%d+)$")
    unit = unit or command:match("^radiancedebug emitter (%d+)$")
    if unit then
        if focusPreview(tonumber(unit),tonumber(piece)) then
            previewSpan = previewSpan > 0 and previewSpan or 1024
            propagationView = true
        else Spring.Echo("Radiance preview: that unit/piece is not a registered emitter") end
        return true
    end
    local exposure = command:match("^radiancedebug exposure ([%d%.]+)$")
    if exposure then
        exposure = tonumber(exposure)
        if exposure then previewExposure = math.max(0.125, math.min(64,exposure)) end
        return true
    end
    if command == "radiancedebug propagation" then
        propagationView = true
        return true
    end
    if command == "radiancedebug direct" then
        propagationView = false
        return true
    end
    local height = command:match("^radiancedebug height (%d+)$")
    if height then
        propagationLayer = math.max(1, math.min(OCCLUSION_LAYER_COUNT,
            math.floor(tonumber(height) * OCCLUSION_LAYER_COUNT / OCCLUSION_WORLD_HEIGHT) + 1))
        refreshAccumulator = ATLAS_REFRESH_SECONDS
        if propagation then propagation.ready = false end
        return true
    end
    if command == "radiancedebug voxels off" or command == "radiancedebug volumes off" then
        debugVoxelUnit = nil
        debugVoxelSummary = ""
        return true
    end

    local requested = command:match("^radiancedebug voxels (%d+)$")
        or command:match("^radiancedebug volumes (%d+)$")
    if command == "radiancedebug voxels" or command == "radiancedebug volumes" or requested then
        local unitID = tonumber(requested) or (Spring.GetSelectedUnits() or {})[1]
        local building = unitID and occlusionBuildings[unitID]
        if not building then
            Spring.Echo("Radiance voxels: select a completed shadow house, or use /radiancedebug voxels UNITID")
            return true
        end
        debugVoxelUnit = unitID
        Spring.Echo(
            "Radiance voxels: locked house " .. unitID ..
            "; occupied column runs are drawn directly over the rendered building; /radiancedebug voxels off to hide"
        )
        return true
    end

    if command == "radiancedebug reset" then
        lockedUnit, lockedPiece = nil, nil
        return true
    end

    local clearance = command:match("^radiancedebug clearance (%d+)$")
    if clearance then
        diagnosticClearance = math.min(512, tonumber(clearance))
        return true
    end
end

local function drawDirectLight(mode)
    emitterU, emitterV, emitterY = getDebugEmitter()
    if not emitterU then
        gl.Clear(GL.COLOR_BUFFER_BIT, 0, 0, 0, 1)
        directLightReady = false
        return
    end

    gl.Clear(GL.COLOR_BUFFER_BIT, 0, 0, 0, 1)
    gl.Blending(false)
    gl.DepthTest(false)
    gl.Texture(false)

    for layer = 1, OCCLUSION_LAYER_COUNT do
        gl.Texture(layer - 1, occlusionTex[layer])
    end

    gl.UseShader(directLightShader)
    gl.Uniform(directEmitterUVLoc, emitterU, emitterV)
    gl.Uniform(directEmitterHeightLoc, emitterY)
    gl.Uniform(directMapSizeLoc, Game.mapSizeX, Game.mapSizeZ)
    gl.Uniform(directRangeLoc, DIRECT_LIGHT_RANGE)
    gl.UniformInt(debugModeLoc, mode or 0)
    gl.Uniform(clearanceLoc, diagnosticClearance)

    gl.MatrixMode(GL.PROJECTION)
    gl.PushMatrix()
    gl.LoadIdentity()
    gl.MatrixMode(GL.MODELVIEW)
    gl.PushMatrix()
    gl.LoadIdentity()
    gl.TexRect(-1, -1, 1, 1, 0, 0, 1, 1)
    gl.PopMatrix()
    gl.MatrixMode(GL.PROJECTION)
    gl.PopMatrix()
    gl.MatrixMode(GL.MODELVIEW)

    gl.UseShader(0)
    for layer = 1, OCCLUSION_LAYER_COUNT do
        gl.Texture(layer - 1, false)
    end
    directLightReady = true
end

local function getVehicleLightOcclusion(height)
    if occlusionDirty then return nil end
    local band = OCCLUSION_WORLD_HEIGHT / OCCLUSION_LAYER_COUNT
    local layer = math.floor(height / band) + 1
    if layer < 1 or layer > OCCLUSION_LAYER_COUNT then return nil end
    return occlusionTex[layer], (layer-1)*band, layer*band
end

local function vehicleHeadlightCascadeActive()
    return sceneEnabled and sceneReady and sceneRadiance ~= nil and
        WG.CaptureVehicleHeadlightEmission ~= nil
end

-- Cars and combat lights share the two existing direct fields and scene pass.
-- Apply night scaling per source so fires can remain luminous during the day.
local function captureLiveLights(bottom,top,gain,metadata)
    local night=sceneTest and 1 or neonLightPercent
    if WG.CaptureVehicleHeadlightEmission and night>0 then
        WG.CaptureVehicleHeadlightEmission(bottom,top,gain*night,metadata)
    end
    if WG.CaptureCombatLightEmission and (not WG.HasCombatLightEmission or WG.HasCombatLightEmission(night)) then
        WG.CaptureCombatLightEmission(bottom,top,gain,night,metadata)
    end
end
local liveVehicleProvider,liveCombatProvider

-- Borrowed textures, valid only until the next update/resize/shutdown.
local rainLighting = {}
local function getRainLighting()
    if not sceneEnabled or not sceneReady or not sceneRadiance or occlusionDirty then return nil end
    local intensity = 1 -- each emitter carries its own day/night scale
    if intensity <= 0 or sceneStrength <= 0 then return nil end
    local band = OCCLUSION_WORLD_HEIGHT / OCCLUSION_LAYER_COUNT
    rainLighting.texture, rainLighting.occupancy = sceneRadiance, occlusionTex[sceneLayer]
    rainLighting.bottom, rainLighting.top = (sceneLayer-1)*band, sceneLayer*band
    rainLighting.intensity, rainLighting.strength = intensity, sceneStrength
    rainLighting.detail = localDetail and localDetail.ready and localDetail or nil
    return rainLighting
end

-- Read-only borrowed fields. Calling this requests a height update at the next
-- normal 5 Hz capture; no fog-specific GPU work when nobody consumes the field.
local function getFogLighting()
    if not sceneEnabled or not sceneReady or not sceneRadiance or occlusionDirty or sceneStrength<=0 then return nil end
    fogRequestedUntil=fogClock+0.6
    if not fogHeights or not fogHeights.ready then return nil end
    fogLighting.texture=sceneRadiance
    fogLighting.heights=fogHeights.texture
    fogLighting.occupancy=occlusionTex[sceneLayer]
    fogLighting.strength=sceneStrength
    fogLighting.headlights=liveHeadlights and liveHeadlights.ready and liveHeadlights.texture or nil
    fogLighting.headlightIntensity=1 -- captures already include per-source intensity
    return fogLighting
end

-- Replace just the two solvers. Other lighting systems own the city masks,
-- window bake, live headlights and shadow records independently of probe count.
local function setRadianceQuality(level)
    local probes = radianceQuality.probes[level]
    if not probes or level == qualityLevel then return qualityLevel end

    local replacement, reason = newPropagation(probes)
    if replacement and localDetail then
        local ok
        ok, reason = localDetail:SetProbes(probes)
        if not ok then
            replacement:Shutdown()
            replacement = nil
        end
    end
    if not replacement then
        Spring.Echo("Radiance cascades keeping " .. radianceQuality.names[qualityLevel] .. ": " .. tostring(reason))
        return qualityLevel
    end

    sceneReady, sceneRadiance = false, nil
    propagation:Shutdown()
    propagation, WG.NeonRadiance = replacement, replacement
    refreshAccumulator = ATLAS_REFRESH_SECONDS
    qualityLevel = level
    radianceQuality.save(level)
    return level
end

function widget:Initialize()
    WG.GetVehicleLightOcclusion = getVehicleLightOcclusion
    WG.IsVehicleHeadlightCascadeActive = vehicleHeadlightCascadeActive
    WG.GetRainRadiance = getRainLighting
    if WG.GetMosaicFogRadiance==nil then WG.GetMosaicFogRadiance=getFogLighting end
    if not gl.RenderToTexture or not gl.CreateTexture or not gl.UnitPiece
        or not gl.BeginEnd or not gl.UnitMultMatrix
    then
        removeSelf("required FBO or unit-piece drawing API is unavailable")
        return
    end

    topDownTex = gl.CreateTexture(ATLAS_SIZE, ATLAS_SIZE, {
        -- Retain HDR source energy until resolve.
        format = GL.RGBA16F or 0x881A,
        min_filter = GL.LINEAR,
        mag_filter = GL.LINEAR,
        wrap_s = GL.CLAMP_TO_EDGE,
        wrap_t = GL.CLAMP_TO_EDGE,
        fbo = true,
    })

    if not topDownTex then
        removeSelf("could not create the L0 emission texture")
        return
    end

    for layer = 1, OCCLUSION_LAYER_COUNT do
        occlusionTex[layer] = gl.CreateTexture(OCCLUSION_ATLAS_SIZE, OCCLUSION_ATLAS_SIZE, {
            min_filter = GL.NEAREST,
            mag_filter = GL.NEAREST,
            wrap_s = GL.CLAMP_TO_EDGE,
            wrap_t = GL.CLAMP_TO_EDGE,
            fbo = true,
        })

        if not occlusionTex[layer] then
            removeSelf("could not create occlusion layer " .. layer)
            return
        end
    end

    if gl.CreateShader then
        directLightTex = gl.CreateTexture(DIRECT_LIGHT_SIZE, DIRECT_LIGHT_SIZE, {
            min_filter = GL.LINEAR,
            mag_filter = GL.LINEAR,
            wrap_s = GL.CLAMP_TO_EDGE,
            wrap_t = GL.CLAMP_TO_EDGE,
            fbo = true,
        })

        local options = {
            min_filter = GL.LINEAR,
            mag_filter = GL.LINEAR,
            wrap_s = GL.CLAMP_TO_EDGE,
            wrap_t = GL.CLAMP_TO_EDGE,
            fbo = true,
        }
        unoccludedTex = gl.CreateTexture(DIRECT_LIGHT_SIZE, DIRECT_LIGHT_SIZE, options)
        firstHitTex = gl.CreateTexture(DIRECT_LIGHT_SIZE, DIRECT_LIGHT_SIZE, options)

        directLightShader = gl.CreateShader({
            fragment = loadDirectLightFragmentShader(),
            uniformInt = {
                occ0 = 0, occ1 = 1, occ2 = 2, occ3 = 3,
                occ4 = 4, occ5 = 5, occ6 = 6, occ7 = 7,
                occ8 = 8, occ9 = 9, occ10 = 10, occ11 = 11,
                occ12 = 12, occ13 = 13, occ14 = 14, occ15 = 15,
            },
        })

        if directLightTex and directLightShader and unoccludedTex and firstHitTex then
            directEmitterUVLoc = gl.GetUniformLocation(directLightShader, "emitterUV")
            directEmitterHeightLoc = gl.GetUniformLocation(directLightShader, "emitterHeight")
            directMapSizeLoc = gl.GetUniformLocation(directLightShader, "mapSize")
            directRangeLoc = gl.GetUniformLocation(directLightShader, "lightRange")
            debugModeLoc = gl.GetUniformLocation(directLightShader, "debugMode")
            clearanceLoc = gl.GetUniformLocation(directLightShader, "emitterClearance")
        else
            Spring.Echo(
                "NeonLight Radiance Cascade: direct-light debug pass disabled: " ..
                (gl.GetShaderLog() or "shader/FBO creation failed")
            )
            if directLightShader then
                gl.DeleteShader(directLightShader)
                directLightShader = nil
            end
            if directLightTex then
                gl.DeleteTexture(directLightTex)
                directLightTex = nil
            end
        end
    end

    if gl.CreateShader then
        local ok, factory = pcall(VFS.Include, "luaui/widgets_mosaic/include/radiance_propagation.lua")
        if ok and type(factory) == "function" then
            local reason
            local pipeline = VFS.Include("luaui/widgets_mosaic/include/fbo_pipeline.lua")
            newPropagation = function(probes)
                return factory(ATLAS_SIZE, false, false, pipeline.New(), probes)
            end
            propagation, reason = newPropagation(radianceQuality.probes[qualityLevel])
            if not propagation and qualityLevel ~= radianceQuality.default then
                Spring.Echo("Radiance cascades retrying at Low: " .. tostring(reason))
                qualityLevel = radianceQuality.default
                propagation, reason = newPropagation(radianceQuality.probes[qualityLevel])
                if propagation then radianceQuality.save(qualityLevel) end
            end
            if not propagation then Spring.Echo("Neon propagation disabled: " .. tostring(reason)) end
        else
            Spring.Echo("Neon propagation module could not load: " .. tostring(factory))
        end
    end
    if propagation then
        WG.NeonRadiance = propagation
        WG.SetMosaicRadianceQuality = setRadianceQuality
        mapLights = VFS.Include("luaui/widgets_mosaic/include/radiance_map_lights.lua")()
        local windowOK,windowFactory=pcall(VFS.Include,"luaui/widgets_mosaic/include/window_lighting.lua")
        if windowOK and type(windowFactory)=="function" then
            windowLighting=windowFactory()
            if windowLighting and windowLighting.RebuildHouses then windowLighting:RebuildHouses() end
        else Spring.Echo("Direct window prototype unavailable: "..tostring(windowFactory)) end
        local detailOK, detailModule=pcall(VFS.Include,"luaui/widgets_mosaic/include/radiance_local.lua")
        if detailOK and type(detailModule)=="table" then
            localDetail=detailModule.New(Occupancy.Draw, radianceQuality.probes[qualityLevel])
        else Spring.Echo("Neon local detail module unavailable: "..tostring(detailModule)) end
        local ok, factory = pcall(VFS.Include,"luaui/widgets_mosaic/include/radiance_scene.lua")
        if ok and type(factory)=="function" then
            local reason
            scene,reason=factory()
            if not scene then Spring.Echo("Neon scene disabled: "..tostring(reason)) end
        else Spring.Echo("Neon scene module could not load: "..tostring(factory)) end
    else
        propagationView = false
    end

    if scene then
        liveHeadlights=VFS.Include("luaui/widgets_mosaic/include/headlight_live_field.lua")()
        if not liveHeadlights then Spring.Echo("Headlights: live atlas allocation failed; retaining 5 Hz cone lighting") end
        if scene.mobileSupported then
            local ok,result,reason=pcall(function()
                local module=VFS.Include("luaui/widgets_mosaic/include/mobile_shadow_field.lua")
                -- Inherit the real LuaUI environment; System does not export _G.
                local config=VFS.Include("scripts/lib_mosaic.lua",
                    setmetatable({MOSAIC_CONFIG_ONLY=true},{__index=getfenv and getfenv(1) or _ENV}))
                return module.New(config.getMobileRadianceShadowTypeTable(UnitDefs))
            end)
            if ok then mobileShadows=result end
            if not mobileShadows then
                mobileShadowFailure=tostring(ok and reason or result)
                Spring.Echo("Mobile radiance shadows unavailable: "..mobileShadowFailure.."; ordinary lighting retained")
            end
        end
    end

    widgetHandler:RegisterGlobal("RecieveAllNeonUnitsPieces", recieveNeonHoloLightPiecesByUnit)
    widgetHandler:RegisterGlobal("ReceiveObjectiveRadiancePieces", receiveObjectiveRadiancePieces)
    widgetHandler:RegisterGlobal("ReceiveParadeRadianceScene", paradeScene.Receive)
    widgetHandler:RegisterGlobal("GetParadeRoofHeight", getParadeRoofHeight)
    widgetHandler:RegisterGlobal("ReceiveBuildingShadowColumnsBegin", receiveBuildingShadowBegin)
    widgetHandler:RegisterGlobal("ReceiveBuildingShadowColumn", receiveBuildingShadowColumn)
    widgetHandler:RegisterGlobal("ReceiveBuildingShadowColumnsEnd", receiveBuildingShadowEnd)
    widgetHandler:RegisterGlobal("ReceiveBuildingShadowColumnsRemove", receiveBuildingShadowRemove)

    Spring.Echo(
        "NeonLight Radiance Cascade: compact building-column occlusion enabled (" ..
        OCCLUSION_LAYER_COUNT .. " layers)"
    )
end

function widget:ViewResize()
    vsx, vsy = gl.GetViewSizes()
    if scene then scene:Resize() end
end

function widget:UnsyncedHeightMapUpdate()
    if windowLighting then windowLighting:TerrainChanged() end
end

function widget:Update(dt)
    fogClock=fogClock+dt
    neonLightPercent = dayPercentToNeonPercent(getDayPercent())
    refreshAccumulator = refreshAccumulator + dt
    if liveHeadlights then liveHeadlights:Update(dt) end
    if windowLighting then windowLighting:Update(dt) end
end

-- Bounds are shared by instances. Transform the center in the shader so piece
-- animation, imported scale and the parade renderer's custom poses stay live.
local glUniform = gl.Uniform
local spGetUnitPieceInfo = Spring.GetUnitPieceInfo
local mathSqrt = math.sqrt
local pieceAnchors = {}
local surfaceAnchor = {0, 0, 0, 0}
local function setPieceAnchor(unitID, defID, pieceID)
    local anchor = surfaceAnchor
    if defID and spGetUnitPieceInfo then
        local pieces = pieceAnchors[defID]
        if not pieces then
            pieces = {}
            pieceAnchors[defID] = pieces
        end
        anchor = pieces[pieceID]
        if not anchor then
            local info = spGetUnitPieceInfo(unitID, pieceID)
            anchor = surfaceAnchor
            if info and not info.isEmpty and info.min and info.max then
                local lo, hi = info.min, info.max
                local dx, dy, dz = hi[1]-lo[1], hi[2]-lo[2], hi[3]-lo[3]
                anchor = {(lo[1]+hi[1])*.5, (lo[2]+hi[2])*.5, (lo[3]+hi[3])*.5,
                    mathSqrt(dx*dx+dy*dy+dz*dz)*.5}
            end
            if info then pieces[pieceID] = anchor end
        end
    end
    glUniform(propagation.anchorLoc, anchor[1], anchor[2], anchor[3], anchor[4])
end

local function drawNeonPieces(captureLayer, domain)
    captureLayer = captureLayer or propagationLayer
    local anchorLoc = domain and propagation and propagation.anchorLoc
    -- Alpha stores source height, not coverage. Material cutout state must not
    -- discard low-height or low-luminance radiance samples.
    gl.AlphaTest(false)
    gl.Clear(GL.COLOR_BUFFER_BIT, 0, 0, 0, 0)
    gl.Clear(GL.DEPTH_BUFFER_BIT, 1)

    gl.DepthTest(true)
    gl.DepthMask(true)
    gl.Blending(false)
    gl.Culling(false)
    gl.Texture(false)
    -- Apply each source's intensity here; objective lights also work in daylight.
    gl.Color(1, 1, 1, 1)
    if propagation then
        local bandHeight = OCCLUSION_WORLD_HEIGHT / OCCLUSION_LAYER_COUNT
        gl.UseShader(propagation.emissionShader)
        glUniform(propagation.atlasSizeLoc, ATLAS_SIZE, ATLAS_SIZE)
        glUniform(propagation.heightLoc, (captureLayer-1)*bandHeight, captureLayer*bandHeight)
    end

    gl.MatrixMode(GL.PROJECTION)
    gl.PushMatrix()
    gl.LoadIdentity()
    gl.Ortho(domain and domain.x or 0, domain and domain.x+domain.span or Game.mapSizeX,
        domain and domain.z or 0, domain and domain.z+domain.span or Game.mapSizeZ, -100000, 100000)

    gl.MatrixMode(GL.MODELVIEW)
    gl.PushMatrix()
    gl.LoadIdentity()
    gl.Rotate(-90, 1, 0, 0)

    local frame=Spring.GetGameFrame()+(Spring.GetFrameTimeOffset and Spring.GetFrameTimeOffset() or 0)
    local function drawUnitPieces(unitID, pieces, objective)
        if Spring.ValidUnitID(unitID) and not Spring.GetUnitIsDead(unitID) then
            local bound, materialBound
            local defID = Spring.GetUnitDefID(unitID)
            if propagation then
                bound = defID and gl.Texture(0,string.format("%%%d:0",defID))
                if not bound then gl.Texture(0,false) end
                gl.UniformInt(propagation.projectToBandLoc, objective and 1 or 0)
            end
            gl.PushMatrix()
            gl.UnitMultMatrix(unitID)

            for _, record in pairs(pieces) do
                -- Numeric entries remain supported for holograms and older senders.
                local descriptor=type(record)=='table' and record
                local pieceID=descriptor and descriptor.piece or record
                local mode=descriptor and descriptor.mode or 'diffuse'
                local strength=objective and 1 or (sceneTest and 1 or neonLightPercent)
                local color, textured, masked=nil,bound and 1 or 0,0
                local lamp,lamps
                if mode=='material' then
                    if materialBound==nil then
                        materialBound=not not (bound and defID and gl.Texture(1,string.format("%%%d:1",defID)))
                    end
                    -- Mixed structural meshes must never fall back to all-over emission.
                    if not materialBound then strength=0 else masked=1 end
                    if descriptor.preset == 'parade_float' and not ObjectiveSources.ParadeCarrier(unitID) then
                        strength = 0
                    end
                    local placeable = descriptor.preset and descriptor.preset:match('^placeable:(%d+)$')
                    if placeable and (not ObjectiveSources.PlaceablesVisible(unitID)
                        or not ObjectiveSources.PlaceableEligible(unitID, tonumber(placeable))) then
                        strength=0
                    end
                elseif descriptor and descriptor.preset=='luxor_waterfall' then
                    -- A dim area source on the actual falling water, independent
                    -- of the building atlas and outside the direct lamp budget.
                    strength=ObjectiveSources.PlaceablesVisible(unitID) and 0.16 or 0
                    color, textured={0.10,0.44,1.0},0
                elseif mode=='lamp' then
                    lamps=ObjectiveSources.AttachedLights(unitID,pieceID,descriptor.preset,frame)
                    lamp=lamps[1]
                    strength=lamp and lamp.strength or 0
                    color=lamp and lamp.color
                    textured=0
                elseif mode=='cloud' then
                    local preset=CloudConfig.Preset(descriptor.preset)
                    strength=0; textured=0
                    if preset then
                        local age=math.max(0,(frame-(descriptor.born or frame))/(Game.gameSpeed or 30))
                        local opacity,density,emission=CloudConfig.Appearance(preset,age)
                        strength=opacity*density*emission*(preset.emission+(preset.glow or 0))
                        color=preset.hot
                    end
                end
                if pieceID and (strength>0 or not objective) then
                    if fogSourceUnits and captureLayer==sceneLayer and not domain and strength>0 then
                        fogSourceUnits[unitID]=true
                    end
                    gl.Color(color and color[1] or 1,color and color[2] or 1,color and color[3] or 1,1)
                    if propagation then
                        gl.UniformInt(propagation.texturedLoc,textured)
                        gl.UniformInt(propagation.materialMaskedLoc,masked)
                        glUniform(propagation.emissionStrengthLoc,strength)
                    end
                    if lamp then
                        for _,source in ipairs(lamps) do
                            gl.Color(source.color[1],source.color[2],source.color[3],1)
                            if propagation then glUniform(propagation.emissionStrengthLoc,source.strength) end
                            -- DrawLamp resets the modelview and submits world vertices.
                            if anchorLoc then glUniform(anchorLoc,source.x,source.y,source.z,-1) end
                            ObjectiveSources.DrawLamp(source)
                        end
                    else
                        if anchorLoc then setPieceAnchor(unitID,defID,pieceID) end
                        gl.PushMatrix()
                        gl.UnitPieceMultMatrix(unitID, pieceID)
                        gl.UnitPiece(unitID, pieceID)
                        gl.PopMatrix()
                    end
                end
            end

            gl.PopMatrix()
            gl.Texture(1,false)
            gl.Color(1,1,1,1)
        end
    end

    if mapLights then mapLights.Capture(propagation,sceneTest and 1 or neonLightPercent) end
    for unitID, pieces in pairs(neonUnitTables) do
        drawUnitPieces(unitID, pieces)
    end
    for unitID, pieces in pairs(objectiveRadianceUnitTables) do
        drawUnitPieces(unitID, pieces, true)
    end
    paradeScene.Capture(propagation,anchorLoc and setPieceAnchor)
    if anchorLoc then glUniform(anchorLoc,0,0,0,0) end
    if propagation then gl.UniformInt(propagation.materialMaskedLoc,0) end

    if propagation and (WG.CaptureVehicleHeadlightEmission or WG.CaptureCombatLightEmission) then
        local bandHeight=OCCLUSION_WORLD_HEIGHT/OCCLUSION_LAYER_COUNT
        captureLiveLights((captureLayer-1)*bandHeight,captureLayer*bandHeight,
            liveHeadlights and liveHeadlights.enabled and 0.08 or 1)
    end

    -- A single unsynced GPU provider, sampled in both coarse and local capture.
    -- Its own shader clips emission to this height band; no per-wave messages.
    if propagation and WG.CaptureShoreBioluminescence then
        local bandHeight=OCCLUSION_WORLD_HEIGHT/OCCLUSION_LAYER_COUNT
        WG.CaptureShoreBioluminescence((captureLayer-1)*bandHeight,captureLayer*bandHeight,domain)
    end

    gl.PopMatrix()
    gl.MatrixMode(GL.PROJECTION)
    gl.PopMatrix()
    gl.MatrixMode(GL.MODELVIEW)

    gl.UseShader(0)
    gl.Color(1, 1, 1, 1)
    gl.DepthMask(false)
    gl.DepthTest(false)
    gl.Blending(false)
    gl.Texture(false)
end

function widget:DrawWorldPreUnit()
    if windowLighting and sceneEnabled then windowLighting:Step() end
    if not topDownTex or refreshAccumulator < ATLAS_REFRESH_SECONDS then
        return
    end

    refreshAccumulator = refreshAccumulator % ATLAS_REFRESH_SECONDS
    if mapLights then mapLights.Refresh() end
    local windowOcclusionChanged=occlusionDirty
    sceneReady = false
    fogSourceUnits=fogClock<=fogRequestedUntil and {} or nil
    if fogHeights then fogHeights.ready=false end
    if localDetail then localDetail.ready=false end
    if occlusionDirty then
        rebuildOcclusionAtlas()
    end

    if windowLighting then
        windowLighting:Refresh(occlusionTex,windowOcclusionChanged,sceneTest and 1 or neonLightPercent)
    end
    local bandHeight = OCCLUSION_WORLD_HEIGHT / OCCLUSION_LAYER_COUNT
    if propagation and scene and sceneEnabled and sceneLayer ~= propagationLayer then
        gl.RenderToTexture(topDownTex, drawNeonPieces, sceneLayer)
        propagation:Draw(topDownTex,occlusionTex[sceneLayer],1,
            (sceneLayer-1)*bandHeight,sceneLayer*bandHeight,true)
        sceneRadiance = propagation.sceneTexture
        if localDetail then
            refreshLocalDetail(sceneLayer,topDownTex,occlusionTex[sceneLayer],drawNeonPieces,drawOcclusionLayer)
        end
    end
    gl.RenderToTexture(topDownTex, drawNeonPieces, propagationLayer)
    if propagation then
        propagation:Draw(topDownTex, occlusionTex[propagationLayer], 1,
            (propagationLayer-1)*bandHeight, propagationLayer*bandHeight)
        if scene and sceneEnabled then
            if sceneLayer == propagationLayer then
                sceneRadiance = propagation.unitTexture
                if localDetail then
                    refreshLocalDetail(sceneLayer,topDownTex,occlusionTex[sceneLayer],drawNeonPieces,drawOcclusionLayer)
                end
            end
            sceneReady = true
        end
    end

    if sceneReady and fogSourceUnits then
        if not fogHeights then
            fogHeights=VFS.Include('luaui/widgets_mosaic/include/radiance_fog_heights.lua').New()
        end
        local lamps
        if (sceneTest or neonLightPercent>0) and WG.GetVehicleHeadlightFogSources then
            lamps=WG.GetVehicleHeadlightFogSources()
        end
        fogHeights:Refresh(fogSourceUnits,lamps)
    end
    fogSourceUnits=nil

    if not propagationView and directLightShader and directLightTex then
        gl.RenderToTexture(directLightTex, function() drawDirectLight(0) end)
        gl.RenderToTexture(unoccludedTex, function() drawDirectLight(1) end)
        gl.RenderToTexture(firstHitTex, function() drawDirectLight(2) end)
    end
end

local function modelVertex(_, x, y, z)
    gl.Vertex(x, y, z)
end

local function emitDebugFaces(building, x0, y0, z0, x1, y1, z1)
    emitBoxFaces(modelVertex, building, x0, y0, z0, x1, y1, z1)
end

local function emitDebugLines(building, x0, y0, z0, x1, y1, z1)
    emitBoxLines(modelVertex, building, x0, y0, z0, x1, y1, z1)
end

function widget:UnitCreated(id,def)
    if windowLighting and windowLighting.TrackHouse then windowLighting:TrackHouse(id,def) end
    if mobileShadows then mobileShadows.collector:UnitCreated(id);mobileShadows:Invalidate() end
end
function widget:UnitDestroyed(id)
    if windowLighting and windowLighting.ForgetHouse then windowLighting:ForgetHouse(id) end
    if mobileShadows then mobileShadows.collector:UnitDestroyed(id);mobileShadows:Invalidate() end
end
function widget:UnitEnteredLos(id)
    if windowLighting then windowLighting:TrackHouse(id) end
    if mobileShadows then mobileShadows:Invalidate() end
end
function widget:UnitLeftLos(id)
    if windowLighting and windowLighting.ForgetHouse then windowLighting:ForgetHouse(id) end
    if mobileShadows then mobileShadows:Invalidate() end
end
function widget:PlayerChanged()
    if windowLighting and windowLighting.RebuildHouses then windowLighting:RebuildHouses() end
    if mobileShadows then mobileShadows:Invalidate() end
end

function widget:DrawWorld()
    local domain=localDetail and localDetail:CameraDomain()
    if mobileShadows then
        local ok,reason=pcall(mobileShadows.Update,mobileShadows,sceneEnabled and sceneReady and domain or nil)
        if not ok then disableMobileShadows("caster update",reason) end
    end
    if liveHeadlights then
        local bandHeight=OCCLUSION_WORLD_HEIGHT/OCCLUSION_LAYER_COUNT
        if liveVehicleProvider~=WG.CaptureVehicleHeadlightEmission or liveCombatProvider~=WG.CaptureCombatLightEmission then
            liveHeadlights.age=1 -- clear stale footprints on provider removal/reload
            liveVehicleProvider,liveCombatProvider=WG.CaptureVehicleHeadlightEmission,WG.CaptureCombatLightEmission
        end
        local night=sceneTest and 1 or neonLightPercent
        local combatActive=WG.CaptureCombatLightEmission and (not WG.HasCombatLightEmission or WG.HasCombatLightEmission(night))
        local active=combatActive or (night>0 and WG.CaptureVehicleHeadlightEmission)
        liveHeadlights:Draw(active and captureLiveLights or nil,(sceneLayer-1)*bandHeight,sceneLayer*bandHeight,
            domain,sceneEnabled and sceneReady and not not active)
    end
    if scene and sceneEnabled and sceneReady then
        local bandHeight=OCCLUSION_WORLD_HEIGHT/OCCLUSION_LAYER_COUNT
        if mobileShadows then
            local capture=liveHeadlights and liveHeadlights.localReady and captureLiveLights or nil
            local ok,reason=pcall(mobileShadows.CaptureSources,mobileShadows,capture,
                (sceneLayer-1)*bandHeight,sceneLayer*bandHeight,domain,localDetail,true)
            if not ok then disableMobileShadows("source capture",reason) end
        end
        -- Sweep direct searchlights at render frequency; the cascade only holds
        -- their small fixed bulb spill, so it cannot leave old searchlight pools.
        local frame=Spring.GetGameFrame()+(Spring.GetFrameTimeOffset and Spring.GetFrameTimeOffset() or 0)
        local objectiveLights=ObjectiveSources.CollectDirect(objectiveRadianceUnitTables,frame)
        scene:Draw(sceneRadiance,occlusionTex[sceneLayer],(sceneLayer-1)*bandHeight,sceneLayer*bandHeight,
            sceneStrength,1,localDetail,liveHeadlights,1,windowLighting,objectiveLights,mobileShadows)
    end
    if windowLighting then windowLighting:DrawWorld() end
    if not debugVoxelUnit then return end

    local building = occlusionBuildings[debugVoxelUnit]
    if not building or not Spring.ValidUnitID(debugVoxelUnit) or Spring.GetUnitIsDead(debugVoxelUnit) then
        debugVoxelUnit = nil
        debugVoxelSummary = ""
        return
    end

    gl.UseShader(0)
    gl.Texture(false)
    gl.DepthTest(false)
    gl.DepthMask(false)
    gl.Culling(false)
    gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)

    gl.PushMatrix()
    gl.UnitMultMatrix(debugVoxelUnit)

    gl.Color(0.1, 0.9, 1.0, 0.10)
    gl.BeginEnd(GL.QUADS, forEachColumnRun, building, emitDebugFaces)

    gl.LineWidth(1.25)
    gl.Color(0.1, 0.95, 1.0, 0.80)
    gl.BeginEnd(GL.LINES, forEachColumnRun, building, emitDebugLines)

    gl.PopMatrix()

    debugVoxelSummary = string.format(
        "Shadow house %d | columns %d | cell %g, floor %g elmos",
        debugVoxelUnit, building.columnCount, building.cellSize, building.levelHeight
    )

    gl.LineWidth(1)
    gl.Color(1, 1, 1, 1)
    gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
    gl.DepthTest(true)
end

function widget:DrawScreen()
    if windowLighting then
        windowLighting:DrawScreen(propagation and propagation.previewShader,
            propagation and propagation.previewExposureLoc,previewExposure)
    end
    if sceneTest and sceneEnabled then
        gl.Color(1,0.8,0.2,1)
        gl.Text("NEON SCENE TEST: full intensity | /radiancelight test off",16,vsy-40,14,"o")
        gl.Color(1,1,1,1)
    end
    if not DEBUG_VIEW or not previewVisible or not topDownTex then return end

    local size = math.floor(math.min(vsy * 0.28, (vsx - 80) / 4))
    local layer = math.max(1, math.min(OCCLUSION_LAYER_COUNT,
        math.floor((emitterY or 0) * OCCLUSION_LAYER_COUNT / OCCLUSION_WORLD_HEIGHT) + 1))
    local textures = {
        unoccludedTex or topDownTex,
        occlusionTex[layer],
        directLightTex or topDownTex,
        firstHitTex or topDownTex,
    }
    local titles = {
        "No occlusion (unit intensity)",
        "Column occupancy at emitter layer " .. layer,
        "Occluded (clearance " .. diagnosticClearance .. ")",
        "First hit: red=near receiver, blue=near emitter",
    }

    if propagationView and propagation and propagation.ready then
        textures = {topDownTex, occlusionTex[propagationLayer], propagation.unitTexture, propagation.texture}
        titles = {"Emission (unit intensity)", "Occupancy band " .. propagationLayer,
            "Propagated radiance (unit intensity)", "Radiance with day/night intensity"}
    end

    local u0,v0,u1,v1 = 0,0,1,1
    if propagationView then
        emitterU, emitterV, emitterY = getDebugEmitter()
        if previewSpan > 0 and emitterU then
            local du = math.min(1,previewSpan/Game.mapSizeX)
            local dv = math.min(1,previewSpan/Game.mapSizeZ)
            u0 = math.max(0, math.min(1-du,emitterU-du*0.5))
            v0 = math.max(0, math.min(1-dv,emitterV-dv*0.5))
            u1,v1 = u0+du,v0+dv
        end
    end
    gl.UseShader(0)
    gl.Blending(false)
    for i = 1, 4 do
        local x, y = 16 + (i - 1) * (size + 16), 16
        gl.Color(1, 1, 1, 1)
        gl.Texture(textures[i])
        if propagationView and propagation and propagation.ready and i ~= 2 then
            gl.UseShader(propagation.previewShader)
            glUniform(propagation.previewExposureLoc,previewExposure)
        end
        gl.TexRect(x, y, x + size, y + size, u0, v1, u1, v0)
        gl.UseShader(0)
        gl.Texture(false)
        if emitterU and emitterU >= u0 and emitterU <= u1 and emitterV >= v0 and emitterV <= v1 then
            local px, py = x + (emitterU-u0)/(u1-u0) * size, y + (v1-emitterV)/(v1-v0) * size
            gl.Color(0, 1, 0, 1)
            gl.Rect(px - 4, py - 1, px + 4, py + 1)
            gl.Rect(px - 1, py - 4, px + 1, py + 4)
        end
        gl.Color(1, 1, 1, 1)
        gl.Text(titles[i], x, y + size + 6, 11, "o")
    end

    if propagationView and propagation then
        gl.Text(string.format("Radiance propagation | height %.0f–%.0f | buildings %d | emission %.2f | range %.0f elmos | preview %.0f elmos, exposure %.2fx | unit %s piece %s",
            propagation.heightMin or 0, propagation.heightMax or 128, occlusionBuildingCount,
            neonLightPercent, (propagation.baseInterval or 0)*85,
            previewSpan,previewExposure,tostring(lockedUnit),tostring(lockedPiece)),16,size+44,13,"o")
    else
        gl.Text(string.format(
            "Radiance diagnostics | unit %s piece %s | height %.1f | column buildings %d | real emission %.2f",
            tostring(lockedUnit), tostring(lockedPiece), emitterY or 0, occlusionBuildingCount, neonLightPercent
        ), 16, size + 44, 13, "o")
    end

    if localDetail and localDetail.ready then
        gl.Text(string.format("Local detail: %.0f elmos | %.1f-elmo cells",localDetail.domain.span,
            localDetail.domain.span/512),16,size+92,12,"o")
    end
    if scene then
        gl.Text(string.format("Scene %s | %s | height %d–%d | strength %.2f%s",
            sceneEnabled and "ON" or "OFF",scene.mode,(sceneLayer-1)*128,sceneLayer*128,
            sceneStrength,sceneTest and " | FULL INTENSITY TEST" or ""),16,size+60,12,"o")
    end
    if debugVoxelUnit then
        gl.Text(debugVoxelSummary, 16, size + 76, 13, "o")
    end

    gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
end

function widget:Shutdown()
    if mapLights then mapLights.Shutdown(); mapLights=nil end
    if WG.SetMosaicRadianceQuality == setRadianceQuality then WG.SetMosaicRadianceQuality = nil end
    if WG.GetMosaicFogRadiance==getFogLighting then WG.GetMosaicFogRadiance=nil end
    if fogHeights then fogHeights:Shutdown();fogHeights=nil end
    if windowLighting then windowLighting:Shutdown();windowLighting=nil end
    if liveHeadlights then liveHeadlights:Shutdown();liveHeadlights=nil end
    if mobileShadows then mobileShadows:Shutdown();mobileShadows=nil end
    if WG.IsVehicleHeadlightCascadeActive == vehicleHeadlightCascadeActive then WG.IsVehicleHeadlightCascadeActive=nil end
    if WG.GetRainRadiance == getRainLighting then WG.GetRainRadiance = nil end
    if WG.GetVehicleLightOcclusion == getVehicleLightOcclusion then WG.GetVehicleLightOcclusion = nil end
    if localDetail then localDetail:Shutdown();localDetail=nil end
    sceneReady=false
    if scene then scene:Shutdown();scene=nil end
    if propagation then
        if WG.NeonRadiance == propagation then WG.NeonRadiance = nil end
        propagation:Shutdown()
        propagation = nil
    end
    widgetHandler:DeregisterGlobal("RecieveAllNeonUnitsPieces")
    widgetHandler:DeregisterGlobal("ReceiveObjectiveRadiancePieces")
    widgetHandler:DeregisterGlobal("ReceiveParadeRadianceScene")
    widgetHandler:DeregisterGlobal("GetParadeRoofHeight")
    widgetHandler:DeregisterGlobal("ReceiveBuildingShadowColumnsBegin")
    widgetHandler:DeregisterGlobal("ReceiveBuildingShadowColumn")
    widgetHandler:DeregisterGlobal("ReceiveBuildingShadowColumnsEnd")
    widgetHandler:DeregisterGlobal("ReceiveBuildingShadowColumnsRemove")

    if unoccludedTex then gl.DeleteTexture(unoccludedTex) end
    if firstHitTex then gl.DeleteTexture(firstHitTex) end

    if topDownTex then
        gl.DeleteTexture(topDownTex)
        topDownTex = nil
    end

    if directLightShader then
        gl.DeleteShader(directLightShader)
        directLightShader = nil
    end
    if directLightTex then
        gl.DeleteTexture(directLightTex)
        directLightTex = nil
    end

    for layer = 1, #occlusionTex do
        if occlusionTex[layer] then
            gl.DeleteTexture(occlusionTex[layer])
        end
    end
    occlusionTex = {}
    occlusionBuildings = {}
    occupancy = newOccupancy()
    occlusionDirty, occlusionBuildingCount = true, 0
    pendingBuildingColumns = {}
end
