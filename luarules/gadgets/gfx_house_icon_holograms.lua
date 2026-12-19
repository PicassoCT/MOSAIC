function gadget:GetInfo()
    return {
        name = 'House icon holograms',
        desc = 'Strategic house holograms with optional solid voxel replacement at every zoom',
        author = 'MOSAIC contributors', license = 'GPL3', layer = 0, enabled = true,
    }
end

local hostRule = 'house_icon_host_'
if gadgetHandler:IsSyncedCode() then
    -- Store the link on each owning player with private visibility. A rule on
    -- the neutral house or even on the occupant could be read by allied teams.
    local links, published = {}, {}
    local dirty = true
    local function setHost(occupant, house)
        links[occupant] = house
        dirty = true
    end
    -- Cache API functions used by callbacks in this scope.
    local spGetPlayerInfo = Spring.GetPlayerInfo
    local spGetPlayerList = Spring.GetPlayerList
    local spGetUnitTeam = Spring.GetUnitTeam
    local spSetPlayerRulesParam = Spring.SetPlayerRulesParam
    local spValidUnitID = Spring.ValidUnitID

    function gadget:Initialize()
        if not Spring.SetPlayerRulesParam then return end
        GG.SetHouseIconHost = setHost
        for house, occupant in pairs(GG.houseHasSafeHouseTable or {}) do
            if spValidUnitID(house) and spValidUnitID(occupant) then setHost(occupant, house) end
        end
    end
    function gadget:UnitDestroyed(id)
        if links[id] then links[id] = nil; dirty = true end
        for occupant, house in pairs(links) do
            if house == id then links[occupant] = nil; dirty = true end
        end
    end
    function gadget:UnitGiven(id) if links[id] then dirty = true end end
    function gadget:GameFrame(frame)
        if not Spring.SetPlayerRulesParam or (not dirty and frame % 30 ~= 0) then return end
        dirty = false
        -- Recheck the player roster for joins, team switches and spectating.
        for _, player in ipairs(spGetPlayerList()) do
            local _, _, spectator, team = spGetPlayerInfo(player, false)
            local previous = published[player] or {}
            for id, house in pairs(previous) do
                if spectator or links[id] ~= house or spGetUnitTeam(id) ~= team then
                    spSetPlayerRulesParam(player, hostRule .. id, nil)
                    previous[id] = nil
                end
            end
            if not spectator then
                for id, house in pairs(links) do
                    if spGetUnitTeam(id) == team and previous[id] ~= house then
                        spSetPlayerRulesParam(player, hostRule .. id, house, {private=true})
                        previous[id] = house
                    end
                end
            end
            published[player] = previous
        end
    end
    function gadget:Shutdown()
        GG.SetHouseIconHost = nil
        for player, previous in pairs(published) do
            for id in pairs(previous) do spSetPlayerRulesParam(player, hostRule .. id, nil) end
        end
    end
    return
end

local mesh = VFS.Include('luarules/gadgets/include/house_icon_mesh.lua')
local bodies = VFS.Include('luarules/gadgets/include/house_icon_bodies.lua')
local shaderDir = 'luarules/gadgets/shaders/house_icon/'
local shader, contourShader, timeUniform, selectedUniform, keyUniform, originUniform
local maskPassUniform
local cubeModeUniform, cubeColorUniform
local cubeMode = false
local modelMasks = {}
local maskTexture, depthTexture, maskFBO
local viewWidth, viewHeight, viewX, viewY = 0,0,0,0
local failedWidth, failedHeight
local houses, suppressed, cached, visible = {}, {}, {}, {}
local bases = {house_asian0=true, house_western0=true, house_arab0=true}
local houseDefs, standalone = {}, {}
-- Non-black diffuse-albedo means sampled offline from the original atlases.
-- This approximate palette needs no texture readbacks or per-house targets.
local facadeColors = {
    house_asian0 = {0.4108, 0.3822, 0.3468},
    house_western0 = {0.5255, 0.5289, 0.5079},
    house_arab0 = {0.6319, 0.5744, 0.4892},
}
local houseColors = {}
for id, def in pairs(UnitDefs) do
    local cp = def.customParams or {}
    standalone[id] = def.name:match('^house_asian[1-4]$') ~= nil
    houseDefs[id] = bases[def.name] or standalone[id] or bases[cp.house_asian_base]
        or bases[cp.house_western_base] or bases[cp.house_arab_base] or cp.house_icon_hologram == '1'
    houseColors[id] = facadeColors[def.name] or facadeColors[cp.house_asian_base]
        or facadeColors[cp.house_western_base] or facadeColors[cp.house_arab_base]
        or facadeColors.house_asian0
