function gadget:GetInfo()
    return {
        name = "Slowmotion gadget",
        desc = "Coordinates temporal dilation for Hiveminds and AI-Cores",
        author = "PicassoCT",
        date = "September 2026",
        license = "GNU GPL, v2 or later",
        layer = 0,
        version = 2,
        enabled = true
    }
end

if gadgetHandler:IsSyncedCode() then
    local TARGET_SLOWMO_SPEED = 0.40
    local DRAIN_INTERVAL_FRAMES = 3
    local DRAIN_MS = 100

    local slowMoActive = false
    local activeTeams = {}
    local activeTeamSignature = ""
    local reportedWantedSpeed = 1.0
    local reportedActualSpeed = 1.0
    local savedGameSpeed = 1.0
    local visualSources, visualTeams = {}, {}

    -- Persistent, visibility-scoped state lets LuaUI reload during dilation.
    -- Only transitions cross the sync boundary; all animation stays client-side.
    -- Cache API functions used by callbacks in this scope.
    local mathMax = math.max
    local spPlaySoundFile = Spring.PlaySoundFile
    local spSendCommands = Spring.SendCommands
    local spSetGameRulesParam = Spring.SetGameRulesParam
    local spSetTeamRulesParam = Spring.SetTeamRulesParam
    local spSetUnitRulesParam = Spring.SetUnitRulesParam
    local spValidUnitID = Spring.ValidUnitID
    local stringMatch = string.match
    local tableConcat = table.concat
    local tableSort = table.sort

    local function publishVisualState(teams, sources)
        for id in pairs(visualSources) do
            if not sources[id] and spValidUnitID(id) then
                spSetUnitRulesParam(id, "slowMoSourceActive", 0, {inlos = true})
            end
        end
        for id in pairs(sources) do
            if not visualSources[id] and spValidUnitID(id) then
                spSetUnitRulesParam(id, "slowMoSourceActive", 1, {inlos = true})
            end
        end
        for team in pairs(visualTeams) do
            if not teams[team] then
                spSetTeamRulesParam(team, "slowMoPrivileged", 0, {allied = true})
            end
        end
        for team in pairs(teams) do
            if not visualTeams[team] then
                spSetTeamRulesParam(team, "slowMoPrivileged", 1, {allied = true})
            end
        end
        visualSources, visualTeams = sources, teams
    end

    local function isTemporalNodeData(data)
        return type(data) == "table"
            and data.rewindMilliSeconds ~= nil
            and data.boolActive ~= nil
    end

    local function getSelectedNode(uTab, requireActive)
        local selectedUnit
        local selectedData

        for unitID, data in pairs(uTab or {}) do
            if isTemporalNodeData(data)
                and (data.rewindMilliSeconds or 0) > 0
                and ((not requireActive) or data.boolActive == true)
            then
                if selectedUnit == nil or unitID < selectedUnit then
                    selectedUnit = unitID
                    selectedData = data
                end
            end
        end

        return selectedUnit, selectedData
    end

    local function anySlowMoRequested()
        if not GG.HiveMind then
            return false
        end

        for _, uTab in pairs(GG.HiveMind) do
            local _, data = getSelectedNode(uTab, true)
            if data then
                return true
            end
        end

        return false
    end

    local function activateChargedTeams()
        if not GG.HiveMind then
            GG.HiveMind = {}
            return
        end

        for _, uTab in pairs(GG.HiveMind) do
            if type(uTab) == "table" then
                local selectedUnit, selectedData = getSelectedNode(uTab, true)
                if not selectedData then
                    selectedUnit, selectedData = getSelectedNode(uTab, false)
                end

                for unitID, data in pairs(uTab) do
                    if isTemporalNodeData(data) then
                        data.boolActive = selectedData ~= nil and unitID == selectedUnit
                    end
                end
            end
        end
    end

    local function rebuildActiveTeams()
        local teams = {}
        local keys = {}
        local sources = {}

        if GG.HiveMind then
            for teamID, uTab in pairs(GG.HiveMind) do
                local id, data = getSelectedNode(uTab, true)
                if data then
                    teams[teamID] = true
                    sources[id] = true
                    keys[#keys + 1] = tostring(teamID)
                end
            end
        end

        tableSort(keys)
        return teams, tableConcat(keys, ","), sources
    end

    -- SendToUnsynced only accepts primitive values. Keep the wire format
    -- deliberately tiny: activeTeams is a set of numeric team IDs, encoded as
    -- "0|2|5". This mirrors the lightweight table transport used by the
    -- hologram/dynamic-lighting code without sending a Lua table across the
    -- synced -> unsynced boundary.
    local function serializeActiveTeams(teams)
        local teamIDs = {}

        for teamID, isActive in pairs(teams or {}) do
            if isActive then
                teamIDs[#teamIDs + 1] = tonumber(teamID) or teamID
            end
        end

        tableSort(teamIDs, function(a, b)
            return tonumber(a) < tonumber(b)
        end)

        for i = 1, #teamIDs do
            teamIDs[i] = tostring(teamIDs[i])
        end

        return tableConcat(teamIDs, "|")
    end

    local function sendSlowMoState()
        SendToUnsynced(
            "setSlowMoState",
            slowMoActive,
            serializeActiveTeams(activeTeams),
            TARGET_SLOWMO_SPEED
        )
    end

    local function enterSlowMo()
        activateChargedTeams()
        local sources
        activeTeams, activeTeamSignature, sources = rebuildActiveTeams()
        publishVisualState(activeTeams, sources)

        if next(activeTeams) == nil then
            return
        end

        savedGameSpeed = tonumber(reportedWantedSpeed) or 1.0
        if savedGameSpeed <= 0 then
            savedGameSpeed = 1.0
        end

        slowMoActive = true
        GG.GameSpeed = reportedActualSpeed
        spSetGameRulesParam("slowMoActive", 1)
        spSetGameRulesParam("slowMoTargetSpeed", TARGET_SLOWMO_SPEED)

        spSendCommands("setSpeed " .. TARGET_SLOWMO_SPEED)
        spPlaySoundFile("sounds/HiveMind/StartLoop.ogg", 1.0)
        sendSlowMoState()
    end

    local function stopAllTemporalNodes()
        if not GG.HiveMind then
            return
        end

        for _, uTab in pairs(GG.HiveMind) do
            if type(uTab) == "table" then
                for _, data in pairs(uTab) do
                    if isTemporalNodeData(data) then
                        data.boolActive = false
                    end
                end
            end
        end
    end

    local function leaveSlowMo()
        slowMoActive = false
        activeTeams = {}
        activeTeamSignature = ""
        publishVisualState({}, {})

        stopAllTemporalNodes()

        spSetGameRulesParam("slowMoActive", 0)
        spSetGameRulesParam("slowMoTargetSpeed", TARGET_SLOWMO_SPEED)
        spSendCommands("setSpeed " .. savedGameSpeed)
        spPlaySoundFile("sounds/HiveMind/EndLoop.ogg", 1.0)
        sendSlowMoState()
    end

    local function drainTemporalCharge()
        if not GG.HiveMind then
            return
        end

        for _, uTab in pairs(GG.HiveMind) do
            local selectedUnit, data = getSelectedNode(uTab, true)
            if selectedUnit and data then
                data.rewindMilliSeconds = mathMax(
                    0,
                    (data.rewindMilliSeconds or 0) - DRAIN_MS
                )

                if data.rewindMilliSeconds <= 0 then
                    data.boolActive = false
                end
            end
        end
    end

    function gadget:Initialize()
        if not GG.HiveMind then
            GG.HiveMind = {}
        end

        -- Clear stale visual flags when LuaRules is reloaded on existing nodes.
        for team, nodes in pairs(GG.HiveMind) do
            if type(nodes) == "table" then
                visualTeams[team] = true
                for id, data in pairs(nodes) do
                    if isTemporalNodeData(data) then visualSources[id] = true end
                end
            end
        end
        publishVisualState({}, {})
        GG.GameSpeed = 1.0
        spSetGameRulesParam("slowMoActive", 0)
        spSetGameRulesParam("slowMoTargetSpeed", TARGET_SLOWMO_SPEED)
        sendSlowMoState()
    end

    function gadget:GameFrame(frame)
        if not slowMoActive then
            if anySlowMoRequested() then
                enterSlowMo()
            end
            return
        end

        if frame % DRAIN_INTERVAL_FRAMES == 0 then
            drainTemporalCharge()
        end

        local newActiveTeams, newSignature, sources = rebuildActiveTeams()
        publishVisualState(newActiveTeams, sources)
        activeTeams = newActiveTeams

        if next(activeTeams) == nil then
            leaveSlowMo()
            return
        end

        if newSignature ~= activeTeamSignature then
            activeTeamSignature = newSignature
            sendSlowMoState()
        end
    end

    function gadget:AllowCommand(
        unitID,
        unitDefID,
        unitTeam,
        cmdID,
        cmdParams,
        cmdOptions,
        cmdTag,
        arg8,
        arg9,
        arg10
    )
        if not slowMoActive or activeTeams[unitTeam] then
            return true
        end

        -- Recoil has had both AllowCommand signatures in circulation:
        -- (..., cmdTag, synced, fromLua)
        -- (..., cmdTag, playerID, fromSynced, fromLua)
        local fromSynced
        local fromLua

        if arg10 ~= nil then
            fromSynced = arg9
            fromLua = arg10
        else
            fromSynced = arg8
            fromLua = arg9
        end

        -- Internal Lua/synced orders keep running. Player-issued orders from
        -- teams outside the temporal field are rejected while time is dilated.
        if fromLua == true or fromSynced == true then
            return true
        end

        return false
    end

    function gadget:RecvLuaMsg(msg, playerID)
        local wanted, actual = stringMatch(
            msg,
            "^CurrentGameSpeed:([%d%.%-]+):([%d%.%-]+)$"
        )

        if wanted then
            reportedWantedSpeed = tonumber(wanted) or reportedWantedSpeed
            reportedActualSpeed = tonumber(actual) or reportedActualSpeed
            GG.GameSpeed = reportedActualSpeed
        end
    end

else
    local reportTimer = 0
    local GetLastUpdateSeconds = Spring.GetLastUpdateSeconds
    -- Cache API functions used by callbacks in this scope.
    local spGetGameSpeed = Spring.GetGameSpeed
    local spGetMyTeamID = Spring.GetMyTeamID
    local spSendLuaRulesMsg = Spring.SendLuaRulesMsg
    local spSendLuaUIMsg = Spring.SendLuaUIMsg
    local stringFormat = string.format
    local stringGmatch = string.gmatch

    local function deserializeActiveTeams(serializedTeams)
        local teams = {}

        if type(serializedTeams) ~= "string" or serializedTeams == "" then
            return teams
        end

        for token in stringGmatch(serializedTeams, "[^|]+") do
            local teamID = tonumber(token)
            if teamID ~= nil then
                teams[teamID] = true
            end
        end

        return teams
    end

    local function setSlowMoState(_, active, serializedTeams, targetSpeed)
        local teams = deserializeActiveTeams(serializedTeams)
        local myTeamID = spGetMyTeamID()
        local privileged = active == true and teams[myTeamID] == true

        spSendLuaUIMsg(
            stringFormat(
                "SlowMoShader|%d|%d|%.3f",
                active and 1 or 0,
                privileged and 1 or 0,
                targetSpeed or 0.40
            ),
            "a"
        )
    end

    local function reportGameSpeed()
        local wantedSpeed, actualSpeed = spGetGameSpeed()
        if not wantedSpeed or not actualSpeed then
            return
        end

        spSendLuaRulesMsg(
            stringFormat(
                "CurrentGameSpeed:%.4f:%.4f",
                wantedSpeed,
                actualSpeed
            )
        )
    end

    function gadget:Initialize()
        gadgetHandler:AddSyncAction("setSlowMoState", setSlowMoState)
        reportGameSpeed()
    end

    function gadget:Shutdown()
        gadgetHandler:RemoveSyncAction("setSlowMoState")
    end

    function gadget:Update()
        local dt = GetLastUpdateSeconds()
        reportTimer = reportTimer + dt
        if reportTimer >= 0.25 then
            reportTimer = 0
            reportGameSpeed()
        end
    end
end
