function gadget:GetInfo()
    return {name='Terrain blended dunes', desc='Map-coloured sand on Dubai decorative buildings',
        author='PicassoCT, Codex', license='GPL3', layer=-90, enabled=true}
end
local config=VFS.Include('luarules/configs/terrain_blend.lua')
local profiles={}
for name,profile in pairs(config.units) do
    if UnitDefNames[name] then profiles[UnitDefNames[name].id]=profile end
end
if not next(profiles) then return false end

if gadgetHandler:IsSyncedCode() then
    -- The map owns the lottery. Publish its actual selection after setup;
    -- never redraw all of the alternative dune meshes over one another.
    local pending={}
    function gadget:UnitCreated(id,defID)
        if profiles[defID] then pending[id]=Spring.GetGameFrame()+300 end
    end
    function gadget:Initialize()
        for _,id in ipairs(Spring.GetAllUnits()) do self:UnitCreated(id,Spring.GetUnitDefID(id)) end
    end
    function gadget:UnitDestroyed(id) pending[id]=nil end
    function gadget:GameFrame(frame)
        if frame%15~=0 or not next(pending) then return end
        for id,deadline in pairs(pending) do
            local profile=profiles[Spring.GetUnitDefID(id)]
            local env=profile and Spring.UnitScript.GetScriptEnv(id)
            if env and env.dunes then
                local names=Spring.GetUnitPieceList(id)
                local selected,seen={},{}
                for _,p in ipairs(env.dunes) do
                    if names[p] and names[p]:match(profile.piecePattern) and not seen[p] then
                        seen[p]=true; selected[#selected+1]=p
                    end
                end
                table.sort(selected)
                Spring.SetUnitRulesParam(id,'terrain_blend_pieces',table.concat(selected,','),{inlos=true})
                pending[id]=nil
            elseif not profile or frame>=deadline then pending[id]=nil end
        end
    end
    return
end

local glPushAttrib=gl.PushAttrib
local glPopAttrib=gl.PopAttrib
local glTexture=gl.Texture
local glUseShader=gl.UseShader
local glUniform=gl.Uniform
local glUniformMatrix=gl.UniformMatrix
local glPushMatrix=gl.PushMatrix
local glPopMatrix=gl.PopMatrix
local glUnitMultMatrix=gl.UnitMultMatrix
local glUnitPieceMultMatrix=gl.UnitPieceMultMatrix
local glUnitPiece=gl.UnitPiece
local glGetSun=gl.GetSun
local shader,cache,terrainTexture
local uniforms,candidates={},{}
local enabled=Spring.GetConfigInt('MosaicTerrainBlend',1)==1
local spGetVisibleUnits=Spring.GetVisibleUnits
local spGetUnitDefID=Spring.GetUnitDefID
local spGetUnitIsDead=Spring.GetUnitIsDead
local spGetUnitNoDraw=Spring.GetUnitNoDraw
local spGetUnitIsCloaked=Spring.GetUnitIsCloaked
local spGetUnitLosState=Spring.GetUnitLosState
local spGetUnitRulesParam=Spring.GetUnitRulesParam
local spGetUnitHealth=Spring.GetUnitHealth
local function canDraw(id,ally,fullView)
    if spGetUnitIsDead(id) or spGetUnitNoDraw(id) or spGetUnitIsCloaked(id) then return false end
    if not fullView then
        local los=spGetUnitLosState(id,ally)
        if not (los and los.los) then return false end
    end
    local _,_,_,_,built=spGetUnitHealth(id)
    return built and built>=1
end
function gadget:Initialize()
    if not gl.CreateShader or not gl.CreateFBO or not gl.ActiveFBO or not gl.IsValidFBO
        or not Spring.GetMapSquareTexture then
        gadgetHandler:RemoveGadget(self); return
    end
    shader=gl.CreateShader({
        vertex=VFS.LoadFile('luarules/gadgets/shaders/terrainBlend.vert'),
        fragment=VFS.LoadFile('luarules/gadgets/shaders/terrainBlend.frag'),
        uniformInt={terrainTex=0,heightTex=1,diffuseTex=2,shadowTex=3},
    })
    if not shader then
        Spring.Echo('[Terrain blend] '..tostring(gl.GetShaderLog()))
        gadgetHandler:RemoveGadget(self); return
    end
    for _,name in ipairs({'viewInverse','shadowMatrix','mapSize','atlasWorldSize','sunDirection',
        'ambient','diffuse','shadowDensity','blendHeight','grainStrength'}) do
        uniforms[name]=gl.GetUniformLocation(shader,name)
    end
    cache=VFS.Include('luarules/gadgets/include/terrain_blend_atlas.lua')(config,Game.mapSizeX,Game.mapSizeZ,gl,Spring,GL)
end
function gadget:DrawWorldPreUnit()
    candidates={}
    if not enabled or not shader then return end
    local _,fullView=Spring.GetSpectatingState()
    local ally=Spring.GetMyAllyTeamID()
    for _,id in ipairs(spGetVisibleUnits(-1,nil,false) or {}) do
        local defID=spGetUnitDefID(id)
        if profiles[defID] and canDraw(id,ally,fullView) then
            local selected=spGetUnitRulesParam(id,'terrain_blend_pieces')
            if type(selected)=='string' and selected~='' then
                local pieces={}
                for p in selected:gmatch('%d+') do pieces[#pieces+1]=tonumber(p) end
                candidates[#candidates+1]={id=id,defID=defID,pieces=pieces}
            end
        end
    end
    if #candidates==0 then return end
    local reason
    terrainTexture,reason=cache.Update()
    if reason then Spring.Echo('[Terrain blend] '..reason) end
end
function gadget:DrawWorld()
    if not enabled or not terrainTexture or #candidates==0 then return end
    local _,fullView=Spring.GetSpectatingState()
    local ally=Spring.GetMyAllyTeamID()
    glPushAttrib(GL.ALL_ATTRIB_BITS)
    if not glTexture(1,'$heightmap') then glPopAttrib(); return end
    local shadows=Spring.GetConfigInt('Shadows',0)>0 and glTexture(3,'$shadow')
    glTexture(0,terrainTexture)
    gl.DepthTest(GL.LEQUAL); gl.DepthMask(false); gl.Blending(false); gl.Culling(false)
    gl.PolygonOffset(-1,-1)
    glUseShader(shader)
    glUniformMatrix(uniforms.viewInverse,'viewinverse')
    glUniformMatrix(uniforms.shadowMatrix,'shadow')
    glUniform(uniforms.mapSize,Game.mapSizeX,Game.mapSizeZ)
    glUniform(uniforms.atlasWorldSize,math.ceil(Game.mapSizeX/config.tileSize)*config.tileSize,
        math.ceil(Game.mapSizeZ/config.tileSize)*config.tileSize)
    glUniform(uniforms.sunDirection,glGetSun('pos'))
    glUniform(uniforms.ambient,glGetSun('ambient','ground'))
    glUniform(uniforms.diffuse,glGetSun('diffuse','ground'))
    glUniform(uniforms.shadowDensity,shadows and glGetSun('shadowDensity','ground') or 0)
    glUniform(uniforms.blendHeight,config.blendHeight)
    glUniform(uniforms.grainStrength,config.grainStrength)
    for _,entry in ipairs(candidates) do
        if canDraw(entry.id,ally,fullView) then
            glTexture(2,'%'..entry.defID..':0')
            glPushMatrix(); glUnitMultMatrix(entry.id)
            for _,p in ipairs(entry.pieces) do
                glPushMatrix(); glUnitPieceMultMatrix(entry.id,p)
                glUnitPiece(entry.id,p); glPopMatrix()
            end
            glPopMatrix()
        end
    end
    glUseShader(0)
    for i=0,3 do glTexture(i,false) end
    glPopAttrib()
end
function gadget:TextCommand(command)
    local action=command:match('^terrainblend%s+(%w+)$')
    if not action then return false end
    if action=='on' or action=='off' then
        enabled=action=='on'
        Spring.SetConfigInt('MosaicTerrainBlend',enabled and 1 or 0)
    elseif action~='status' then return false end
    local copied,total,w,h=0,0,0,0
    if cache then copied,total,w,h=cache.Status() end
    Spring.Echo(string.format('[Terrain blend] %s; cached %d/%d tiles, %dx%d RGBA atlas',
        enabled and 'on' or 'off',copied,total,w,h))
    return true
end
function gadget:Shutdown()
    if cache then cache.Release() end
    if shader then gl.DeleteShader(shader) end
    shader,cache,terrainTexture=nil,nil,nil
    candidates={}
end
