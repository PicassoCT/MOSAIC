-- Four fixed-size 2D radiance cascades for one occupancy height band.
-- RGB is radiance; alpha is transmittance. Only static path visibility persists.
local PATH = "luaui/widgets_mosaic/shaders/radiancecascade/"
local COUNT, PROBES, SIZE, RESOLVE_SIZE = 4, 128, 256, 512
local MAX_STEPS = 256
local glCreateTexture, glDeleteTexture = gl.CreateTexture, gl.DeleteTexture
local glRenderToTexture, glActiveFBO = gl.RenderToTexture, gl.ActiveFBO
local glTexture, glUseShader = gl.Texture, gl.UseShader
local glUniform, glUniformInt = gl.Uniform, gl.UniformInt
local glGetUniformLocation, glGetNumber = gl.GetUniformLocation, gl.GetNumber
local VISIBILITY_UNIT = 7

local function fullscreen()
    gl.MatrixMode(GL.PROJECTION); gl.PushMatrix(); gl.LoadIdentity()
    gl.MatrixMode(GL.MODELVIEW); gl.PushMatrix(); gl.LoadIdentity()
    gl.TexRect(-1,-1,1,1,0,0,1,1)
    gl.PopMatrix()
    gl.MatrixMode(GL.PROJECTION); gl.PopMatrix()
    gl.MatrixMode(GL.MODELVIEW)
end

-- Colour and lamp records always use the current solve. The third attachment
-- alternates between two banks of static path flags, never the light itself.
local function releaseCache(cache)
    for _,bank in ipairs(cache.banks) do
        for _,fbo in ipairs(bank.fbos) do gl.DeleteFBO(fbo) end
    end
    for _,bank in ipairs(cache.banks) do
        for _,texture in ipairs(bank.textures) do glDeleteTexture(texture) end
    end
    for _,shader in ipairs(cache.shaders) do gl.DeleteShader(shader) end
end

local function locations(shader, resolve, heightAware, cached)
    local uniforms = {shader=shader}
    local function add(name)
        uniforms[name] = glGetUniformLocation(shader, name)
    end
    if resolve then
        add("intensity")
    else
        add("cascadeIndex"); add("hasParent"); add("localField"); add("baseInterval")
    end
    if heightAware then add("anchorsActive") end
    if heightAware or not resolve then
        add("mapSize"); add("domainOrigin"); add("worldSize")
    end
    if cached then
        add("visibilityValid")
        assert(uniforms.visibilityValid and uniforms.visibilityValid ~= -1, "missing visibility uniform")
    end
    return uniforms
end

