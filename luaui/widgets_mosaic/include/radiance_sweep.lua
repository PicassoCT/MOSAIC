-- Optional whole-map solver. Only loaded from a draw call after opt-in.
-- The caller owns the usual scene, unit and preview textures.
local PATH = "luaui/widgets_mosaic/shaders/radiancecascade/"
local SIZE, STRIP = 512, 32
local glUseShader, glTexture = gl.UseShader, gl.Texture
local glBindImageTexture, glDispatchCompute = gl.BindImageTexture, gl.DispatchCompute
local glMemoryBarrier = gl.MemoryBarrier
local glUniform, glUniformInt = gl.Uniform, gl.UniformInt
local format = GL.RGBA16F or 0x881A
local imageBarrier = GL.SHADER_IMAGE_ACCESS_BARRIER_BIT or 0x20
local fetchBarrier = GL.TEXTURE_FETCH_BARRIER_BIT or 0x08
local framebufferBarrier = GL.FRAMEBUFFER_BARRIER_BIT or 0x400

local function compile(file, samplers)
    local source = assert(VFS.LoadFile(PATH .. file), "missing " .. file)
    local shader = gl.CreateShader({compute = source, uniformInt = samplers})
    if not shader then error(file .. " failed to compile: " .. tostring(gl.GetShaderLog())) end
    return shader
end

local function unbindImage()
    glBindImageTexture(0, nil, nil, nil, nil, format)
end

local Sweep = {}
Sweep.__index = Sweep

function Sweep.New()
    return setmetatable({}, Sweep)
end

function Sweep:Initialize()
    for _, name in ipairs({"BindImageTexture", "DispatchCompute", "MemoryBarrier"}) do
        assert(gl[name], "Recoil LuaUI is missing gl." .. name)
    end
    local version = Platform and Platform.glVersionNum
    if not version and gl.GetString then
        -- Some MOSAIC widget environments omit Platform.
        local major, minor = (gl.GetString(GL.VERSION or 0x1F02) or ""):match("^(%d+)%.(%d+)")
        if major then version = tonumber(major) * 10 + tonumber(minor) end
    end
    assert(not version or version >= 43, "OpenGL 4.3 required")
    assert(not Platform or Platform.glHaveGL4 ~= false, "Recoil GL4 support disabled or unavailable")
    self.sweep = compile("sweep.comp", {emissionTex = 0, occupancyTex = 1})
    self.resolve = compile("sweep_resolve.comp", {emissionTex = 0, occupancyTex = 1, sweepTex = 2})
    self.column = gl.GetUniformLocation(self.sweep, "columnStart")
    self.mapSize = gl.GetUniformLocation(self.sweep, "mapSize")
    self.intensity = gl.GetUniformLocation(self.resolve, "intensity")
    -- Eight octants plus two banks of eight strip edges, four angles wide.
    self.field = assert(gl.CreateTexture(4 * SIZE, 2 * SIZE + 16, {
        format = format, min_filter = GL.NEAREST, mag_filter = GL.NEAREST,
        wrap_s = GL.CLAMP_TO_EDGE, wrap_t = GL.CLAMP_TO_EDGE, fbo = false,
    }), "cannot allocate radiance sweep field")
end

function Sweep:Shutdown()
    if self.imageBound then
        -- A failed dispatch may have written a target reused by the FBO fallback.
        pcall(glMemoryBarrier, imageBarrier + fetchBarrier + framebufferBarrier)
        pcall(unbindImage)
        self.imageBound = nil
    end
    if self.field then gl.DeleteTexture(self.field); self.field = nil end
    if self.resolve then gl.DeleteShader(self.resolve); self.resolve = nil end
    if self.sweep then gl.DeleteShader(self.sweep); self.sweep = nil end
end

function Sweep:Resolve(target, intensity)
    glBindImageTexture(0, target, 0, nil, GL.WRITE_ONLY or 0x88B9, format)
    glUniform(self.intensity, intensity)
    glDispatchCompute(SIZE / 16, SIZE / 16, 1)
    glMemoryBarrier(fetchBarrier + framebufferBarrier)
end

function Sweep:Draw(emission, occupancy, target, preview, gain)
    glTexture(0, emission)
    glTexture(1, occupancy)
    assert(glUseShader(self.sweep), "cannot activate radiance sweep")
    glUniform(self.mapSize, Game.mapSizeX, Game.mapSizeZ)
    -- Finish prior texture reads before overwriting the same scratch and outputs.
    glMemoryBarrier(imageBarrier)
    glBindImageTexture(0, self.field, 0, nil, GL.READ_WRITE or 0x88BA, format)
    self.imageBound = true
    for column = 0, SIZE - STRIP, STRIP do
        glUniformInt(self.column, column)
        glDispatchCompute(SIZE / STRIP, 8, 1)
        glMemoryBarrier(imageBarrier)
    end
    glMemoryBarrier(fetchBarrier)
    assert(glUseShader(self.resolve), "cannot activate radiance sweep resolve")
    glTexture(2, self.field)
    self:Resolve(target, 1)
    if preview and preview ~= target then self:Resolve(preview, gain) end
    unbindImage()
    self.imageBound = nil
end

return Sweep
