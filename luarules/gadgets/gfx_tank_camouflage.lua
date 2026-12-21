function gadget:GetInfo()
    return {
        name = "Tank Canopy Camouflage",
        desc = "Imperfect terrain projection on tank panels and smuggler camouflage netting",
        author = "PicassoCT, Codex",
        license = "GPL3",
        layer = -100,
        enabled = true,
    }
end

if gadgetHandler:IsSyncedCode() then return false end
local camouflageProfiles = {}
for name,prefix in pairs({ground_tank_day='tank_camo_',armsdealersmuggleroutpost='smuggler_camo_'}) do
    local def=UnitDefNames[name]
    if def then camouflageProfiles[def.id]={count=prefix..'count',piece=prefix..'piece_'} end
end
if not next(camouflageProfiles) then return false end

local shader, terrainTexture
local uniforms = {}
local width, height, originX, originY = 0, 0, 0, 0
local candidates = {}
local captured = false

-- Cache API functions used by callbacks in this scope.
local glBlending = gl and gl.Blending
local glCopyToTexture = gl and gl.CopyToTexture
local glCreateShader = gl and gl.CreateShader
local glCreateTexture = gl and gl.CreateTexture
local glCulling = gl and gl.Culling
local glDeleteShader = gl and gl.DeleteShader
local glDeleteTexture = gl and gl.DeleteTexture
local glDepthMask = gl and gl.DepthMask
local glDepthTest = gl and gl.DepthTest
local glGetShaderLog = gl and gl.GetShaderLog
local glGetUniformLocation = gl and gl.GetUniformLocation
local glPolygonOffset = gl and gl.PolygonOffset
local glPopAttrib = gl and gl.PopAttrib
local glPopMatrix = gl and gl.PopMatrix
local glPushAttrib = gl and gl.PushAttrib
local glPushMatrix = gl and gl.PushMatrix
local glTexture = gl and gl.Texture
local glUniform = gl and gl.Uniform
local glUnitMultMatrix = gl and gl.UnitMultMatrix
local glUnitPiece = gl and gl.UnitPiece
local glUnitPieceMultMatrix = gl and gl.UnitPieceMultMatrix
local glUseShader = gl and gl.UseShader
local spEcho = Spring.Echo
local spGetFrameTimeOffset = Spring.GetFrameTimeOffset
local spGetGameFrame = Spring.GetGameFrame
local spGetMyAllyTeamID = Spring.GetMyAllyTeamID
local spGetSpectatingState = Spring.GetSpectatingState
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitEngineDrawMask = Spring.GetUnitEngineDrawMask
local spSetUnitEngineDrawMask = Spring.SetUnitEngineDrawMask
local bitAnd, bitOr = math.bit_and, math.bit_or
local shadowPasses = 16 + 32 -- Recoil SO_SHOPAQ_FLAG and SO_SHTRAN_FLAG
local spGetUnitHealth = Spring.GetUnitHealth
local spGetUnitIsCloaked = Spring.GetUnitIsCloaked
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitLosState = Spring.GetUnitLosState
local spGetUnitNoDraw = Spring.GetUnitNoDraw
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetViewGeometry = Spring.GetViewGeometry
local spGetVisibleUnits = Spring.GetVisibleUnits

local function releaseTexture()
    if terrainTexture then glDeleteTexture(terrainTexture) end
    terrainTexture = nil
    captured = false
end

local function canDraw(unitID, allyTeam, fullView)
    if spGetUnitIsDead(unitID) or spGetUnitNoDraw(unitID)
        or spGetUnitIsCloaked(unitID) then return false end
    local los = fullView or spGetUnitLosState(unitID, allyTeam)
    if not fullView and not (los and los.los) then return false end
    local _, _, _, _, build = spGetUnitHealth(unitID)
    return build and build >= 1
end

function gadget:Initialize()
    if not gl.CreateShader or not gl.CopyToTexture or not gl.UnitPieceMultMatrix then
        gadgetHandler:RemoveGadget(self)
        return
    end
    local path = "luarules/gadgets/shaders/tankCamouflage."
    shader = glCreateShader({
        vertex = VFS.LoadFile(path .. "vert"),
        fragment = VFS.LoadFile(path .. "frag"),
        uniformInt = {terrainTex = 0},
    })
    if not shader then
        spEcho("Tank canopy camouflage: " .. (glGetShaderLog() or "shader unavailable"))
        gadgetHandler:RemoveGadget(self)
        return
    end
    for _, name in ipairs({"viewport", "effectTime", "seed", "pixelSize"}) do
        uniforms[name] = glGetUniformLocation(shader, name)
    end
end

function gadget:ViewResize()
    releaseTexture()
end

