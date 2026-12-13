function gadget:GetInfo()
    return {
        name = "Unit lifetime cleanup",
        desc = "Release unit-owned events and references after death processing",
        author = "MOSAIC contributors", license = "GPL3",
        layer = 1000000, enabled = true,
    }
end

if not gadgetHandler:IsSyncedCode() then return end

-- Only registries keyed by an individual live unit belong here. Leave team,
-- definition, projectile, historical and frame indexes to their owners.
local unitRegistries = {
    CivilianUnitInternalLogicActive = true,
    TravelFunctionRegistry = true,
    OperativesDiscovered = true,
    DiedPeacefully = true,
    DisguiseCivilianFor = true,
    SocialEngineeredPeople = true,
    ParachutPassengers = true,
    myParent = true,
}

local function removeConversationLinks(id)
    local outgoing, incoming = GG.DiscoveredUnitConversationPartners, GG.ConversationOrigins
    if not outgoing or not incoming then return end
    if outgoing[id] then
        for other in pairs(outgoing[id]) do
            local origins = incoming[other]
            if origins then
                origins[id] = nil
                if not next(origins) then incoming[other] = nil end
            end
        end
        outgoing[id] = nil
    end
    if incoming[id] then
        for other in pairs(incoming[id]) do
            local partners = outgoing[other]
            if partners then
                partners[id] = nil
                if not next(partners) then outgoing[other] = nil end
            end
        end
        incoming[id] = nil
    end
end

function gadget:UnitDestroyed(id)
    if GG.EventStream then GG.EventStream:UnitDestroyed(id) end
    removeConversationLinks(id)
    local passengers = GG.ParachutPassengers
    local chutes = GG.ParachuteForPassenger
    if passengers and chutes then
        local passenger = passengers[id]
        if passenger and chutes[passenger.id] == id then chutes[passenger.id] = nil end
        local chute = chutes[id]
        if chute then
            chutes[id] = nil
            if passengers[chute] and passengers[chute].id == id then
                passengers[chute] = nil
                Spring.DestroyUnit(chute, false, true)
            end
        end
    end
    for name in pairs(unitRegistries) do
        local registry = GG[name]
        if registry then registry[id] = nil end
    end
end
