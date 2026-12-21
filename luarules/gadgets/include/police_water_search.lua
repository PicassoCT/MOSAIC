-- A report owns a fixed location, never a swimmer ID or a live target.
local M = {}
local spCreateUnit = Spring.CreateUnit
local spGetUnitTeam, spGetUnitRulesParam = Spring.GetUnitTeam, Spring.GetUnitRulesParam
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitStates = Spring.GetUnitStates
local spSetUnitRulesParam, spGiveOrderToUnit = Spring.SetUnitRulesParam, Spring.GiveOrderToUnit
local moveCtrl = Spring.MoveCtrl
local max = math.max
local visible = {inlos=true}

function M.New(config, officers, position, spawnLocation)
    local cfg, gaia = config.police.waterSearch, Spring.GetGaiaTeamID()
    local searches = {}
    local api = {}
    local function clear(search, destroyed)
        local id = search.id
        if not id then return end
        local state = officers[id]
        local crashing=not destroyed and position(id) and spGetUnitRulesParam(id,"aircraft_crash_deadline")
        if state then state.waterSearch=crashing and true or nil end
        if not destroyed and position(id) then
            spSetUnitRulesParam(id,"police_water_searchlight",0,visible)
            spSetUnitRulesParam(id,"police_water_search",0,visible)
            if search.hovering and not spGetUnitRulesParam(id,"aircraft_crash_deadline") then
                moveCtrl.Disable(id)
            end
            if not crashing and spGetUnitTeam(id)==gaia then
                spGiveOrderToUnit(id,CMD.FIRE_STATE,{search.fireState or 2},{})
            end
        end
    end
    local function availableSpinner(target, searching)
        local best,bestDistance
        local def=UnitDefNames[cfg.unitName]
        if not def then return end
        for id,state in pairs(officers) do
            if spGetUnitDefID(id)==def.id and (not not state.waterSearch)==searching
                and not state.incident and not state.patrol and not state.chase and not state.cordon
                and not state.returningToPad and spGetUnitTeam(id)==gaia
                and not spGetUnitRulesParam(id,"aircraft_crash_deadline") then
                local p=position(id)
                if p then
                    local distance=(p.x-target.x)^2+(p.z-target.z)^2
                    if not best or distance<bestDistance or (distance==bestDistance and id<best) then
                        best,bestDistance=id,distance
                    end
                end
            end
        end
        return best,bestDistance
    end
    function api.Report(p, frame)
        for _,search in ipairs(searches) do
            local target=search.target
            if (p.x-target.x)^2+(p.z-target.z)^2 < cfg.mergeRadius^2 then return false end
        end
        if #searches>=cfg.maxSearches then return false end
        searches[#searches+1]={target={x=p.x,y=max(0,p.y),z=p.z},
            due=frame+config.police.dispatch.reportDelayFrames,
            expires=frame+cfg.reportLifetimeFrames}
        return true
    end
    local function dispatch(search, frame)
        local id=availableSpinner(search.target,false)
        if not id then
            local count=0
            for _,state in pairs(officers) do if not state.patrol then count=count+1 end end
            if count>=config.police.population.maxOfficers then return end
            local x,y,z=spawnLocation(search.target)
            if not x then return end
            y=max(0,y)+cfg.height
            GG.PoliceWaterSearchSpawn=true
            id=spCreateUnit(cfg.unitName,x,y,z,0,gaia)
            GG.PoliceWaterSearchSpawn=nil
            if not id then return end
        end
        search.id,search.expires=id,frame+cfg.approachFrames
        search.fireState=(spGetUnitStates(id) or {}).firestate
        officers[id]=officers[id] or {}
        officers[id].waterSearch=true
        spSetUnitRulesParam(id,"police_water_search",1,visible)
        spSetUnitRulesParam(id,"police_water_search_x",search.target.x,visible)
        spSetUnitRulesParam(id,"police_water_search_z",search.target.z,visible)
        spGiveOrderToUnit(id,CMD.FIRE_STATE,{0},{})
        spGiveOrderToUnit(id,CMD.MOVE_STATE,{0},{})
        spGiveOrderToUnit(id,CMD.MOVE,{search.target.x,search.target.y+cfg.height,search.target.z},{})
    end
    function api.Update(frame)
        for i=#searches,1,-1 do
            local search=searches[i]
            local id=search.id
            local remove=false
            if not id then
                if frame>=search.expires then remove=true
                elseif frame>=search.due then
                    dispatch(search,frame)
                    search.due=frame+cfg.retryFrames
                end
            else
                local p=position(id)
                if not p or spGetUnitTeam(id)~=gaia or spGetUnitRulesParam(id,"aircraft_crash_deadline") then
                    clear(search,not p);remove=true
                elseif search.hovering then
                    if frame>=search.expires then
                        clear(search);remove=true
                    end
                else
                    local target=search.target
                    local near=(p.x-target.x)^2+(p.z-target.z)^2<=cfg.arrivalRadius^2
                    if frame>=search.expires then
                        clear(search);remove=true
                    elseif near then
                        spGiveOrderToUnit(id,CMD.STOP,{},{})
                        moveCtrl.Enable(id)
                        moveCtrl.SetVelocity(id,0,0,0)
                        moveCtrl.SetPosition(id,p.x,max(p.y,target.y+cfg.height),p.z)
                        search.hovering,search.expires=true,frame+cfg.hoverFrames
                        spSetUnitRulesParam(id,"police_water_searchlight",1,visible)
                    end
                end
            end
            if remove and searches[i]==search then table.remove(searches,i) end
        end
    end
    function api.Removed(id, destroyed)
        for i=#searches,1,-1 do
            if searches[i].id==id then clear(searches[i],destroyed);table.remove(searches,i) end
        end
    end
    function api.ReleaseForIncident(p,kind)
        if not cfg.interruptKinds[kind] then return end
        local id,distance=availableSpinner(p,true)
        if id and distance<=cfg.interruptRadius^2 then api.Removed(id);return id end
    end
    function api.Retire(id)
        api.Removed(id)
        local state=officers[id]
        if state then
            if state.incident then state.incident.officer=nil end
            state.incident=nil
            state.returningToPad=true
        end
        GG.PoliceInPursuit[id]=nil
    end
    function api.Landed(id)
        api.Removed(id)
        -- Normal service retirement must not count as a killed officer.
        officers[id]=nil
        GG.PoliceInPursuit[id]=nil
    end
    function api.Shutdown()
        while #searches>0 do clear(table.remove(searches)) end
    end
    return api
end
return M
