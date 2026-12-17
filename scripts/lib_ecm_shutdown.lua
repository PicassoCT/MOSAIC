-- Explicit, one-use attack on visible production infrastructure. Native
-- paralysis pauses the factory without discarding its queue or build progress.
return function(Spring, UnitDefs, rules, stunUnit)
    local targetDefs={}
    for id,def in pairs(UnitDefs) do
        if rules.shutdownTargets[def.name] then targetDefs[id]=true end
    end
    local spGetUnitDefID=Spring.GetUnitDefID
    local spGetUnitTeam=Spring.GetUnitTeam
    local spGetUnitPosition=Spring.GetUnitPosition
    local spGetUnitLosState=Spring.GetUnitLosState
    local spGetUnitAllyTeam=Spring.GetUnitAllyTeam
    local spGetUnitIsCloaked=Spring.GetUnitIsCloaked
    local spGetUnitIsStunned=Spring.GetUnitIsStunned
    local spGetUnitTransporter=Spring.GetUnitTransporter
    local spGetUnitHealth=Spring.GetUnitHealth
    local spAreTeamsAllied=Spring.AreTeamsAllied
    local spDestroyUnit=Spring.DestroyUnit
    local spSpawnCEG=Spring.SpawnCEG
    local spent=false
    return function(source,target)
        if spent or not target or not targetDefs[spGetUnitDefID(target)] then return false end
        local team,enemy=spGetUnitTeam(source),spGetUnitTeam(target)
        if not team or not enemy or team==enemy or spAreTeamsAllied(team,enemy) then return false end
        local los=spGetUnitLosState(target,spGetUnitAllyTeam(source))
        if not (los==true or type(los)=='table' and los.los) or spGetUnitIsCloaked(target)
            or spGetUnitIsStunned(source) or spGetUnitTransporter(source) then return false end
        local hp=spGetUnitHealth(target)
        if not hp or hp<=0 then return false end
        local x,_,z=spGetUnitPosition(source)
        local tx,ty,tz=spGetUnitPosition(target)
        if not x or not tx or (x-tx)^2+(z-tz)^2>rules.shutdownRadius^2 then return false end
        spent=true
        stunUnit(target,rules.shutdownSeconds)
        spSpawnCEG('electric_arc',tx,ty+20,tz,0,1,0)
        spDestroyUnit(source,false,true)
        return true
    end
end
