function gadget:GetInfo()
    return {
        name = "Neon Hologram Rendering ",
        desc = "Renders transparent holograms ",
        author = "Picasso",
        date = "3rd of May 2010",
        license = "GPL3",
        layer = -12,
        version = 2,
        enabled = true,
        hidden = true,
    }
end

if (gadgetHandler:IsSyncedCode()) then
    VFS.Include("scripts/lib_mosaic.lua")    
    VFS.Include("scripts/lib_UnitScript.lua")    
    
    local frameGameStart = Spring.GetGameFrame()     
    local myAllyTeamID = 0
    local myTeam = nil
    local objectiveRadiancePieces = {}
    -- Static lamps must also reach late joiners and survive an unsynced reload.
    _G.ObjectiveRadiancePieces = objectiveRadiancePieces

    -- Cache API functions used by callbacks in this scope.
    local spGetAllUnits = Spring.GetAllUnits
    local spGetGameFrame = Spring.GetGameFrame
    local spGetMyAllyTeamID = Spring.GetMyAllyTeamID
    local spGetMyTeamID = Spring.GetMyTeamID
    local spGetUnitDefID = Spring.GetUnitDefID
    local spSetUnitNoDraw = Spring.SetUnitNoDraw
    local tableRemove = table.remove

    function GG.SetObjectiveRadiancePieceVisible(unitID, pieceID, visible, mode, preset)
        if not unitID or not pieceID then return end
        local pieces = objectiveRadiancePieces[unitID]
        if visible then
            if not pieces then
                pieces = {}
                objectiveRadiancePieces[unitID] = pieces
            end
            mode=mode or 'diffuse'
            local previous=pieces[pieceID]
            if previous and previous.mode==mode and previous.preset==preset then return end
            pieces[pieceID] = {piece=pieceID,mode=mode,preset=preset,born=spGetGameFrame()}
        else
            if not pieces or not pieces[pieceID] then return end
            pieces[pieceID] = nil
            if not next(pieces) then objectiveRadiancePieces[unitID] = nil end
        end
        local record=visible and pieces[pieceID]
        SendToUnsynced("setObjectiveRadiancePiece", unitID, pieceID, visible and 1 or 0,
            mode or 'diffuse', preset or '', record and record.born or 0)
    end

    -- TODO: Add bloomstage - write to low level aphabitmask
    -- Texture back to resolution
    -- read back and add_alpha to texture

    function gadget:PlayerChanged(playerID)
        if Spring.GetMyAllyTeamID then
            myAllyTeamID = spGetMyAllyTeamID()
        end
        if Spring.GetMyTeamID then
            myTeam = spGetMyTeamID()
        end
    end

    function HEAD()
        return "Neon Hologram Rendering: "
    end

    local neonHologramTypeTable = getHologramTypes(UnitDefs)
    local neonHologramTypeNames = getHologramTypeNames(UnitDefs)
    local engineVersion = getEngineVersion()

    -- set minimun engine version
    local unsupportedEngine = true
    local enabled = false
    if ( 104.0 < engineVersion  and engineVersion >= 105)  then
        unsupportedEngine = false
        enabled = true
    end

    function reRegisterAllAlreadyExistingUnits()
        local allUnits = spGetAllUnits()
        for _,id in pairs(allUnits) do
            unitDefID = spGetUnitDefID(id)
            if neonHologramTypeTable[unitDefID] then
                registerUnitIfHolo(id, unitDefID)
            end
        end
    end

    function gadget:Initialize()
        if not GG.VisibleUnitPieces then GG.VisibleUnitPieces = {} end
        if not GG.VisibleUnitPieceUpateStates then GG.VisibleUnitPieceUpateStates = {} end

        if Spring.GetMyTeamID then
            myTeam = spGetMyTeamID ()
        end
       reRegisterAllAlreadyExistingUnits()
    end

    local allNeonUnits= {}
    local neonUnitDataTransfer = {}
    _G.NeonHologramUnits = neonUnitDataTransfer
    function registerUnitIfHolo(unitID, unitDefID)
         if neonHologramTypeTable[unitDefID] and not neonUnitDataTransfer[unitID] then
            spSetUnitNoDraw(unitID, true)

            allNeonUnits[#allNeonUnits + 1]= unitID
            neonUnitDataTransfer[unitID] = unitDefID
            --conditionalEcho(boolDebugActive, "Registering neon unit "..unitID.. " of type "..neonHologramTypeNames[unitDefID])
           SendToUnsynced("setUnitNeonLuaDraw", unitID, unitDefID)
        end
    end



    local spCallAsUnit = Spring.UnitScript.CallAsUnit
    function callEnvironmentForUpdate(id)
        local env = Spring.UnitScript.GetScriptEnv(id)
        if env and env.updateCheckCache then
          spCallAsUnit(id, env.updateCheckCache)
        end
    end

    function updateDataFromEnvironments()
        local visibleUnitNeedingUpdates =  GG.VisibleUnitPieceUpateStates
        for unitID, request in pairs(visibleUnitNeedingUpdates) do
            if request then
                callEnvironmentForUpdate(unitID)
                visibleUnitNeedingUpdates[unitID] = false --Request consumed
            end
        end
        GG.VisibleUnitPieceUpateStates = visibleUnitNeedingUpdates
    end

    local cachedUnitPieces = {}

    function gadget:GameFrame(frame)
		if frame > frameGameStart then  
            updateDataFromEnvironments()
            _G.NeonHologramPieces = GG.VisibleUnitPieces
            if next(neonUnitDataTransfer) ~= nil then
                --echo("gadget:GameFrame:gfx_neonHolograms.lua "..frame)
                local VisibleUnitPieces = GG.VisibleUnitPieces   
                if VisibleUnitPieces then
        			for id, defID in pairs(neonUnitDataTransfer) do     
                        local thisVisibleUnitPieces = VisibleUnitPieces[id]

        				if id and defID and thisVisibleUnitPieces and thisVisibleUnitPieces ~= cachedUnitPieces[id] then
                            cachedUnitPieces[id] = thisVisibleUnitPieces
                            --conditionalEcho(boolDebugActive, HEAD().." Start:Sending Neon Hologram unit "..neonHologramTypeNames[defID].." data:"..toString(thisVisibleUnitPieces).. " - ")
        					SendToUnsynced("updateUnitNeonLuaDraw", id, defID, unpack(thisVisibleUnitPieces))                                 
        				end
        			end 
                end   
            end
		end
    end

    function gadget:UnitCreated(unitID, unitDefID)        
       registerUnitIfHolo(unitID, unitDefID)
    end

    -- Registration follows unit lifetime, not an individual ally team's LOS.
    -- Visibility remains an unsynced per-client rendering decision.

    function gadget:UnitDestroyed(unitID, unitDefID)
        if objectiveRadiancePieces[unitID] then
            objectiveRadiancePieces[unitID] = nil
            SendToUnsynced("unsetObjectiveRadianceUnit", unitID)
        end
        if neonHologramTypeTable[unitDefID] then
            neonUnitDataTransfer[unitID] = nil
            cachedUnitPieces[unitID] = nil
            if GG.VisibleUnitPieces then GG.VisibleUnitPieces[unitID] = nil end
            if GG.VisibleUnitPieceUpateStates then GG.VisibleUnitPieceUpateStates[unitID] = nil end
            SendToUnsynced("unsetUnitNeonLuaDraw", unitID)
            for i=#allNeonUnits, 1, -1 do
                if allNeonUnits[i] == unitID then
                    tableRemove(allNeonUnits, i)
                end
            end
        end
    end

else -- unsynced
    local DAYLENGTH                 = 28800
    local LuaShader                 = VFS.Include("luarules/gadgets/include/LuaShader.lua")
    local neoVertexShaderFirstPass  = VFS.LoadFile ("luarules/gadgets/shaders/neonHologramShader.vert")
    local neoFragmentShaderFirstPass = VFS.LoadFile("luarules/gadgets/shaders/neonHologramShader.frag")


    local glDepthTest               = gl.DepthTest
    local glDepthMask               = gl.DepthMask
    local glCulling                 = gl.Culling
    local glBlending                = gl.Blending
    
    local GL_SRC_ALPHA              = GL.SRC_ALPHA
    local GL_ONE                    = GL.ONE
    local GL_ONE_MINUS_SRC_ALPHA    = GL.ONE_MINUS_SRC_ALPHA     
    local GL_BACK                   = GL.BACK
    local GL_FRONT                  = GL.FRONT
    
    local glPushPopMatrix           = gl.PushPopMatrix
    local glUnitMultMatrix          = gl.UnitMultMatrix
    local glUnitPieceMultMatrix     = gl.UnitPieceMultMatrix
    local glUnitPiece               = gl.UnitPiece

    local glTexture                 = gl.Texture
    local glUnitShapeTextures       = gl.UnitShapeTextures
    local glCreateTexture           = gl.CreateTexture
    local glDeleteTexture           = gl.DeleteTexture
    local neonUnitTables            = {}
    local glUnitShapeTextures       = gl.UnitShapeTextures
    local canRTT    = (gl.RenderToTexture ~= nil)
    local canCTT    = (gl.CopyToTexture ~= nil)
    local canShader = (gl.CreateShader ~= nil)
    local canFBO    = (gl.DeleteTextureFBO ~= nil)
    local NON_POWER_OF_TWO = gl.HasExtension("GL_ARB_texture_non_power_of_two")


-------Shader--FirstPass -----------------------------------------------------------

    local neonHologramShader
    local blurShader
    local vsx, vsy,vpx,vpy
    local spGetUnitPosition = Spring.GetUnitPosition
    local spIsUnitInView = Spring.IsUnitInView
    local spGetUnitPiecePosDir = Spring.GetUnitPiecePosDir
    local spIsSphereInView = Spring.IsSphereInView
    local screentex = nil
    local afterglowbuffertex = nil
    local UnitUnitDefIDMap = {}
    local rainPercent = 0.0
    local boolRainyArea = false
-------------------------------------------------------------------------------------
-- Cache API functions used by callbacks in this scope.
local mathCeil = math.ceil
local mathFloor = math.floor
local mathMax = math.max
local mathMin = math.min
local spEcho = Spring.Echo
local spGetCameraPosition = Spring.GetCameraPosition
local spGetGameFrameCached = Spring.GetGameFrame
local spGetGameSeconds = Spring.GetGameSeconds
local spGetMyAllyTeamIDCached = Spring.GetMyAllyTeamID
local spGetSpectatingState = Spring.GetSpectatingState
local spGetUnitIsCloaked = Spring.GetUnitIsCloaked
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitLosState = Spring.GetUnitLosState
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetViewGeometry = Spring.GetViewGeometry
local spValidUnitID = Spring.ValidUnitID
local stringByte = string.byte
local stringFormat = string.format
local stringLen = string.len

local function getDayTime()
    local morningOffset = (DAYLENGTH / 2)
    local Frame = (spGetGameFrameCached() + morningOffset) % DAYLENGTH
    local percent = Frame / DAYLENGTH
    local hours = mathFloor((Frame / DAYLENGTH) * 24)
    local minutes = mathCeil((((Frame / DAYLENGTH) * 24) - hours) * 60)
    local seconds = 60 - ((24 * 60 * 60 - (hours * 60 * 60) - (minutes * 60)) % 60)
    return hours, minutes, seconds, percent
end

local function getDetermenisticHash()
  local accumulated = 0
  local mapName = Game.mapName
  local mapNameLength = stringLen(mapName)

  for i=1, mapNameLength do
    accumulated = accumulated + stringByte(mapName,i)
  end

  accumulated = accumulated + Game.mapSizeX
  accumulated = accumulated + Game.mapSizeZ
  return accumulated
end

local function isRainyArea()
    return getDetermenisticHash() % 2 == 0 or boolIsMapNameOverride 
end

local function getDayTime()
    local morningOffset = (DAYLENGTH / 2)
    local Frame = (spGetGameFrameCached() + morningOffset) % DAYLENGTH
    local percent = Frame / DAYLENGTH
    local hours = mathFloor((Frame / DAYLENGTH) * 24)
    local minutes = mathCeil((((Frame / DAYLENGTH) * 24) - hours) * 60)
    local seconds = 60 - ((24 * 60 * 60 - (hours * 60 * 60) - (minutes * 60)) % 60)
    return hours, minutes, seconds, percent
end

local function isRaining()   

    if boolRainyArea == nil then
        boolRainyArea = isRainyArea()        
--        Spring.Echo("Is rainy area:"..tostring(boolRainyArea))
    end

    if boolRainyArea == false then
        return false
    end

    local gameFrames = spGetGameFrameCached()
    local dayNr = gameFrames / DAYLENGTH

    return dayNr % 3 < 1.0 and (hours > 18 or hours < 7)
end

local function CanDoBloom()
  if (not canCTT) then
    spEcho("blur api: your hardware is missing the necessary CopyToTexture feature")
    return false
  end

  if (not canRTT) then
    spEcho("blur api: your hardware is missing the necessary RenderToTexture feature")
    return false
  end

  if (not canShader) then
    spEcho("blur api: your hardware does not support shaders")
    return false
  end

  if (not canFBO) then
    spEcho("blur api: your hardware does not fbo textures")
    return false
  end

  if (not NON_POWER_OF_TWO) then
    spEcho("blur api: your hardware does not non-2^n-textures")
    return false
  end

  return true
end

-------Shader--2ndPass -----------------------------------------------------------
--Glow Reflection etc.
--Execution of the shader
    function gadget:ViewResize() --TODO test/assert
        spEcho("View Resize event")
        vsx, vsy, vpx, vpy = spGetViewGeometry()
        if screentex ~= nil then 
            glDeleteTexture(screentex)
        end
        if afterglowbuffertex ~= nil then
            glDeleteTexture(afterglowbuffertex)
        end

        screentex= glCreateTexture(vsx,vsy, {
            target = target,
            min_filter = GL.LINEAR,
            mag_filter = GL.LINEAR,
            wrap_s   = GL.CLAMP_TO_EDGE,
            wrap_t   = GL.CLAMP_TO_EDGE,
          })

        afterglowbuffertex = glCreateTexture(vsx,vsy,
            {
            fbo = true,
            min_filter = GL.LINEAR, 
            mag_filter = GL.LINEAR,
            wrap_s = GL.CLAMP_TO_EDGE, 
            wrap_t = GL.CLAMP_TO_EDGE,
            })
    end

    local counterNeonUnits = 0
    local neonHoloParts= {}
    local objectiveRadiancePieces = {}
    local objectiveSnapshotPending = true
    local neonSnapshotPending = true

    -- Read-only for LUPS. Resolve the current table even after a late-join snapshot.
    local function getObjectiveRadiancePieces(unitID)
        return objectiveRadiancePieces[unitID]
    end

    local function setObjectiveRadiancePiece(_, unitID, pieceID, visible, mode, preset, born)
        local pieces = objectiveRadiancePieces[unitID]
        if visible == 1 then
            if not pieces then pieces = {}; objectiveRadiancePieces[unitID] = pieces end
            pieces[pieceID] = {piece=pieceID,mode=mode or 'diffuse',preset=preset,born=born or 0}
        elseif pieces then
            pieces[pieceID] = nil
            if not next(pieces) then objectiveRadiancePieces[unitID] = nil end
        end
    end

    local function unsetObjectiveRadianceUnit(_, unitID)
        objectiveRadiancePieces[unitID] = nil
    end

    local function setUnitNeonLuaDraw(callname, unitID, unitDefID)
        Spring.UnitRendering.SetUnitLuaDraw(unitID, false) 
        UnitUnitDefIDMap[unitID] = unitDefID
        if not neonUnitTables[unitID] then counterNeonUnits = counterNeonUnits + 1 end
        neonUnitTables[unitID] = {}
    end
    local function updateUnitNeonLuaDraw(callname, unitID, unitDefID, ...)
        local piecesTable = {...}
        --Spring.Echo("Drawing Unit with Lua Neonshader "..unitID.. " of type"..UnitDefs[unitDefID].name)
        if not neonUnitTables[unitID] then counterNeonUnits = counterNeonUnits + 1 end
        neonUnitTables[unitID] =  piecesTable  
        UnitUnitDefIDMap[unitID] = unitDefID     
    end	

    local function unsetUnitNeonLuaDraw(callname, unitID)
        if neonUnitTables[unitID] then counterNeonUnits = counterNeonUnits - 1 end
        neonUnitTables[unitID] = nil
        UnitUnitDefIDMap[unitID] = nil
    end    

    local function InitializeTextures()
        gadget:ViewResize()
    end

    local str_blurShader_part1 = 
    [[
       #version 150 compatibility      
    
        void main() {
          vec2 texCoord = vec2(gl_TextureMatrix[0] * gl_TexCoord[0]);
        }
    ]]

    local blurShader = 
    [[
      uniform sampler2D tex0;
     
      void main(void)
      {

        vec2 texCoord = vec2(gl_TextureMatrix[0] * gl_TexCoord[0]);

        gl_FragColor = vec4(0.0,0.0,0.0,1.0);
        gl_FragColor.rgb += 1.0/16.0 * texture2D(tex0, texCoord + vec2(-0.0017, -0.0017)).rgb;
        gl_FragColor.rgb += 2.0/16.0 * texture2D(tex0, texCoord + vec2(-0.0017,  0.0)).rgb;
        gl_FragColor.rgb += 1.0/16.0 * texture2D(tex0, texCoord + vec2(-0.0017,  0.0017)).rgb;
        gl_FragColor.rgb += 2.0/16.0 * texture2D(tex0, texCoord + vec2( 0.0,    -0.0017)).rgb;
        gl_FragColor.rgb += 5.0/16.0 * texture2D(tex0, texCoord + vec2( 0.0,     0.0)).rgb;
        gl_FragColor.rgb += 2.0/16.0 * texture2D(tex0, texCoord + vec2( 0.0,     0.0017)).rgb;
        gl_FragColor.rgb += 1.0/16.0 * texture2D(tex0, texCoord + vec2( 0.0017, -0.0017)).rgb;
        gl_FragColor.rgb += 2.0/16.0 * texture2D(tex0, texCoord + vec2( 0.0017,  0.0)).rgb;
        gl_FragColor.rgb += 1.0/16.0 * texture2D(tex0, texCoord + vec2( 0.0017,  0.0017)).rgb;
      }
  ]]

    local function updateRainPercent()
        if isRaining() == true   then--isRaining() then
            rainPercent = mathMin(1.0, rainPercent + 0.0002)
            --Spring.Echo("Rainvalue:".. rainPercent)
        else
            rainPercent = mathMax(0.0, rainPercent - 0.0001)
            --Spring.Echo("Rainvalue:".. rainPercent)
        end
        rainPercent = 1.0

    end

    -- Stationary parade projections must obey their own LOS, not their source
    -- truck's visibility. The same gate feeds both rendering and cascade light.
    local function neonVisible(unitID)
        if not spValidUnitID(unitID) or spGetUnitIsDead(unitID) then return false end
        -- One gate hides commercial ads and their radiance during the parade.
        -- Keep receiving piece updates so restoration uses the live animation.
        if spGetUnitRulesParam(unitID, "city_parade_hide_commercial") == 1 then return false end
        local def = UnitDefs[UnitUnitDefIDMap[unitID]]
        if def and (def.customParams or {}).parade_hologram then
            if spGetUnitIsCloaked(unitID) then return false end
            local _, fullView = spGetSpectatingState()
            local los = spGetUnitLosState(unitID, spGetMyAllyTeamIDCached())
            return fullView or (los and los.los) or false
        end
        return true
    end

    function gadget:GameFrame(frame)
        if neonSnapshotPending and SYNCED.NeonHologramUnits and SYNCED.NeonHologramPieces then
            for id, defID in pairs(SYNCED.NeonHologramUnits) do
                local pieces = {}
                for i, piece in pairs(SYNCED.NeonHologramPieces[id] or {}) do pieces[i] = piece end
                updateUnitNeonLuaDraw(nil,id,defID,unpack(pieces))
            end
            neonSnapshotPending = false
        end
        if objectiveSnapshotPending and SYNCED.ObjectiveRadiancePieces then
            objectiveRadiancePieces = {}
            for unitID, pieces in pairs(SYNCED.ObjectiveRadiancePieces) do
                local copy = {}
                for pieceID, record in pairs(pieces) do
                    copy[pieceID] = {piece=record.piece, mode=record.mode,
                        preset=record.preset, born=record.born}
                end
                objectiveRadiancePieces[unitID] = copy
            end
            objectiveSnapshotPending = false
        end
        if Script.LuaUI('RecieveAllNeonUnitsPieces') then
            local visible = {}
            for id, pieces in pairs(neonUnitTables) do
                if neonVisible(id) then visible[id] = pieces end
            end
            Script.LuaUI.RecieveAllNeonUnitsPieces(visible)
        end
        if Script.LuaUI('ReceiveObjectiveRadiancePieces') then
            Script.LuaUI.ReceiveObjectiveRadiancePieces(objectiveRadiancePieces)
        end
        updateRainPercent()
    end
 
    local blimpProjector, blimpDisplays = nil, {}
    local sandGrains
    if VFS.FileExists("LuaUI/Widgets_Map/Include/dhubai_weather.lua",VFS.MAP) then
        sandGrains=VFS.Include("luarules/gadgets/include/hologram_sand.lua")
    end
    local boolActivated = false
    function gadget:Initialize() 
        GG.GetObjectiveRadiancePieces = getObjectiveRadiancePieces
        if UnitDefNames.advertising_blimp then
            blimpProjector = VFS.Include("luarules/gadgets/include/blimp_projector.lua")
            blimpProjector.Initialize()
        end
		InitializeTextures()
        gadgetHandler:AddSyncAction("setUnitNeonLuaDraw", setUnitNeonLuaDraw)
        gadgetHandler:AddSyncAction("updateUnitNeonLuaDraw", updateUnitNeonLuaDraw)
        gadgetHandler:AddSyncAction("unsetUnitNeonLuaDraw", unsetUnitNeonLuaDraw) --TODO debug
        gadgetHandler:AddSyncAction("setObjectiveRadiancePiece", setObjectiveRadiancePiece)
        gadgetHandler:AddSyncAction("unsetObjectiveRadianceUnit", unsetObjectiveRadianceUnit)
		frameGameStart = spGetGameFrameCached()+1



        neonHologramShader = LuaShader({
            vertex =   neoVertexShaderFirstPass, --defaultVertexShader
            fragment = neoFragmentShaderFirstPass,--defaultFragmentShader
            textures = {
                    [0] = tex1,
                    [1] = tex2,
                    [2] = normaltex,
                    [3] = reflecttex,
                    [4] = screentex,
                    [5] = afterglowbuffertex
                },       
            uniform = {
                time =  spGetGameSeconds(),
                timepercent = 0.5,
                rainPercent= 0
            },     
            uniformInt = {
                tex1 = 0,
                tex2 = 1,
                normaltex = 2,
                reflecttex = 3,
                screentex = 4,
                typeDefID = 5
            },
            uniformFloat = {
              -- viewPortSize and rainPercent are optimized out by the active
              -- hologram shader: do not initialize nonexistent uniforms.
              unitCenterPosition = {0,0,0},
              --vCamPositionWorld = {0,0,0}
            },
        }, "Neon Hologram Shader")

        boolActivated = neonHologramShader:Initialize()
        if not boolActivated then 
                spEcho("NeonShader:: did not compile")
                gadgetHandler:RemoveGadget(self)
                return 
        end

        if not CanDoBloom() then
            gadgetHandler:RemoveGadget(self)
            return 
        end

       spEcho("NeonShader:: did compile")
    end

    local holoDefIDTypeIDMap = {}
    local projectedViewRadius = {}
    holoNameTypeIDMap = {
        ["house_western_hologram_casino"]   =   1,
        ["house_western_hologram_brothel"]  =   2,
        ["house_western_hologram_buisness"] =   3,
        ["house_asian_hologram_buisness"] =     4,
        ["advertising_blimp_hologram"] =        3,
        ["advertising_blimp_pornorama"] =       1,
        ["advertising_blimp_asian_hologram1"] =  2,
        ["advertising_blimp_asian_hologram2"] =  2,

    }

    for i=1,#UnitDefs do
        if UnitDefs[i].name:find("^advertising_blimp_") then
            blimpDisplays[UnitDefs[i].id] = true
        end
        local params = UnitDefs[i].customParams or {}
        local custom = tonumber(params.neon_hologram_type)
        if params.neon_piece_view_radius then
            projectedViewRadius[UnitDefs[i].id] = tonumber(params.neon_piece_view_radius)
        end
        if custom then holoNameTypeIDMap[UnitDefs[i].name] = custom end
        if holoNameTypeIDMap[UnitDefs[i].name] ~= nil then
            holoDefIDTypeIDMap[UnitDefs[i].id] = holoNameTypeIDMap[UnitDefs[i].name] 
            --Spring.Echo("gfx_neonHolograms.lua: Defined hologram types for "..UnitDefs[i].name.." as ".. holoNameTypeIDMap[UnitDefs[i].name] )
        end
    end       

    -- A projected panel can be in shot with its carrier outside the view.
    -- GetUnitPiecePosDir returns a vertex, so bound the full panel diagonal.
    local function projectionInView(id, pieces)
        local radius = projectedViewRadius[UnitUnitDefIDMap[id]]
        if not radius or not pieces[1] then return false end
        local x, y, z = spGetUnitPiecePosDir(id, pieces[1])
        return x and spIsSphereInView(x, y, z, radius)
    end

    local function RenderAllNeonUnitsDrawWorld()

        if counterNeonUnits == 0 or not boolActivated then
            return
        end 

        glDepthTest(true)
        glDepthMask(false)
        glCulling(GL_BACK)

        neonHologramShader:ActivateWith(
            function()  
                glTexture(2, "$normal") 
                glTexture(3, "$reflection") 
                -- The active shader does not sample the framebuffer.

               -- neonHologramShader:SetUniformMatrix("viewInvMat", "viewinverse")
               --neonHologramShader:SetUniformFloatArray("vCamPositionWorld", {cx,cy,cz} )
                -- No viewport/rain uniform writes: their corresponding shader
                -- expressions are currently unused (GLSL removes the uniforms).
                local cx,cy,cz  = spGetCameraPosition()
                local timeSeconds = spGetGameSeconds()
                local _,_,_, timepercent = getDayTime()
 

                glBlending(GL_SRC_ALPHA, GL_ONE)
                --variables

                for unitID, neonHoloParts in pairs(neonUnitTables) do
                    if neonVisible(unitID) and (spIsUnitInView(unitID) or projectionInView(unitID, neonHoloParts)) then
                        local x,y,z = spGetUnitPosition(unitID)
                        local unitDefID = UnitUnitDefIDMap[unitID]
                        if blimpDisplays[unitDefID] and blimpProjector and x then
                            local distanceSq = (cx-x)^2 + (cy-y)^2 + (cz-z)^2
                            blimpProjector.Queue(unitID, unitDefID, neonHoloParts, distanceSq)
                        end
                        local timePercentOffset = (timepercent + (unitID/DAYLENGTH))%1.0
                        --local distToCam = math.sqrt((cx-x)^2 * (cy -y)^2 + (cz-z)^2)
                        --if distToCam < 3000 then
                            glTexture(0, stringFormat("%%%d:0", unitDefID))
                            glTexture(1, stringFormat("%%%d:1", unitDefID))
                            neonHologramShader:SetUniformInt("typeDefID",  holoDefIDTypeIDMap[unitDefID])                        
                            neonHologramShader:SetUniformFloat("unitCenterPosition", x, y, z)                       
                            neonHologramShader:SetUniformFloat("timepercent",  timePercentOffset)
                            neonHologramShader:SetUniformFloat("time", timeSeconds + unitID)
                    
                            glCulling(GL_FRONT)
                            for  _, pieceID in ipairs(neonHoloParts)do

                              glPushPopMatrix( function()
                                    glUnitMultMatrix(unitID)
                                    glUnitPieceMultMatrix(unitID, pieceID)
                                    glUnitPiece(unitID, pieceID)
                                end)
                            end
                               
                            glCulling(GL_BACK)
                            for _,pieceID in ipairs(neonHoloParts)do
                              glPushPopMatrix( function()
                                    glUnitMultMatrix(unitID)
                                    glUnitPieceMultMatrix(unitID, pieceID)
                                    glUnitPiece(unitID, pieceID)
                                end)
                            end
                        --[[else --do a traditional unshaded transparent draw for units in the distance
                            glDepthMask(false)
                                glBlending(GL_SRC_ALPHA, GL_ONE)
                                glUnitRaw(unitID, true)
                                glBlending(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)
                           glDepthMask(true)
                        end]]
                    end
                end  


                glBlending(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)    
                --Cleanup
                glTexture(0, false)
                glTexture(1, false)
                glTexture(2, false)
                glTexture(3, false)        
                glTexture(4, false)        
                glDepthTest(false)
            end         
        )
    end

    --TODO: Draw Texture Rectangle for glowy shine around the drawn pieces + afterglowbuffertex
    --Shader does not apply to it



    --function gadget:DrawWorld(deferredPass, drawReflection, drawRefraction)
    function gadget:DrawWorld()
        RenderAllNeonUnitsDrawWorld()
        if blimpProjector then blimpProjector.Draw() end
        if boolActivated and sandGrains and Script.LuaUI('GetHologramSandstormStrength') then
            sandGrains.Draw(Script.LuaUI.GetHologramSandstormStrength(),neonUnitTables,neonVisible)
        end
    end

    function gadget:Shutdown()
        if blimpProjector then blimpProjector.Shutdown() end
        GG.GetObjectiveRadiancePieces = nil
        spEcho("NeonShader:: shutting down gadget")
        boolActivated = false
        if neonHologramShader then
            neonHologramShader:Finalize()
            neonHologramShader = nil
        end
        -- DeleteTexture also releases the texture's FBO and depth attachment.
        if screentex then glDeleteTexture(screentex); screentex = nil end
        if afterglowbuffertex then glDeleteTexture(afterglowbuffertex); afterglowbuffertex = nil end

        gadgetHandler:RemoveSyncAction("setUnitNeonLuaDraw")
        gadgetHandler:RemoveSyncAction("updateUnitNeonLuaDraw")
        gadgetHandler:RemoveSyncAction("unsetUnitNeonLuaDraw")
        gadgetHandler:RemoveSyncAction("setObjectiveRadiancePiece")
        gadgetHandler:RemoveSyncAction("unsetObjectiveRadianceUnit")
    end
end