local function allocateCache(cache, solver, cascadeSource, resolveSource, cascadeSamplers, resolveSamplers)
    local function compile(source, samplers, resolve)
        local inputs = {visibilityTex=VISIBILITY_UNIT}
        for name, unit in pairs(samplers) do inputs[name] = unit end
        local fragment = source:gsub("#version 150 compatibility",
            "#version 150 compatibility\n#define CACHE_VISIBILITY 1", 1)
        local shader = gl.CreateShader({fragment=fragment, uniformInt=inputs})
        if not shader then error(gl.GetShaderLog() or "visibility shader compilation failed") end
        cache.shaders[#cache.shaders+1] = shader
        return locations(shader, resolve, true, true)
    end
    cache.cascade = compile(cascadeSource, cascadeSamplers, false)
    cache.resolve = compile(resolveSource, resolveSamplers, true)
    -- Three 256² RGBA16F masks and a 512² R16F resolve mask per bank.
    -- Half floats store 0..255 exactly even with GL_DITHER enabled.
    for _,bank in ipairs(cache.banks) do
        for i=1,COUNT do
            local resolve = i == COUNT -- C3 has no parent, so this slot is free.
            local size = resolve and RESOLVE_SIZE or SIZE
            local texture = glCreateTexture(size, size, {
                format=resolve and (GL.R16F or 0x822D) or (GL.RGBA16F or 0x881A),
                min_filter=GL.NEAREST, mag_filter=GL.NEAREST,
                wrap_s=GL.CLAMP_TO_EDGE, wrap_t=GL.CLAMP_TO_EDGE, fbo=false,
            })
            assert(texture, "visibility texture allocation failed")
            bank.textures[i] = texture
            local fbo = gl.CreateFBO({
                color0=resolve and solver.unitTexture or solver.textures[i],
                color1=resolve and solver.unitSourceTexture or solver.sourceTextures[i],
                color2=texture, drawbuffers={0x8CE0,0x8CE1,0x8CE2},
            })
            bank.fbos[i] = assert(fbo, "visibility framebuffer allocation failed")
            assert(gl.IsValidFBO(fbo), "visibility framebuffer incomplete")
        end
    end
end

return function(emissionSize, singleOutput, heightAware, pipeline)
    emissionSize = emissionSize or 1024
    -- The camera-local solver has its own paired source-position attachments.
    heightAware = heightAware and singleOutput and true or false
    if singleOutput or not (pipeline and pipeline.optimized) then pipeline = nil end
    local function release(texture)
        if pipeline then pipeline:Delete(texture) else glDeleteTexture(texture) end
    end
    local self = {textures = {}, sourceTextures = {}, fbos = {}, ready = false,
        sourceReady = false, heightAware = heightAware}
    local function stopSweep()
        if self.sweep then
            self.sweep:Shutdown()
            self.sweep = nil
        end
        self.sweepRequested = false
    end
    function self:Shutdown()
        stopSweep()
        self.ready, self.sourceReady = false, false
        if self.cache then releaseCache(self.cache); self.cache = nil end
        -- FBO attachments must be released before their textures.
        for i = 1, #self.fbos do gl.DeleteFBO(self.fbos[i]) end
        self.fbos = {}; self.resolveFBO = nil
        for _, key in ipairs({"cascadeShader","resolveShader","emissionShader","previewShader"}) do
            if self[key] then gl.DeleteShader(self[key]); self[key] = nil end
        end
        for i = 1, #self.textures do release(self.textures[i]) end
        self.textures = {}
        for i = 1, #self.sourceTextures do glDeleteTexture(self.sourceTextures[i]) end
        self.sourceTextures = {}
        self.texture = nil -- borrowed alias of the unit or scaled output
        for _, key in ipairs({"scaledTexture","unitTexture","sceneTexture","unitSourceTexture"}) do
            if self[key] then release(self[key]); self[key] = nil end
        end
    end
    local function fail(message)
        self:Shutdown()
        return nil, message
    end
    if heightAware then
        for _, name in ipairs({"CreateFBO","DeleteFBO","ActiveFBO","IsValidFBO"}) do
            if not gl[name] then return fail("source provenance requires gl." .. name) end
        end
    end
    local function source(name)
        return VFS.LoadFile(PATH .. name)
    end
    local cascadeSource, resolveSource = source("propagate.frag"), source("resolve.frag")
    local emissionVertex, emissionFragment = source("emission_slice.vert"), source("emission_slice.frag")
    local emissionGeometry, previewSource = source("emission_slice.geom"), source("preview.frag")
    if not emissionGeometry or not previewSource then return fail("missing capture/preview shader source") end
    if not cascadeSource or not resolveSource or not emissionVertex or not emissionFragment then
        return fail("missing propagation shader source")
    end
    local defines = string.format("#define BASE_PROBES %d\n#define CASCADE_COUNT %d\n#define MAX_TRACE_STEPS %d\n", PROBES, COUNT, MAX_STEPS)
    if heightAware then
        local pairsSource=source("light_pair.glsl")
        if not pairsSource then return fail("missing adaptive light shader") end
        local function inject() return pairsSource end
        cascadeSource=cascadeSource:gsub("// LIGHT_PAIR_HELPERS",inject,1)
        resolveSource=resolveSource:gsub("// LIGHT_PAIR_HELPERS",inject,1)
        defines = defines .. "#define HEIGHT_AWARE 1\n"
        resolveSource = resolveSource:gsub("#version 150 compatibility",
            "#version 150 compatibility\n#define HEIGHT_AWARE 1\n", 1)
    end
    cascadeSource = cascadeSource:gsub("#version 150 compatibility", "#version 150 compatibility\n" .. defines, 1)
    local cascadeSamplers = {emissionTex=0, occupancyTex=1, parentTex=2, coarseEmissionTex=3, coarseOccupancyTex=4}
    local resolveSamplers = {cascadeTex=0, occupancyTex=1, emissionTex=2}
    if heightAware then
        cascadeSamplers.parentSourceTex=5
        resolveSamplers.cascadeSourceTex=3
        cascadeSamplers.anchorTex=6
        resolveSamplers.anchorTex=6
    end
    self.cascadeShader = gl.CreateShader({fragment = cascadeSource,
        uniformInt = cascadeSamplers})
    if not self.cascadeShader then return fail("cascade shader: " .. (gl.GetShaderLog() or "failed")) end
    self.resolveShader = gl.CreateShader({fragment = resolveSource,
        uniformInt = resolveSamplers})
    if not self.resolveShader then return fail("resolve shader: " .. (gl.GetShaderLog() or "failed")) end
    self.emissionShader = gl.CreateShader({vertex=emissionVertex,geometry=emissionGeometry,fragment=emissionFragment,
        uniformInt={sourceTex=0,materialTex=1,textured=0,materialMasked=0}})
    if not self.emissionShader then return fail("emission slice shader: " .. (gl.GetShaderLog() or "failed")) end
    self.previewShader = gl.CreateShader({fragment=previewSource,uniformInt={previewTex=0}})
    if not self.previewShader then return fail("preview shader: " .. (gl.GetShaderLog() or "failed")) end
    local options = {format = GL.RGBA16F or 0x881A, min_filter=GL.NEAREST, mag_filter=GL.NEAREST,
        wrap_s=GL.CLAMP_TO_EDGE, wrap_t=GL.CLAMP_TO_EDGE, fbo=not heightAware}
    local function target(size)
        if pipeline then return pipeline:Texture(size, size, options) end
        return glCreateTexture(size, size, options)
    end
    local sourceOptions = {format = GL.RGBA32F or 0x8814, min_filter=GL.NEAREST, mag_filter=GL.NEAREST,
        wrap_s=GL.CLAMP_TO_EDGE, wrap_t=GL.CLAMP_TO_EDGE, fbo=false}
    local function pairedFBO(radiance, provenance)
        local fbo = gl.CreateFBO({color0=radiance,color1=provenance,drawbuffers={0x8CE0,0x8CE1}})
        if not fbo then return end
        self.fbos[#self.fbos+1] = fbo
        if not gl.IsValidFBO(fbo) then return end
        return fbo
    end
    for i=1,COUNT do
        local tex=target(SIZE)
        if not tex then return fail("cascade FBO allocation failed") end
        self.textures[i]=tex
        if heightAware then
            self.sourceTextures[i]=glCreateTexture(SIZE,SIZE,sourceOptions)
            if not self.sourceTextures[i] then return fail("cascade source texture allocation failed") end
            if not pairedFBO(tex,self.sourceTextures[i]) then return fail("cascade source framebuffer incomplete") end
        end
    end
    self.unitTexture=target(RESOLVE_SIZE)
    if not singleOutput then
        if not pipeline then self.scaledTexture=target(RESOLVE_SIZE) end
        self.texture=self.scaledTexture or self.unitTexture
        self.sceneTexture=target(RESOLVE_SIZE)
    end
    if not self.unitTexture or (not singleOutput and (not self.sceneTexture or
            (not pipeline and not self.scaledTexture))) then
        return fail("resolve FBO allocation failed")
    end
    if heightAware then
        self.unitSourceTexture=glCreateTexture(RESOLVE_SIZE,RESOLVE_SIZE,sourceOptions)
        if not self.unitSourceTexture then return fail("resolve source texture allocation failed") end
        self.resolveFBO=pairedFBO(self.unitTexture,self.unitSourceTexture)
        if not self.resolveFBO then return fail("resolve source framebuffer incomplete") end
    end
    local loc=glGetUniformLocation
    self.previewExposureLoc=loc(self.previewShader,"exposure")
    self.anchorLoc=loc(self.emissionShader,"sourceAnchor")
    self.texturedLoc=loc(self.emissionShader,"textured")
    self.materialMaskedLoc=loc(self.emissionShader,"materialMasked")
    self.emissionStrengthLoc=loc(self.emissionShader,"emissionStrength")
    self.projectToBandLoc=loc(self.emissionShader,"projectToBand")
    self.atlasSizeLoc=loc(self.emissionShader,"atlasSize")
    self.heightLoc=loc(self.emissionShader,"heightRange")
    local cascade=locations(self.cascadeShader,false,heightAware)
    local resolve=locations(self.resolveShader,true,heightAware)
    local domain, anchors, activeCache

    local function disableCache(reason)
        if self.cache then releaseCache(self.cache); self.cache=nil end
        activeCache=nil
        self.cacheFailure="using uncached local lighting: "..tostring(reason)
        Spring.Echo("Radiance visibility cache: "..self.cacheFailure)
    end
    local function beginCache(mode, occupancy, coarseOccupancy)
        activeCache=nil
        if not mode or self.cacheFailure then
            if self.cache then self.cache.ready=false end
            self.cacheStatus="bypassed"
            return
        end
        if not self.cache then
            self.cache={shaders={}, read=1, banks={{textures={},fbos={}},{textures={},fbos={}}}}
            local ok,reason=pcall(allocateCache,self.cache,self,cascadeSource,resolveSource,cascadeSamplers,resolveSamplers)
            if not ok then disableCache(reason); return end
        end
        local cache=self.cache
        -- The owner signals edits made in-place to either occupancy texture.
        -- Texture replacements, domain and world dimensions are checked here.
        cache.valid=mode=="reuse" and cache.ready and cache.occupancy==occupancy
            and cache.coarse==coarseOccupancy and cache.x==domain.x and cache.z==domain.z
            and cache.span==domain.span and cache.layer==self.heightMin
            and cache.width==self.mapSizeX and cache.depth==self.mapSizeZ
        cache.ready=false
        cache.occupancy,cache.coarse=occupancy,coarseOccupancy
        cache.x,cache.z,cache.span,cache.layer=domain.x,domain.z,domain.span,self.heightMin
        cache.width,cache.depth=self.mapSizeX,self.mapSizeZ
        cache.input,cache.output=cache.banks[cache.read],cache.banks[3-cache.read]
        activeCache=cache
    end
    local function activate(program)
        local enabled=glUseShader(program.shader)
        if program.visibilityValid then
            assert(enabled~=false, "visibility shader could not be activated")
            if not activeCache.output.routingChecked and glGetNumber then
                -- Some drivers can accept an FBO without routing colour 2.
                local attachment=glGetNumber(0x8827) -- GL_DRAW_BUFFER2
                assert(attachment==nil or attachment==0x8CE2, "third draw buffer unavailable")
            end
            glUniformInt(program.visibilityValid,activeCache.valid and 1 or 0)
        end
        if heightAware then glUniformInt(program.anchorsActive,anchors and 1 or 0) end
    end
    local function cascadePass(index)
        local program=activeCache and index<COUNT-1 and activeCache.cascade or cascade
        activate(program)
        glUniformInt(program.cascadeIndex,index)
        glUniformInt(program.hasParent,index < COUNT-1 and 1 or 0)
        glUniform(program.mapSize,domain and domain.span or Game.mapSizeX,domain and domain.span or Game.mapSizeZ)
        glUniformInt(program.localField,domain and 1 or 0)
        glUniform(program.domainOrigin,domain and domain.x or 0,domain and domain.z or 0)
        glUniform(program.worldSize,Game.mapSizeX,Game.mapSizeZ)
        -- Two emission texels on the shorter map axis; highest interval needs
        -- at most 256 half-texel steps even for rectangular maps.
        glUniform(program.baseInterval,self.baseInterval)
        fullscreen()
    end
    local function resolvePass(intensity)
        local program=activeCache and activeCache.resolve or resolve
        activate(program)
        glUniform(program.intensity,intensity)
        if heightAware then
            glUniform(program.worldSize,Game.mapSizeX,Game.mapSizeZ)
            glUniform(program.mapSize,domain.span,domain.span)
            glUniform(program.domainOrigin,domain.x,domain.z)
        end
        fullscreen()
    end
    local function pairedPass(slot, ordinaryFBO, draw, arg)
        local fbo=ordinaryFBO
        if activeCache and slot then
            local bound=glTexture(VISIBILITY_UNIT,activeCache.input.textures[slot])
            assert(bound~=false, "visibility texture unavailable")
            fbo=activeCache.output.fbos[slot]
        end
        glActiveFBO(fbo,draw,arg)
    end
    local function solve(pass, emission, occupancy, intensity, sceneOnly)
        for index=COUNT-1,0,-1 do
            -- Never sample the texture attached to the current target FBO.
            glTexture(2,index < COUNT-1 and self.textures[index+2] or emission)
            if heightAware then
                glTexture(5,index < COUNT-1 and self.sourceTextures[index+2] or emission)
                pairedPass(index<COUNT-1 and index+1,self.fbos[index+1],cascadePass,index)
            else
                pass(self.textures[index+1],cascadePass,index)
            end
        end
        glTexture(0,self.textures[1]); glTexture(1,occupancy); glTexture(2,emission)
        if heightAware then glTexture(3,self.sourceTextures[1]) end
        if sceneOnly then
            pass(self.sceneTexture,resolvePass,1)
        else
            if heightAware then pairedPass(COUNT,self.resolveFBO,resolvePass,1)
            else pass(self.unitTexture,resolvePass,1) end
            if self.texture and self.texture ~= self.unitTexture then pass(self.texture,resolvePass,intensity) end
        end
    end
    local function drawSweep(emission, occupancy, intensity, sceneOnly)
        if not self.sweep then
            local Sweep = VFS.Include("luaui/widgets_mosaic/include/radiance_sweep.lua")
            self.sweep = Sweep.New()
            self.sweep:Initialize()
        end
        if sceneOnly then
            self.sweep:Draw(emission, occupancy, self.sceneTexture)
        else
            self.sweep:Draw(emission, occupancy, self.unitTexture, self.texture, intensity)
        end
    end
    function self:Draw(emission, occupancy, intensity, heightMin, heightMax, sceneOnly, localDomain, coarseEmission, coarseOccupancy, anchorTexture, cacheMode)
        self.sourceReady=false
        if heightAware and (sceneOnly or not localDomain) then self.ready=false; return false end
        local useSweep = self.sweepRequested and not singleOutput and not localDomain
        if not sceneOnly then
            self.ready = false
            if not singleOutput then
                -- At unit gain the preview and world read identical RGBA16F.
                -- Compute can share the result even when MosaicFBO is off.
                if intensity == 1 and (pipeline or useSweep) then
                    self.texture = self.unitTexture
                else
                    self.scaledTexture = self.scaledTexture or target(RESOLVE_SIZE)
                    if not self.scaledTexture then return false end
                    self.texture = self.scaledTexture
                end
            end
            self.heightMin, self.heightMax = heightMin, heightMax
        end
        domain=localDomain
        anchors=anchorTexture
        self.mapSizeX, self.mapSizeZ = Game.mapSizeX, Game.mapSizeZ
        self.baseInterval = 2 * math.min(Game.mapSizeX,Game.mapSizeZ) / emissionSize
        if heightAware then
            beginCache(cacheMode,occupancy,coarseOccupancy)
            glTexture(6,anchors or emission)
        end
        gl.AlphaTest(false) -- cascade alpha is transmittance, never coverage
        gl.DepthTest(false); gl.DepthMask(false); gl.Blending(false); gl.Culling(false)
        gl.Color(1,1,1,1)
        -- Only the global solver can opt in. Local cascades still carry the
        -- source positions used for height-aware mobile visibility.
        local swept = false
        if useSweep then
            local first = not self.sweep
            local ok, reason = pcall(drawSweep, emission, occupancy, intensity, sceneOnly)
            if ok then
                swept = true
                if first then Spring.Echo("Radiance sweeping active (global, 32 angular channels)") end
            else
                glUseShader(0)
                glTexture(2, false)
                stopSweep()
                Spring.Echo("Radiance sweeping failed, using cascades: " .. tostring(reason))
            end
        elseif self.sweep then
            stopSweep()
        end
        if not swept then
            glTexture(0,emission); glTexture(1,occupancy)
            glTexture(3,coarseEmission or emission);glTexture(4,coarseOccupancy or occupancy)
            if activeCache then
                local ok,reason=pcall(solve,glRenderToTexture,emission,occupancy,intensity,sceneOnly)
                glTexture(VISIBILITY_UNIT,false)
                if ok then
                    activeCache.read=3-activeCache.read
                    activeCache.ready,activeCache.output.routingChecked=true,true
                    self.cacheStatus=activeCache.valid and "reusing paths" or "filling paths"
                else
                    -- Re-run all four levels with the existing paired FBOs. A
                    -- partially drawn cache must never escape into scene lighting.
                    glUseShader(0)
                    disableCache(reason)
                    glTexture(0,emission); glTexture(1,occupancy)
                    glTexture(3,coarseEmission or emission); glTexture(4,coarseOccupancy or occupancy)
                    solve(glRenderToTexture,emission,occupancy,intensity,sceneOnly)
                end
            elseif pipeline then
                pipeline:Run(self.textures[COUNT], solve, emission, occupancy, intensity, sceneOnly)
            else
                solve(glRenderToTexture, emission, occupancy, intensity, sceneOnly)
            end
        end
        glUseShader(0)
        for unit=0,(heightAware and 6 or 4) do glTexture(unit,false) end
        if not sceneOnly then self.ready=true end
        self.sourceReady=heightAware
        return true
    end
    return self
end
