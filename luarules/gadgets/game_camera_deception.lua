function gadget:GetInfo()
    return {
        name = "Camera Deception",
        desc = "Proximity-based false camera contacts, countered by ECM and temporary physical presence",
        author = "MOSAIC",
        layer = 0,
        enabled = true,
    }
end

local config = VFS.Include("scripts/lib_camera_deception.lua")
local cameraProfiles = {
    [UnitDefNames.spycam.id] = {range = UnitDefs[UnitDefNames.spycam.id].losRadius},
}
local sourceDefID = UnitDefNames.icon_cameradeception.id
local ecmDefID = UnitDefNames.icon_emc.id
local teamParam = "camera_deception_team"
local suppressedParam = "camera_deception_suppressed"
-- Cache API functions used by callbacks in this scope.
local spGetUnitPieceMap = Spring.GetUnitPieceMap

local function cameraProfile(id, defID)
    local profile = cameraProfiles[defID]
    if profile and not profile.eye then
        local pieces = spGetUnitPieceMap(id)
        profile.eye = pieces and pieces.Eye
    end
    return profile
end

if gadgetHandler:IsSyncedCode() then
    local sources, cameras, affected = {}, {}, {}
    local allied = {allied = true}
    local gaiaTeam = Spring.GetGaiaTeamID()
    local physicalTypes = {}
    for defID, def in pairs(UnitDefs) do
        local cp, categories = def.customParams or {}, def.modCategories or {}
        if cp.baseclass ~= "Abstract" and not categories.abstract and not categories.notarget then
            physicalTypes[defID] = true
        end
    end

    -- Cache API functions used by callbacks in this scope.
    local mathMax = math.max
    local spAreTeamsAllied = Spring.AreTeamsAllied
    local spGetAllUnits = Spring.GetAllUnits
    local spGetUnitDefID = Spring.GetUnitDefID
    local spGetUnitIsStunned = Spring.GetUnitIsStunned
    local spGetUnitPosition = Spring.GetUnitPosition
    local spGetUnitRulesParam = Spring.GetUnitRulesParam
    local spGetUnitTeam = Spring.GetUnitTeam
    local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
    local spSetUnitRulesParam = Spring.SetUnitRulesParam

    local function operational(id)
        local stunned, _, inBuild = spGetUnitIsStunned(id)
        return not stunned and not inBuild
    end

    local function setFeed(id, team, suppressed)
        local old = affected[id]
        if not old or old.team ~= team then
            spSetUnitRulesParam(id, teamParam, team, allied)
        end
        if not old or old.suppressed ~= suppressed then
            spSetUnitRulesParam(id, suppressedParam, suppressed and 1 or 0, allied)
        end
        if old then
            old.team, old.suppressed = team, suppressed
        else
            affected[id] = {team = team, suppressed = suppressed}
        end
    end

    local function clearFeed(id)
        if not affected[id] then return end
        affected[id] = nil
        spSetUnitRulesParam(id, teamParam, -1, allied)
        spSetUnitRulesParam(id, suppressedParam, 0, allied)
    end

    function gadget:UnitCreated(id, defID)
        if defID == sourceDefID then sources[id] = true end
        local profile = cameraProfile(id, defID)
        if profile then
            cameras[id] = profile
            SendToUnsynced("camera_deception_add", id)
        end
    end

    function gadget:UnitDestroyed(id)
        sources[id], affected[id] = nil, nil
        if cameras[id] then
            cameras[id] = nil
            SendToUnsynced("camera_deception_remove", id)
        end
        -- The next bounded update removes feeds with no nearby carrier.
    end

    function gadget:Initialize()
        for _, id in ipairs(spGetAllUnits()) do
            self:UnitCreated(id, spGetUnitDefID(id))
            if cameras[id] then
                local team = spGetUnitRulesParam(id, teamParam)
                if team and team >= 0 then
                    affected[id] = {team = team,
                        suppressed = spGetUnitRulesParam(id, suppressedParam) == 1}
                end
            end
        end
    end

    function gadget:GameFrame(frame)
        if frame % config.updateFrames ~= 0 then return end
        local candidates = {}
        -- Engine spatial index, bounded radius; never scan every unit per source.
        for sourceID in pairs(sources) do
            if operational(sourceID) then
                local x, _, z = spGetUnitPosition(sourceID)
                local team = spGetUnitTeam(sourceID)
                for _, id in ipairs(spGetUnitsInCylinder(x, z, config.broadcastRange)) do
                    if cameras[id] and operational(id)
                        and not spAreTeamsAllied(team, spGetUnitTeam(id)) then
                        -- Stable winner when multiple carriers reach a camera together.
                        if not candidates[id] or sourceID < candidates[id].source then
                            candidates[id] = {source = sourceID, team = team}
                        end
                    end
                end
            end
        end
        -- Rebuild coverage from live carriers. Departed, destroyed, captured or
        -- disabled sources cannot leave active feeds behind. Uncovered cameras
        -- need no further spatial queries.
        for id in pairs(affected) do
            if not candidates[id] then clearFeed(id) end
        end
        for id, candidate in pairs(candidates) do
            local team = candidate.team
            local x, y, z = spGetUnitPosition(id)
            local range = cameras[id].range
            local fx, fz = config.Direction(id, cameras[id].eye)
            local cleanse, suppressed = false, false
            -- One local query covers both ECM and physical verification.
            local nearby = spGetUnitsInCylinder(x, z, mathMax(range, config.countermeasureRange))
            for _, otherID in ipairs(nearby) do
                if otherID ~= id then
                    local otherTeam = spGetUnitTeam(otherID)
                    if otherTeam ~= gaiaTeam and not spAreTeamsAllied(team, otherTeam) then
                        local defID = spGetUnitDefID(otherID)
                        local ox, oy, oz = spGetUnitPosition(otherID)
                        local dx, dz = ox - x, oz - z
                        if defID == ecmDefID and operational(otherID)
                            and dx * dx + dz * dz <= config.countermeasureRange^2 then
                            cleanse = true
                            break
                        end
                        if physicalTypes[defID] and config.InCone(dx, dz, fx, fz, range, oy - y) then
                            suppressed = true
                        end
                    end
                end
            end
            if cleanse then clearFeed(id)
            else setFeed(id, team, suppressed) end
        end
    end
