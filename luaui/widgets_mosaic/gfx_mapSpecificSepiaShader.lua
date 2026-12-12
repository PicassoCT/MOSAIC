function widget:GetInfo()
    return {
        name = "Sepia Shader Filter",
        desc = "Daylight colour grading by city location, with optional classic sepia",
        author = "ChatGPT",
        date = "2025-06-28",
        license = "MIT",
        layer = 0,
        enabled = true,
    }
end

-- Share the location widget's map metadata and deterministic city selection.
-- Load only the config helpers, without initializing synced game state.
local MosaicConfig = VFS.Include("scripts/lib_mosaic.lua",
    setmetatable({MOSAIC_CONFIG_ONLY = true}, {__index = getfenv and getfenv(1) or _ENV}))
local location = MosaicConfig.getCityGeography(Game)
local grading = VFS.Include("luaui/widgets_mosaic/include/location_grading.lua")
local grade = grading.Resolve(location)
local mapKey = Game.mapName:lower()
local defaultEnabled = not location.isDubaiMap and not mapKey:find("tabula", 1, true)

local defaultStrength = 0.75
local dayLength = 28800
local sunrise = dayLength / 4
local sunset = 3 * sunrise
local radiansPerFrame = 2 * math.pi / dayLength
local spGetGameFrame = Spring.GetGameFrame
local spGetViewGeometry = Spring.GetViewGeometry
local mathSin = math.sin
local glCreateShader = gl.CreateShader
local glUseShader = gl.UseShader
local glDeleteShader = gl.DeleteShader
local glTexture = gl.Texture
local glTexRect = gl.TexRect
local glCopyToTexture = gl.CopyToTexture
local glUniform = gl.Uniform
local glPushAttrib = gl.PushAttrib
local glPopAttrib = gl.PopAttrib
local glBlending = gl.Blending
local glAlphaTest = gl.AlphaTest
local glDepthTest = gl.DepthTest
local glDepthMask = gl.DepthMask
local glCulling = gl.Culling
local attribMask = GL.ENABLE_BIT + GL.DEPTH_BUFFER_BIT + GL.TEXTURE_BIT + GL.CURRENT_BIT
local sepiaShader, sepiaUniformIntensity, sceneTexture
local classicUniform, lastClassic
local vsx, vsy, vpx, vpy
local allocationFailed = false

-- Keep the controls available even when the map defaults to off.
local enabledByMap, strengthByMap, classicByMap = {}, {}, {}
local enabled, strength, classic = defaultEnabled, defaultStrength, false
local function clampStrength(value)
    return math.max(0, math.min(1, value))
end

local sepia = {
    getGradeName = function() return grade.name end,
    getClassic = function() return classic end,
    setClassic = function(value)
        classic = value == true
        classicByMap[mapKey] = classic
    end,
    getEnabled = function() return enabled end,
    setEnabled = function(value)
        enabled = value == true
        enabledByMap[mapKey] = enabled
    end,
    getStrength = function() return strength end,
    setStrength = function(value)
        strength = clampStrength(value)
        strengthByMap[mapKey] = strength
    end,
}

function widget:GetConfigData()
    return { enabledByMap = enabledByMap, strengthByMap = strengthByMap, classicByMap = classicByMap }
end

function widget:SetConfigData(data)
    enabledByMap = data.enabledByMap or {}
    strengthByMap = data.strengthByMap or {}
    classicByMap = data.classicByMap or {}
    classic = classicByMap[mapKey] == true
    enabled = enabledByMap[mapKey]
    if enabled == nil then enabled = defaultEnabled end
    strength = clampStrength(strengthByMap[mapKey] or defaultStrength)
end

