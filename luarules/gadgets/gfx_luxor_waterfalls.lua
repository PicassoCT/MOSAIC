function gadget:GetInfo()
    return {
        name = "Luxor Waterfalls",
        desc = "Opaque illuminated water with flowing surface glitter",
        author = "PicassoCT, Codex",
        license = "GPL3",
        layer = -13,
        enabled = true,
    }
end

if gadgetHandler:IsSyncedCode() then return false end

local luxorDef = UnitDefNames.house_asian4
if not luxorDef then return false end
local shader
local uniforms = {}
local piecesByUnit = {}

-- Cache API functions used by callbacks in this scope.
local glBlending = gl and gl.Blending
local glCreateShader = gl and gl.CreateShader
local glCulling = gl and gl.Culling
local glDeleteShader = gl and gl.DeleteShader
local glDepthMask = gl and gl.DepthMask
local glDepthTest = gl and gl.DepthTest
local glGetShaderLog = gl and gl.GetShaderLog
local glGetSun = gl and gl.GetSun
local glGetUniformLocation = gl and gl.GetUniformLocation
local glPolygonOffset = gl and gl.PolygonOffset
local glPopAttrib = gl and gl.PopAttrib
local glPopMatrix = gl and gl.PopMatrix
local glPushAttrib = gl and gl.PushAttrib
local glPushMatrix = gl and gl.PushMatrix
local glTexture = gl and gl.Texture
local glUniform = gl and gl.Uniform
local glUniformMatrix = gl and gl.UniformMatrix
local glUnitMultMatrix = gl and gl.UnitMultMatrix
local glUnitPiece = gl and gl.UnitPiece
local glUnitPieceMultMatrix = gl and gl.UnitPieceMultMatrix
local glUseShader = gl and gl.UseShader
local spEcho = Spring.Echo
local spGetCameraPosition = Spring.GetCameraPosition
local spGetFrameTimeOffset = Spring.GetFrameTimeOffset
local spGetGameFrame = Spring.GetGameFrame
local spGetMyAllyTeamID = Spring.GetMyAllyTeamID
local spGetSpectatingState = Spring.GetSpectatingState
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitIsCloaked = Spring.GetUnitIsCloaked
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitLosState = Spring.GetUnitLosState
local spGetUnitNoDraw = Spring.GetUnitNoDraw
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetVisibleUnits = Spring.GetVisibleUnits

function gadget:Initialize()
    if not gl.CreateShader then
        gadgetHandler:RemoveGadget(self)
        return
    end
    local path = "luarules/gadgets/shaders/luxorWaterfall."
    shader = glCreateShader({
        vertex = VFS.LoadFile(path .. "vert"),
        fragment = VFS.LoadFile(path .. "frag"),
        uniformInt = {diffuseTex = 0, materialTex = 1},
    })
    if not shader then
        spEcho("Luxor Waterfalls: " .. (glGetShaderLog() or "shader unavailable"))
        -- The ordinary illuminated meshes remain visible if GLSL is unavailable.
        gadgetHandler:RemoveGadget(self)
        return
    end
    for _, name in ipairs({"viewInverse", "effectTime", "seed", "cameraPosition", "ambient"}) do
        uniforms[name] = glGetUniformLocation(shader, name)
    end
end

local function getPieces(unitID)
    local cached = piecesByUnit[unitID]
    if cached then return cached end
    local count = spGetUnitRulesParam(unitID, "luxor_waterfall_count")
    if not count or count == 0 then return end
    local pieces = {}
    for i = 1, count do
        local piece = spGetUnitRulesParam(unitID, "luxor_waterfall_piece_" .. i)
        if not piece then return end -- wait until the complete set is visible
        pieces[i] = piece
    end
    piecesByUnit[unitID] = pieces
    return pieces
end

function gadget:DrawWorld()
    if not shader then return end
    local candidates = {}
    local _, fullView = spGetSpectatingState()
    local allyTeam = spGetMyAllyTeamID()
    -- Unsynced gadgets can have full read access: explicitly check local LOS.
    -- GetVisibleUnits' third argument excludes icons.
    for _, unitID in ipairs(spGetVisibleUnits(-1, nil, false) or {}) do
        if spGetUnitDefID(unitID) == luxorDef.id
            and not spGetUnitIsDead(unitID)
            and not spGetUnitNoDraw(unitID)
            and not spGetUnitIsCloaked(unitID)
            and spGetUnitRulesParam(unitID, "luxor_waterfall_visible") == 1 then
            local los = fullView or spGetUnitLosState(unitID, allyTeam)
            if fullView or (los and los.los) then
                local pieces = getPieces(unitID)
                if pieces then candidates[#candidates + 1] = {id = unitID, pieces = pieces} end
            end
        end
    end
    if #candidates == 0 then return end

    glPushAttrib(GL.ALL_ATTRIB_BITS)
    glDepthTest(GL.LEQUAL)
    glDepthMask(true)
    glBlending(false)
    glCulling(false)
    -- Draw directly over the existing opaque surface without z-fighting.
    glPolygonOffset(-1, -1)
    glTexture(0, "%" .. luxorDef.id .. ":0")
    glTexture(1, "%" .. luxorDef.id .. ":1")
    glUseShader(shader)
    glUniformMatrix(uniforms.viewInverse, "viewinverse")
    glUniform(uniforms.effectTime,
        (spGetGameFrame() + (spGetFrameTimeOffset() or 0)) / (Game.gameSpeed or 30))
    glUniform(uniforms.cameraPosition, spGetCameraPosition())
    local ar, ag, ab = glGetSun("ambient", "unit")
    glUniform(uniforms.ambient, ar or .5, ag or .5, ab or .5)
    for _, entry in ipairs(candidates) do
        glUniform(uniforms.seed, entry.id * .173)
        glPushMatrix()
        glUnitMultMatrix(entry.id)
        for _, piece in ipairs(entry.pieces) do
            glPushMatrix()
            glUnitPieceMultMatrix(entry.id, piece)
            glUnitPiece(entry.id, piece)
            glPopMatrix()
        end
        glPopMatrix()
    end
    glUseShader(0)
    glTexture(1, false)
    glTexture(0, false)
    glPopAttrib()
end

function gadget:UnitDestroyed(unitID)
    piecesByUnit[unitID] = nil
end

function gadget:Shutdown()
    if shader then glDeleteShader(shader); shader = nil end
    piecesByUnit = {}
end
