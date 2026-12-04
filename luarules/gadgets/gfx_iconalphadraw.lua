function gadget:GetInfo()
    return {
        name = "Transparent Icon Rendering",
        desc = "Transparent unit-based icons for Spring 105 and Recoil",
        author = "Picasso",
        date = "3rd of May 2010",
        license = "GPL3",
        layer = math.huge,
        version = 3,
        enabled = true
    }
end

if gadgetHandler:IsSyncedCode() then
    VFS.Include("scripts/lib_mosaic.lua")

    local transparentTypeTable = getIconTypes(UnitDefs)

    function gadget:UnitCreated(unitID, unitDefID)
        if transparentTypeTable[unitDefID] then
            SendToUnsynced("setIconLuaDraw", unitID, unitDefID)
        end
    end

    function gadget:UnitDestroyed(unitID, unitDefID)
        if transparentTypeTable[unitDefID] then
            SendToUnsynced("unsetIconLuaDraw", unitID, unitDefID)
        end
    end

    -- Cache API functions used by callbacks in this scope.
    local spGetAllUnits = Spring.GetAllUnits
    local spGetUnitDefID = Spring.GetUnitDefID

    function gadget:Initialize()
        -- Re-register units when LuaRules is reloaded in a running match.
        for _, unitID in ipairs(spGetAllUnits()) do
            self:UnitCreated(unitID, spGetUnitDefID(unitID))
        end
    end

