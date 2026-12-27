local M = {}
function M.New(S, G, defs, names, policy)
    local api, producers, servers, counted = {}, {}, {}, {}
    local batches, completed = {}, {}
    local lastFactors, lastPrices, lastReasons, costDefs = {}, {}, {}, {}
    local threatKnown = {}
    local threatDefIDs = {[names.launcher.id]=true}
    for name in pairs(policy.warheadNames) do
        if names[name] then threatDefIDs[names[name].id]=true end
    end
    for _,team in ipairs(S.GetTeamList()) do
        threatKnown[team]=S.GetTeamRulesParam(team,'strategic_threat_known')==1
    end
    local lastBlockade
    local gaia = S.GetGaiaTeamID()
    local factions = {protagon=true, antagon=true}
    local starters = {operativeinvestigator='protagon', operativepropagator='antagon'}
    local serverDef = names.propagandaserver.id
    local serverMoney=tonumber((defs[serverDef].customParams or {}).mosaic_server_money)
    local safehouses = {[names.protagonsafehouse.id]=true, [names.antagonsafehouse.id]=true}
    local products = {
        [names[policy.trade.buy].id]='energy',
        [names[policy.trade.sell].id]='metal',
    }
    local field = policy.fieldTrade
    local fieldID = field and names[field.product] and names[field.product].id
    if fieldID then products[fieldID]='energy' end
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
    -- Public announcements reach every opponent. A private sighting only
    -- reaches the observing alliance. Losing sight never undoes discovery.
    function api.RevealUnit(defID,owner,observerAlly)
        if not threatDefIDs[defID] or not owner or owner==gaia then return end
        local teams
        if observerAlly==nil then
            teams=S.GetTeamList()
        else
            teams=S.GetTeamList(observerAlly)
            if not teams then return end
        end
        for _,team in ipairs(teams) do
            if not threatKnown[team] and team~=owner and api.Side(team)=='protagon'
                and not S.AreTeamsAllied(team,owner) then
                threatKnown[team]=true
                S.SetTeamRulesParam(team,'strategic_threat_known',1,{allied=true})
            end
        end
    end
    local function militaryMultiplier(team,side)
        return side=='protagon' and not threatKnown[team] and policy.protagonMaterialMultiplier or 1
    end
    function api.Restriction(team,side)
        side=side or api.Side(team)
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
        return (def.energyCost or 0) * (policy.militaryNames[def.name] and militaryMultiplier(team,api.Side(team)) or 1)
    end
    local function setCost(id,defID,team)
        local cost=api.MaterialCost(team,defID)
        -- Repricing an upgrade only changes the price of its unfinished part.
        local cp=defs[defID].customParams
        if cp and cp.isupgrade then
            local previous=S.GetUnitRulesParam(id,'material_cost')
            if previous and previous~=cost then
                local _,_,_,_,built=S.GetUnitHealth(id)
                local adjustment=S.GetUnitRulesParam(id,'upgrade_material_adjustment') or 0
                S.SetUnitRulesParam(id,'upgrade_material_adjustment',adjustment+(previous-cost)*(built or 0))
            end
        end
        S.SetUnitCosts(id,{energyCost=cost})
        S.SetUnitRulesParam(id,'material_cost',cost,{allied=true})
    end

    -- Store the cumulative purchase price on the building, not its reusable ID.
    -- A finished assembly's unit definition need not match its upgrade price.
    function api.Investment(id)
        local money=S.GetUnitRulesParam(id,'safehouse_invested_money')
        if money then return money,S.GetUnitRulesParam(id,'safehouse_invested_material') end
        local _,metal,energy=S.GetUnitCosts(id)
        return metal,energy+(S.GetUnitRulesParam(id,'upgrade_material_adjustment') or 0)
    end
    function api.SetInvestment(id,money,material)
        S.SetUnitRulesParam(id,'safehouse_invested_money',money)
        S.SetUnitRulesParam(id,'safehouse_invested_material',material)
    end

    -- Credit exact amounts without the team's income multiplier. Keep any
    -- excess until there is storage space, including after a rules reload.
    local pendingRefunds={}
    local function credit(team,resource,amount)
        if amount<=0 then return 0 end
        local current,capacity=S.GetTeamResources(team,resource)
        local paid=math.min(amount,math.max(0,capacity-current))
        if paid>0 then S.SetTeamResource(team,resource,current+paid) end
        return amount-paid
    end
    local function payRefund(team,money,material)
        money=credit(team,'metal',money)
        material=credit(team,'energy',material)
        local pending=pendingRefunds[team]
        if not pending or pending.money~=money or pending.material~=material then
            S.SetTeamRulesParam(team,'overbuild_money_due',money)
            S.SetTeamRulesParam(team,'overbuild_material_due',material)
            if money>0 or material>0 then
                pendingRefunds[team]={money=money,material=material}
            else
                pendingRefunds[team]=nil
            end
        end
    end
    function api.RefundOverbuild(team,money,material)
        local pending=pendingRefunds[team]
        if pending then money,material=money+pending.money,material+pending.material end
        payRefund(team,money,material)
    end
    local function uncount(id)
        local team=counted[id]
        if team then
            G.Propgandaservers[team]=math.max(0,(G.Propgandaservers[team] or 0)-1)
            counted[id]=nil
        end
    end
    local function paused(id)
        return G.SurveillancePaused and G.SurveillancePaused[id]
    end
    function api.SurveillanceChanged(id,disabled)
        if not servers[id] then return end
        if disabled then uncount(id) end
        if serverMoney then S.SetUnitResourcing(id,'umm',disabled and 0 or serverMoney) end
        if producers[id] then
            S.SetUnitResourcing(id,'ume',disabled and 0 or producers[id]*api.Factor(S.GetUnitTeam(id)))
        end
    end
    function api.Remove(id)
        uncount(id)
        counted[id],servers[id],producers[id],batches[id],completed[id],costDefs[id] = nil,nil,nil,nil,nil,nil
    end
    local function authorized(def,builder,team)
        if not builder or not alive(builder) then return false end
        local source=S.GetUnitDefID(builder)
        if def==fieldID then
            return source==names.operativepropagator.id and api.Side(team)=='antagon'
        end
        return safehouses[source]
    end
    function api.Track(id,defID,team,builder)
        api.Remove(id)
        local oldID=G.UnitReplacement and G.UnitReplacement.oldID
        if oldID and S.GetUnitDefID(oldID)==defID and S.GetUnitRulesParam(oldID,'safehouse_invested_money') then
            api.SetInvestment(id,api.Investment(oldID))
        end
        local def = defs[defID]
        local base = tonumber((def.customParams or {}).mosaic_material_income) or 0
        if base>0 then producers[id]=base end
        if defID==serverDef then servers[id]=true end
        if policy.militaryNames[def.name] then
            costDefs[id]=defID
            setCost(id,defID,team)
        end
        if defID==serverDef then api.SurveillanceChanged(id,paused(id))
        elseif base>0 then S.SetUnitResourcing(id,'ume',base*api.Factor(team)) end
        if products[defID] then
            local _,_,_,_,built=S.GetUnitHealth(id)
            if authorized(defID,builder,team) and (built or 0)<1 then
                batches[id]={builder=builder,team=team,resource=products[defID]}
            else completed[id]=true end -- reload leftovers and orphan products never pay
        end
    end
    local function ready(id,team,product)
        if not alive(id) or S.GetUnitTeam(id)~=team or team==gaia then return false end
        local hp,_,stun,_,built=S.GetUnitHealth(id)
        return hp and hp>0 and (built or 0)>=1 and (stun or 0)<hp and (product==fieldID or S.GetUnitIsActive(id))
    end
    function api.CanCreate(def,builder,team)
        if not products[def] then return true end
        return authorized(def,builder,team) and ready(builder,team,def) or false
    end
    function api.BuildStep(builder,team,id,def,part)
        if not products[def] then return true end
        local batch=batches[id]
        return part>0 and batch and batch.builder==builder and batch.team==team and ready(builder,team,def) or false
    end
    function api.Finish(id,def,team)
        if not products[def] then return end
        local batch=batches[id]
        batches[id]=nil
        if batch and not completed[id] and batch.team==team and ready(batch.builder,team,def) then
            local deposit=batch.resource=='metal' and policy.trade.moneyDeposit or 0
            local amount=def==fieldID and field.material
                or (batch.resource=='energy' and api.BuyMaterialReturn(team) or policy.trade.receive)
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
        local factors,prices,reasons={},{},{}
        local pricesChanged=false
        for _,team in ipairs(S.GetTeamList()) do
            local side=api.Side(team)
            reasons[team]=api.Restriction(team,side)
            factors[team]=incomeFactors[reasons[team]]
            prices[team]=militaryMultiplier(team,side)
            if lastPrices[team]~=prices[team] then
                pricesChanged=true
                S.SetTeamRulesParam(team,'military_material_multiplier',prices[team],{allied=true})
                if G.morphHandler and G.morphHandler.RefreshMaterialPrices then
                    G.morphHandler.RefreshMaterialPrices(team)
                end
            end
            if lastFactors[team]~=factors[team] or lastReasons[team]~=reasons[team] then
                S.SetTeamRulesParam(team,'material_income_factor',factors[team],{allied=true})
                S.SetTeamRulesParam(team,'material_income_reason',reasons[team],{allied=true})
                S.SetTeamRulesParam(team,'material_buy_return',api.BuyMaterialReturn(team),{allied=true})
            end
        end
        for id,base in pairs(producers) do
            local team=S.GetUnitTeam(id)
            if alive(id) and lastFactors[team]~=factors[team] then
                S.SetUnitResourcing(id,'ume',servers[id] and paused(id) and 0 or base*(factors[team] or 1))
            end
        end
        if pricesChanged then
            for id,defID in pairs(costDefs) do
                local team=S.GetUnitTeam(id)
                if prices[team] and lastPrices[team]~=prices[team] and alive(id) then
                    setCost(id,defID,team)
                end
            end
        end
        lastFactors,lastPrices,lastReasons=factors,prices,reasons
        if frame%30~=0 then return end
        for team,pending in pairs(pendingRefunds) do
            payRefund(team,pending.money,pending.material)
        end
        -- Complete, owned servers count toward the network, including captures.
        for id in pairs(servers) do
            local hp,_,_,_,built=S.GetUnitHealth(id)
            if hp and hp>0 and (built or 0)>=1 and not counted[id] and not paused(id) then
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
