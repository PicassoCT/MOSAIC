-- Nearby mobile units pay their own team's funds into one fixed-cost rebuild.
-- Progress lives on the objective record, so reloads never charge it twice.
local M={}
function M.New(Spring,UnitDefs,policy,sides,complete)
    local public={public=true}
    local eligibleDefs={}
    for id,def in pairs(UnitDefs) do
        if (def.speed or 0)>0 and not def.isBuilding and not (def.customParams or {}).isupgrade then eligibleDefs[id]=true end
    end
    local function sortedKeys(t)
        local ids={};for id in pairs(t) do ids[#ids+1]=id end;table.sort(ids);return ids
    end
    local api={}
    function api.Update(records)
        for _,id in ipairs(sortedKeys(records)) do
            local record=records[id]
            local paid=record.restorationPaid or 0
            local restoringTeams=record.boolProProtagon and sides.antagon or sides.protagon
            local beneficiaries=record.boolProProtagon and sides.protagon or sides.antagon
            local nearby=Spring.GetUnitsInCylinder(record.x,record.z,policy.radius) or {}
            table.sort(nearby)
            local contributors={}
            for _,unit in ipairs(nearby) do
                local team=Spring.GetUnitTeam(unit)
                if restoringTeams[team] and eligibleDefs[Spring.GetUnitDefID(unit)]
                    and not Spring.GetUnitIsDead(unit) and not Spring.GetUnitTransporter(unit)
                    and Spring.GetUnitRulesParam(unit,'standoff_withdrawing')~=1
                    and Spring.GetUnitRulesParam(unit,'betrayal_runner')~=1 then
                    local hp,_,stun,_,built=Spring.GetUnitHealth(unit)
                    local allied=false
                    for other in pairs(beneficiaries) do if Spring.AreTeamsAllied(team,other) then allied=true;break end end
                    if not allied and hp and hp>0 and (stun or 0)<hp and (built or 0)>=1 then
                        contributors[team]=(contributors[team] or 0)+1
                    end
                end
            end
            local active=0
            for _,team in ipairs(sortedKeys(contributors)) do
                local funds=math.max(0,Spring.GetTeamResources(team,'metal') or 0)
                local debit=math.min(policy.metalCost-paid,contributors[team]*policy.metalPerUnitSecond,funds)
                -- UseTeamResource is authoritative, even if another gadget
                -- spent funds since the preceding balance query.
                if debit>0 and Spring.UseTeamResource(team,'metal',debit) then
                    paid=paid+debit;active=active+contributors[team]
                end
            end
            record.restorationPaid=paid
            Spring.SetUnitRulesParam(id,'objective_restore_progress',paid/policy.metalCost,public)
            Spring.SetUnitRulesParam(id,'objective_restore_remaining',math.max(0,policy.metalCost-paid),public)
            Spring.SetUnitRulesParam(id,'objective_restore_workers',active,public)
            if record.restorationLabel then
                Spring.SetUnitTooltip(id,record.restorationLabel..' Rebuilt '..math.floor(paid/policy.metalCost*100)
                    ..'%; '..active..' funded units.')
            end
            if paid>=policy.metalCost then complete(id) end
        end
    end
    return api
end
return M
