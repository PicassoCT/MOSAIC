function gadget:GetInfo()
    return {
        name = "Helicopter Rotor Blur",
        desc = "Translucent main and tail rotor discs at flight speed",
        author = "PicassoCT, Codex",
        license = "GPL3",
        layer = 0,
        enabled = true,
    }
end

if gadgetHandler:IsSyncedCode() then return false end

local rotorProfiles = {
    air_copter_blackhawk = {"rotors", "tailrotors"},
}
local profilesByDef = {}
for name, profile in pairs(rotorProfiles) do
    local def = UnitDefNames[name]
    if def then profilesByDef[def.id] = profile end
end

local discList
local piecesByUnit = {}
local segments = 64
-- Soft hub and outer edge; each annulus shares vertices without overlapping layers.
local rings = {{0, 0}, {.12, .09}, {.30, .16}, {.65, .13}, {.90, .08}, {1, 0}}

-- Cache API functions used by callbacks in this scope.
local glAlphaTest = gl and gl.AlphaTest
local glBeginEnd = gl and gl.BeginEnd
local glBlending = gl and gl.Blending
local glCallList = gl and gl.CallList
local glColor = gl and gl.Color
local glCulling = gl and gl.Culling
local glDeleteList = gl and gl.DeleteList
local glDepthMask = gl and gl.DepthMask
local glDepthTest = gl and gl.DepthTest
local glLighting = gl and gl.Lighting
local glPopAttrib = gl and gl.PopAttrib
local glPopMatrix = gl and gl.PopMatrix
local glPushAttrib = gl and gl.PushAttrib
local glPushMatrix = gl and gl.PushMatrix
local glRotate = gl and gl.Rotate
local glScale = gl and gl.Scale
local glShadeModel = gl and gl.ShadeModel
local glTexture = gl and gl.Texture
local glTranslate = gl and gl.Translate
local glUnitMultMatrix = gl and gl.UnitMultMatrix
local glUnitPieceMultMatrix = gl and gl.UnitPieceMultMatrix
local glUseShader = gl and gl.UseShader
local glVertex = gl and gl.Vertex
local mathCos = math.cos
local mathSin = math.sin
local spGetFrameTimeOffset = Spring.GetFrameTimeOffset
local spGetGameFrame = Spring.GetGameFrame
local spGetMyAllyTeamID = Spring.GetMyAllyTeamID
local spGetSpectatingState = Spring.GetSpectatingState
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitIsCloaked = Spring.GetUnitIsCloaked
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitLosState = Spring.GetUnitLosState
local spGetUnitNoDraw = Spring.GetUnitNoDraw
local spGetUnitPieceInfo = Spring.GetUnitPieceInfo
local spGetUnitPieceMap = Spring.GetUnitPieceMap
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetVisibleUnits = Spring.GetVisibleUnits

local function discVertex(radius, opacity, angle)
    local streak = .80 + .20 * mathCos(4 * angle - radius * .6)
    glColor(.20, .22, .23, opacity * streak)
    glVertex(radius * mathCos(angle), radius * mathSin(angle), 0)
end

function gadget:Initialize()
    -- A shared fixed-function mesh avoids shader/texture dependencies and per-frame geometry.
    discList = gl.CreateList(function()
        for i = 1, #rings - 1 do
            glBeginEnd(GL.TRIANGLE_STRIP, function()
                for segment = 0, segments do
                    local angle = segment * math.pi * 2 / segments
                    discVertex(rings[i][1], rings[i][2], angle)
                    discVertex(rings[i + 1][1], rings[i + 1][2], angle)
                end
            end)
        end
    end)
end

local function getPieces(unitID, profile)
    if piecesByUnit[unitID] then return piecesByUnit[unitID] end
    local map = spGetUnitPieceMap(unitID)
    if not map then return end
    local pieces = {}
    for _, name in ipairs(profile) do
        local piece = map[name]
        local info = piece and spGetUnitPieceInfo(unitID, piece)
        if not info or not info.min or not info.max then return end
        local center, half = {}, {}
        for axis = 1, 3 do
            center[axis] = (info.min[axis] + info.max[axis]) * .5
            half[axis] = (info.max[axis] - info.min[axis]) * .5
        end
        -- Use the authored disc's bounds in piece space, including imported model scaling.
        local normal = 1
        for axis = 2, 3 do
            if half[axis] < half[normal] then normal = axis end
        end
        pieces[#pieces + 1] = {piece = piece, center = center, half = half, normal = normal}
    end
    piecesByUnit[unitID] = pieces
    return pieces
end

function gadget:DrawWorld()
    if not discList then return end
    local candidates = {}
    local _, fullView = spGetSpectatingState()
    local allyTeam = spGetMyAllyTeamID()
    for _, unitID in ipairs(spGetVisibleUnits(-1, nil, false) or {}) do
        local profile = profilesByDef[spGetUnitDefID(unitID)]
        if profile and not spGetUnitIsDead(unitID)
            and not spGetUnitNoDraw(unitID) and not spGetUnitIsCloaked(unitID)
            and spGetUnitRulesParam(unitID, "helicopter_rotor_blur") == 1 then
            -- Unsynced gadgets may have full read access; radar alone must not reveal rotors.
            local los = fullView or spGetUnitLosState(unitID, allyTeam)
            if fullView or (los and los.los) then
                local pieces = getPieces(unitID, profile)
                if pieces then candidates[#candidates + 1] = {id = unitID, pieces = pieces} end
            end
        end
    end
    if #candidates == 0 then return end

    glPushAttrib(GL.ALL_ATTRIB_BITS)
    glUseShader(0)
    glTexture(false)
    glLighting(false)
    glAlphaTest(false)
    glShadeModel(GL.SMOOTH)
    glDepthTest(GL.LEQUAL)
    glDepthMask(false)
    glBlending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
    glCulling(false)
    local frame = spGetGameFrame() + (spGetFrameTimeOffset() or 0)
    local angle = frame * 660 / (Game.gameSpeed or 30)
    for _, entry in ipairs(candidates) do
        glPushMatrix()
        glUnitMultMatrix(entry.id)
        for _, disc in ipairs(entry.pieces) do
            glPushMatrix()
            glUnitPieceMultMatrix(entry.id, disc.piece)
            glTranslate(unpack(disc.center))
            if disc.normal == 1 then
                glRotate(90, 0, 1, 0)
                glScale(disc.half[3], disc.half[2], 1)
            elseif disc.normal == 2 then
                glRotate(90, 1, 0, 0)
                glScale(disc.half[1], disc.half[3], 1)
            else
                glScale(disc.half[1], disc.half[2], 1)
            end
            glRotate(angle + entry.id * 17, 0, 0, 1)
            glCallList(discList)
            glPopMatrix()
        end
        glPopMatrix()
    end
    glPopAttrib()
end

function gadget:UnitDestroyed(unitID)
    piecesByUnit[unitID] = nil
end

function gadget:Shutdown()
    if discList then glDeleteList(discList); discList = nil end
    piecesByUnit = {}
end
