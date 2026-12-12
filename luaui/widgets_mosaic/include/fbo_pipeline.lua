-- Per-effect targets. Borrowed engine textures are inputs, never attachments.
-- A sequence owns the framebuffer only inside one Recoil draw call-in.
local glCreateTexture, glDeleteTexture = gl.CreateTexture, gl.DeleteTexture
local glCreateFBO, glDeleteFBO = gl.CreateFBO, gl.DeleteFBO
local glIsValidFBO, glActiveFBO = gl.IsValidFBO, gl.ActiveFBO
local glRawBindFBO, glViewport = gl.RawBindFBO, gl.Viewport
local glRenderToTexture = gl.RenderToTexture
local Pipeline = {}
Pipeline.__index = Pipeline

function Pipeline.New()
    local optimized = Spring.GetConfigInt and Spring.GetConfigInt("MosaicFBO", 1) ~= 0
        and glCreateFBO and glDeleteFBO and glIsValidFBO and glActiveFBO ~= nil
    local self = setmetatable({
        targets = {}, optimized = not not optimized,
        chained = optimized and glRawBindFBO and glViewport ~= nil,
    }, Pipeline)

    -- Bind once per pass. The outer ActiveFBO restores the caller's framebuffer,
    -- matrices and viewport even if a draw fails. Never nest RenderToTexture.
    self.nextPass = function(texture, draw, ...)
        local target = self.targets[texture]
        if target ~= self.bound then
            glRawBindFBO(target.fbo)
            if target.width ~= self.bound.width or target.height ~= self.bound.height then
                glViewport(0, 0, target.width, target.height)
            end
            self.bound = target
        end
        draw(...)
    end
    self.singlePass = function(texture, draw, ...)
        self:Draw(texture, draw, ...)
    end
    return self
end

-- The first attachment identifies the target. Other attachments stay owned
-- by the caller and must outlive the FBO (e.g. normals and material IDs).
function Pipeline:Attach(width, height, desc)
    if not glCreateFBO or not glDeleteFBO or not glIsValidFBO or not glActiveFBO then return false end
    local fbo = glCreateFBO(desc)
    if not fbo then return false end
    if not glIsValidFBO(fbo) then
        glDeleteFBO(fbo)
        return false
    end
    self.targets[desc.color0] = {fbo = fbo, width = width, height = height}
    return true
end

function Pipeline:Texture(width, height, options)
    local opts = {}
    for key, value in pairs(options) do opts[key] = value end
    if self.optimized then
        opts.fbo = false
        local texture = glCreateTexture(width, height, opts)
        if texture then
            if self:Attach(width, height, {color0 = texture, drawbuffers = {0x8CE0}}) then
                return texture
            end
            glDeleteTexture(texture)
        end
        -- A mixed sequence must restore the previous FBO after every pass.
        self.optimized, self.chained = false, false
        Spring.Echo("MOSAIC FBO: using texture-backed fallback for this effect")
    end
    if not glRenderToTexture then return nil end
    opts.fbo = true
    return glCreateTexture(width, height, opts)
end

function Pipeline:Draw(texture, draw, ...)
    local target = self.targets[texture]
    if target then
        glActiveFBO(target.fbo, true, draw, ...)
    else
        glRenderToTexture(texture, draw, ...)
    end
end

-- render(pass, ...) submits pass(outputTexture, draw, ...) in dependency order.
-- The first output is bound on entry so the first pass needs no extra bind.
function Pipeline:Run(first, render, ...)
    if self.chained then
        self.bound = self.targets[first]
        glActiveFBO(self.bound.fbo, true, render, self.nextPass, ...)
        self.bound = nil
    else
        render(self.singlePass, ...)
    end
end

function Pipeline:Delete(texture)
    if not texture then return end
    local target = self.targets[texture]
    if target then
        glDeleteFBO(target.fbo)
        self.targets[texture] = nil
    end
    glDeleteTexture(texture)
end

return Pipeline
