-- Unsynced, map-sized water transport. The camera and screen targets can
-- change without invalidating the drainage field.
local glCreateShader, glDeleteShader = gl.CreateShader, gl.DeleteShader
local glUseShader, glGetUniformLocation = gl.UseShader, gl.GetUniformLocation
local glTexture, glUniform, glTexRect = gl.Texture, gl.Uniform, gl.TexRect
local glBlending, glDepthTest, glCulling = gl.Blending, gl.DepthTest, gl.Culling
local mathMin, mathFloor = math.min, math.floor
local tickRate, maxSteps = 10, 3
local cellSize = math.max(16, Game.mapSizeX/384, Game.mapSizeZ/384)
local width, height = math.ceil(Game.mapSizeX/cellSize), math.ceil(Game.mapSizeZ/cellSize)
local options = {
    format = GL.RGBA16F or 0x881A,
    min_filter = GL.LINEAR, mag_filter = GL.LINEAR,
    wrap_s = GL.CLAMP_TO_EDGE, wrap_t = GL.CLAMP_TO_EDGE,
}

return function(pipeline, shaderPath)
    local shader, waterPassLoc, firstStepLoc, rainLoc
    local live, snapshot = {}, {}
    local flow = {enabled = true}
    local pending = 0

    local function release(field)
        pipeline:Delete(field.state)
        pipeline:Delete(field.flux)
        pipeline:Delete(field.nextState)
        pipeline:Delete(field.nextFlux)
        field.state, field.flux, field.nextState, field.nextFlux = nil, nil, nil, nil
        field.initialized, field.amount, field.steps = nil, nil, nil
    end

    local function compile()
        local source = VFS.LoadFile(shaderPath .. "rainHydraulics.frag")
        if not source then return false end
        shader = glCreateShader({
            vertex = "#version 150 compatibility\nvoid main() { gl_Position = gl_Vertex; }",
            fragment = source,
            uniformInt = {heightTex = 0, stateTex = 1, fluxTex = 2},
        })
        if not shader then
            Spring.Echo(gl.GetShaderLog())
            return false
        end
        firstStepLoc = glGetUniformLocation(shader, "firstStep")
        rainLoc = glGetUniformLocation(shader, "rainAmount")
        waterPassLoc = glGetUniformLocation(shader, "waterPass")
        return true
    end

    local function allocate(field)
        if not shader and not compile() then return false end
        field.state = pipeline:Texture(width, height, options)
        field.flux = pipeline:Texture(width, height, options)
        field.nextState = pipeline:Texture(width, height, options)
        field.nextFlux = pipeline:Texture(width, height, options)
        return field.state and field.flux and field.nextState and field.nextFlux
    end

    local function quad()
        glTexRect(-1, -1, 1, 1, 0, 0, 1, 1)
    end

    local function simulate(pass, field, steps)
        for i = 1, steps do
            glUniform(firstStepLoc, field.initialized and 0 or 1)
            glTexture(1, field.state)
            glTexture(2, field.flux)
            glUniform(waterPassLoc, 0)
            pass(field.nextFlux, quad)
            glTexture(2, field.nextFlux)
            glUniform(waterPassLoc, 1)
            pass(field.nextState, quad)
            field.flux, field.nextFlux = field.nextFlux, field.flux
            field.state, field.nextState = field.nextState, field.state
            field.initialized = true
        end
    end

    function flow.update(dt)
        if flow.enabled and not live.failed then
            pending = mathMin(pending + dt*tickRate, maxSteps)
        end
    end

    function flow.draw(amount, capturing)
        local field = capturing and snapshot or live
        if not flow.enabled or field.failed then return end
        local steps
        if capturing then
            -- A repeatable stepped storm on a separate field. The screenshot
            -- waits for exactly four seconds of transport at each new level.
            if field.amount ~= amount then
                field.amount, field.steps = amount, 40
            end
            steps = mathMin(field.steps, 8)
            field.steps = field.steps - steps
        else
            steps = mathFloor(pending)
            pending = pending - steps
        end
        if steps == 0 then return field.state end
        if (not field.state and not allocate(field)) or not glTexture(0, "$heightmap") then
            release(field)
            field.failed = true
            Spring.Echo("Rain: hydraulic flow unavailable, using local terrain channels")
            return
        end
        glBlending(false)
        glDepthTest(false)
        glCulling(false)
        glUseShader(shader)
        glUniform(rainLoc, amount)
        pipeline:Run(field.nextFlux, simulate, field, steps)
        glUseShader(0)
        -- The following rain draw replaces all three texture bindings.
        return field.state
    end

    function flow.captureReady()
        return not snapshot.steps or snapshot.steps == 0
    end

    function flow.endCapture()
        release(snapshot)
        snapshot.failed = false
    end

    function flow.dry()
        pending = 0
        live.failed = false
        if live.state then release(live) end
    end

    function flow.shutdown()
        flow.dry()
        flow.endCapture()
        if shader then glDeleteShader(shader) end
        shader = nil
    end

    return flow
end
