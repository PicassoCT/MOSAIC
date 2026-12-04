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


-- modified the script: only corpses with the customParam "featuredecaytime" will disappear

if (gadgetHandler:IsSyncedCode()) then

    VFS.Include("scripts/lib_mosaic.lua")
    local GameConfig = getGameConfig()

    function gadget:Initialize()
        if not GG.TrackedPersons then GG.TrackedPersons = {} end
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

            if stringFind(msg, "SetGameState:") then
                msg = msg:gsub("SetGameState:", "")
                GG.GlobalGameStateOverride = msg
            end

            if stringFind(msg, "ResetGameState") then
                GG.GlobalGameStateOverride = nil
            end

        end
    end
end
