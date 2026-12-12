-- A one-shot, fixed drive-by waypoint. This never exposes the suspect and
-- never updates the waypoint to follow a moving disguised unit.
local M={}
function M.New(config,position,move)
    local cfg=config.police.nearMiss
    if not cfg then return {Update=function()return false end,Cancel=function()end} end
    local spGetUnitDefID,spGetUnitTeam=Spring.GetUnitDefID,Spring.GetUnitTeam
    local spGetUnitIsCloaked,spGetUnitTransporter=Spring.GetUnitIsCloaked,Spring.GetUnitTransporter
    local spGetUnitVelocity,spGetGroundHeight=Spring.GetUnitVelocity,Spring.GetGroundHeight
    local spTestMoveOrder=Spring.TestMoveOrder
    local mathSqrt,mathRandom,mathMax,mathMin=math.sqrt,math.random,math.max,math.min
    local operativeDefs={}
    for name in pairs(cfg.operativeNames) do
        if UnitDefNames[name] then operativeDefs[UnitDefNames[name].id]=true end
    end
    local carDef=UnitDefNames.policetruck.id
    local teamReady={}
    local function passable(x,z)
        return x>32 and z>32 and x<Game.mapSizeX-32 and z<Game.mapSizeZ-32
            and spGetGroundHeight(x,z)>=0 and spTestMoveOrder(carDef,x,spGetGroundHeight(x,z),z)
    end
    local function routeClear(p,goal,target)
        local dx,dz=goal.x-p.x,goal.z-p.z
        local lengthSquared=dx*dx+dz*dz
        if lengthSquared<1 then return false end
        local t=mathMax(0,mathMin(1,((target.x-p.x)*dx+(target.z-p.z)*dz)/lengthSquared))
        if (p.x+t*dx-target.x)^2+(p.z+t*dz-target.z)^2<cfg.minimumGap^2 then return false end
        local steps=math.ceil(mathSqrt(lengthSquared)/64)
        for i=1,steps do
            if not passable(p.x+dx*i/steps,p.z+dz*i/steps) then return false end
        end
        return true
    end
    local api={}
    function api.Cancel(state)state.nearMiss=nil end
    function api.Update(id,state,frame)
        local incident=state.incident
        if not incident then api.Cancel(state);return false end
        local p=position(id)
        if not p then api.Cancel(state);return false end
        if state.nearMiss then
            local pass=state.nearMiss
            if frame>=pass.expires or (p.x-pass.goal.x)^2+(p.z-pass.goal.z)^2<55^2 then
                api.Cancel(state);state.nextOrder=0;return false
            end
            return true -- keep the original engine move; no tracking/reissuing
        end
        -- Narrow to the exact response and suspect types before spatial work.
        if incident.nearMissTried or not cfg.incidentKinds[incident.kind]
            or spGetUnitDefID(id)~=carDef or not operativeDefs[spGetUnitDefID(incident.attacker)]
            or not spGetUnitIsCloaked(incident.attacker) or spGetUnitTransporter(incident.attacker)
            or frame+cfg.minimumRemainingFrames>incident.expires then return false end
        local team=spGetUnitTeam(incident.attacker)
        if team==nil or frame<(teamReady[team] or 0) then return false end
        local target=position(incident.attacker)
        if not target or target.y<0 or spGetGroundHeight(target.x,target.z)<0 then return false end
        local vx,_,vz=spGetUnitVelocity(incident.attacker)
        local dx,dz=target.x-incident.location.x,target.z-incident.location.z
        local fromCrime=dx*dx+dz*dz
        if not vx or vx*vx+vz*vz<0.01 or vx*dx+vz*dz<=0
            or fromCrime<cfg.minimumEscapeDistance^2 or fromCrime>cfg.maximumEscapeDistance^2 then return false end
        local approachX,approachZ=target.x-p.x,target.z-p.z
        local distance=mathSqrt(approachX*approachX+approachZ*approachZ)
        if distance<cfg.minimumCarDistance or distance>cfg.maximumCarDistance then return false end
        incident.nearMissTried=true
        if mathRandom(100)>cfg.chancePercent then return false end
        approachX,approachZ=approachX/distance,approachZ/distance
        local side=mathRandom(2)==1 and -1 or 1
        for attempt=1,2 do
            local offset=side*cfg.sideOffset
            local goal={x=target.x+approachX*cfg.passDistance-approachZ*offset,
                z=target.z+approachZ*cfg.passDistance+approachX*offset}
            if routeClear(p,goal,target) then
                state.nearMiss={goal=goal,expires=frame+cfg.durationFrames}
                state.nextOrder=frame+cfg.durationFrames
                teamReady[team]=frame+cfg.cooldownFrames
                move(id,goal)
                return true
            end
            side=-side
        end
        return false
    end
    return api
end
return M