local function CreateSepiaShader()
    local shader = glCreateShader({
        fragment = [[
            uniform sampler2D tex0;
            uniform float intensity;
            uniform float classicSepia;
            uniform vec3 shadowTint;
            uniform vec3 highlightTint;
            uniform float saturation;
            uniform float contrast;

            vec3 sepia(vec3 rgb) {
                return vec3(
                    dot(rgb, vec3(0.393, 0.769, 0.189)),
                    dot(rgb, vec3(0.349, 0.686, 0.168)),
                    dot(rgb, vec3(0.272, 0.534, 0.131))
                );
            }

            vec3 locationGrade(vec3 rgb) {
                float luma = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
                vec3 tint = mix(shadowTint, highlightTint, smoothstep(0.1, 0.82, luma));
                vec3 adjustment = tint + (rgb - luma) * (saturation - 1.0)
                    + (luma - 0.5) * (contrast - 1.0);
                // Leave black, white and high-chroma signals such as neon alone.
                float chroma = max(max(rgb.r, rgb.g), rgb.b) - min(min(rgb.r, rgb.g), rgb.b);
                float mask = 4.0 * luma * (1.0 - luma) * (1.0 - smoothstep(0.35, 0.72, chroma));
                return clamp(rgb + mask * adjustment, 0.0, 1.0);
            }

            void main() {
                vec4 color = texture2D(tex0, gl_TexCoord[0].st);
                vec3 graded = classicSepia > 0.5 ? sepia(color.rgb) : locationGrade(color.rgb);
                gl_FragColor = vec4(mix(color.rgb, graded, intensity), color.a);
            }
        ]],
        vertex = [[
            void main() {
                gl_Position = gl_ModelViewProjectionMatrix * gl_Vertex;
                gl_TexCoord[0] = gl_MultiTexCoord0;
            }
        ]],
        uniformInt = {
            tex0 = 0,
        },
        uniformFloat = {
            shadowTint = grade.shadows,
            highlightTint = grade.highlights,
            contrast = grade.contrast,
            saturation = grade.saturation,
        }
    })

    return shader
end

local function releaseScene()
    if sceneTexture then
        gl.DeleteTexture(sceneTexture)
        sceneTexture = nil
    end
end

function widget:ViewResize()
    releaseScene()
    vsx, vsy, vpx, vpy = spGetViewGeometry()
    allocationFailed = false
end

function widget:Initialize()
    WG.sepia = sepia
    self:ViewResize()
end

function widget:Shutdown()
    if WG.sepia == sepia then WG.sepia = nil end
    releaseScene()
    if sepiaShader then glDeleteShader(sepiaShader) end
end

local function prepareScene()
    if allocationFailed or vsx <= 0 or vsy <= 0 then return false end
    if not sepiaShader then
        sepiaShader = CreateSepiaShader()
        if not sepiaShader then
            Spring.Echo("Sepia shader compilation failed", gl.GetShaderLog())
            allocationFailed = true
            return false
        end
        sepiaUniformIntensity = gl.GetUniformLocation(sepiaShader, "intensity")
        classicUniform = gl.GetUniformLocation(sepiaShader, "classicSepia")
    end
    sceneTexture = gl.CreateTexture(vsx, vsy, {
        format = GL.RGBA8,
        min_filter = GL.NEAREST, mag_filter = GL.NEAREST,
        wrap_s = GL.CLAMP_TO_EDGE, wrap_t = GL.CLAMP_TO_EDGE,
    })
    if not sceneTexture then
        Spring.Echo("Sepia could not allocate a scene texture. Retrying on resize.")
        allocationFailed = true
        return false
    end
    return true
end

local function getIntensity()
    if not enabled or strength <= 0 then return 0 end
    local phase = (spGetGameFrame() + dayLength / 2) % dayLength
    -- Exact endpoints avoid a nearly-zero but still active draw at sunset.
    if phase <= sunrise or phase >= sunset then return 0 end
    return strength * mathSin((phase - sunrise) * radiansPerFrame)
end

function widget:DrawScreenEffects()
    local intensity = getIntensity()
    if intensity <= 0 then
        releaseScene()
        return
    end
    if not sceneTexture and not prepareScene() then return end

    -- Read the current viewport once, then grade directly into the caller's target.
    glPushAttrib(attribMask)
    glCopyToTexture(sceneTexture, 0, 0, vpx, vpy, vsx, vsy)
    glBlending(false)
    glAlphaTest(false)
    glDepthTest(false)
    glDepthMask(false)
    glCulling(false)
    glUseShader(sepiaShader)
    if lastClassic ~= classic then
        glUniform(classicUniform, classic and 1 or 0)
        lastClassic = classic
    end
    glUniform(sepiaUniformIntensity, intensity)
    glTexture(0, sceneTexture)
    glTexRect(0, 0, vsx, vsy, 0, 0, 1, 1)
    glTexture(0, false)
    glUseShader(0)
    glPopAttrib()
end