else
    local iconUnits = {}
    local iconShader
    local uniforms = {}
    local emcDefID = UnitDefNames.icon_emc.id

    ---------------------------------------------------------------------------
    -- Engine selection
    --
    -- Spring 105.0 and earlier:
    --     Preserve the original DrawUnit interception.
    --
    -- Recoil 105.1 and later:
    --     Hide the engine-rendered model and explicitly redraw it during
    --     DrawWorld with explicitly bound model textures and additive blending.
    ---------------------------------------------------------------------------

    local engineVersionString = Engine.version or "0"
    local engineMajorMinor =
        tonumber(engineVersionString:match("^(%d+%.?%d*)")) or 0

    local useLegacyDrawUnit = engineMajorMinor <= 105.0

    ---------------------------------------------------------------------------
    -- Cached API functions
    ---------------------------------------------------------------------------

    local spValidUnitID = Spring.ValidUnitID
    local spSetUnitNoDraw = Spring.SetUnitNoDraw
    local spSetUnitLuaDraw = Spring.UnitRendering.SetUnitLuaDraw
    local spSetUnitAlwaysUpdateMatrix = Spring.SetUnitAlwaysUpdateMatrix

    local glUnitRaw = gl.UnitRaw
    local glBlending = gl.Blending
    local glDepthMask = gl.DepthMask

    local GL_SRC_ALPHA = GL.SRC_ALPHA
    local GL_ONE = GL.ONE
    local GL_ONE_MINUS_SRC_ALPHA = GL.ONE_MINUS_SRC_ALPHA

    ---------------------------------------------------------------------------
    -- Icon registration
    ---------------------------------------------------------------------------

    local function setIconLuaDraw(_, unitID, unitDefID)
        iconUnits[unitID] = unitDefID

        -- Keep the engine model visible if shader compilation failed.
        if not useLegacyDrawUnit and not iconShader then return end

        if useLegacyDrawUnit then
            -- Original Spring 105 rendering path.
            spSetUnitLuaDraw(unitID, true)
        else
            -- Recoil path.
            --
            -- SetUnitNoDraw prevents the normal opaque unit render.
            -- AlwaysUpdateMatrix is required because otherwise a noDraw unit's
            -- render matrix can remain at identity, placing gl.Unit at 0/0.
            spSetUnitLuaDraw(unitID, false)
            spSetUnitAlwaysUpdateMatrix(unitID, true)
            spSetUnitNoDraw(unitID, true)
        end
    end

    local function unsetIconLuaDraw(_, unitID)
        iconUnits[unitID] = nil

        if spValidUnitID(unitID) then
            spSetUnitLuaDraw(unitID, false)

            if not useLegacyDrawUnit then
                spSetUnitNoDraw(unitID, false)
                spSetUnitAlwaysUpdateMatrix(unitID, false)
            end
        end
    end

    -- Cache API functions used by callbacks in this scope.
    local glCreateShader = gl and gl.CreateShader
    local glCulling = gl and gl.Culling
    local glDeleteShader = gl and gl.DeleteShader
    local glDepthTest = gl and gl.DepthTest
    local glGetShaderLog = gl and gl.GetShaderLog
    local glGetUniformLocation = gl and gl.GetUniformLocation
    local glPopAttrib = gl and gl.PopAttrib
    local glPushAttrib = gl and gl.PushAttrib
    local glTexture = gl and gl.Texture
    local glUniform = gl and gl.Uniform
    local glUnitMultMatrix = gl and gl.UnitMultMatrix
    local glUseShader = gl and gl.UseShader
    local spEcho = Spring.Echo
    local spGetAllUnitsCached = Spring.GetAllUnits
    local spGetCameraPosition = Spring.GetCameraPosition
    local spGetGameSeconds = Spring.GetGameSeconds
    local spGetMyAllyTeamID = Spring.GetMyAllyTeamID
    local spGetSpectatingState = Spring.GetSpectatingState
    local spGetUnitDefIDCached = Spring.GetUnitDefID
    local spGetUnitIsCloaked = Spring.GetUnitIsCloaked
    local spGetUnitLosState = Spring.GetUnitLosState
    local spGetUnitRulesParam = Spring.GetUnitRulesParam
    local spGetUnitTeam = Spring.GetUnitTeam
    local spIsUnitInView = Spring.IsUnitInView
    local stringFormat = string.format
    local tableSort = table.sort

    function gadget:Initialize()
        if not useLegacyDrawUnit then
            iconShader = glCreateShader({
                vertex = VFS.LoadFile("luarules/gadgets/shaders/iconAlpha.vert"),
                fragment = VFS.LoadFile("luarules/gadgets/shaders/iconAlpha.frag"),
                uniformInt = { diffuseTex = 0, shadingTex = 1 },
            })
            if iconShader then
                for _, name in ipairs({"teamColor", "opacity", "time", "glitch", "seed"}) do
                    uniforms[name] = glGetUniformLocation(iconShader, name)
                end
            else
                spEcho("[Transparent Icon Rendering] Shader failed; using engine models:",
                    glGetShaderLog() or "no shader log")
            end
        end

        gadgetHandler:AddSyncAction(
            "setIconLuaDraw",
            setIconLuaDraw
        )

        gadgetHandler:AddSyncAction(
            "unsetIconLuaDraw",
            unsetIconLuaDraw
        )

        -- Also recover units whose creation messages predate this gadget.
        VFS.Include("scripts/lib_mosaic.lua")
        local iconTypes = getIconTypes(UnitDefs)
        for _, unitID in ipairs(spGetAllUnitsCached()) do
            local unitDefID = spGetUnitDefIDCached(unitID)
            if iconTypes[unitDefID] then
                setIconLuaDraw(nil, unitID, unitDefID)
            end
        end

        spEcho(
            "[Transparent Icon Rendering] Engine:",
            engineVersionString,
            useLegacyDrawUnit and "legacy DrawUnit path"
                or "Recoil DrawWorld path"
        )
    end

    ---------------------------------------------------------------------------
    -- Spring 105.0 and earlier
    ---------------------------------------------------------------------------

    function gadget:DrawUnit(unitID, drawMode)
        if not useLegacyDrawUnit then
            return
        end

        if not iconUnits[unitID] then
            return
        end
        if spGetUnitRulesParam(unitID, 'raid_interior_hidden') == 1 then return true end

        glDepthMask(false)
        glBlending(GL_SRC_ALPHA, GL_ONE)

        -- DrawUnit already provides the unit transformation, hence UnitRaw.
        glUnitRaw(unitID, true)

        glBlending(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)
        glDepthMask(true)

        -- Suppress the normal engine rendering of this unit.
        return true
    end

    ---------------------------------------------------------------------------
    -- Recoil 105.1 and later
    ---------------------------------------------------------------------------

    -- Older Recoil builds do not expose GetUnitDrawPosition.
    -- GetUnitPosition supplies the world-space root position in that case.
    local spGetUnitDrawPosition = Spring.GetUnitDrawPosition or Spring.GetUnitPosition

    local glPushMatrix = gl.PushMatrix
    local glPopMatrix = gl.PopMatrix
    local glTranslate = gl.Translate
    function gadget:DrawWorld()
        if useLegacyDrawUnit or not iconShader then
            return
        end

        -- noDraw models still need explicit LOS and cloak filtering.
        local _, fullView = spGetSpectatingState()
        local allyTeamID = spGetMyAllyTeamID()
        local cx, cy, cz = spGetCameraPosition()
        local visible = {}
        for unitID, unitDefID in pairs(iconUnits) do
            if not spValidUnitID(unitID) then
                iconUnits[unitID] = nil
            elseif spIsUnitInView(unitID) and not spGetUnitIsCloaked(unitID)
                and spGetUnitRulesParam(unitID, 'raid_interior_hidden') ~= 1 then
                local los = spGetUnitLosState(unitID, allyTeamID)
                if fullView or (los and los.los) then
                    local x, y, z = spGetUnitDrawPosition(unitID)
                    if x then
                        visible[#visible + 1] = {
                            id = unitID, def = unitDefID, x = x, y = y, z = z,
                            distance = (x-cx)^2 + (y-cy)^2 + (z-cz)^2,
                        }
                    end
                end
            end
        end
        if #visible == 0 then return end
        tableSort(visible, function(a, b)
            if a.distance == b.distance then return a.id < b.id end
            return a.distance > b.distance
        end)

        glPushAttrib(GL.ALL_ATTRIB_BITS)
        glDepthTest(true)
        glDepthMask(false)
        glCulling(false)
        glBlending(GL_SRC_ALPHA, GL_ONE)
        glUseShader(iconShader)
        glUniform(uniforms.opacity, 0.25) -- restrained additive emission
        glUniform(uniforms.time, spGetGameSeconds())

        for _, unit in ipairs(visible) do
            local r, g, b = Spring.GetTeamColor(spGetUnitTeam(unit.id))
            glUniform(uniforms.teamColor, r, g, b)
            glUniform(uniforms.glitch, unit.def == emcDefID and 1 or 0)
            glUniform(uniforms.seed, unit.id)
            glTexture(0, stringFormat("%%%d:0", unit.def))
            glTexture(1, stringFormat("%%%d:1", unit.def))

            glPushMatrix()
            if unit.def == emcDefID then
                -- Include MoveCtrl yaw so the deliberate turn is visible.
                -- AlwaysUpdateMatrix is enabled when this unit is registered.
                glUnitMultMatrix(unit.id)
            else
                glTranslate(unit.x, unit.y, unit.z)
            end
            -- UnitRaw supplies the animated local-piece transforms only.
            glUnitRaw(unit.id, true)
            glPopMatrix()
        end

        glTexture(1, false)
        glTexture(0, false)
        glUseShader(0)
        glPopAttrib()
    end

    ---------------------------------------------------------------------------
    -- Cleanup
    ---------------------------------------------------------------------------

    function gadget:Shutdown()
        gadgetHandler:RemoveSyncAction("setIconLuaDraw")
        gadgetHandler:RemoveSyncAction("unsetIconLuaDraw")

        for unitID in pairs(iconUnits) do
            if spValidUnitID(unitID) then
                spSetUnitLuaDraw(unitID, false)

                if not useLegacyDrawUnit then
                    spSetUnitNoDraw(unitID, false)
                    spSetUnitAlwaysUpdateMatrix(unitID, false)
                end
            end
        end
        if iconShader then glDeleteShader(iconShader) end
    end
end
