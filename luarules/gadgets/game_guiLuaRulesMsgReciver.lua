function gadget:GetInfo()
    return {
        name = "mosaic_guiReciver",
        desc = "Recives messages from the gui thread",
        author = "zwzsg",
        date = "3rd of May 2010",
        license = "Free",
        layer = 0,
        version = 1,
        enabled = true
    }
end


if (gadgetHandler:IsSyncedCode()) then

    VFS.Include("scripts/lib_mosaic.lua")
    local states = getGameConfig().game.states
    local debugStates = {
        [states.normal] = true,
        [states.launchLeak] = true,
        [states.anarchy] = true,
        [states.postLaunch] = true,
        [states.pacification] = true,
    }
    local help = " [status|normal|launchleak|anarchy|postlaunch|pacification|reset]"
    local spEcho = Spring.Echo
    local spIsCheatingEnabled = Spring.IsCheatingEnabled

    local function gameStateCommand(_, _, words, playerID)
        local state = (words[1] or "status"):lower()
        if #words > 1 or (state ~= "status" and state ~= "reset" and not debugStates[state]) then
            spEcho("Usage: /gamestate" .. help)
        elseif state == "status" then
            spEcho("Game state: " .. tostring(GG.GlobalGameState) ..
                " | override: " .. (GG.GlobalGameStateOverride or "off"))
        elseif (playerID ~= 0 and playerID ~= 255) or not spIsCheatingEnabled() then
            -- Same permissions as the synced gadget management commands.
            spEcho("Game state overrides require the host and /cheat.")
        elseif state == "reset" then
            GG.GlobalGameStateOverride = nil
            spEcho("Game state override cleared. Automatic transitions resumed.")
        else
            -- Let the normal state machine apply the change on its next update.
            GG.GlobalGameStateOverride = state
            spEcho("Game state override: " .. state .. ". Use /gamestate reset to clear.")
        end
        return true
    end

    function gadget:Initialize()
        if not GG.TrackedPersons then GG.TrackedPersons = {} end
        gadgetHandler:AddChatAction("gamestate", gameStateCommand, help)
    end

    function gadget:Shutdown()
        gadgetHandler:RemoveChatAction("gamestate")
    end

    -- Cache API functions used by callbacks in this scope.
    local stringFind = string.find

    function gadget:RecvLuaMsg(msg, playerID)
        if msg then
            -- Spring.Echo("RecvLuaMsg"..msg)

            if stringFind(msg, "SET_TRACKED:") then
                id = msg:gsub( "SET_TRACKED:", "")
                idTracked = tonumber(id)

                GG.TrackedPersons[idTracked] = true
            end

            if stringFind(msg, "SET_UNTRACKED:") then
                id = msg:gsub( "SET_UNTRACKED:", "")
                idTracked = tonumber(id)
                GG.TrackedPersons[idTracked] = nil
            end
        end
    end
end