end

-- Cache API functions used by callbacks in this scope.
local glActiveFBO = gl and gl.ActiveFBO
local glAlphaTest = gl and gl.AlphaTest
local glBeginEnd = gl and gl.BeginEnd
local glBlending = gl and gl.Blending
local glCallList = gl and gl.CallList
local glClear = gl and gl.Clear
local glColorMask = gl and gl.ColorMask
local glCopyToTexture = gl and gl.CopyToTexture
local glCreateFBO = gl and gl.CreateFBO
local glCreateShader = gl and gl.CreateShader
local glCreateTexture = gl and gl.CreateTexture
local glCulling = gl and gl.Culling
local glDeleteFBO = gl and gl.DeleteFBO
local glDeleteList = gl and gl.DeleteList
local glDeleteShader = gl and gl.DeleteShader
local glDeleteTexture = gl and gl.DeleteTexture
local glDepthMask = gl and gl.DepthMask
local glDepthTest = gl and gl.DepthTest
local glGetShaderLog = gl and gl.GetShaderLog
local glGetUniformLocation = gl and gl.GetUniformLocation
local glIsValidFBO = gl and gl.IsValidFBO
local glMultMatrix = gl and gl.MultMatrix
local glPopAttrib = gl and gl.PopAttrib
local glPopMatrix = gl and gl.PopMatrix
local glPushAttrib = gl and gl.PushAttrib
local glPushMatrix = gl and gl.PushMatrix
local glScissor = gl and gl.Scissor
local glTexCoord = gl and gl.TexCoord
local glTexRect = gl and gl.TexRect
local glTexture = gl and gl.Texture
local glUniform = gl and gl.Uniform
local glUseShader = gl and gl.UseShader
local glVertex = gl and gl.Vertex
local mathFloor = math.floor
local spEcho = Spring.Echo
local spGetAllUnits = Spring.GetAllUnits
local spGetConfigInt = Spring.GetConfigInt
local spGetGameSeconds = Spring.GetGameSeconds
local spGetMyAllyTeamID = Spring.GetMyAllyTeamID
local spGetMyPlayerID = Spring.GetMyPlayerID
local spGetMyTeamID = Spring.GetMyTeamID
local spGetPlayerRulesParam = Spring.GetPlayerRulesParam
local spGetSelectedUnits = Spring.GetSelectedUnits
local spGetSpectatingState = Spring.GetSpectatingState
local spGetUnitBasePosition = Spring.GetUnitBasePosition
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitIsCloaked = Spring.GetUnitIsCloaked
local spGetUnitLosState = Spring.GetUnitLosState
local spGetUnitNoDraw = Spring.GetUnitNoDraw
local spGetUnitEngineDrawMask = Spring.GetUnitEngineDrawMask
local spSetUnitEngineDrawMask = Spring.SetUnitEngineDrawMask
local spUnitIconGetDraw = Spring.UnitIconGetDraw
local spGetUnitPieceInfo = Spring.GetUnitPieceInfo
local spGetUnitPieceMatrix = Spring.GetUnitPieceMatrix
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetUnitTeamCached = Spring.GetUnitTeam
local spGetUnitVectors = Spring.GetUnitVectors
local spGetViewGeometry = Spring.GetViewGeometry
local spIsGUIHidden = Spring.IsGUIHidden
local spIsUnitIcon = Spring.IsUnitIcon
local spIsUnitInView = Spring.IsUnitInView
local spUnitIconSetDraw = Spring.UnitIconSetDraw
local spValidUnitIDCached = Spring.ValidUnitID

