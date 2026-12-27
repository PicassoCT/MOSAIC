-- Consume only the published graph: hidden unit positions/ownership are never
-- queried here. A civilian host is inferred from its public position, just as
-- a player follows a graph line to a building before attempting a raid.
return function(policy, teamID, gaia)
    local M={}
    local function distance(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end
    local function position(p)
        return type(p)=='table' and type(p.x)=='number' and type(p.z)=='number'
            and p.x==p.x and p.z==p.z and math.abs(p.x)<math.huge and math.abs(p.z)<math.huge
    end
    function M.Targets(locations,houses,ownedSites,frame,visibleTargets)
        local visible,raids,contacts={},{},{}
        for _,target in ipairs(visibleTargets) do
            if target.kind=='enemy' then visible[target.id]=target end
        end
        for _,location in pairs(locations or {}) do
            if type(location)=='table' and type(location.endFrame)=='number' and location.endFrame>frame then
                for id,node in pairs(location.revealedUnits or {}) do
                    local owner=type(node)=='table' and (node.teamID or location.teamID)
                    local def=type(node)=='table' and UnitDefs[node.defID]
                    if type(id)=='number' and def and position(node.pos) and owner and owner~=gaia
                        and not Spring.AreTeamsAllied(owner,teamID) then
                        local value=(policy.productionValues[def.name] or (def.name:find('operative') and 10 or 3))
                            +policy.revealBonus+(node.boolIsParent and policy.revealParentBonus or 0)
                        local seen=visible[id]
                        if seen then seen.value=math.max(seen.value,value);seen.network=true end
                        local host,best
                        if policy.productionValues[def.name] and (def.speed or 0)==0 then
                            for _,house in ipairs(houses) do
                                local d=distance(house.pos,node.pos)
                                if d<policy.productionRadius^2 and not ownedSites[house.id]
                                    and (not best or d<best or (d==best and house.id<host.id)) then
                                    host,best=house,d
                                end
                            end
                        end
                        if host then
                            local old=raids[host.id]
                            if not old or value>old.value then
                                raids[host.id]={id=host.id,pos=host.pos,def=host.def,value=value,
                                    kind='production',producerName=def.name,confirmed=true,network=true}
                            end
                        elseif not seen then
                            local old=contacts[id]
                            if not old or value>old.value then
                                contacts[id]={id=id,pos=node.pos,def=def,value=value,kind='network',network=true}
                            end
                        end
                    end
                end
            end
        end
        local leads,targets={},{}
        for _,lead in pairs(raids) do leads[#leads+1]=lead end
        for _,target in pairs(contacts) do targets[#targets+1]=target end
        table.sort(leads,function(a,b)return a.id<b.id end)
        table.sort(targets,function(a,b)return a.id<b.id end)
        return leads,targets
    end
    return M
end
