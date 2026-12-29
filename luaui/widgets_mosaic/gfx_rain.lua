function widget:GetInfo()
    return {
        name = "Raymarched Rain",
        desc = "Lets it rain",
        author = "Picasso",
        date = "2023",
        license = "GNU GPL, v2 or later",
        layer = -13,
        enabled = true, --  loaded by default?
        hidden = false
    }
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

-- > debugEchoT(
local boolDebugActive = false
local reflectionDebug = false
local rainDetailDebug = 0
local rainIsolation = 0
local weathermanActive = false
local naturalRainPercent = 0.0
local rainShader = nil
local bindRainLighting
local glitterEnabled = true
local neonEnabled = true
local neonStrengthLoc, nightIntensity
local rainShaderFingerprint = "uncompiled"
local function sourceFingerprint(source)
    local a,b = 1,0
    for i=1,#source do
        a=(a+source:byte(i))%65521
        b=(b+a)%65521
    end
    return string.format("adler32:%08x",b*65536+a)
end

--------------------------------------------------------------------------------
--------------------------Configuration Components -----------------------------
local shaderFilePath        = "luaui/widgets_mosaic/shaders/"
local noisetextureFilePath  = ":l:luaui/images/noisetextures/rgbnoise.png"
local DAYLENGTH             = 28800

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------

local GL_ONE_MINUS_SRC_ALPHA = GL.ONE_MINUS_SRC_ALPHA
local GL_SRC_ALPHA           = GL.SRC_ALPHA
local glBlending             = gl.Blending
local glCopyToTexture        = gl.CopyToTexture
local glCreateShader         = gl.CreateShader
local glCreateTexture        = gl.CreateTexture
local glDeleteShader         = gl.DeleteShader
local glDeleteTexture        = gl.DeleteTexture
local glGetShaderLog         = gl.GetShaderLog
local glGetUniformLocation   = gl.GetUniformLocation
local glRenderToTexture      = gl.RenderToTexture
local glResetState           = gl.ResetState
local glTexture              = gl.Texture
local glTexRect              = gl.TexRect
local glUniform              = gl.Uniform
local glUniformMatrix        = gl.UniformMatrix
local glUseShader            = gl.UseShader
local spGetCameraPosition    = Spring.GetCameraPosition
local time                   = Spring.GetGameSeconds
local spGetCameraDirection   = Spring.GetCameraDirection
local eyex,eyey,eyez         = 0,0,0


--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
-- Variables
local pausedTime = 0
local lastFrametime = Spring.GetTimer()
local pipeline, hydraulics
local flowMapScaleLoc
local flowMapSlot = 6
local screentex, depthCopyTex, raincanvastex
local targetsFailed = false

local cityCenterLoc
local boolRainyArea = nil
local vsx, vsy, vpx, vpy = Spring.GetViewGeometry()
local rainPicPath                   = ":i256,256:luaui/images/snow/rain5.png"
local rainDroplettextureFilePath    = ":i256,256:luaui/images/snow/rain_droplets.png"
local startTimer = Spring.GetTimer()
local diffTime = 0
local uniformViewPrjInv
local uniformViewInv
local uniformViewProjection
local GL_DEPTH_COMPONENT   = 0x1902

local timePercentLoc
local reflectionDebugLoc
local rainIsolationLoc
local rainDetailDebugLoc
local rainPercentLoc
local rainPercent = 0.0
local terrainWetness, terrainFlowTime = 0, 0
local terrainWetnessLoc, terrainFlowTimeLoc
local terrainRunoffPath = "luaui/images/rain/terrain-runoff.png"
local function getRainIntensity() return rainPercent end
local function getRainWetness() return math.max(rainPercent, terrainWetness) end
-- Exponential response is independent of frame rate. Constants are visual
-- fill/drain times, not rainfall rates or a simulation of a map's watershed.
local function updateTerrainWater(dt)
    local _, _, paused = Spring.GetGameSpeed()
    if paused then return end
    dt = math.max(dt, 0)
    if hydraulics and getRainWetness() > 0.001 then hydraulics.update(dt) end
    local tau = rainPercent > terrainWetness and 8 or 35
    local decay = math.exp(-dt/tau)
    local old = terrainWetness
    terrainWetness = rainPercent + (old-rainPercent)*decay
    -- Integrate speed instead of multiplying absolute time by changing rain;
    -- changing weather must not teleport crests along the channels.
    local integral = rainPercent*dt + (old-rainPercent)*tau*(1-decay)
    terrainFlowTime = terrainFlowTime + 0.20*dt + 0.80*integral
end
local timePercent = 0
local hours = 12
local minutes = 0
local seconds = 0

local sunCol = {0,0,0}
local skyCol = {0,0,0}
local sunPos = {0.0,0.0, 1.0}

local uniformSunColor
local uniformSkyColor
local uniformSunPos
local uniformEyePos
local uniformRainAltitude
local uniformProjection
local uniformTime
local uniformViewPortSize
local modelDepthTexIndex    = 0
local mapDepthTexIndex      = 1
local rainDroplettTexIndex  = 2
local screentexIndex        = 3
local normaltexIndex        = 4
local normalunittexIndex    = 5
local noisetexIndex         = 7
local raintexIndex          = 8
local dephtCopyTexIndex     = 9
local eyePos = {spGetCameraPosition()}
local eyeDir = {spGetCameraDirection()}
-- /rainreflection on isolates wet-surface reflections and temporarily forces rain.
-- /rainreflection off restores the current weather amount.
-- /Weatherman on forces full rain locally; off restores the natural weather cycle.

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
local function releaseTargets()
    if raincanvastex then pipeline:Delete(raincanvastex) end
    if screentex then glDeleteTexture(screentex) end
    if depthCopyTex then glDeleteTexture(depthCopyTex) end
    raincanvastex, screentex, depthCopyTex = nil, nil, nil
end

function widget:ViewResize()
    releaseTargets()
    vsx, vsy, vpx, vpy = Spring.GetViewGeometry()
    targetsFailed = false
end

-- Keep only the two world snapshots and the half-float overlay. Map and
-- model normals are borrowed from Recoil, including after viewport changes.
local function ensureTargets()
    if raincanvastex then return true end
    if targetsFailed or vsx < 1 or vsy < 1 then return false end

    depthCopyTex = glCreateTexture(vsx, vsy, {
        format = GL_DEPTH_COMPONENT,
        min_filter = GL.NEAREST,
        mag_filter = GL.NEAREST,
    })
    if depthCopyTex then
        screentex = glCreateTexture(vsx, vsy, {
            min_filter = GL.LINEAR,
            mag_filter = GL.LINEAR,
            wrap_s = GL.CLAMP_TO_EDGE,
            wrap_t = GL.CLAMP_TO_EDGE,
        })
    end
    if screentex then
        raincanvastex = pipeline:Texture(vsx, vsy, {
            min_filter = GL.LINEAR,
            mag_filter = GL.LINEAR,
            wrap_s = GL.CLAMP_TO_EDGE,
            wrap_t = GL.CLAMP_TO_EDGE,
            format = GL.RGBA16F or 0x881A,
        })
    end
    if raincanvastex then return true end

    releaseTargets()
    targetsFailed = true
    Spring.Echo("Rain: could not allocate render targets. Retrying on viewport resize.")
    return false
end

local quality, activeLevel
local function compileRain(level)
    if level == activeLevel then return true end
    local fragmentShader = quality.fragment(level, shaderFilePath)
    local vertexShader = VFS.LoadFile(shaderFilePath .. "rainShader.vert")
    if not fragmentShader or not vertexShader then
        Spring.Echo("Rain shader source unavailable for quality " .. tostring(level))
        return false
    end
    local uniformInt = {
        modelDepthTex = modelDepthTexIndex,
        mapDepthTex = mapDepthTexIndex,
        rainDroplettTex = rainDroplettTexIndex,
        screentex = screentexIndex,
        normaltex = normaltexIndex,
        normalunittex= normalunittexIndex,      
        noisetex = noisetexIndex,
        raintex = raintexIndex,
        dephtCopyTex = dephtCopyTexIndex,
        rainRadianceTex = 10, rainOccupancyTex = 11,
        rainLocalRadianceTex = 12, rainLocalOccupancyTex = 13,
        terrainFlowTex = flowMapSlot, terrainRunoffTex = 14
    }

    local candidate =
        glCreateShader(
        {
            fragment = fragmentShader,
            vertex = vertexShader,
            uniformInt = uniformInt,
            uniform = {
                timePercent = 0,
                rainPercent= 0,
                terrainWetness = 0, terrainFlowTime = 0,
                clipZeroToOne = (Platform and Platform.glSupportClipSpaceControl) and 1 or 0,
                reflectionDebug = 0,
                rainDetailDebug = 0,
                rainIsolation = 0,
                time = diffTime,
                scale = 0,
            },
            uniformFloat = {
                viewPortSize = {vsx, vsy},
                cityCenter  = {0,0,0},
                sunCol    = {0,0,0},
                skyCol    = {0,0,0},
                sunPos      = {0,0,1},
                eyePos = {0, 0, 0},
                eyeDir = {0, 0, 0}
            }
        }
    )

    if not candidate then
        Spring.Echo("Rain shader compilation failed for " .. quality.names[level])
        Spring.Echo(glGetShaderLog())
        return false
    end

    -- Only retire the previous program once the replacement has linked.
    -- Switching quality must not reset the weather clock or the wet ground.
    if rainShader then glDeleteShader(rainShader) end
    rainShader, activeLevel = candidate, level
    rainShaderFingerprint = sourceFingerprint(fragmentShader .. vertexShader)
    timePercentLoc                  = glGetUniformLocation(rainShader, "timePercent")
    rainPercentLoc                  = glGetUniformLocation(rainShader, "rainPercent")
    flowMapScaleLoc = glGetUniformLocation(rainShader, "flowMapScale")
    terrainWetnessLoc = glGetUniformLocation(rainShader, "terrainWetness")
    terrainFlowTimeLoc = glGetUniformLocation(rainShader, "terrainFlowTime")
    reflectionDebugLoc              = glGetUniformLocation(rainShader, "reflectionDebug")
    rainIsolationLoc = glGetUniformLocation(rainShader, "rainIsolation")
    neonStrengthLoc = glGetUniformLocation(rainShader, "rainNeonStrength")
    rainDetailDebugLoc              = glGetUniformLocation(rainShader, "rainDetailDebug")
    uniformViewPortSize             = glGetUniformLocation(rainShader, "viewPortSize")
    cityCenterLoc                   = glGetUniformLocation(rainShader, "cityCenter")
    uniformTime                     = glGetUniformLocation(rainShader, "time")
    uniformEyePos                   = glGetUniformLocation(rainShader, "eyePos")
    uniformRainAltitude             = glGetUniformLocation(rainShader, "rainAltitude")
    unformEyeDir                    = glGetUniformLocation(rainShader, "eyeDir")

    uniformViewPrjInv               = glGetUniformLocation(rainShader, 'viewProjectionInv')
    uniformViewInv                  = glGetUniformLocation(rainShader, 'viewInv')
    uniformViewMatrix               = glGetUniformLocation(rainShader, 'viewMatrix')
    uniformViewProjection           = glGetUniformLocation(rainShader, 'viewProjection')
    uniformProjection               = glGetUniformLocation(rainShader, 'projection')
    uniformSunColor                 = glGetUniformLocation(rainShader, 'sunCol')
    uniformSkyColor                 = glGetUniformLocation(rainShader, 'skyCol')
    uniformSunPos                   = glGetUniformLocation(rainShader, 'sunPos')
    bindRainLighting = VFS.Include("luaui/widgets_mosaic/include/rain_lighting.lua")(rainShader)
    Spring.Echo("gfx_rain: Shader compiled: " .. quality.names[level])
    return true
end

--------------------------------------------------------------------------------
--------------------------------------------------------------------------------
local function getDetermenisticHash()
    local accumulated = 0
    local mapName = Game.mapName
    local mapNameLength = string.len(mapName)

    for i = 1, mapNameLength do
        accumulated = accumulated + string.byte(mapName, i)
    end

    accumulated = accumulated + Game.mapSizeX
    accumulated = accumulated + Game.mapSizeZ
    return accumulated
end
local boolIsMapNameOverride = false
local function isMapNameRainyOverride(mapName)
    local map = string.lower(mapName)
    local ManualBuildingPlacement = {}        
        ManualBuildingPlacement[1] = "mosaic_lastdayofdubai_v"

      for i=1, #ManualBuildingPlacement do
        if string.find(map, ManualBuildingPlacement[i] ) then return true end
    end
    return false
end

local function isRainyArea()
    return getDetermenisticHash() % 2 == 0 or boolIsMapNameOverride 
end

local function getDayTime()
    local morningOffset = (DAYLENGTH / 2)
    local Frame = (Spring.GetGameFrame() + morningOffset) % DAYLENGTH
    local percent = Frame / DAYLENGTH
    local hours = math.floor((Frame / DAYLENGTH) * 24)
    local minutes = math.ceil((((Frame / DAYLENGTH) * 24) - hours) * 60)
    local seconds = 60 - ((24 * 60 * 60 - (hours * 60 * 60) - (minutes * 60)) % 60)
    return hours, minutes, seconds, percent
end

local function isRaining()   

    if boolRainyArea == nil then
        boolRainyArea = isRainyArea()        
--        Spring.Echo("Is rainy area:"..tostring(boolRainyArea))
    end

    if boolRainyArea == false then
        return false
    end

    local gameFrames = Spring.GetGameFrame()
    local dayNr = gameFrames / DAYLENGTH

    return dayNr % 3 < 1.0 and (hours > 18 or hours < 7)
end

local tresholdCrossValueStore = 0.0
local function onTresholdCrossWriteToMapTexture()
    if math.abs(tresholdCrossValueStore - rainPercent) > 0.1 then
        tresholdCrossValueStore = rainPercent

        --glCopyToTexture("$map_reflection", 0, 0, vpx, vpy, vsx, vsy)
    end
end

local accumulatedDT = 0
local lastActiveRainSoundDt = 0

local rainCapture = VFS.Include("luaui/widgets_mosaic/include/rain_capture.lua")({
    ready = function() return rainShader ~= nil and not targetsFailed end,
    save = function()
        return {rain = rainPercent, debug = boolDebugActive, reflection = reflectionDebug,
            isolation = rainIsolation, detail = rainDetailDebug, wetness = terrainWetness, flowTime = terrainFlowTime}
    end,
    restore = function(state)
        if hydraulics then hydraulics.endCapture() end
        rainPercent, boolDebugActive = state.rain, state.debug
        reflectionDebug, rainDetailDebug = state.reflection, state.detail
        rainIsolation = state.isolation or 0
        terrainWetness, terrainFlowTime = state.wetness, state.flowTime
    end,
    prepare = function()
        boolDebugActive, reflectionDebug, rainDetailDebug = false, false, 0
        hours, minutes, seconds, timePercent = getDayTime()
        sunCol, skyCol = {gl.GetAtmosphere("sunColor")}, {gl.GetAtmosphere("skyColor")}
        sunPos = {gl.GetSun("pos")}
    end,
    -- Snapshot stages show settled water at each level, with a repeatable phase.
    setRain = function(amount) rainPercent, terrainWetness = amount, amount end,
    metadata = function()
        return "rain_isolation\t" .. rainIsolation .. "\nwater_revision\thydraulic-runoff-v8\nhydraulics_requested\t" .. tostring(hydraulics.enabled) .. "\nshader_fingerprint\t" .. rainShaderFingerprint .. "\n" .. string.format("time_percent\t%.8f\nsun_rgb\t%s\nsky_rgb\t%s\nsun_direction\t%s\nglitter\t%s\nneon_reflections\t%s\n",
            timePercent, table.concat(sunCol, ","), table.concat(skyCol, ","),
            table.concat(sunPos, ","), tostring(glitterEnabled), tostring(neonEnabled))
    end,
})

local function setRainQuality(level)
    if not quality.names[level] or rainCapture.active() then return activeLevel end
    if level ~= activeLevel and compileRain(level) then
        targetsFailed = false
        quality.save(level)
    end
    return activeLevel
end

function widget:Update(dt)  
    if rainCapture.update(dt) then return end
    accumulatedDT = accumulatedDT + dt
    -- Keep the natural cycle running underneath visual overrides.
    if isRaining() then
        naturalRainPercent = math.min(1.0, naturalRainPercent + 0.0002)
    else
        naturalRainPercent = math.max(0.0, naturalRainPercent - 0.0001)
    end
    rainPercent = (weathermanActive or boolDebugActive) and 1.0 or naturalRainPercent
    updateTerrainWater(dt)
    if boolDebugActive then  
        rainPercent = 1.0
        return 
    end
    if rainPercent > 0.25 and accumulatedDT - lastActiveRainSoundDt > 5.0 then
        if math.random(0,1) == 1 then
            local randThunderIndex = math.random(1,6)
            local pathToThunder = "LuaUi/sounds/weather/thunder/thunder"..randThunderIndex..".ogg"
            Spring.PlaySoundFile(pathToThunder, math.min(1.0, (2.0 * rainPercent)+ 0.1), 'ui')
        end
        Spring.PlaySoundFile("LuaUi/sounds/weather/rain.ogg", math.min(1.0, 2.0 * rainPercent), 'ui')
        lastActiveRainSoundDt= accumulatedDT
    end
end

function widget:Shutdown()
    if WG.SetMosaicRainQuality == setRainQuality then WG.SetMosaicRainQuality = nil end
    rainCapture.shutdown()
    if hydraulics then hydraulics.shutdown() end
    if WG.GetMosaicRainIntensity == getRainIntensity then WG.GetMosaicRainIntensity = nil end
    if WG.GetVehicleHeadlightWetness == getRainWetness then WG.GetVehicleHeadlightWetness = nil end
    releaseTargets()
    if rainShader then
        glDeleteShader(rainShader)
        rainShader = nil
    end
end

local function updateUniforms(flowMap)
    onTresholdCrossWriteToMapTexture()
    diffTime = Spring.DiffTimers(lastFrametime, startTimer) 
    diffTime = diffTime - pausedTime
    diffTime = rainCapture.shaderTime() or diffTime
    --Spring.Echo("Time passed:"..diffTime)
    glUniform(rainPercentLoc, rainPercent)
    glUniform(terrainWetnessLoc, terrainWetness)
    glUniform(flowMapScaleLoc, flowMap and 1/Game.mapSizeX or 0, flowMap and 1/Game.mapSizeZ or 0)
    glUniform(terrainFlowTimeLoc, rainCapture.shaderTime() or terrainFlowTime)
    glUniform(reflectionDebugLoc, reflectionDebug and 1 or 0)
    glUniform(rainDetailDebugLoc, rainDetailDebug)
    glUniform(rainIsolationLoc, rainIsolation)
    glUniform(neonStrengthLoc, neonEnabled and glitterEnabled and rainIsolation ~= 1
        and nightIntensity(timePercent) or 0)
    glUniform(timePercentLoc, timePercent)
    glUniform(uniformViewPortSize, vsx, vsy )
    glUniform(uniformTime, diffTime )
    local eyePos = {spGetCameraPosition()}
    glUniform(uniformEyePos,eyePos[1],eyePos[2], eyePos[3] )
    -- Height above the terrain or sea lets the entire view skip subpixel work.
    local ground = Spring.GetGroundHeight(eyePos[1], eyePos[3]) or 0
    glUniform(uniformRainAltitude, eyePos[2] - math.max(ground, 0))
    local eyeDir = {spGetCameraDirection()}
    glUniform(unformEyeDir,eyeDir[1], eyeDir[2], eyeDir[3] )


    glUniform(uniformSunColor, sunCol[1], sunCol[2], sunCol[3]);
    glUniform(uniformSkyColor, skyCol[1], skyCol[2], skyCol[3]);
    glUniform(uniformSunPos, sunPos[1], sunPos[2], sunPos[3]);

    glUniformMatrix(uniformViewPrjInv     , "viewprojectioninverse")
    glUniformMatrix(uniformViewInv        , "viewinverse")
    glUniformMatrix(uniformViewProjection , "viewprojection")
    glUniformMatrix(uniformViewMatrix     , "view")
    glUniformMatrix(uniformProjection     , "projection")

end

local function renderToTextureFunc()
    glTexRect(-1, -1, 1, 1, 0, 0, 1, 1)
end

local function cleanUp()
    glResetState()
    glUseShader(0)
    for slot = 0, 14 do glTexture(slot, false) end
    glBlending(true)
end

local function prepareTextures(flowMap)
    glBlending(false)
    -- CopyToTexture leaves the destination on texture unit 0. Take both
    -- snapshots before binding the separate model and combined depth inputs.
    glCopyToTexture(screentex, 0, 0, vpx, vpy, vsx, vsy)
    glCopyToTexture(depthCopyTex, 0, 0, vpx, vpy, vsx, vsy)
    glTexture(modelDepthTexIndex,"$model_gbuffer_zvaltex")
    glTexture(mapDepthTexIndex,"$map_gbuffer_zvaltex")
    glTexture(rainDroplettTexIndex, rainDroplettextureFilePath);
    glTexture(screentexIndex, screentex)
    glTexture(normaltexIndex,"$map_gbuffer_normtex")
    glTexture(normalunittexIndex,"$model_gbuffer_normtex")
    glTexture(noisetexIndex, noisetextureFilePath);
    glTexture(raintexIndex, rainPicPath)
    glTexture(dephtCopyTexIndex, depthCopyTex)
    glTexture(flowMapSlot, flowMap or false)
    glTexture(14, terrainRunoffPath)
end

function widget:DrawScreenEffects()
    if not raincanvastex or getRainWetness() <= 0.001 then return end
    glBlending(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA) 
    glTexture(0, raincanvastex)
    glTexRect(0, vsy, vsx, 0)
    glTexture(0, false);
end

-- Capture after the complete scene, effects and UI, not the intermediate rain FBO.
function widget:DrawScreenPost()
    if hydraulics.captureReady() then rainCapture.draw() end
end

function widget:Initialize()
    WG.GetMosaicRainIntensity = getRainIntensity
    WG.GetVehicleHeadlightWetness = getRainWetness
    local Pipeline = VFS.Include("luaui/widgets_mosaic/include/fbo_pipeline.lua")
    pipeline = Pipeline.New()
    hydraulics = VFS.Include("luaui/widgets_mosaic/include/rain_hydraulics.lua")(Pipeline.New(), shaderFilePath)
    if not glCreateShader or not glCopyToTexture or (not pipeline.optimized and not glRenderToTexture) then
        Spring.Echo("Rain: shader, scene capture or render target support unavailable")
        widgetHandler:RemoveWidget(self)
        return
    end
    boolIsMapNameOverride = isMapNameRainyOverride(Game.mapName)
    -- Stay loaded on dry maps so Weatherman can override their weather.
    lastFrametime = Spring.GetTimer()
    self:ViewResize()
    startTimer = Spring.GetTimer()
    nightIntensity = VFS.Include("luaui/widgets_mosaic/include/radiance_time.lua").Intensity
    quality = VFS.Include("luaui/widgets_mosaic/include/rain_quality.lua")
    local level = quality.read()
    if not compileRain(level) then
        if level == quality.default or not compileRain(quality.default) then
            widgetHandler:RemoveWidget(self)
            return
        end
        quality.save(quality.default)
    end
    WG.SetMosaicRainQuality = setRainQuality
end

local function cameraIsUnchanged()
    local newCamPos = {spGetCameraPosition()}
    local newCamDir = {spGetCameraDirection()}
        if newCamPos ~= eyePos then return false end

        if  newCamDir ~= eyeDir then return false end
        return true
    end

function widget:DrawWorld()
    if not rainShader then return end
    if getRainWetness() <= 0.001 then
        if not rainCapture.active() then hydraulics.dry() end
        if raincanvastex then releaseTargets() end
        return
    end
    local _, _, isPaused = Spring.GetGameSpeed()
    if raincanvastex and isPaused and not rainCapture.active() and cameraIsUnchanged() then
        local currentTime = Spring.GetTimer()
        pausedTime = pausedTime + Spring.DiffTimers(currentTime, lastFrametime)
        return
    end
    if not ensureTargets() then
        if targetsFailed and rainCapture.active() then rainCapture.command("rainsnap cancel") end
        return
    end

    lastFrametime = Spring.GetTimer()
    local flowMap = hydraulics.draw(rainPercent, rainCapture.shaderTime() ~= nil)
    prepareTextures(flowMap)
    glUseShader(rainShader)
    updateUniforms(flowMap)
    bindRainLighting(glitterEnabled)
    pipeline:Draw(raincanvastex, renderToTextureFunc)
    cleanUp()
end

function widget:GameFrame()
    hours,minutes,seconds, timePercent = getDayTime()
    sunCol = {gl.GetAtmosphere("sunColor")}
    skyCol = {gl.GetAtmosphere("skyColor")}
    sunPos = {gl.GetSun('pos')}

    eyePos = {spGetCameraPosition()}
    eyeDir =  {spGetCameraDirection()} 
end
--------------------------------------------------------------------------------
--------------------------------------------------------------------------------


function widget:TextCommand(command)
    if rainCapture.command(command) then return true end
    local weatherCommand = command:lower():match("^%s*(.-)%s*$")
    if rainCapture.active() and (weatherCommand:match("^rain") or weatherCommand:match("^weatherman")) then
        Spring.Echo("Rain capture: finish or /rainsnap cancel before changing rain debug settings")
        return true
    end
    if weatherCommand == "weatherman on" or weatherCommand == "weatherman off" then
        weathermanActive = weatherCommand == "weatherman on"
        rainPercent = (weathermanActive or boolDebugActive) and 1.0 or naturalRainPercent
        Spring.Echo(weathermanActive and "Weatherman: rain forced on (local visuals)"
            or "Weatherman: natural weather restored")
        return true
    elseif weatherCommand == "weatherman" or weatherCommand:match("^weatherman%s") then
        Spring.Echo("Usage: /Weatherman on | /Weatherman off")
        return true
    end
    if weatherCommand == "rainneon on" or weatherCommand == "rainneon off" then
        neonEnabled = weatherCommand == "rainneon on"
        Spring.Echo(neonEnabled and "Rain: elongated night reflections on" or "Rain: elongated night reflections off")
        return true
    end
    if weatherCommand == "rainflow on" or weatherCommand == "rainflow off" then
        hydraulics.enabled = weatherCommand == "rainflow on"
        if not hydraulics.enabled then hydraulics.dry() end
        Spring.Echo(hydraulics.enabled and "Rain: hydraulic runoff enabled" or "Rain: local channels only")
        return true
    end
    local isolationViews = { ["rainview noreflections"] = 1,
        ["rainview norelief"] = 2, ["rainview nofoam"] = 3 }
    if isolationViews[command] then
        rainIsolation = isolationViews[command]
        rainDetailDebug, reflectionDebug = 0, false
        Spring.Echo("Rain layer comparison: " .. command .. "; /rainview off restores all layers")
        return true
    end
    if command == "rainview off" then
        rainIsolation, reflectionDebug = 0, false
    end
    local detailViews = { ["rainview off"] = 0, ["rainview rain"] = 1,
                          ["rainview runoff"] = 2, ["rainview normals"] = 3,
                          ["rainview scale"] = 4, ["rainview beads"] = 5,
                          ["rainview flow"] = 6 }
    if detailViews[command] ~= nil then
        rainDetailDebug = detailViews[command]
        if rainDetailDebug == 4 then
            Spring.Echo("Rain scale: 4 engine units per projected square; cyan models, orange terrain")
        elseif rainDetailDebug == 5 then
            Spring.Echo("Rain beads: roof droplet/wake coverage, 4x display gain")
        elseif rainDetailDebug == 6 then
            Spring.Echo("Rain flow: red +X, green +Z, brightness = discharge, blue = accumulated water")
        end
        Spring.Echo("Rain detail view: " .. command .. " (uses current weather)")
        return true
    end
    if command == "rainglitter on" or command == "rainglitter off" then
        glitterEnabled = command == "rainglitter on"
        return true
    end
    if command == "rainreflection on" then
        reflectionDebug = true
        boolDebugActive = true
        rainPercent = 1.0
        Spring.Echo("Rain: reflection-only view enabled")
        return true
    elseif command == "rainreflection off" then
        reflectionDebug = false
        boolDebugActive = false
        rainPercent = weathermanActive and 1.0 or naturalRainPercent
        Spring.Echo("Rain: normal rendering restored")
        return true
    end
end