local function underlyingIconDraw(id)
    local previous = suppressed[id]
    if previous then return previous.iconDraw end
    return spUnitIconGetDraw(id)
end

local function restoreModel(id)
    local previous = modelMasks[id]
    if previous ~= nil then
        if spValidUnitIDCached(id) and spGetUnitEngineDrawMask(id) == 0 then
            spSetUnitEngineDrawMask(id, previous)
        end
        modelMasks[id] = nil
    end
end

local function restore(id)
    restoreModel(id)
    if suppressed[id] then
        if spValidUnitIDCached(id) and not
            (spGetUnitRulesParam and spGetUnitRulesParam(id, 'raid_interior_hidden') == 1) then
            spUnitIconSetDraw(id, suppressed[id].iconDraw)
        end
        suppressed[id] = nil
    end
end

local function forget(id)
    if cached[id] then glDeleteList(cached[id].list); cached[id] = nil end
end

local function releaseTargets()
    if maskFBO then glDeleteFBO(maskFBO); maskFBO = nil end
    if maskTexture then glDeleteTexture(maskTexture); maskTexture = nil end
    if depthTexture then glDeleteTexture(depthTexture); depthTexture = nil end
end

local function ensureTargets()
    if not contourShader then return false end
    local width,height,x,y = spGetViewGeometry()
    viewX,viewY = x or 0,y or 0
    if width <= 0 or height <= 0 then return false end
    if maskFBO and width == viewWidth and height == viewHeight then return true end
    if width == failedWidth and height == failedHeight then return false end
    releaseTargets()
    viewWidth,viewHeight = width,height
    -- One shared ID mask for all visible houses, not one texture per house.
    maskTexture = glCreateTexture(width,height, {
        format=GL.RGBA8 or 0x8058, min_filter=GL.NEAREST, mag_filter=GL.NEAREST,
        wrap_s=GL.CLAMP_TO_EDGE, wrap_t=GL.CLAMP_TO_EDGE,
    })
    depthTexture = glCreateTexture(width,height, {
        -- BAR105 does not export this enum to Lua; omitting it creates an
        -- RGBA8 texture, which cannot be used as the FBO's depth attachment.
        format=GL.DEPTH_COMPONENT24 or 0x81A6, min_filter=GL.NEAREST, mag_filter=GL.NEAREST,
        wrap_s=GL.CLAMP_TO_EDGE, wrap_t=GL.CLAMP_TO_EDGE,
    })
    if maskTexture and depthTexture then
        maskFBO = glCreateFBO({color0=maskTexture, depth=depthTexture})
    end
    if not maskFBO or not glIsValidFBO(maskFBO) then
        releaseTargets()
        failedWidth,failedHeight = width,height
        spEcho('[House icon holograms] Contour framebuffer unavailable; retaining the original hologram material.')
        return false
    end
    failedWidth,failedHeight = nil,nil
    return true
end

function gadget:ViewResize()
    releaseTargets()
    failedWidth,failedHeight = nil,nil
end

local function emit(x0,y0,z0, x1,y1,z1, x2,y2,z2, x3,y3,z3)
    glTexCoord(0,0); glVertex(x0,y0,z0)
    glTexCoord(0,1); glVertex(x1,y1,z1)
    glTexCoord(1,1); glVertex(x2,y2,z2)
    glTexCoord(1,0); glVertex(x3,y3,z3)
end