-- Shadows are baked into the terrain before DrawWorldPreUnit. Exclude only
-- active projectors from shadow casting, then return the bits we removed.
local function restoreShadows()
    for _, entry in ipairs(candidates) do
        if entry.shadowBits then
            local mask = spGetUnitEngineDrawMask(entry.id)
            if mask then spSetUnitEngineDrawMask(entry.id, bitOr(mask, entry.shadowBits)) end
            entry.shadowBits = nil
        end
    end
end

function gadget:DrawGenesis()
    restoreShadows() -- the last world pass may have been skipped
    captured = false
    candidates = {}
    if not shader then return end
    local _, fullView = spGetSpectatingState()
    local allyTeam = spGetMyAllyTeamID()
    -- Unsynced gadgets may read every unit: both LOS and the non-icon visible
    -- list are required. Do this before allocating or copying any framebuffer.
    for _, unitID in ipairs(spGetVisibleUnits(-1, nil, false) or {}) do
        local profile=camouflageProfiles[spGetUnitDefID(unitID)]
        if profile and canDraw(unitID, allyTeam, fullView) then
            local count = spGetUnitRulesParam(unitID, profile.count) or 0
            if count > 0 then
                local pieces = {}
                for i = 1, count do
                    local id = spGetUnitRulesParam(unitID, profile.piece .. i)
                    if not id then break end
                    pieces[i] = id
                end
                if #pieces == count then
                    local entry = {id = unitID, pieces = pieces}
                    candidates[#candidates + 1] = entry
                    if spGetUnitEngineDrawMask and spSetUnitEngineDrawMask then
                        local mask = spGetUnitEngineDrawMask(unitID)
                        local bits = mask and bitAnd(mask, shadowPasses)
                        if bits and bits ~= 0 then
                            entry.shadowBits = bits
                            spSetUnitEngineDrawMask(unitID, mask - bits)
                        end
                    end
                end
            end
        end
    end
end

function gadget:DrawWorldPreUnit()
    restoreShadows()
    if not shader or #candidates == 0 then return end

    local sx, sy, ox, oy = spGetViewGeometry()
    if sx <= 0 or sy <= 0 then return end
    if sx ~= width or sy ~= height then releaseTexture() end
    width, height, originX, originY = sx, sy, ox or 0, oy or 0
    if not terrainTexture then
        terrainTexture = glCreateTexture(width, height, {
            format = GL.RGB8,
            min_filter = GL.NEAREST, mag_filter = GL.NEAREST,
            wrap_s = GL.CLAMP_TO_EDGE, wrap_t = GL.CLAMP_TO_EDGE,
        })
        if not terrainTexture then
            spEcho("Tank canopy camouflage: terrain copy unavailable; using ordinary panels")
            gadgetHandler:RemoveGadget(self)
            return
        end
    end
    -- Recoil draws lit terrain before DrawWorldPreUnit, units/features after it.
    -- One shared copy for visible tanks and outposts; no second world
    -- render, per-unit textures, GPU readback, or dependency on deferred buffers.
    glCopyToTexture(terrainTexture, 0, 0, originX, originY, width, height)
    captured = true
end

function gadget:DrawWorld()
    if not shader or not captured then return end
    captured = false -- never reuse an old view if the pre-unit pass is skipped
    local _, fullView = spGetSpectatingState()
    local allyTeam = spGetMyAllyTeamID()
    glPushAttrib(GL.ALL_ATTRIB_BITS)
    glDepthTest(GL.LEQUAL)
    glDepthMask(false)
    glBlending(false)
    glCulling(false)
    glPolygonOffset(-1, -1)
    glTexture(0, terrainTexture)
    glUseShader(shader)
    glUniform(uniforms.viewport, originX, originY, width, height)
    glUniform(uniforms.effectTime,
        (spGetGameFrame() + (spGetFrameTimeOffset() or 0)) / (Game.gameSpeed or 30))
    glUniform(uniforms.pixelSize, 6)
    for _, entry in ipairs(candidates) do
        if canDraw(entry.id, allyTeam, fullView) then
            glUniform(uniforms.seed, entry.id * 0.173)
            glPushMatrix()
            glUnitMultMatrix(entry.id)
            for _, pieceID in ipairs(entry.pieces) do
                glPushMatrix()
                glUnitPieceMultMatrix(entry.id, pieceID)
                glUnitPiece(entry.id, pieceID)
                glPopMatrix()
            end
            glPopMatrix()
        end
    end
    glUseShader(0)
    glTexture(0, false)
    glPopAttrib()
end

function gadget:Shutdown()
    restoreShadows()
    candidates = {}
    releaseTexture()
    if shader then glDeleteShader(shader); shader = nil end
    candidates = {}
end
