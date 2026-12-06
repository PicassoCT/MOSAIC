-- Remember observations, never query hidden factories or synced house occupancy.
-- Repeated enemy appearances near a building are grounds for investigation,
-- not proof of its occupant. The ordinary raid rules decide what is inside.
return function(policy)
    local M={}
    local evidence,seen,investigating={},{},{}
    local function distance(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end
    function M.Observe(targets,houses,frame,ownedSites,revealedLeads)
        local existing={}
        for _,h in ipairs(houses) do existing[h.id]=true end
        for id,expiry in pairs(seen) do if frame>expiry then seen[id]=nil end end
        for id,e in pairs(evidence) do
            if frame-e.frame>policy.evidenceLifetime or ownedSites[id] or not existing[id] then evidence[id]=nil end
        end
        for _,target in ipairs(targets) do
            if target.kind=='enemy' then
                local value=policy.productionValues[target.def.name]
                local fresh=not seen[target.id]
                seen[target.id]=frame+policy.evidenceLifetime
                if value or (fresh and (target.def.speed or 0)>0) then
                    local host,best
                    for _,h in ipairs(houses) do
                        local d=distance(h.pos,target.pos)
                        if d<policy.productionRadius^2 and not ownedSites[h.id] and (not best or d<best) then
                            host,best=h,d
                        end
                    end
                    if host then
                        local e=evidence[host.id] or {samples=0,value=10}
                        e.samples=e.samples+1;e.frame=frame;e.pos=host.pos;e.def=host.def
                        e.value=math.max(e.value,value or 10)
                        e.confirmed=e.confirmed or value~=nil
                        evidence[host.id]=e
                    end
                end
            end
        end
        local candidates={}
        for id,e in pairs(evidence) do
            if (e.confirmed or e.samples>=2) and frame>=(investigating[id] or 0) then
                candidates[id]={id=id,pos=e.pos,def=e.def,value=e.value,kind='production',confirmed=e.confirmed}
            end
        end
        -- Graph leads stay live only while published; do not turn an expired
        -- graph into another evidenceLifetime of hidden-location knowledge.
        for _,lead in ipairs(revealedLeads or {}) do
            if frame>=(investigating[lead.id] or 0)
                and (not candidates[lead.id] or candidates[lead.id].value<lead.value) then
                candidates[lead.id]=lead
            end
        end
        local result={}
        for _,lead in pairs(candidates) do result[#result+1]=lead end
        table.sort(result,function(a,b) return a.id<b.id end)
        return result
    end
    function M.Begin(id,frame) investigating[id]=frame+policy.investigationFrames end
    function M.Forget(id) evidence[id],seen[id],investigating[id]=nil,nil,nil end
    return M
end