else
    local cameras, active = {}, {}
    local contactDefID = UnitDefNames.ground_walker_mg.id
    -- Cache API functions used by callbacks in this scope.
    local glColor = gl and gl.Color
    local glDepthTest = gl and gl.DepthTest
    local glPopMatrix = gl and gl.PopMatrix
    local glPushMatrix = gl and gl.PushMatrix
    local glRotate = gl and gl.Rotate
    local glTranslate = gl and gl.Translate
    local glUnitShape = gl and gl.UnitShape
    local mathAtan2 = math.atan2
    local mathDeg = math.deg
    local spAreTeamsAlliedCached = Spring.AreTeamsAllied
    local spGetAllUnitsCached = Spring.GetAllUnits
    local spGetFrameTimeOffset = Spring.GetFrameTimeOffset
    local spGetGameFrame = Spring.GetGameFrame
    local spGetGroundHeight = Spring.GetGroundHeight
    local spGetMyTeamID = Spring.GetMyTeamID
    local spGetSpectatingState = Spring.GetSpectatingState
    local spGetUnitDefIDCached = Spring.GetUnitDefID
    local spGetUnitPositionCached = Spring.GetUnitPosition
    local spGetUnitRulesParamCached = Spring.GetUnitRulesParam
    local spGetUnitTeamCached = Spring.GetUnitTeam
    local spIsPosInLos = Spring.IsPosInLos
    local spIsSphereInView = Spring.IsSphereInView

    local function addCamera(_, id)
        cameras[id] = cameraProfile(id, spGetUnitDefIDCached(id))
    end
    local function removeCamera(_, id) cameras[id], active[id] = nil, nil end

    function gadget:Initialize()
        gadgetHandler:AddSyncAction("camera_deception_add", addCamera)
        gadgetHandler:AddSyncAction("camera_deception_remove", removeCamera)
        for _, id in ipairs(spGetAllUnitsCached()) do
            addCamera(nil, id)
        end
    end

    function gadget:Shutdown()
        gadgetHandler:RemoveSyncAction("camera_deception_add")
        gadgetHandler:RemoveSyncAction("camera_deception_remove")
    end

    function gadget:GameFrame(frame)
        if frame % config.updateFrames ~= 0 then return end
        for id in pairs(cameras) do
            local team = spGetUnitRulesParamCached(id, teamParam)
            if team and team >= 0 and spGetUnitRulesParamCached(id, suppressedParam) == 0 then
                active[id] = team
            else active[id] = nil end
        end
    end

    function gadget:DrawWorld()
        local frame = spGetGameFrame() + spGetFrameTimeOffset()
        local _, fullView = spGetSpectatingState()
        local myTeam = spGetMyTeamID()
        glDepthTest(true)
        glColor(1, 1, 1, 1)
        for id, team in pairs(active) do
            local cameraTeam = spGetUnitTeamCached(id)
            -- Recheck ownership live: cached contacts must not leak after a team switch.
            if cameraTeam and (fullView or spAreTeamsAlliedCached(myTeam, cameraTeam))
                and not spAreTeamsAlliedCached(team, cameraTeam)
                and spGetUnitRulesParamCached(id, teamParam) == team
                and spGetUnitRulesParamCached(id, suppressedParam) == 0 then
                local x, y, z = spGetUnitPositionCached(id)
                local range = cameras[id].range
                if x and spIsSphereInView(x, y, z, range) then
                    local fx, fz = config.Direction(id, cameras[id].eye)
                    for index = 1, config.contactCount do
                        local dx, dz = config.Contact(id, index, frame, range, fx, fz)
                        local px, pz = x + dx, z + dz
                        if px >= 0 and pz >= 0 and px <= Game.mapSizeX and pz <= Game.mapSizeZ then
                            local py = spGetGroundHeight(px, pz)
                            if spIsPosInLos(px, py, pz) then
                                glPushMatrix()
                                glTranslate(px, py, pz)
                                glRotate(mathDeg(mathAtan2(fx, fz)), 0, 1, 0)
                                glUnitShape(contactDefID, team, false, false, false)
                                glPopMatrix()
                            end
                        end
                    end
                end
            end
        end
        glDepthTest(false)
    end
end
