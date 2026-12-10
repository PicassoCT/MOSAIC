local M = {}
function M.New(S, G, defs, names, policy)
    local api, producers, servers, counted = {}, {}, {}, {}
    local batches, completed = {}, {}
    local lastFactors, lastSides, lastReasons, costDefs = {}, {}, {}, {}
    local lastBlockade
    local gaia = S.GetGaiaTeamID()
    local factions = {protagon=true, antagon=true}
    local starters = {operativeinvestigator='protagon', operativepropagator='antagon'}
    local serverDef = names.propagandaserver.id
    local safehouses = {[names.protagonsafehouse.id]=true, [names.antagonsafehouse.id]=true}
    local products = {
        [names[policy.trade.buy].id]='energy',
        [names[policy.trade.sell].id]='metal',
    }
    G.Propgandaservers = G.Propgandaservers or {}
    local function alive(id) return S.ValidUnitID(id) and not S.GetUnitIsDead(id) end
    function api.Side(team)
        if team==gaia then return nil end
        local _,_,_,_,side = S.GetTeamInfo(team,false)
        side = side and side:lower()
        if factions[side] then return side end
        local start = tonumber(S.GetTeamRulesParam(team,'startUnit'))
        for name,faction in pairs(starters) do
            if names[name] and names[name].id==start then return faction end
        end
    end
    function api.Restriction(team)
        local side=api.Side(team)
        if side=='protagon' then
            if S.GetGameRulesParam('standoff_active')==1 or (G.GlobalGameState and G.GlobalGameState~='normal') then
                return 'mobilization'
            end
            return 'unrestricted'
        end
        if side~='antagon' then return 'unrestricted' end
        if S.GetGameRulesParam('standoff_active')==1 then return 'standoff' end
        if not G.GlobalGameState or G.GlobalGameState=='normal' then return 'normal' end
        if G.RefugeeExitGuards and G.RefugeeExitGuards.IsBorderGuarded() then return 'blockade' end
        return 'crisis'
    end
    local incomeFactors={unrestricted=1,mobilization=policy.protagonEscalationIncomeMultiplier,
        normal=1,crisis=policy.crisisIncomeMultiplier,blockade=0,standoff=0}
    function api.Factor(team) return incomeFactors[api.Restriction(team)] end
    function api.BuyMaterialReturn(team)
        return api.Restriction(team)=='mobilization' and policy.trade.protagonEscalationReceive or policy.trade.receive
    end
    function api.MaterialCost(team, defID)
        local def = defs[defID]
        return (def.energyCost or 0) * (api.Side(team)=='protagon' and policy.militaryNames[def.name]
            and policy.protagonMaterialMultiplier or 1)
    end
    function api.Remove(id)
        local team = counted[id]
        if team then G.Propgandaservers[team]=math.max(0,(G.Propgandaservers[team] or 0)-1) end
        counted[id],servers[id],producers[id],batches[id],completed[id],costDefs[id] = nil,nil,nil,nil,nil,nil
    end
    function api.Track(id,defID,team,builder)
        api.Remove(id)
        local def = defs[defID]
        local base = tonumber((def.customParams or {}).mosaic_material_income) or 0
        if base>0 then producers[id]=base end
        if defID==serverDef then servers[id]=true end
        if policy.militaryNames[def.name] then
            costDefs[id]=defID
            S.SetUnitCosts(id,{energyCost=api.MaterialCost(team,defID)})
            S.SetUnitRulesParam(id,'material_cost',api.MaterialCost(team,defID),{allied=true})
        end
        if base>0 then S.SetUnitResourcing(id,'ume',base*api.Factor(team)) end
        if products[defID] then
            local _,_,_,_,built=S.GetUnitHealth(id)
            if builder and alive(builder) and safehouses[S.GetUnitDefID(builder)] and (built or 0)<1 then
                batches[id]={builder=builder,team=team,resource=products[defID]}
            else completed[id]=true end -- reload leftovers and orphan products never pay
        end
    end
    local function ready(id,team)
        if not alive(id) or S.GetUnitTeam(id)~=team or team==gaia then return false end
        local hp,_,stun,_,built=S.GetUnitHealth(id)
        return hp and hp>0 and (built or 0)>=1 and (stun or 0)<hp and S.GetUnitIsActive(id)
    end
    function api.CanCreate(def,builder,team)
        if not products[def] then return true end
        return builder and alive(builder) and safehouses[S.GetUnitDefID(builder)] and ready(builder,team) or false
    end
    function api.BuildStep(builder,team,id,def,part)
        if not products[def] then return true end
        local batch=batches[id]
        return part>0 and batch and batch.builder==builder and batch.team==team and ready(builder,team) or false
    end
    function api.Finish(id,def,team)
        if not products[def] then return end
        local batch=batches[id]
        batches[id]=nil
        if batch and not completed[id] and batch.team==team and ready(batch.builder,team) then
            local deposit=batch.resource=='metal' and policy.trade.moneyDeposit or 0
            local amount=batch.resource=='energy' and api.BuyMaterialReturn(team) or policy.trade.receive
            S.AddTeamResource(team,batch.resource,amount+deposit)
        end
        completed[id]=true
    end
    function api.Capture(id,def,team)
        for product,batch in pairs(batches) do
            if batch.builder==id or product==id then batches[product]=nil;completed[product]=true end
        end
        api.Track(id,def,team)
    end
    function api.Frame(frame)
        local blockade=G.GlobalGameState and G.GlobalGameState~='normal'
            and G.RefugeeExitGuards and G.RefugeeExitGuards.IsBorderGuarded() or false
        if blockade~=lastBlockade then
            S.SetGameRulesParam('border_blockade_active',blockade and 1 or 0,{public=true})
            lastBlockade=blockade
        end
        for id in pairs(completed) do
            completed[id]=nil
            if alive(id) then S.DestroyUnit(id,false,true) end
        end
        -- Re-evaluate the blockade every frame; native income must not leak on
        -- the engine's staggered slow-update tick when a crisis starts.
        local factors,sides,reasons={},{},{}
        for _,team in ipairs(S.GetTeamList()) do
            reasons[team]=api.Restriction(team)
            factors[team]=incomeFactors[reasons[team]]
            sides[team]=api.Side(team)
            if lastFactors[team]~=factors[team] or lastSides[team]~=sides[team] or lastReasons[team]~=reasons[team] then
                S.SetTeamRulesParam(team,'material_income_factor',factors[team],{allied=true})
                S.SetTeamRulesParam(team,'material_income_reason',reasons[team],{allied=true})
                S.SetTeamRulesParam(team,'material_buy_return',api.BuyMaterialReturn(team),{allied=true})
                S.SetTeamRulesParam(team,'military_material_multiplier',sides[team]=='protagon'
                    and policy.protagonMaterialMultiplier or 1,{allied=true})
            end
        end
        for id,base in pairs(producers) do
            local team=S.GetUnitTeam(id)
            if alive(id) and lastFactors[team]~=factors[team] then
                S.SetUnitResourcing(id,'ume',base*(factors[team] or 1))
            end
        end
        for id,defID in pairs(costDefs) do
            local team=S.GetUnitTeam(id)
            if alive(id) and lastSides[team]~=sides[team] then
                local cost=api.MaterialCost(team,defID)
                S.SetUnitCosts(id,{energyCost=cost})
                S.SetUnitRulesParam(id,'material_cost',cost,{allied=true})
            end
        end
        lastFactors,lastSides,lastReasons=factors,sides,reasons
        if frame%30~=0 then return end
        -- Complete, owned servers count toward the network, including captures.
        for id in pairs(servers) do
            local hp,_,_,_,built=S.GetUnitHealth(id)
            if hp and hp>0 and (built or 0)>=1 and not counted[id] then
                local team=S.GetUnitTeam(id)
                counted[id]=team
                G.Propgandaservers[team]=(G.Propgandaservers[team] or 0)+1
            end
        end
        for id,team in pairs(counted) do
            if alive(id) then
                local amount=G.Propgandaservers[team] or 0
                S.AddUnitResource(id,'m',amount)
                S.AddUnitResource(id,'e',amount*(factors[team] or 1))
            end
        end
    end
    return api
end
return M
