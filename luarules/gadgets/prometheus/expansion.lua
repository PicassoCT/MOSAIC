-- Public geography and starting locations inform expansion, never hidden units.
return function(teamID,gaia,terrain,policy)
    local P={enemyStarts={}}
    local spGetTeamList=Spring.GetTeamList
    local spGetTeamStartPosition=Spring.GetTeamStartPosition
    local spAreTeamsAllied=Spring.AreTeamsAllied
    local sqrt,min,max=math.sqrt,math.min,math.max
    local function distance(a,b) return sqrt((a.x-b.x)^2+(a.z-b.z)^2) end
    function P.CaptureStarts()
        -- Capture once at GameStart. Moving units cannot update this knowledge.
        if P.captured then return end
        P.captured=true
        for _,id in ipairs(spGetTeamList() or {}) do
            if id==teamID or (id~=gaia and not spAreTeamsAllied(teamID,id)) then
                local x,_,z=spGetTeamStartPosition(id)
                if x and z and x>=0 and z>=0 and x<Game.mapSizeX and z<Game.mapSizeZ then
                    local p={x=x,z=z,team=id}
                    if id==teamID then P.start=p else P.enemyStarts[#P.enemyStarts+1]=p end
                end
            end
        end
    end
    local function exposure(origin,p)
        local penalty=0
        for _,enemy in ipairs(P.enemyStarts) do
            local d=distance(enemy,p)
            local forward=max(0,distance(P.start or origin,p)-d)
            local close=max(0,policy.enemyApproachRadius*2-d)
            local dx,dz=p.x-origin.x,p.z-origin.z
            local length=dx*dx+dz*dz
            local t=length>0 and max(0,min(1,((enemy.x-origin.x)*dx+(enemy.z-origin.z)*dz)/length)) or 0
            local approach=distance(enemy,{x=origin.x+t*dx,z=origin.z+t*dz})
            penalty=max(penalty,(forward+close)*policy.enemyExposureWeight
                +max(0,1-approach/policy.enemyApproachRadius)*policy.enemyApproachPenalty)
        end
        return penalty
    end
    function P.Evaluate(origin,candidates,assets,objectives,partners)
        local scores,details={}, {}
        local housing,concentration={}, {}
        local routes=terrain.ready and terrain.Routes(origin)
        local partnerRoutes={}
        for i,partner in ipairs(partners or {}) do
            partnerRoutes[i]=terrain.ready and terrain.Routes(partner)
        end
        for _,h in ipairs(candidates) do
            local r=terrain.ready and terrain.Region(h.pos)
            if r then housing[r.id]=(housing[r.id] or 0)+1 end
        end
        for _,p in ipairs(assets) do
            local r=terrain.ready and terrain.Region(p)
            if r then concentration[r.id]=(concentration[r.id] or 0)+1 end
        end
        for _,h in ipairs(candidates) do
            local p=h.pos
            local connected=not terrain.ready or terrain.Connected(origin,p)~=false
            local logistics
            for i,partner in ipairs(partners or {}) do
                if not terrain.ready or terrain.Connected(partner,p)~=false then
                    local route=partnerRoutes[i]
                    local d=(route and terrain.RouteDistance(route,p)) or distance(partner,p)
                    logistics=min(logistics or math.huge,d)
                end
            end
            if connected and (not partners or #partners==0 or logistics) then
                local travel=(routes and terrain.RouteDistance(routes,p)) or distance(origin,p)
                local score=travel+exposure(origin,p)+(logistics or 0)*policy.logisticsDistanceWeight
                local objectiveDistance
                for _,objective in ipairs(objectives) do
                    if not terrain.ready or terrain.Connected(p,objective)~=false then
                        objectiveDistance=min(objectiveDistance or math.huge,distance(p,objective))
                    end
                end
                -- A district cut off from every objective loses the access bonus.
                score=score+(objectiveDistance or (#objectives>0 and max(Game.mapSizeX,Game.mapSizeZ) or 0))*policy.objectiveDistanceWeight
                local r=terrain.ready and terrain.Region(p)
                if r then
                    local controlled=r.entrances>0 and r.entrances<=policy.maximumEntrances
                        and r.entranceWidth<=policy.maximumEntranceWidth and not r.narrow
                    if controlled then
                        local capacity=min(1,(housing[r.id] or 0)/policy.usefulHouses)
                        local reward=policy.defensibilityReward*capacity/(1+(r.entrances-1)*0.5)
                            *(1-r.entranceWidth/(policy.maximumEntranceWidth*2))
                        score=score-reward
                    end
                    -- Clustering costs apply to every district, even an island
                    -- with no land entrance. Count reserved construction too.
                    local n=concentration[r.id] or 0
                    score=score+policy.districtConcentrationPenalty*n*n
                    details[h.id]={district=r.id,entrances=r.entrances,width=r.entranceWidth,
                        houses=housing[r.id] or 0,concentration=concentration[r.id] or 0,travel=travel}
                end
                for _,asset in ipairs(assets) do
                    score=score+policy.localConcentrationPenalty
                        *max(0,1-distance(asset,p)/policy.localConcentrationRadius)
                end
                scores[h.id]=score
            end
        end
        return scores,details
    end
    return P
end
