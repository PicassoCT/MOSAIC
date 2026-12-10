function gadget:GetInfo()
    return {
        name = "Give AI Money",
        desc = " ",
        author = "Picasso",
        date = "Sep. 2022",
        license = "GNU GPL, v2 or later",
        layer = 1,
        enabled = true
    }
end

if (gadgetHandler:IsSyncedCode()) then

    everyNthFrame = math.floor(0.5*60*30)

    -- Cache API functions used by callbacks in this scope.
    local spAddTeamResource = Spring.AddTeamResource
    local spGetTeamInfo = Spring.GetTeamInfo
    local spGetTeamList = Spring.GetTeamList

    function gadget:GameFrame(frame)

        if frame % everyNthFrame == 0 then
            list= spGetTeamList()
            for i=1, #list do
                id = list[i]
                 nteamID, leader, isDead, isAiTeam, side, allyTeam, incomeMultiplier, customTeamKeys =  spGetTeamInfo(id)
                    if not isDead and isAiTeam then
                        spAddTeamResource (id,"metal", 350)
                        spAddTeamResource (id,"energy",350 * (GG.MaterialEconomy and GG.MaterialEconomy.Factor(id) or 1))
                    end
            end
        end    
    end
end