local function bodyParts(id, names)
    local parts = {}
    for piece in tostring(names):gmatch('%d+') do
        local index = tonumber(piece)
        local info = spGetUnitPieceInfo(id,index)
        local encoded = info and bodies[info.name:lower()]
        if encoded then
            local matrix = {spGetUnitPieceMatrix(id,index)}
            local grid = mesh.body(encoded,info)
            if grid and #matrix == 16 then
                parts[#parts+1] = {grid=grid, matrix=matrix}
            end
        end
    end
    return parts
end

local function buildList(id, source, isBody)
    local parts = isBody and bodyParts(id,source) or {{grid=source}}
    if #parts == 0 or #parts[1].grid.columns == 0 then return end
    return gl.CreateList(function()
        for _, part in ipairs(parts) do
            -- Bake piece transforms into positions. Scanlines then follow
            -- model height even when the mesh's authored up axis is rotated.
            local m = part.matrix
            local writer = emit
            if m then
                local function transform(x,y,z)
                    return m[1]*x+m[5]*y+m[9]*z+m[13], m[2]*x+m[6]*y+m[10]*z+m[14],
                           m[3]*x+m[7]*y+m[11]*z+m[15]
                end
                local det = m[1]*(m[6]*m[11]-m[7]*m[10])-m[5]*(m[2]*m[11]-m[3]*m[10])+m[9]*(m[2]*m[7]-m[3]*m[6])
                writer = function(x0,y0,z0,x1,y1,z1,x2,y2,z2,x3,y3,z3)
                    x0,y0,z0 = transform(x0,y0,z0); x1,y1,z1 = transform(x1,y1,z1)
                    x2,y2,z2 = transform(x2,y2,z2); x3,y3,z3 = transform(x3,y3,z3)
                    if det < 0 then emit(x3,y3,z3,x2,y2,z2,x1,y1,z1,x0,y0,z0)
                    else emit(x0,y0,z0,x1,y1,z1,x2,y2,z2,x3,y3,z3) end
                end
            end
            glBeginEnd(GL.QUADS, mesh.surface, part.grid, writer)
        end
    end)
end

function gadget:UnitCreated(id, defID)
    if houseDefs[defID] then houses[id] = defID end
end
function gadget:UnitEnteredLos(id, team, allyTeam, defID)
    self:UnitCreated(id, defID or spGetUnitDefID(id))
end
function gadget:UnitDestroyed(id)
    restore(id); forget(id); houses[id] = nil
end
function gadget:UnitLeftLos(id) restore(id) end

function gadget:Initialize()
    if not (gl.CreateShader and Spring.UnitIconSetDraw and Spring.IsUnitIcon) then
        spEcho('[House icon holograms] Disabled: requires gl.CreateShader, Spring.UnitIconSetDraw and Spring.IsUnitIcon')
        gadgetHandler:RemoveGadget(self); return
    end
    shader = glCreateShader({
        vertex = VFS.LoadFile(shaderDir .. 'house.vert'),
        fragment = VFS.LoadFile(shaderDir .. 'house.frag'),
    })
    if not shader then
        spEcho('[House icon holograms] Shader failed:', glGetShaderLog() or '')
        gadgetHandler:RemoveGadget(self); return
    end
    -- The contour is an enhancement: its shader or framebuffer support must
    -- never disable the existing wireframe and scanline material.
    if gl.CreateFBO and gl.ActiveFBO and gl.CopyToTexture and gl.IsValidFBO
        and gl.CreateTexture and gl.DeleteFBO and gl.DeleteTexture and Spring.GetViewGeometry then
        contourShader = glCreateShader({
            vertex = VFS.LoadFile(shaderDir .. 'contour.vert'),
            fragment = VFS.LoadFile(shaderDir .. 'contour.frag'),
            uniformInt = {buildingMask=0, resolvedDepth=1},
        })
        if not contourShader then
            spEcho('[House icon holograms] Contour shader failed; retaining the original hologram material:', glGetShaderLog() or '')
        end
    else
        spEcho('[House icon holograms] Contour APIs unavailable; retaining the original hologram material.')
    end
    timeUniform = glGetUniformLocation(shader,'time')
    selectedUniform = glGetUniformLocation(shader,'selected')
    keyUniform = glGetUniformLocation(shader,'buildingKey')
    maskPassUniform = glGetUniformLocation(shader,'maskPass')
    cubeModeUniform = glGetUniformLocation(shader,'cubeMode')
    cubeColorUniform = glGetUniformLocation(shader,'cubeColor')
    if contourShader then originUniform = glGetUniformLocation(contourShader,'viewportOrigin') end
    if spUnitIconGetDraw then GG.GetHouseIconUnderlyingDraw = underlyingIconDraw end
    for _, id in ipairs(spGetAllUnits()) do self:UnitCreated(id, spGetUnitDefID(id)) end
end

local function selectedHosts()
    local hosts = {}
    if spGetSpectatingState() or not Spring.GetPlayerRulesParam then return hosts end
    local player = spGetMyPlayerID()
    local team = spGetMyTeamID()
    for _, id in ipairs(spGetSelectedUnits()) do
        if spGetUnitTeamCached(id) == team then
            local host = spGetPlayerRulesParam(player,hostRule .. id)
            if host then hosts[host] = true end
        end
    end
    return hosts
end

function gadget:DrawWorldPreUnit()
    visible = {}
    local requestedCubes = spGetConfigInt('MosaicHouseCubes',0) ~= 0
    local nextCubeMode = requestedCubes and spGetUnitEngineDrawMask and spSetUnitEngineDrawMask and true or false
    if nextCubeMode ~= cubeMode then
        for id in pairs(suppressed) do restore(id) end
        cubeMode = nextCubeMode
        if cubeMode then releaseTargets() end
    end
    if not shader or (not cubeMode and (spGetConfigInt('MosaicHouseHolograms',1) == 0 or spIsGUIHidden())) then
        for id in pairs(suppressed) do restore(id) end
        return
    end
    local _, fullView = spGetSpectatingState()
    local allyTeam, active = spGetMyAllyTeamID(), {}
    local grids = GG.HouseIconShadowGrids or {}
    local buildBudget = 3
    for id, defID in pairs(houses) do
        if not spValidUnitIDCached(id) then
            self:UnitDestroyed(id)
        elseif (cubeMode or spIsUnitIcon(id)) and (cubeMode or spIsUnitInView(id)) and
            not spGetUnitIsCloaked(id) and not spGetUnitNoDraw(id) and
            not (spGetUnitRulesParam and spGetUnitRulesParam(id,'raid_interior_hidden') == 1) then
            local los = spGetUnitLosState(id, allyTeam)
            if fullView or (los and los.los) then
                local isBody = standalone[defID]
                local source = grids[id]
                if isBody then source = spGetUnitRulesParam(id,'house_icon_bodies') end
                local entry = cached[id]
                if entry and entry.source ~= source then forget(id); entry = nil end
                if not entry and source and (isBody or #source.columns > 0) and buildBudget > 0
                    and spIsUnitInView(id) then
                    buildBudget = buildBudget - 1
                    local list = buildList(id, source, isBody)
                    if list and list ~= 0 then entry = {source=source, list=list}; cached[id] = entry end
                end
                local drawMask = cubeMode and spGetUnitEngineDrawMask(id)
                if entry and (not cubeMode or (drawMask ~= nil and (drawMask ~= 0 or modelMasks[id] ~= nil))) then
                    active[id] = true
                    if spIsUnitInView(id) then visible[#visible+1] = id end
                    if not suppressed[id] then
                        local iconDraw = true
                        if spUnitIconGetDraw then iconDraw = spUnitIconGetDraw(id) end
                        suppressed[id] = {iconDraw=iconDraw}
                        spUnitIconSetDraw(id,false)
                    end
                    if cubeMode and modelMasks[id] == nil then
                        modelMasks[id] = drawMask
                        spSetUnitEngineDrawMask(id,0)
                    end
                end
            end
        end
    end
    if #visible > 0 and not cubeMode then ensureTargets() end
    for id in pairs(suppressed) do if not active[id] then restore(id) end end
end

local function drawGeometry(selected, maskPass)
    glUseShader(shader)
    glUniform(timeUniform,spGetGameSeconds())
    glUniform(maskPassUniform,maskPass)
    glUniform(cubeModeUniform,cubeMode and 1 or 0)
    for _, id in ipairs(visible) do
        local x,y,z = spGetUnitBasePosition(id)
        local front,up,right = spGetUnitVectors(id)
        local entry = cached[id]
        if entry and x and front and up and right then
            glUniform(selectedUniform,selected[id] and 1 or 0)
            if cubeMode then
                local color = houseColors[houses[id]]
                glUniform(cubeColorUniform,color[1],color[2],color[3])
            end
            -- RGB8 exactly stores a 24-bit identity. Every piece uses the same
            -- key, so even overlapping standalone bodies have one contour.
            local key = id + 1
            glUniform(keyUniform,(key % 256)/255,(mathFloor(key/256) % 256)/255,
                (mathFloor(key/65536) % 256)/255)
            glPushMatrix()
            glMultMatrix(-right[1],-right[2],-right[3],0, up[1],up[2],up[3],0,
                front[1],front[2],front[3],0, x,y,z,1)
            glCallList(entry.list)
            glPopMatrix()
        end
    end
end

local function drawMask(selected)
    glDepthTest(GL.LEQUAL); glDepthMask(true); glCulling(GL.BACK)
    glBlending(false); glAlphaTest(false); glColorMask(true,true,true,true)
    glClear(GL.COLOR_BUFFER_BIT,0,0,0,0)
    drawGeometry(selected,1)
end

function gadget:DrawWorld()
    if #visible == 0 then return end
    glPushAttrib(GL.ALL_ATTRIB_BITS)
    glScissor(false)
    -- Keep the main framebuffer's depth untouched. This private copy both
    -- hides houses behind the scene and resolves occlusion among their pieces.
    local selected = selectedHosts()
    if cubeMode then
        -- One opaque pass; no copied depth, mask framebuffer or contour pass.
        glTexture(false); glDepthTest(GL.LEQUAL); glDepthMask(true)
        glCulling(GL.BACK); glBlending(false); glAlphaTest(false)
        drawGeometry(selected,0)
        glUseShader(0); glPopAttrib()
        return
    end
    if maskFBO then
        glCopyToTexture(depthTexture,0,0,viewX,viewY,viewWidth,viewHeight)
        glTexture(false)
        glActiveFBO(maskFBO,drawMask,selected)
    end
    -- Restore the original translucent wireframe, including overlapping
    -- internal edges. Only the private mask resolves self-occlusion.
    glDepthTest(GL.LEQUAL); glDepthMask(false); glCulling(GL.BACK)
    glBlending(GL.SRC_ALPHA,GL.ONE)
    drawGeometry(selected,0)
    if maskFBO then
        glDepthTest(false); glDepthMask(false); glCulling(false)
        glBlending(GL.SRC_ALPHA,GL.ONE)
        glUseShader(contourShader)
        glUniform(originUniform,viewX,viewY)
        glTexture(0,maskTexture)
        glTexture(1,depthTexture)
        glTexRect(-1,-1,1,1)
        glTexture(1,false)
        glTexture(0,false)
    end
    glUseShader(0); glPopAttrib()
end
function gadget:Shutdown()
    for id in pairs(suppressed) do restore(id) end
    for id in pairs(cached) do forget(id) end
    releaseTargets()
    if shader then glDeleteShader(shader); shader=nil end
    if contourShader then glDeleteShader(contourShader); contourShader=nil end
    if GG.GetHouseIconUnderlyingDraw == underlyingIconDraw then GG.GetHouseIconUnderlyingDraw = nil end
end
