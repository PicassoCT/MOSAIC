-- MOSAIC-specific managers. Decisions use owned units, visible enemies and
-- public objective state and known starting positions. All command submission
-- goes through framework.lua.
function CreateMosaicStrategy(teamID, allyTeamID, side)
    local S={}
    local difficulty=gadget.difficulty or "medium"
    local hard=difficulty=="hard" or difficulty=="impossible"
    local caps={servers=hard and 4 or 3, operatives=hard and 4 or 3,
        assets=hard and 3 or 2, scouts=2, combat=hard and 12 or 8, agents=2}
    local safe=side.."safehouse"
    local operative=side=="antagon" and "operativepropagator" or "operativeinvestigator"
    local assembly=side.."assembly"
    local gaia=Spring.GetGaiaTeamID()
    local expansionPolicy=VFS.Include("luarules/configs/prometheus/expansion.lua")
    if not gadget.expansionTerrain then
        gadget.expansionTerrain=VFS.Include("luarules/gadgets/prometheus/expansion_terrain.lua")(expansionPolicy)
    end
    local terrain=gadget.expansionTerrain
    local coast=VFS.Include("luarules/gadgets/prometheus/operative_coast.lua")(terrain)
    local expansion=VFS.Include("luarules/gadgets/prometheus/expansion.lua")(teamID,gaia,terrain,expansionPolicy)
    local spGetUnitCommands=Spring.GetUnitCommands
    local spGetUnitIsBuilding=Spring.GetUnitIsBuilding
    local spGetUnitPosition=Spring.GetUnitPosition
    local spGetUnitTeam=Spring.GetUnitTeam
    local spGetUnitIsCloaked=Spring.GetUnitIsCloaked
    local spGetUnitIsActive=Spring.GetUnitIsActive
    local spGetUnitIsStunned=Spring.GetUnitIsStunned
    local spGetUnitRulesParam=Spring.GetUnitRulesParam
    local spGetTeamRulesParam=Spring.GetTeamRulesParam
    local caution=VFS.Include("luarules/gadgets/prometheus/unit_caution.lua")(allyTeamID)
    local adaptation=VFS.Include("luarules/gadgets/prometheus/adaptation.lua")(teamID,gaia,caps)
    local doctrine=VFS.Include("luarules/gadgets/prometheus/endgame.lua")()
    local balance,healthyCombat=0,0
    local productionCapacity=VFS.Include("luarules/gadgets/prometheus/production_capacity.lua")()
    local containment=VFS.Include("luarules/gadgets/prometheus/containment.lua")(side,terrain)
    local objectivePolicy=VFS.Include("luarules/configs/prometheus/objectives.lua")
    local launchProgram=VFS.Include("luarules/gadgets/prometheus/launch_program.lua")(side,objectivePolicy)
    local security=VFS.Include("luarules/gadgets/prometheus/security.lua")(side)
    local strategicSeparation=VFS.Include("luarules/configs/strategic_separation.lua")
    local strategicSites={}
    local strategicPartners -- viable counterpart sites when establishing the first facility
    local productionIntel=VFS.Include("luarules/gadgets/prometheus/production_intel.lua")(objectivePolicy)
    local revealIntel=VFS.Include("luarules/gadgets/prometheus/reveal_intel.lua")(objectivePolicy,teamID,gaia)
    local raidJobs={}
    local containmentPolicy=VFS.Include("luarules/configs/prometheus/containment.lua")
    local counters={
        air={"ground_truck_rocket","ground_turret_rocket","air_copter_mg","ground_walker_mg"},
        armor={"air_copter_antiarmor","ground_walker_drone"},
        raids={"operativeasset","ground_walker_mg","air_copter_mg"},
        fortified={"ground_walker_drone","air_copter_antiarmor","ground_walker_flame"},
        expansion={"operativeasset","ground_walker_mg"},
        balanced={},
    }
    local morphs=VFS.Include("luarules/configs/side_morph_defs/"..(side=="antagon" and "Antagon" or "Protagon")..".lua")
    local morphOptions=morphs[safe] or {}
    local ew=VFS.Include("luarules/gadgets/prometheus/electronic_warfare.lua")(side,allyTeamID,objectivePolicy,morphOptions)
    local materialPolicy=VFS.Include('luarules/configs/material_economy.lua')
    local helionPolicy=VFS.Include('luarules/configs/helion.lua')
    local standoffPolicy=VFS.Include("luarules/configs/eye_for_an_eye.lua")
    local standoffMilitary={}
    for name in pairs(standoffPolicy.mobileMilitary) do
        if UnitDefNames[name] and not standoffPolicy.defensiveExceptions[name] then
            standoffMilitary[UnitDefNames[name].id]=true
        end
    end
    local frame=0
    local owned,ready,counts={}, {}, {}
    local pending,orders,settings,missions,visited,blockedSites={}, {}, {}, {}, {}, {}
    local siteRetryPolicy={baseDelay=1800,maxDelay=18000}
    local houses,targets,threats={}, {}, {}
    local publicObjectives,publicDrops,observers={},{},{}
    local surveyedSectors={}
    local sectorSize=math.max(512,math.max(Game.mapSizeX,Game.mapSizeZ)/6)
    local sectorPenalty=Game.mapSizeX^2+Game.mapSizeZ^2
    local function sector(p) return math.floor(p.x/sectorSize)..":"..math.floor(p.z/sectorSize) end
    local budgetM,budgetE,debt=0,0,0
    local trade=materialPolicy.trade
    local salesOrdered,peakDebt=0,0
    local ownedWalkers,travellers={},{}
    local diagnostics={ticks=0,queued=0,rejected=0,economy="not started",recon="not started",tactics="not started"}
    local nextReport=0
    local home={x=Game.mapSizeX/2,z=Game.mapSizeZ/2}
    local economicNames={[safe]=true,propagandaserver=true,[assembly]=true,[materialPolicy.smuggler.name]=true}
    economicNames[ew.producer]=true
    if side=='protagon' then
        economicNames[helionPolicy.morphFrom]=true
        economicNames[helionPolicy.name]=true
    end
    for name in pairs(objectivePolicy.infrastructure) do economicNames[name]=true end
    local specialistNames={[operative]=true,operativeasset=true,civilianagent=true,air_copter_scoutlett=true}
    specialistNames[objectivePolicy.transport]=true
    specialistNames[objectivePolicy.payload]=true
    for name in pairs(ew.software) do specialistNames[name]=true end
    specialistNames[ew.taxi]=true
    local function definition(id) return UnitDefs[Spring.GetUnitDefID(id) or -1] end
    local function alive(id) return id and Spring.ValidUnitID(id) and not Spring.GetUnitIsDead(id) end
    local function position(id)
        local x,y,z=spGetUnitPosition(id)
        if x then return {x=x,y=y,z=z} end
    end
    local function distance(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end
    local counter=objectivePolicy.counterHelion
    local battery,visibleBattery
    local spIsPosInLos=Spring.IsPosInLos
    if side=='antagon' then
        function S.HelionBeam(x,y,z,tx,ty,tz,owner)
            if owner and not Spring.AreTeamsAllied(teamID,owner)
                and (spIsPosInLos(x,y,z,allyTeamID) or spIsPosInLos(tx,ty,tz,allyTeamID)) then
                battery={x=x,y=y,z=z,expires=frame+counter.memory}
            end
        end
    end
    local zapPolicy=gadget.zapperPolicy
    local zap=VFS.Include("luarules/gadgets/prometheus/zapper.lua")(zapPolicy,teamID,allyTeamID,gaia,distance,position)
    local function siteDistance(id,site)
        local x,_,z=spGetUnitPosition(id)
        if x then return math.sqrt((x-site.x)^2+(z-site.z)^2) end
    end
    local function mobile(def) return (def.speed or 0)>0 and not (def.customParams or {}).isupgrade end
    local function house(def)
        local n=def.name
        return (n:find("^house_asian") or n:find("^house_western") or n:find("^house_arab"))
            and not n:find("hologram") and not n:find("decal") and not n:find("ruin")
    end
    local function canBuild(id,defID)
        if Spring.GetGameRulesParam and Spring.GetGameRulesParam("standoff_active")==1
            and side=="protagon" and standoffMilitary[defID] then return false end
        for _,opt in ipairs((definition(id) or {}).buildOptions or {}) do if opt==defID then return true end end
        return false
    end
    local function afford(m,e)
        return budgetM>=(m or 0) and budgetE>=(e or 0)
    end
    local function reserve(m,e) budgetM=budgetM-(m or 0);budgetE=budgetE-(e or 0) end
    local function materialCost(def,base)
        local cost=base or def.energyCost or 0
        if side~='protagon' or not materialPolicy.militaryNames[def.name] then return cost end
        return cost*(spGetTeamRulesParam(teamID,'military_material_multiplier') or materialPolicy.protagonMaterialMultiplier)
    end
    local spGetUnitTransporter=Spring.GetUnitTransporter
    local function issue(id,cmd,params,options)
        if not GiveOrderToUnit(id,cmd,params,options or {}) then
            diagnostics.rejected=diagnostics.rejected+1
            return false
        end
        diagnostics.queued=diagnostics.queued+1
        return true
    end
    local travel=VFS.Include("luarules/gadgets/prometheus/operative_travel.lua")(coast,teamID,issue)
    local function chuteBudget(id,chute,cmd,commit)
        if debt>0 or not canBuild(id,chute.id) then return false end
        local build=cmd<0 and UnitDefs[-cmd]
        local m,e=chute.metalCost or 0,materialCost(chute)
        if not afford(m+(build and build.metalCost or 0),e+(build and materialCost(build) or 0)) then return false end
        if commit then reserve(m,e) end
        return true
    end
    local function busy(id)
        if pending[id] then return true end
        local def=definition(id)
        local q=def and def.isFactory and Spring.GetFactoryCommands(id,0) or spGetUnitCommands(id,0)
        if type(q)=="table" then return #q>0 end
        return (q or 0)>0
    end
    local function canCommand(id)
        return ready[id] and not travel.active[id] and spGetUnitRulesParam(id,"standoff_withdrawing")~=1
            and not gadget.betrayalContacts[id]
            and spGetUnitRulesParam(id,"betrayal_runner")~=1 and not spGetUnitTransporter(id)
    end
    local function available(id)
        return not caution.Paused(id,frame) and canCommand(id)
    end
    local function send(id,cmd,params,job,force)
        if not canCommand(id) then return false end
        if cmd==CMD.CLOAK and params[1]==1 and travel.CloakBlocked(id,frame) then return false end
        -- Guard duty and ordinary tactics share one veto. No automatic
        -- retargeting of Gaia traffic, even after an assignment changes.
        if cmd==CMD.ATTACK and caution.walkers[definition(id).name] then
            local target=params[1]
            if (spGetUnitTeam(target)==gaia and not security.ConvoyAttacker(target,frame) and (debt>0 or spGetUnitRulesParam(target,"objective_protagon")==nil
                or spGetUnitRulesParam(target,"objective_destroyed")==1))
                or not caution.Progress(target,frame) then
                send(id,CMD.STOP,{},"defend without collateral")
                return false
            end
        end
        local signature=tostring(cmd)..":"..table.concat(params or {},",")
        local instantaneous=cmd==CMD.CLOAK or cmd==CMD.FIRE_STATE or cmd==CMD.MOVE_STATE
        local last=instantaneous and settings[id] and settings[id][cmd] or (not instantaneous and orders[id])
        if not force and last and last.signature==signature and (busy(id) or frame-last.frame<300) then return true end
        -- Plan only after duplicate suppression. Keep the final destination
        -- as the job signature so revisiting tactics does not clear the queue.
        local options,staged={},false
        local destination
        if (cmd==CMD.MOVE or cmd==CMD.FIGHT or cmd<0) and params and params[3] then
            local def=definition(id)
            if def and zapPolicy.operatives[def.id] then
                local p=position(id)
                if not p then return false end
                destination={x=params[1],z=params[3]}
                -- A distant build implicitly walks the builder to the site.
                -- Do not let the economy override a wounded unit's retreat.
                local needsWalk=cmd>=0 or distance(p,destination)>(def.buildDistance or 90)^2
                if cmd<0 and needsWalk and not travel.Fit(id) then return false end
                if travel.Exposed(id,def,p,destination.x,destination.z) then
                    send(id,CMD.CLOAK,{1},"seek cover")
                    -- Do not strand an exposed casualty in combat waiting for
                    -- cloak. Withdraw locally if the first leg is dry.
                    if job=="retreat wounded unit" and not (last and last.job=="local withdrawal") then
                        local leg=coast.Withdraw(def,p,destination)
                        if leg then return send(id,CMD.MOVE,leg,"local withdrawal") end
                    end
                    return false
                end
                local via,waiting,crossing
                if needsWalk then
                    via,waiting,crossing=coast.Plan(id,def,p,destination,frame)
                end
                if waiting then return false end
                if crossing then
                    staged=travel.Begin(id,def,p,cmd,params,job,crossing,frame,chuteBudget)
                    if staged==false then return false end
                elseif via then
                    for _,point in ipairs(via) do
                        if not issue(id,CMD.MOVE,point,options) then return false end
                        options={"shift"}
                    end
                end
            end
        end
        if not staged and not issue(id,cmd,params,options) then return false end
        local record={signature=signature,frame=frame,job=job,destination=destination}
        if instantaneous then
            settings[id]=settings[id] or {};settings[id][cmd]=record
        else orders[id]=record end
        return true
    end
    local function productionBusy(id)
        if travel.active[id] then return true end
        if raidJobs[id] and (frame<raidJobs[id].expires or spGetUnitRulesParam(id,"raid_active")==1) then return true end
        if pending[id] then return true end
        if not busy(id) then return false end
        local job=orders[id] and orders[id].job or ""
        return not (job=="recover dead drop" or job:find("scout") or job:find("recon") or job:find("raid") or job:find("defend"))
    end
    local function count(name) return counts[name] or 0 end
    local function risk(p,radius)
        local value=0
        for _,enemy in ipairs(threats) do
            if distance(p,enemy.pos)<radius*radius then value=value+enemy.power end
        end
        return value
    end
    local function combatUnit(def)
        return mobile(def) and not specialistNames[def.name] and #(def.weapons or {})>0
    end
    local function reviewTravel()
        travel.escalated=adaptation.tier>0
        for _,id in ipairs(travellers) do
            local trip=travel.active[id]
            local def=definition(id)
            if def and zapPolicy.operatives[def.id] and (trip or ready[id]) then
                local p=position(id)
                local cancelled=false
                if trip then
                    local result=p and not gadget.betrayalContacts[id] and
                        spGetUnitRulesParam(id,"betrayal_runner")~=1 and travel.Advance(id,def,p,frame,chuteBudget)
                    if type(result)=="table" then
                        cancelled=not send(id,result.cmd,result.params,result.job,true)
                    elseif not result then cancelled=true end
                elseif p and canCommand(id) then
                    local order=orders[id]
                    local dest=order and order.destination
                    if travel.Rescue(id,def,p,frame,dest) then
                        pending[id],orders[id],ready[id]=nil,nil,nil
                    elseif dest and (not spGetUnitIsBuilding or not spGetUnitIsBuilding(id)) and
                        ((pending[id] and distance(p,dest)>(def.buildDistance or 90)^2 and not travel.Fit(id))
                        or travel.Exposed(id,def,p,dest.x,dest.z)) then
                        cancelled=true
                    end
                end
                if cancelled then
                    travel.Forget(id)
                    pending[id],orders[id]=nil,nil
                    if canCommand(id) then
                        if p and not travel.Rescue(id,def,p,frame) then
                            send(id,CMD.STOP,{},"abandon exposed journey",true)
                            if def.canCloak then send(id,CMD.CLOAK,{1},"seek cover") end
                        end
                        ready[id]=nil -- no immediate reissue in this decision tick
                    end
                end
            end
        end
    end
    local function observeVisible(id,def,pos,enemy,convoyAttacker)
        local hijacked=ew.active and ew.Hijacked(id,def.name)
        local power=math.max(1,(def.metalCost or 100)/500)
        if convoyAttacker or hijacked or #(def.weapons or {})>0 then
            threats[#threats+1]={id=id,pos=pos,power=power,def=def,convoyAttacker=convoyAttacker}
        end
        local value=economicNames[def.name] and 8 or (def.name:find("safehouse") and 10 or 3)
        value=objectivePolicy.productionValues[def.name] or value
        if def.name:find("operative") then value=10 end
        local target={id=id,pos=pos,value=hijacked and 12 or value,def=def,kind="enemy",hijacked=hijacked}
        targets[#targets+1]=target
        if enemy then
            zap.Observe(target)
            -- This branch already requires our own LOS. Never
            -- query hidden cameras, enemy orders or private LOS.
            local check=def.name=="checkpoint" and containmentPolicy.revealRadius
            local sight=math.max(def.losRadius or 0,check or 0)
            if sight>0 and (not def.onOffable or not spGetUnitIsActive or spGetUnitIsActive(id))
                and not spGetUnitIsStunned(id) then
                observers[#observers+1]={pos=pos,range2=sight^2,check=check and check^2}
            end
        end
        if side=='antagon' and enemy and def.name==helionPolicy.name
            and (not visibleBattery or distance(home,pos)<distance(home,visibleBattery.pos)) then
            visibleBattery=target
        end
    end
    local function scan()
        healthyCombat=0
        zap.Begin()
        visibleBattery=nil
        owned=Spring.GetTeamUnits(teamID) or {};table.sort(owned)
        ready,counts,ownedWalkers,travellers={},{},{},{}
        for _,id in ipairs(owned) do
            local def=definition(id)
            if def and alive(id) then
                counts[def.name]=count(def.name)+1
                if zapPolicy.operatives[def.id] then travellers[#travellers+1]=id end
                if caution.walkers[def.name] then ownedWalkers[#ownedWalkers+1]=id end
                local hp,maxHP,paralyze,_,built=Spring.GetUnitHealth(id)
                if hp and (built or 0)>=1 and (paralyze or 0)<hp then
                    ready[id]=true
                    if side=="antagon" and maxHP and hp>=maxHP*.4 and combatUnit(def) and available(id) then
                        healthyCombat=healthyCombat+1
                    end
                end
                local order=orders[id]
                if zapPolicy.operatives[def.id] and order and order.job=="covert sabotage" then
                    -- A moving ground target can lead a cloaked agent away
                    -- from its other jobs. Bound attempts to ten seconds.
                    local target=zap.Approach(id)
                    if target then
                        zap.Claim(target)
                        if frame-order.frame>=300 or (hp and maxHP and hp<maxHP*.4) then
                            send(id,CMD.STOP,{},"cancel stalled sabotage",true)
                        end
                    end
                end
                local p=pending[id]
                local paused=def.isFactory and spGetUnitRulesParam(id,"surveillance_paused")==1
                if paused then ready[id]=nil end
                if p and def.id~=p.source then
                    pending[id]=nil -- completed morph or recycled ID
                elseif p and paused then
                    p.expires=math.max(p.expires,frame+1800)
                elseif p and p.morph and spGetUnitIsBuilding then
                    -- A resource shortage can stretch an upgrade beyond its nominal
                    -- duration. Only progress on the requested product buys more time.
                    local product=spGetUnitIsBuilding(id)
                    local upgradeDef=product and definition(product)
                    if upgradeDef and upgradeDef.name==p.morph then
                        local _,_,_,_,progress=Spring.GetUnitHealth(product)
                        if progress and progress>(p.progress or 0) then
                            p.progress=progress
                            p.expires=math.max(p.expires,frame+1800)
                        end
                    end
                end
            end
        end
        for id,p in pairs(pending) do
            if p.progressDistance and alive(id) then
                -- A long crossing can take minutes. Walking the same stretch
                -- twice must never renew the construction deadline.
                local remaining=siteDistance(id,p.pos)
                p.remaining=remaining
                if remaining and remaining<=p.progressDistance-64 then
                    p.progressDistance=remaining
                    p.expires=frame+1800
                end
                if p.smuggler and remaining and remaining<=256 then
                    -- UnitCreated clears this job as soon as construction starts.
                    p.expires=math.min(p.expires,frame+450)
                end
            end
            if not alive(id) or spGetUnitTeam(id)~=teamID then
                pending[id]=nil
            elseif travel.active[id] then
                -- The crossing controller has its own approach/build deadlines.
                -- Do not release the reserved site while still airborne.
                p.expires=math.max(p.expires,frame+450)
                counts[p.target]=count(p.target)+1
            elseif frame>p.expires then
                -- No creation/progress before deadline: release the job and choose
                -- another building, rather than leaving the producer idle forever.
                local siteKey=p.house or p.smuggler
                if siteKey then
                    local failure=blockedSites[siteKey] or {failures=0}
                    failure.failures=failure.failures+1
                    failure.retryFrame=frame+math.min(siteRetryPolicy.maxDelay,
                        siteRetryPolicy.baseDelay*2^math.min(4,failure.failures-1))
                    blockedSites[siteKey]=failure
                    local queue=spGetUnitCommands(id,1)
                    local head=type(queue)=="table" and queue[1]
                    Spring.Echo('Prometheus team '..teamID..': expansion site '..siteKey
                        ..' stalled; attempts='..failure.failures..'; retry_after='..failure.retryFrame
                        ..' builder='..id..' distance='..math.floor(p.remaining or -1)
                        ..' command='..tostring(head and head.id or 'idle'))
                end
                send(id,CMD.STOP,{},"cancel stalled production",true)
                pending[id]=nil
            else
                counts[p.target]=count(p.target)+1
                if p.morph then
                    local sourceName=UnitDefs[p.source].name
                    counts[sourceName]=math.max(0,count(sourceName)-1)
                end
            end
        end
        budgetM=Spring.GetTeamResources(teamID,"metal") or 0
        budgetE=Spring.GetTeamResources(teamID,"energy") or 0
        debt=spGetTeamRulesParam(teamID,"collateral_debt") or 0
        peakDebt=math.max(peakDebt,debt)
        for _,id in ipairs(owned) do
            if ready[id] and economicNames[definition(id).name] then home=position(id) or home;break end
        end
        houses,targets,threats={}, {}, {}
        publicObjectives,publicDrops,observers={},{},{}
        ew.Begin(frame,debt,budgetM,budgetE,owned,ready,pending,definition)
        local all=Spring.GetAllUnits() or {};table.sort(all)
        for _,id in ipairs(all) do
            local t=spGetUnitTeam(id)
            local neutral=t==gaia
            local enemy=t and t~=gaia and not Spring.AreTeamsAllied(t,teamID)
            local convoyAttacker=(neutral or enemy) and security.ConvoyAttacker(id,frame)
            -- Explicit LOS guard even when the host is a full-view spectator.
            local los=(enemy or convoyAttacker) and Spring.GetUnitLosState(id,allyTeamID)
            local visible=los==true or (type(los)=="table" and los.los)
            if neutral or visible then
                local def=definition(id)
                local neutralTaxi=neutral and def and def.name==ew.taxi
                local pos
                if neutralTaxi then
                    if ew.active then ew.ObserveTaxi(id,position) end
                else
                    pos=position(id)
                end
                if def and pos then
                    if neutral and house(def) then houses[#houses+1]={id=id,pos=pos,def=def} end
                    if neutral and def.name=="deaddropicon" then
                        local expires=spGetUnitRulesParam(id,"betrayal_drop_expires")
                        if expires and expires>frame and visited["drop"..id]~=expires then
                            publicDrops[#publicDrops+1]={id=id,pos=pos,expires=expires}
                        end
                    end
                    if visible and ew.software[def.name] then
                        -- Software cannot be countered by ordinary combat orders.
                        if ew.active and not spGetUnitIsCloaked(id) then ew.ObserveSoftware(def.name,pos) end
                    elseif visible and not spGetUnitIsCloaked(id)
                        and not (zapPolicy.machines[def.id] and zap.Disabled(id)) then
                        observeVisible(id,def,pos,enemy,convoyAttacker)
                    elseif neutral then
                        local defender=spGetUnitRulesParam(id,"objective_protagon")
                        local destroyed=spGetUnitRulesParam(id,"objective_destroyed")==1
                        if defender~=nil then
                            publicObjectives[#publicObjectives+1]=pos
                            local ours=(defender==1)==(side=="protagon")
                            -- The objective gadget flips the beneficiary when it creates a destroyed marker.
                            if not ours then
                                targets[#targets+1]={id=id,pos=pos,value=6+(spGetUnitRulesParam(id,"objective_income") or 0),
                                    def=def,kind="objective",restore=destroyed,restoreRadius=spGetUnitRulesParam(id,"objective_restore_radius") or 220}
                            end
                        elseif spGetUnitRulesParam(id,"objective_security_site") and
                            (function() local l=Spring.GetUnitLosState(id,allyTeamID);return l==true or (type(l)=="table" and l.los) end)() then
                            threats[#threats+1]={id=id,pos=pos,power=math.max(1,(def.metalCost or 500)/500),def=def}
                        end
                    end
                end
            end
        end
        if visibleBattery then
            local p=visibleBattery.pos
            battery={x=p.x,y=p.y,z=p.z,expires=frame+counter.memory}
        elseif battery and (frame>=battery.expires or spIsPosInLos(battery.x,battery.y,battery.z,allyTeamID)) then
            -- A fresh look at an empty site invalidates the lead. Never
            -- query a remembered enemy ID after it drops out of sight.
            battery=nil
        end
        table.sort(houses,function(a,b) return a.id<b.id end)
        local ownedSites={}
        for _,id in ipairs(owned) do
            if economicNames[definition(id).name] then
                local p=position(id)
                for _,h in ipairs(houses) do if p and distance(p,h.pos)<180^2 then ownedSites[h.id]=true end end
            end
        end
        local graphLeads,graphContacts=revealIntel.Targets(GG and GG.RevealedGraphSnapshot,houses,ownedSites,frame,targets)
        local leads=productionIntel.Observe(targets,houses,frame,ownedSites,graphLeads)
        diagnostics.revealedLeads=#graphLeads+#graphContacts
        diagnostics.productionLeads=#leads
        for _,lead in ipairs(leads) do targets[#targets+1]=lead end
        for _,contact in ipairs(graphContacts) do targets[#targets+1]=contact end
    end
    local function separated(name,p)
        return not strategicSeparation.opposite[name] or
            (p and strategicSeparation.Allows(name,p.x,p.z,strategicSites))
    end
    local function strategicSite(name,p)
        if not separated(name,p) then return false end
        if terrain.ready and strategicSeparation.opposite[name] then
            local hasPartner,reachable=false,false
            for _,partner in ipairs(strategicSites) do
                if partner.name==strategicSeparation.opposite[name] then
                    hasPartner=true
                    if terrain.Connected(p,partner)~=false then reachable=true end
                end
            end
            if hasPartner and not reachable then return false end
        end
        if not strategicPartners or not strategicSeparation.opposite[name] then return true end
        for _,partner in ipairs(strategicPartners) do
            if distance(p,partner)>=strategicSeparation.minimumDistance^2
                and (not terrain.ready or terrain.Connected(p,partner)~=false) then return true end
        end
        return false
    end
    local function houseAvailable(h)
        for _,id in ipairs(owned) do
            local def=definition(id)
            local p=def and economicNames[def.name] and position(id)
            if p and distance(p,h.pos)<180^2 then return false end
        end
        for _,p in pairs(pending) do if p.house==h.id then return false end end
        local failure=blockedSites[h.id]
        return (not failure or failure.retryFrame<=frame) and risk(h.pos,650)<2
    end
    local function site(builder,upgradeName)
        local origin=position(builder)
        if not origin then return end
        local candidates,assets,partners={}, {}, {}
        for _,id in ipairs(owned) do
            local def=definition(id)
            local p=def and economicNames[def.name] and position(id)
            if p then assets[#assets+1]=p end
        end
        for _,id in ipairs(owned) do
            local pendingSite=pending[id]
            if pendingSite and pendingSite.house and pendingSite.pos then
                local occupied=false
                for _,p in ipairs(assets) do if distance(p,pendingSite.pos)<180^2 then occupied=true;break end end
                if not occupied then assets[#assets+1]=pendingSite.pos end
            end
        end
        for _,p in ipairs(strategicSites) do
            if p.name==strategicSeparation.opposite[upgradeName] then partners[#partners+1]=p end
        end
        for _,h in ipairs(houses) do
            if houseAvailable(h) and strategicSite(upgradeName,h.pos) then
                local y=Spring.GetGroundHeight(h.pos.x,h.pos.z)
                local def=UnitDefNames[safe]
                if def and Spring.TestBuildOrder(def.id,h.pos.x,y,h.pos.z,0)>0 then
                    candidates[#candidates+1]=h
                end
            end
        end
        local scores,details=expansion.Evaluate(origin,candidates,assets,publicObjectives,partners)
        local best,score,bestFailures
        for _,h in ipairs(candidates) do
            if scores[h.id] then
                local failure=blockedSites[h.id]
                local exposure=risk(h.pos,1000)
                local s=scores[h.id]+exposure*800
                if doctrine.surviving then
                    -- Prefer a separate low-risk district, preserving all hard
                    -- connectivity, placement and launch separation checks.
                    s=s+exposure*2400+4000*(details[h.id] and details[h.id].concentration or 0)
                end
                local failures=failure and failure.failures or 0
                -- Try untested sites before recycling failed construction.
                if not score or failures<bestFailures or (failures==bestFailures and s<score) then
                    best,score,bestFailures=h,s,failures
                end
            end
        end
        if best then
            diagnostics.expansionSite=details[best.id]
            local detail=details[best.id]
            diagnostics.expansion="house "..best.id..(detail and (" district="..detail.district
                .." entrances="..detail.entrances.." width="..detail.width
                .." investment="..detail.concentration) or " terrain pending")
        else diagnostics.expansion="no reachable eligible house" end
        return best
    end
    local checkWall=VFS.Include("luarules/gadgets/prometheus/wall_access.lua")(safe,assembly)
    local function wallAllowed(slot)
        return checkWall(slot,owned,pending,houses)
    end
    local function build(id,name,h)
        if debt>0 and name~=trade.sell and name~="icon_cybercrime" then return false end
        local def=UnitDefNames[name]
        if not def or not canBuild(id,def.id) or productionBusy(id) then return false end
        if not afford(def.metalCost,materialCost(def)) then diagnostics.economy="waiting: resources for "..name;diagnostics.economyBlocker=diagnostics.economyBlocker or diagnostics.economy;return false end
        local params={}
        if not definition(id).isFactory then
            if not h then return false end
            params={h.pos.x,Spring.GetGroundHeight(h.pos.x,h.pos.z),h.pos.z,h.facing or 0}
        end
        if send(id,-def.id,params,"produce "..name) then
            pending[id]={target=name,source=definition(id).id,house=h and h.id,pos=h and h.pos,facing=h and h.facing,
                progressDistance=h and (h.smuggler or (h.id and name==safe)) and siteDistance(id,h.pos),
                containment=h and h.containment,security=h and h.security,smuggler=h and h.smuggler,expires=frame+1800}
            counts[name]=count(name)+1
            reserve(def.metalCost,materialCost(def))
            diagnostics.economy="building "..name
            return true
        end
        return false
    end
    local function upgrade(id,name)
        if debt>0 then return false end
        local dest=UnitDefNames[name]
        if not dest or busy(id) or not strategicSite(name,position(id)) then return false end
        local spec
        local sourceName=definition(id).name
        for _,opt in ipairs(morphs[sourceName] or {}) do if opt.into==name then spec=opt;break end end
        local energy=spec and materialCost(dest,spec.energy)
        if not spec or not afford(spec.metal,energy) then
            diagnostics.economy="waiting: upgrade resources for "..name;diagnostics.economyBlocker=diagnostics.economyBlocker or diagnostics.economy;return false
        end
        -- Use the command descriptor installed by UnitMorph. No assumptions
        -- about global GG in the unsynced realm or command ID allocation order.
        local command
        for _,desc in ipairs(Spring.GetUnitCmdDescs(id) or {}) do
            if desc.id>0 and desc.texture=="#"..dest.id and not desc.disabled then command=desc.id;break end
        end
        if not command then diagnostics.economy="waiting: morph menu for "..name;diagnostics.economyBlocker=diagnostics.economyBlocker or diagnostics.economy;return false end
        if send(id,command,{},"upgrade "..name) then
            pending[id]={target=name,source=definition(id).id,expires=frame+(spec.time+60)*30,
                morph=side..'_morph_'..sourceName..'_'..name}
            counts[name]=count(name)+1
            counts[sourceName]=math.max(0,count(sourceName)-1) -- conversion consumes its source building
            reserve(spec.metal,energy)
            diagnostics.economy="upgrading "..name
            return true
        end
        return false
    end
    local function nearestHome(p)
        local best,score=home,nil
        for _,id in ipairs(owned) do
            if ready[id] and economicNames[definition(id).name] then
                local q=position(id)
                local s=q and distance(p,q)+risk(q,650)*500000
                if s and (not score or s<score) then best,score=q,s end
            end
        end
        return best
    end
    local function move(id,p,job,cmd)
        local def=definition(id)
        local x=math.max(16,math.min(Game.mapSizeX-16,p.x))
        local z=math.max(16,math.min(Game.mapSizeZ-16,p.z))
        local y=Spring.GetGroundHeight(x,z)
        if not def.canFly and Spring.TestMoveOrder and not Spring.TestMoveOrder(def.id,x,y,z) then return false end
        return send(id,cmd or CMD.MOVE,{x,y,z},job)
    end
    local function securityContext()
        return {frame=frame,owned=owned,ready=ready,pending=pending,threats=threats,
            definition=definition,position=position,available=available,count=count,
            productionBusy=productionBusy,build=build,wallAllowed=wallAllowed,send=send,move=move,risk=risk,funded=afford,
            walkers=caution.walkers,busy=busy,job=function(id) return orders[id] and orders[id].job end}
    end
    local function borderSite(defID,builders,limit)
        local best,builder,score,bestFailures
        local groundHeight,buildPosition,testBuild = Spring.GetGroundHeight,Spring.Pos2BuildPos,Spring.TestBuildOrder
        local post=UnitDefs[defID]
        local halfWidth,halfDepth=post.xsize*4,post.zsize*4
        local function consider(x,z,adjacent)
            if x<halfWidth or z<halfDepth or x>Game.mapSizeX-halfWidth or z>Game.mapSizeZ-halfDepth then return end
            local y=groundHeight(x,z)
            if y<0 then return end
            x,y,z=buildPosition(defID,x,y,z,0)
            if not x or groundHeight(x,z)<0 or math.min(x,z,Game.mapSizeX-x,Game.mapSizeZ-z)>limit then return end
            local key='border '..x..','..z
            local failed=blockedSites[key]
            if failed and frame<failed.retryFrame then return end
            local failures=failed and failed.failures or 0
            if bestFailures and failures>bestFailures then return end
            local pos={x=x,z=z}
            local nearest,dist
            if adjacent then
                nearest,dist=adjacent.id,distance(adjacent.pos,pos)
            else
                for _,candidate in ipairs(builders) do
                    local d=distance(candidate.pos,pos)
                    if not dist or d<dist then nearest,dist=candidate.id,d end
                end
            end
            if not nearest or (failures==bestFailures and dist>=score) or risk(pos,650)>=2 then return end
            local result,feature=testBuild(defID,x,y,z,0)
            if not result or result<=1 or feature then return end
            best,builder,score,bestFailures={pos=pos,facing=0,smuggler=key},nearest,dist,failures
        end
        -- Already near the border? Start from here, including after a failed
        -- approach. Allow 64 units beyond the yard for the builder and
        -- disguise, within the propagator's 90 + 112 reach after snapping.
        local offset=math.max(halfWidth,halfDepth)+64
        for _,candidate in ipairs(builders) do
            local x,z=candidate.pos.x,candidate.pos.z
            if math.min(x,z,Game.mapSizeX-x,Game.mapSizeZ-z)<=limit+offset+8 then
                consider(x-offset,z,candidate);consider(x+offset,z,candidate)
                consider(x,z-offset,candidate);consider(x,z+offset,candidate)
            end
        end
        if bestFailures==0 then return best,builder end
        -- Try the usual line first. Search further inland or towards the
        -- edge only if that whole line is blocked, unsafe or under water.
        for _,inset in ipairs({192,320,112}) do
            if inset<=limit then
                for i=1,15 do
                    local x,z=Game.mapSizeX*i/16,Game.mapSizeZ*i/16
                    consider(inset,z);consider(Game.mapSizeX-inset,z)
                    consider(x,inset);consider(x,Game.mapSizeZ-inset)
                end
                if bestFailures==0 then return best,builder end
            end
        end
        return best,builder
    end
    local function smuggle()
        local cfg=materialPolicy.smuggler
        local post=UnitDefNames[cfg.name]
        if not post or not UnitDefNames[cfg.product] then return 'missing definitions' end
        local factor=spGetTeamRulesParam(teamID,'material_income_factor')
        if not factor then return 'waiting: income data' end
        if factor==1 then return 'normal supply' end
        if count(cfg.name)==0 then
            if not afford(post.metalCost,materialCost(post)) then return 'waiting: outpost funds' end
            local builders={}
            for _,id in ipairs(owned) do
                if available(id) and canBuild(id,post.id) and not productionBusy(id) then
                    local pos=position(id)
                    if pos then builders[#builders+1]={id=id,pos=pos} end
                end
            end
            if #builders==0 then return 'waiting: free propagator' end
            local site,builder=borderSite(post.id,builders,cfg.borderDistance)
            if not site then return 'waiting: safe buildable border' end
            if build(builder,cfg.name,site) then return 'ordered '..site.smuggler end
            return 'outpost order rejected'
        end
        for id,job in pairs(pending) do
            if job.smuggler then
                return 'travelling to '..job.smuggler..' builder='..id..' distance='..math.floor(job.remaining or -1)
            end
        end
        local status='outpost unfinished or unavailable'
        local batches=0
        for _,id in ipairs(owned) do
            if available(id) and definition(id).name==cfg.name then
                -- Use the previous planning tick's funding target. The old 2500
                -- ceiling stopped deliveries long before a warhead was affordable.
                if budgetE>=math.max(2500,diagnostics.supplyTarget or 0) then return 'stock sufficient' end
                if productionBusy(id) then status='outpost busy'
                elseif budgetM<cfg.batchMoney then status='waiting: batch funds'
                elseif build(id,cfg.product) then batches=batches+1
                else status='batch order rejected' end
            end
        end
        if batches>0 then return 'batches ordered '..batches end
        return status
    end
    -- The base alone takes seven minutes. Start while still at peace and
    -- keep the commitment if a production lead drops out of sight.
    local airspaceCommitted=false
    local function wantsAirspaceDefense()
        if side~='protagon' or not UnitDefNames[helionPolicy.name] then return false end
        if count('propagandaserver')==0 and count(helionPolicy.morphFrom)==0 then return false end
        airspaceCommitted=airspaceCommitted or count(helionPolicy.morphFrom)>0 or count(helionPolicy.name)>0
            or (spGetTeamRulesParam(teamID,'material_income_factor') or 1)>1
            or (count('propagandaserver')>=objectivePolicy.minimumServers and count(assembly)>0
                and (frame>=objectivePolicy.airspaceFrames or diagnostics.productionLeads>0))
        return airspaceCommitted and count(helionPolicy.name)==0
    end
    -- Citywide coverage makes a quiet location close to reinforcements more
    -- valuable than a central firing position. Compare only free owned hubs.
    local function chooseBase()
        local best, danger, support
        local reinforcements={}
        for _,id in ipairs(owned) do
            if ready[id] and definition(id).name==assembly then
                reinforcements[#reinforcements+1]=position(id)
            end
        end
        if #reinforcements==0 then reinforcements[1]=home end
        for _,id in ipairs(owned) do
            if definition(id).name==safe and available(id) and not busy(id) then
                local pos=position(id)
                if pos then
                    local exposure=risk(pos,1000)
                    local d=math.huge
                    for _,point in ipairs(reinforcements) do d=math.min(d,distance(pos,point)) end
                    if not best or exposure<danger or exposure==danger and d<support then
                        best,danger,support=id,exposure,d
                    end
                end
            end
        end
        return best
    end
    local function airspaceDefense()
        local cfg=helionPolicy
        if side~='protagon' or not UnitDefNames[cfg.name] then return 0,0 end
        if wantsAirspaceDefense() and count(cfg.morphFrom)>0 then
            for _,id in ipairs(owned) do
                if definition(id).name==cfg.morphFrom and available(id)
                    and not productionBusy(id) and upgrade(id,cfg.name) then break end
            end
            if count(cfg.name)==0 then
                return cfg.buildMoney,materialCost(UnitDefNames[cfg.name],cfg.buildMaterial)
            end
        end
        if count(cfg.name)==0 then return 0,0 end
        local armed=false
        for _,id in ipairs(owned) do
            if definition(id).name==cfg.name then
                local shots=spGetUnitRulesParam(id,'helion_intercepts') or 0
                if shots>0 then armed=true end
                if shots<cfg.capacity and available(id) then build(id,cfg.product) end
            end
        end
        if not armed and count(cfg.product)==0 then return cfg.chargeMoney,cfg.chargeMaterial end
        return 0,0
    end
    local function emergencySale()
        -- Use the ordinary safehouse queue and its deposit. Retain material
        -- for rebuilding and never start a second batch while one is pending.
        local reserve=UnitDefNames[safe].energyCost or 0
        if debt<=0 and budgetM>=trade.spend then return end
        if budgetE<trade.spend+reserve or budgetM<trade.moneyDeposit or count(trade.sell)>0
            or count(trade.buy)>0 then return end
        for _,id in ipairs(owned) do
            if definition(id).name==safe and available(id) and not busy(id) and build(id,trade.sell) then
                salesOrdered=salesOrdered+1
                return
            end
        end
    end
    -- A local purchase costs twice as much as the border route. Use one
    -- available Propagator near a safe house site during a supply shortage.
    local fieldOffsets={0,32,-32}
    local function fieldSite(def,pos)
        for _,offset in ipairs(fieldOffsets) do
            local x,y,z=Spring.Pos2BuildPos(def,pos.x+offset,Spring.GetGroundHeight(pos.x+offset,pos.z),pos.z,0)
            if x then
                local result,feature=Spring.TestBuildOrder(def,x,y,z,0)
                if result and result>1 and not feature then return {x=x,z=z} end
            end
        end
    end
    local function fieldPurchase(builders,keepMoney,target)
        local cfg=materialPolicy.fieldTrade
        local product=UnitDefNames[cfg.product]
        if not product or debt>0 or budgetE>=target or budgetM<keepMoney+cfg.money
            or count(cfg.product)>0 or count(trade.sell)>0 then return end
        local factor=spGetTeamRulesParam(teamID,'material_income_factor')
        if not factor or factor>=1 then return end
        local nearest,builder,score
        for _,id in ipairs(builders) do
            if not busy(id) and canBuild(id,product.id) then
                local p=position(id)
                if p then
                    for _,h in ipairs(houses) do
                        local d=distance(p,h.pos)
                        if d<400^2 and (not score or d<score) and risk(h.pos,400)==0 then
                            local site=fieldSite(product.id,h.pos)
                            if site then builder,nearest,score=id,site,d end
                        end
                    end
                end
            end
        end
        if builder then build(builder,cfg.product,{pos=nearest}) end
    end
    local function replaceOperatives()
        for _,id in ipairs(owned) do
            if count(operative)>=2 then break end
            if available(id) and definition(id).name==safe and not busy(id) then build(id,operative) end
        end
    end
    local function economy()
        diagnostics.economy="waiting: producers busy / roster at role limits"
        diagnostics.economyBlocker=nil
        emergencySale()
        local defenceM,defenceE=0,0
        if debt<=0 then
            if doctrine.surviving then replaceOperatives() end
            if side=="antagon" then diagnostics.smuggling=smuggle() end
            defenceM,defenceE=airspaceDefense()
        else
            if side=="antagon" then diagnostics.smuggling="waiting: collateral debt" end
            diagnostics.economyBlocker="waiting: collateral debt"
        end
        -- Hold the next defence payment out of the construction budget too.
        -- A second assembly must not consume the Helion morph or first shot.
        reserve(defenceM,defenceE)
        local desiredServers=math.min(caps.servers,1+math.floor(frame/5400)+math.min(2,caps.tier))
        -- Keep the supply floor. Extra income and conventional expansion
        -- can wait until both launch facilities and their cargo are funded.
        if doctrine.surviving then desiredServers=objectivePolicy.minimumServers end
        local wantsAssembly=not doctrine.surviving and count(assembly)<caps.assemblies and count("propagandaserver")>=2
        local wantsBase=wantsAirspaceDefense() and count(helionPolicy.morphFrom)==0
        local wantedUpgrade=launchProgram.Upgrade(count,frame,doctrine.surviving)
            or (wantsBase and helionPolicy.morphFrom)
            or (wantsAssembly and count(assembly)>=1 and assembly or nil)
            or count("propagandaserver")<desiredServers and "propagandaserver"
            or (wantsAssembly and assembly or nil)
        -- Keep one active recruitment hub while another converts. Upgrades
        -- require separate city buildings, not stacking everything at home.
        local desiredSafe=wantedUpgrade and 2 or 1
        local needsStrategicSite=false
        strategicPartners=nil
        if debt<=0 and strategicSeparation.opposite[wantedUpgrade] then
            local reservations={}
            for id,p in pairs(pending) do if p.morph then reservations[id]=p.target end end
            strategicSites=strategicSeparation.Collect(teamID,reservations)
            local opposite=strategicSeparation.opposite[wantedUpgrade]
            local hasPartner=false
            for _,s in ipairs(strategicSites) do if s.name==opposite then hasPartner=true;break end end
            if not hasPartner then
                -- Avoid putting the first factory in a central building from
                -- which every possible launcher host would be too close.
                strategicPartners={}
                local function partner(p)
                    if p and separated(opposite,p) then strategicPartners[#strategicPartners+1]=p end
                end
                for _,id in ipairs(owned) do
                    if definition(id).name==safe and not (pending[id] and pending[id].morph) then partner(position(id)) end
                end
                for _,p in pairs(pending) do if p.target==safe then partner(p.pos) end end
                for _,h in ipairs(houses) do
                    if houseAvailable(h) and Spring.TestBuildOrder(UnitDefNames[safe].id,
                        h.pos.x,Spring.GetGroundHeight(h.pos.x,h.pos.z),h.pos.z,0)>0 then partner(h.pos) end
                end
            end
            needsStrategicSite=true
            -- Include unfinished safehouses and builders already en route; do
            -- not order endless distant outposts while one is being established.
            for _,id in ipairs(owned) do
                if definition(id).name==safe and not (pending[id] and pending[id].morph)
                    and strategicSite(wantedUpgrade,position(id)) then needsStrategicSite=false;break end
            end
            for _,p in pairs(pending) do
                if p.target==safe and strategicSite(wantedUpgrade,p.pos) then needsStrategicSite=false;break end
            end
        else strategicSites={} end
        local builders={}
        for _,id in ipairs(owned) do
            if available(id) and not security.Reserved(id) and definition(id).name==operative then builders[#builders+1]=id end
        end
        if debt<=0 and (count(safe)<desiredSafe or needsStrategicSite) then
            for _,id in ipairs(builders) do
                if not productionBusy(id) then
                    local h=site(id,wantedUpgrade)
                    if h then
                        if build(id,safe,h) then needsStrategicSite=false;break end
                    else
                        diagnostics.economy=needsStrategicSite and "waiting: distant safe building for "..wantedUpgrade
                            or "waiting: unoccupied safe building"
                        diagnostics.economyBlocker=diagnostics.economy
                    end
                end
            end
        end
        local recruitmentHubs=0
        for _,id in ipairs(owned) do
            if ready[id] and definition(id).name==safe and not (pending[id] and pending[id].morph) then
                recruitmentHubs=recruitmentHubs+1
            end
        end
        if debt<=0 and wantedUpgrade and recruitmentHubs>=2 then
            if wantsBase then
                local id=chooseBase()
                if id then upgrade(id,wantedUpgrade) end
            else
                for _,id in ipairs(owned) do
                    if available(id) and definition(id).name==safe and upgrade(id,wantedUpgrade) then break end
                end
            end
        end
        -- Train roles instead of an unbounded cheapest-unit queue. Respect the
        -- current roster AND outstanding orders; never queue more than one job.
        local combatCount=0
        for _,id in ipairs(owned) do
            local def=definition(id)
            if def and combatUnit(def) then combatCount=combatCount+1 end
        end
        for _,p in pairs(pending) do
            local def=UnitDefNames[p.target]
            if def and combatUnit(def) then combatCount=combatCount+1 end
        end
        diagnostics.combatCount=combatCount
        diagnostics.productionCapped=combatCount>=caps.combat or count(operative)>=caps.operatives
            or count("operativeasset")>=caps.assets or count("air_copter_scoutlett")>=caps.scouts
            or count("civilianagent")>=caps.agents
        -- Bank the next economy step before optional replacements consume
        -- it. Otherwise one income server can be trapped funding small losses
        -- forever, without ever affording the next 2,000-metal safehouse.
        local reserveMetal,reserveEnergy=0,0
        if wantedUpgrade then
            if count(safe)<desiredSafe or needsStrategicSite then
                local def=UnitDefNames[safe]
                reserveMetal,reserveEnergy=def.metalCost or 0,def.energyCost or 0
            else
                for _,spec in ipairs(morphOptions) do
                    if spec.into==wantedUpgrade then reserveMetal,reserveEnergy=spec.metal or 0,spec.energy or 0;break end
                end
            end
        end
        budgetM,budgetE=budgetM+defenceM,budgetE+defenceE
        reserveMetal,reserveEnergy=reserveMetal+defenceM,reserveEnergy+defenceE
        local launchM,launchE=launchProgram.Update({frame=frame,teamID=teamID,owned=owned,ready=ready,
            count=count,definition=definition,available=available,canBuild=canBuild,build=build,
            position=position,send=send,funded=function(m,e) return budgetM-m>=reserveMetal and budgetE-e>=reserveEnergy end})
        -- The launch program must be able to pay its bill *after* protecting
        -- the next infrastructure purchase. Keep buying toward that same total.
        diagnostics.supplyTarget=reserveEnergy+launchE
        reserveMetal,reserveEnergy=math.max(reserveMetal,launchM),math.max(reserveEnergy,launchE)
        if side=='antagon' then fieldPurchase(builders,reserveMetal,diagnostics.supplyTarget) end
        diagnostics.reserveMetal,diagnostics.reserveEnergy=reserveMetal,reserveEnergy
        -- Protect launch construction before optional skirmish recruitment can
        -- consume its builder, defensive force or fortification budget.
        local securityState=securityContext()
        security.Update(securityState,reserveMetal,reserveEnergy,launchProgram.Courier())
        local armored,airborne=0,0
        for _,t in ipairs(threats) do
            if t.def.canFly then airborne=airborne+1 end
            if (t.def.metalCost or 0)>2000 then armored=armored+1 end
        end
        diagnostics.productionBusy=false
        for _,id in ipairs(owned) do
            local def=definition(id)
            if def.name==assembly and ready[id] and not diagnostics.productionBusy then
                diagnostics.productionBusy=busy(id)
            end
            if debt<=0 and available(id) and def.isFactory and not busy(id) then
                local choices={}
                -- Keep essential builders/scouting, then counter observed forces
                -- before filling optional specialist slots. Actual build menus
                -- and costs below still decide what this producer can supply.
                if count(operative)<2 then choices[#choices+1]=operative end
                if not doctrine.surviving and count("air_copter_scoutlett")<1 then choices[#choices+1]="air_copter_scoutlett" end
                if not doctrine.surviving and count("civilianagent")<1 then choices[#choices+1]="civilianagent" end
                for _,name in ipairs(security.Recruitment(securityState) or {}) do
                    -- The bounded security complement must still be recruited
                    -- when an older skirmish roster already fills its own cap.
                    choices[#choices+1]=name
                end
                -- Even in survival mode, leave room for a limited sortie.
                -- Ordinary funding and real menus below protect launch reserves.
                if battery and count(counter.aircraft)<counter.limit and combatCount<caps.combat then
                    choices[#choices+1]=counter.aircraft
                end
                if not doctrine.surviving then
                    if combatCount<caps.combat and count("propagandaserver")>=1 then
                        for _,name in ipairs(counters[adaptation.mode]) do
                            if count(name)<caps.counterPerType then choices[#choices+1]=name end
                        end
                    end
                    if count(operative)<caps.operatives then choices[#choices+1]=operative end
                    if count("air_copter_scoutlett")<caps.scouts then choices[#choices+1]="air_copter_scoutlett" end
                    if count("operativeasset")<caps.assets and count("propagandaserver")>=1 then choices[#choices+1]="operativeasset" end
                    if count("civilianagent")<caps.agents then choices[#choices+1]="civilianagent" end
                    if combatCount<caps.combat and count("propagandaserver")>=1 then
                        local roster=side=="antagon" and {"ground_walker_mg","ground_walker_drone","civilian_truck_mg","ground_walker_flame","air_copter_antiarmor"}
                            or {"ground_walker_mg","ground_truck_mg","air_copter_mg","air_copter_antiarmor"}
                        if armored>0 then table.insert(roster,1,"air_copter_antiarmor") end
                        if airborne>0 then table.insert(roster,1,"ground_truck_rocket") end
                        for _,name in ipairs(roster) do if count(name)<caps.rosterPerType then choices[#choices+1]=name end end
                    end
                end
                local materialShortfall=budgetE<reserveEnergy
                for _,name in ipairs(choices) do
                    local def=UnitDefNames[name]
                    if def and canBuild(id,def.id) and budgetM>=(def.metalCost or 0)+reserveMetal
                        and budgetE<materialCost(def)+reserveEnergy then materialShortfall=true end
                    local essential=(name==operative and count(operative)<2)
                        or (name=="civilianagent" and count(name)<1)
                        or (name=="air_copter_scoutlett" and count(name)<1)
                    local funded=def and budgetM-(def.metalCost or 0)>=reserveMetal
                        and budgetE-materialCost(def)>=reserveEnergy
                    if essential and defenceM>0 then
                        essential=def and afford((def.metalCost or 0)+defenceM,materialCost(def)+defenceE)
                    end
                    if essential or funded then
                        if build(id,name) then
                            if not specialistNames[name] then combatCount=combatCount+1 end
                            break
                        end
                    end
                end
                -- Use the mobilization purchase only when material blocks a
                -- planned job, while preserving the next infrastructure budget.
                if side=='protagon' and def.name==safe and materialShortfall and count(trade.sell)==0
                    and (spGetTeamRulesParam(teamID,'material_buy_return') or trade.receive)>trade.receive
                    and budgetM-trade.spend>=reserveMetal and count(trade.buy)==0 then
                    build(id,trade.buy)
                end
            end
        end
        -- Finite emergency cybercrime near a fresh city building. The icon's
        -- actual construction and resource costs are used, and each site has a
        -- recovery cooldown; it is never spammed as an infinite money exploit.
        if count("propagandaserver")==0 and (budgetM<2000 or budgetE<2000) and count("icon_cybercrime")==0 then
            for _,id in ipairs(builders) do
                if not busy(id) then
                    local p=position(id)
                    for _,h in ipairs(houses) do
                        if p and distance(p,h.pos)<400^2 and (visited["cyber"..h.id] or 0)<=frame then
                            if build(id,"icon_cybercrime",h) then visited["cyber"..h.id]=frame+7200;break end
                        end
                    end
                    break
                end
            end
        end
        return wantedUpgrade
    end
    local function scout(id)
        local p=position(id)
        if not p then return end
        local mission=missions[id]
        if mission then
            if distance(p,mission.pos)<140^2 or frame-mission.start>1200 or risk(mission.pos,600)>3 then
                visited[mission.site]=frame+3600
                surveyedSectors[mission.sector]=(surveyedSectors[mission.sector] or 0)+1
                missions[id]=nil
            else move(id,mission.pos,"reconnaissance");return end
        end
        local best,score
        for _,h in ipairs(houses) do
            if (visited[h.id] or 0)<=frame and risk(h.pos,650)<2 then
                local region=sector(h.pos)
                local assigned=false
                for _,m in pairs(missions) do if m.sector==region then assigned=true end end
                -- Prefer a new part of the city over another nearby building.
                -- The sector visit count survives individual-site cooldowns.
                local s=distance(p,h.pos)+(surveyedSectors[region] or 0)*sectorPenalty
                if not assigned and (not score or s<score) then best,score=h,s end
            end
        end
        if best then
            missions[id]={site=best.id,pos=best.pos,start=frame,sector=sector(best.pos)}
            move(id,best.pos,"scout city block")
            diagnostics.recon="scouting separate city sectors"
        else diagnostics.recon="waiting: no safe unexplored block" end
    end
    local function recon()
        diagnostics.recon="waiting: no available scouts"
        for _,id in ipairs(owned) do
            local def=definition(id)
            if available(id) and (def.name=="air_copter_scoutlett" or def.name=="civilianagent") then
                if risk(position(id) or home,500)>3 then move(id,nearestHome(position(id) or home),"withdraw scout")
                else scout(id) end
            end
        end
    end
    local function compatible(attacker,target)
        return not (attacker.name=="ground_truck_rocket" and not target.canFly)
            and not (attacker.name=="air_copter_antiarmor" and target.canFly)
    end
    local function selectTarget(p,role,group,assignments,attacker,attackerID)
        local best,score
        local concealed=role and #observers>0 and spGetUnitIsCloaked(attackerID)
        for _,t in ipairs(targets) do
            local eligible=t.restore or not role or (role=="raid" and t.kind=="production")
                or (role=="assassin" and (t.kind=="enemy" or t.kind=="network") and t.def.name:find("operative"))
            -- Suspected civilian hosts are investigated by raid operatives only.
            if t.kind=='production' and role~='raid' then eligible=false end
            if not t.restore and caution.walkers[attacker.name]
                and ((t.kind=='objective' and debt>0) or caution.Avoid(t.id,frame)) then eligible=false end
            -- Do not send anti-air trucks to shoot a ground building, or
            -- anti-armour gunships to intercept planes they cannot damage.
            if not t.restore and not compatible(attacker,t.def) then eligible=false end
            if role and t.def.canFly then eligible=false end
            if eligible and (assignments[t.id] or 0)<(role and 1 or (3+math.floor(adaptation.tier/2))) then
                local danger=risk(t.pos,650)
                if danger<=math.max(group*2,role and (attacker.metalCost or 500)/500*1.5 or 0) then
                    local d2=distance(p,t.pos)
                    if role then d2=coast.Cost(attacker,p,t.pos,d2) end
                    if role and d2>200^2 and #observers>0 then
                        -- Deliberate raids can justify exposure. Discount
                        -- approaches through a gate before choosing the target.
                        local checkpoint,watched=travel.Discovery(p,t.pos,observers)
                        if checkpoint then danger=danger+3
                        elseif watched and not concealed then danger=danger+objectivePolicy.deadDrop.watchedApproach end
                    end
                    local s=t.value/(1+d2/1000000+danger)
                    if doctrine.closing then s=doctrine.Priority(t)+s/(1+s) end
                    if not score or s>score then best,score=t,s end
                end
            end
        end
        return best,score or 0
    end
    local function homeThreatened()
        for _,t in ipairs(threats) do
            if distance(t.pos,home)<900^2 and spGetUnitTeam(t.id)~=gaia then return true end
        end
        return false
    end
    local function fortify(emergency)
        if side~='protagon' then return end
        local context={frame=frame,home=home,houses=houses,targets=targets,servers=count('propagandaserver'),
            metal=budgetM,energy=budgetE,reserveMetal=diagnostics.reserveMetal or 0,
            reserveEnergy=diagnostics.reserveEnergy or 0,builders={},guards={},structures={},pending={},
            build=build,wallAllowed=wallAllowed,move=move,risk=risk}
        for _,p in pairs(pending) do if p.containment then context.pending[p.containment]=true end end
        for _,id in ipairs(owned) do
            local def=definition(id)
            local pos=def and position(id)
            if pos then
                if containmentPolicy.structureNames[def.name] then
                    context.structures[#context.structures+1]={id=id,name=def.name,pos=pos,ready=ready[id]}
                elseif available(id) and not pending[id] and not security.Reserved(id) then
                    if def.name==operative and not productionBusy(id) then
                        context.builders[#context.builders+1]={id=id,pos=pos}
                    elseif containmentPolicy.guardNames[def.name] then
                        local hp,maxHP=Spring.GetUnitHealth(id)
                        if hp and maxHP and hp>=maxHP*.6 and risk(pos,500)<3 then
                            context.guards[#context.guards+1]={id=id,pos=pos}
                        end
                    end
                end
            end
        end
        context.emergency=emergency
        containment.Update(context)
        diagnostics.containment=containment.status
    end
    local function reviewWalkers()
        local resting=0
        for _,id in ipairs(ownedWalkers) do
            if canCommand(id) then
                -- Engine auto-acquisition can choose passing Gaia vehicles
                -- even when the strategy never issued an attack on them.
                if not (settings[id] and settings[id][CMD.FIRE_STATE]) then
                    send(id,CMD.FIRE_STATE,{0},"hold fire around civilians")
                end
                if caution.Observe(id,frame) then
                    send(id,CMD.STOP,{},"break off after civilian fine",true)
                    if security.Reserved(id) then send(id,CMD.MOVE_STATE,{1},"release launch move state") end
                    local p=position(id)
                    if p then move(id,nearestHome(p),"retreat after civilian fine") end
                end
                if caution.Paused(id,frame) then resting=resting+1 end
            end
        end
        diagnostics.resting=resting
    end
    local function deploy(u)
        local id,p=u.id,u.pos
        if u.target then
            return send(id,CMD.ATTACK,{u.target.id},"attack priority contact")
        end
        if not u.goal then return move(id,nearestHome(p),"defend reserve") end
        if u.role~="assault" then
            local best,d
            for _,t in ipairs(threats) do
                local gap=distance(t.pos,p)
                if gap<500^2 and distance(t.pos,u.goal)<700^2 and spGetUnitTeam(t.id)~=gaia
                    and compatible(u.def,t.def) and (not d or gap<d) then best,d=t,gap end
            end
            if best then return send(id,CMD.ATTACK,{best.id},"defend district") end
        end
        local job=u.role=="assault" and "attack formation" or "defend "..u.role
        local offset=64*(u.slot%3-1)
        local dest={x=u.goal.x+offset,z=u.goal.z+64*(math.floor((u.slot-1)/3)%3-1)}
        if distance(p,dest)<96^2 then
            if busy(id) then send(id,CMD.STOP,{},job) end
        elseif not move(id,dest,job) and not move(id,u.goal,job)
            and not (u.fallback and move(id,u.fallback,job)) then
            -- Do not keep chasing an obsolete contact through a blocked waypoint.
            if busy(id) then send(id,CMD.STOP,{},job) end
        end
    end
    local function counterBattery(u)
        if visibleBattery then
            return send(u.id,CMD.ATTACK,{visibleBattery.id},"attack Helion")
        end
        -- Fly within the drone's 640 sight range. Do not ground-fire into
        -- fog or require a ground route across a river to reach the site.
        local d=math.sqrt(distance(u.pos,battery))
        local k=d>counter.approach and counter.approach/d or 0
        return move(u.id,{x=battery.x+k*(u.pos.x-battery.x),
            z=battery.z+k*(u.pos.z-battery.z)},"attack Helion search")
    end
    -- A clue has the same distance and danger discounts as other targets.
    -- Allow for turns and a collection check before the public deadline.
    local function recoveryValue(u,drop)
        local policy=objectivePolicy.deadDrop
        local d2=distance(u.pos,drop.pos)
        if d2>policy.maxDistance^2 then return 0 end
        local time=(drop.expires-frame)/Game.gameSpeed
        local checkpoint,watched,arrival=travel.Discovery(u.pos,drop.pos,observers)
        if checkpoint then return 0 end
        local concealed=spGetUnitIsCloaked(u.id)
        local needCover=not concealed and (watched or travel.Exposed(u.id,u.def,u.pos,drop.pos.x,drop.pos.z))
        if needCover and (not u.def.canCloak or travel.CloakBlocked(u.id,frame)) then return 0 end
        local speed=(concealed or needCover) and policy.disguisedSpeed or u.def.speed
        local eta=math.sqrt(d2)*policy.etaMargin/speed+policy.pickupSeconds
        if eta>=time then return 0 end
        -- Share visible danger across candidates for this scan only.
        if not drop.danger then
            drop.danger=risk(drop.pos,policy.ambushRadius)>0 and math.huge or risk(drop.pos,650)
        end
        -- Ordinary sight cannot strip a disguise, but a civilian standing
        -- where a public cache disappears is a behavioural clue.
        local suspicion=arrival and policy.watchedPickup or (needCover and policy.watchedApproach or 0)
        return policy.value*(u.hp/u.maxHP)*(1-eta/time)/(1+d2/1000000+drop.danger+suspicion),needCover
    end
    -- Send one responder for the best net gain across the whole team. Price
    -- against the actual raid/assassination this unit would otherwise take.
    -- No access to the dossier, its former employer or hidden opponents.
    local function planRecovery(fighters,assignments)
        if doctrine.surviving then return end
        local policy=objectivePolicy.deadDrop
        local responder,cache,cover,gain=nil,nil,nil,policy.minGain
        for _,u in ipairs(fighters) do
            if u.pos and zapPolicy.operatives[u.def.id] and u.hp>=u.maxHP*policy.minHealth
                and not u.role and not u.withdraw and spGetUnitRulesParam(u.id,"raid_active")~=1
                and spGetUnitRulesParam(u.id,"betrayal_pending")~=1 then
                local role=u.def.name==operative and "raid" or "assassin"
                local target,alternative=selectTarget(u.pos,role,1,assignments,u.def,u.id)
                if not target or (not doctrine.closing and not objectivePolicy.infrastructure[target.producerName]) then
                    for _,drop in ipairs(publicDrops) do
                        local value,needCover=recoveryValue(u,drop)
                        local net=value-alternative
                        if net>gain and coast.Dry(u.pos,drop.pos) then
                            responder,cache,cover,gain=u,drop,needCover,net
                        end
                    end
                end
            end
        end
        if responder then responder.cache,responder.needCover=cache,cover end
    end
    local function tactics()
        local force={}
        local assignments={}
        local fighters={}
        for _,id in ipairs(owned) do
            local def=definition(id)
            local raid=raidJobs[id]
            local activeRaid=raid and spGetUnitRulesParam(id,"raid_active")==1
            local hp,maxHP=Spring.GetUnitHealth(id)
            if raid and ((frame>=raid.expires and not activeRaid) or not alive(raid.target) or (hp and maxHP and hp<maxHP*.4)) then
                -- A pending attack targets the surviving house. Retire only
                -- our matching order, leaving active raids and newer jobs alone.
                if not activeRaid and orders[id] and orders[id].job=="raid exposed network" and not pending[id] then
                    local queue=spGetUnitCommands(id,1)
                    local order=type(queue)=="table" and queue[1]
                    if order and order.id==CMD.ATTACK and order.params and order.params[1]==raid.target then
                        send(id,CMD.STOP,{},"cancel expired raid",true)
                    end
                end
                raidJobs[id]=nil;raid=nil
            end
            if not raid and hp and maxHP and maxHP>0 and mobile(def) and not pending[id]
                and not security.Reserved(id) and not containment.Reserved(id) and not launchProgram.Reserved(id)
                and available(id) then
                local job=orders[id] and orders[id].job or ""
                local agent=zapPolicy.operatives[def.id]
                local combat=combatUnit(def)
                -- Revisit tactical orders without claiming unrelated busy units.
                if (agent or combat) and (not busy(id)
                    or (agent and (job=="scout city block" or job=="reconnaissance" or job=="recover dead drop"))
                    or job:find("raid") or job:find("attack") or job:find("defend") or job:find("retreat")) then
                    local u={id=id,def=def,pos=position(id),hp=hp,maxHP=maxHP}
                    fighters[#fighters+1]=u
                    if u.pos and hp>=maxHP*.4 and combat then force[#force+1]=u end
                end
            end
        end
        if side=="protagon" then
            local site=security.protectedHelion
            local armed=site and (not spGetUnitIsActive or spGetUnitIsActive(site.id))
                and (spGetUnitRulesParam(site.id,"helion_intercepts") or 0)>0
            doctrine.Offensive(frame,balance,#force,budgetE-(diagnostics.reserveEnergy or 0),armed,
                debt>0 or homeThreatened() or (site and risk(site.pos,650)>0))
            if doctrine.closing then
                doctrine.Plan({frame=frame,home=home,start=expansion.enemyStarts[1],houses=houses,
                    targets=targets,risk=risk,avoid=caution.Avoid,debt=debt,compatible=compatible,
                    sector=sector,surveyed=surveyedSectors,penalty=sectorPenalty},force)
            end
        end
        if #publicDrops>0 then planRecovery(fighters,assignments) end
        local sortie=0
        local withdrawn,defending,attacking,covert,scouting=0,0,0,0,0
        for index,u in ipairs(fighters) do
            local id=u.id
            if u.pos then
                local def,p,hp,maxHP=u.def,u.pos,u.hp,u.maxHP
                local retreat=hp/maxHP<0.4 or u.withdraw or (not u.role and
                    risk(p,500)>math.max(3,#fighters,(def.metalCost or 500)/500*2))
                local isOp=zapPolicy.operatives[def.id]
                if isOp and orders[id] and orders[id].cache and
                    (not u.cache or orders[id].cache.id~=u.cache.id) then
                    send(id,CMD.STOP,{},"leave lost cache")
                end
                -- A healthy cloaked agent can disable a superior target
                -- already in reach without approaching an unsafe position.
                if isOp and hp>=maxHP*.4 and zap.Sabotage(id,p,frame,send,risk,retreat or doctrine.surviving) then
                    covert=covert+1
                elseif not retreat and not isOp and zap.Evade(id,def,p,move) then
                    defending=defending+1
                elseif retreat then
                    move(id,nearestHome(p),"retreat wounded unit")
                    if def.canCloak then send(id,CMD.CLOAK,{1},"retreat cloak") end
                    withdrawn=withdrawn+1
                elseif u.needCover then
                    if busy(id) then send(id,CMD.STOP,{},"wait for disguise") end
                    send(id,CMD.CLOAK,{1},"conceal recovery")
                elseif u.cache and move(id,u.cache.pos,"recover dead drop") then
                    orders[id].cache=u.cache
                    covert=covert+1
                elseif battery and def.name==counter.aircraft and sortie<counter.limit and counterBattery(u) then
                    sortie=sortie+1
                    if visibleBattery then attacking=attacking+1 else scouting=scouting+1 end
                elseif u.role then
                    deploy(u)
                    if u.role=="assault" then attacking=attacking+1 else defending=defending+1 end
                else
                    local intruder
                    for _,t in ipairs(threats) do
                        if distance(t.pos,home)<900^2 and spGetUnitTeam(t.id)~=gaia then intruder=t;break end
                    end
                    if intruder and not isOp and (assignments[intruder.id] or 0)<3+math.floor(adaptation.tier/2)
                        and compatible(def,intruder.def) then
                        assignments[intruder.id]=(assignments[intruder.id] or 0)+1
                        send(id,CMD.ATTACK,{intruder.id},"defend network")
                        defending=defending+1
                    elseif doctrine.surviving then
                        -- Local defence, no long raids or paid restorations. Keep
                        -- the remaining propagator available for rebuilding.
                        if def.canCloak then send(id,CMD.CLOAK,{1},"defend clandestine cover") end
                        move(id,nearestHome(p),"defend clandestine network")
                        defending=defending+1
                    else
                        local role=def.name==operative and "raid" or (def.name=="operativeasset" and "assassin" or nil)
                        local target=selectTarget(p,role,isOp and 1 or math.min(3+math.floor(adaptation.tier/2),#fighters),assignments,def,id)
                        if target then
                            if isOp then covert=covert+1 else attacking=attacking+1 end
                            assignments[target.id]=(assignments[target.id] or 0)+1
                            if target.kind=='network' then
                                -- A graph contact grants a position, not a
                                -- targetable unit in fog. Acquire LOS on arrival.
                                move(id,target.pos,"attack revealed network",CMD.MOVE)
                            elseif target.restore then
                                if distance(p,target.pos)>(target.restoreRadius*.7)^2 then
                                    local offset=(index%2==0 and -1 or 1)*target.restoreRadius*.25
                                    move(id,{x=target.pos.x+offset,z=target.pos.z-offset},"attack restore objective",CMD.MOVE)
                                else send(id,CMD.STOP,{},"attack restore objective") end
                            elseif isOp then
                                if distance(p,target.pos)>(role=="raid" and objectivePolicy.raidRange or 200)^2 then
                                    if def.canCloak then send(id,CMD.CLOAK,{1},"approach cloak") end
                                    move(id,target.pos,role=="assassin" and "attack covert approach" or "raid approach")
                                else
                                    if def.canCloak then send(id,CMD.CLOAK,{0},"raid decloak") end
                                    if send(id,CMD.ATTACK,{target.id},role=="assassin" and "attack exposed operative" or "raid exposed network")
                                        and target.kind=='production' then
                                        productionIntel.Begin(target.id,frame)
                                        raidJobs[id]={target=target.id,expires=frame+objectivePolicy.investigationFrames}
                                    end
                                end
                            else
                                -- Successful opponents face larger coordinated groups.
                                -- Approach from alternating offsets, then engage.
                                if distance(p,target.pos)>500^2 then
                                    local offset=(index%2==0 and -1 or 1)*(200+adaptation.tier*25)
                                    move(id,{x=target.pos.x+offset,z=target.pos.z-offset},"attack flank",CMD.MOVE)
                                elseif not send(id,CMD.ATTACK,{target.id},"attack strategic target")
                                    and caution.Avoid(target.id,frame) then
                                    move(id,nearestHome(p),"retreat from stalled objective")
                                    attacking=attacking-1;withdrawn=withdrawn+1
                                end
                            end
                        elseif isOp then
                            if busy(id) and orders[id] and orders[id].job=="raid exposed network" then
                                covert=covert+1
                            else scouting=scouting+1;scout(id) end
                        else
                            defending=defending+1
                            local offset=(index%4)*160
                            move(id,{x=home.x+offset,z=home.z-240},"defend dispersed reserve")
                        end
                    end
                end
            end
        end
        diagnostics.counterHelion=battery and ((visibleBattery and "engage" or "search").." aircraft="..sortie)
        diagnostics.tactics=("%s balance=%d available=%d offensive=%d holding=%d withdrawing=%d covert=%d scouting=%d"):format(
            doctrine.status,balance,#force,attacking,defending,withdrawn,covert,scouting)
    end
    -- A full decision cycle lasts as long as a zap. Between cycles, revisit
    -- only local combat orders using the last scan and fresh LOS checks.
    function S.ZapperContact(f)
        local hits=zap.Breaches()
        if not hits then return end
        frame=f
        local nearby={}
        for _,t in ipairs(targets) do
            if t.kind=="enemy" and not t.disabled and zap.VisibleEnemy(t) then
                local p=position(t.id)
                for _,hit in pairs(hits) do
                    if p and distance(p,hit)<400^2 then
                        nearby[#nearby+1]={id=t.id,pos=p,def=t.def,value=t.value}
                        break
                    end
                end
            end
        end
        local committed=0
        for _,id in ipairs(owned) do
            local job=orders[id] and orders[id].job
            if job and (job:find("attack") or job:find("defend")) and spGetUnitTeam(id)==teamID
                and available(id) and not pending[id] and not raidJobs[id] and not spGetUnitIsStunned(id) then
                local queue=spGetUnitCommands(id,1)
                local head=type(queue)=="table" and queue[1]
                local wasted=head and head.id==CMD.ATTACK and head.params and hits[head.params[1]]
                local reserve=job=="defend dispersed reserve" or job=="attack flank"
                local def=definition(id)
                local best,score
                if (wasted or reserve) and committed<3 and def and mobile(def) and not specialistNames[def.name]
                    and not security.Reserved(id) and not containment.Reserved(id) and not launchProgram.Reserved(id) then
                    local p=position(id)
                    for _,t in ipairs(nearby) do
                        local d=p and distance(p,t.pos)
                        if d and d<500^2 and compatible(def,t.def) and not caution.Avoid(t.id,frame) then
                            local value=t.value/(1+d/100000)
                            if not score or value>score then best,score=t,value end
                        end
                    end
                end
                if best and send(id,CMD.ATTACK,{best.id},"attack through disabled defence") then
                    committed=committed+1
                elseif wasted then
                    send(id,CMD.STOP,{},"stop attacking disabled machine",true)
                end
            end
        end
    end
    function S.GameStart()
        expansion.CaptureStarts()
        local x,_,z=Spring.GetTeamStartPosition(teamID)
        if x and x>=0 and z and z>=0 then home={x=x,z=z} end
    end
    function S.GameFrame(f)
        frame=f;diagnostics.ticks=diagnostics.ticks+1
        scan()
        reviewTravel()
        reviewWalkers()
        adaptation.Observe(targets,home,frame,ew.active)
        adaptation.Update(frame)
        balance=adaptation.RecentBalance(frame,doctrine.memory)
        if side=="antagon" then doctrine.Survival(frame,balance,healthyCombat) end
        productionCapacity.Update(frame,{metal=budgetM,energy=budgetE,debt=debt,
            reserveMetal=diagnostics.reserveMetal,reserveEnergy=diagnostics.reserveEnergy,
            servers=count('propagandaserver'),assemblies=count(assembly),
            busy=diagnostics.productionBusy,capped=diagnostics.productionCapped,
            strategicThreat=(diagnostics.productionLeads or 0)>0})
        caps=adaptation.Caps(productionCapacity.tier)
        security.Prepare(securityContext())
        local priority=economy()
        local emergency=(ew.active or side=="protagon") and homeThreatened()
        recon();fortify(emergency)
        if ew.active then
            ew.Update({frame=frame,home=home,owned=owned,targets=targets,pending=pending,orders=orders,
                priority=priority or diagnostics.economyBlocker or (doctrine.surviving and "survival"),emergency=emergency,
                metal=budgetM,energy=budgetE,reserveMetal=diagnostics.reserveMetal,reserveEnergy=diagnostics.reserveEnergy,
                count=count,definition=definition,position=position,available=available,busy=busy,
                productionBusy=productionBusy,reserved=security.Reserved,site=site,materialCost=materialCost,
                build=build,upgrade=upgrade,send=send,move=move})
        end
        diagnostics.electronicWarfare=ew.status
        tactics()
        if frame>=nextReport then
            nextReport=frame+900
            local readyCount=0
            for _ in pairs(ready) do readyCount=readyCount+1 end
            Spring.Echo("Prometheus team "..teamID..": ticks="..diagnostics.ticks.." units="..#owned.." ready="..readyCount
                .." queued_total="..diagnostics.queued.." rejected_total="..diagnostics.rejected.."; economy="..diagnostics.economy
                .."; economy blocker="..(diagnostics.economyBlocker or "none")
                .."; recon="..diagnostics.recon.."; tactics="..diagnostics.tactics
                ..(diagnostics.counterHelion and "; Helion="..diagnostics.counterHelion or "")
                .."; strategic="..launchProgram.status.." production_leads="..(diagnostics.productionLeads or 0)
                .." revealed_leads="..(diagnostics.revealedLeads or 0)
                .." servers="..count('propagandaserver').." assemblies="..count(assembly)
                .."; containment="..(diagnostics.containment or containment.status)
                .."; expansion="..(diagnostics.expansion or terrain.status).." known_starts="..#expansion.enemyStarts
                ..(diagnostics.smuggling and "; smuggling="..diagnostics.smuggling or "")
                .."; security="..security.status
                .."; electronic warfare="..ew.status
                .."; production_tier="..caps.tier.." growth_reason="..(adaptation.tier>productionCapacity.tier and "combat response" or productionCapacity.reason)
                .." assembly_limit="..caps.assemblies.." combat_limit="..caps.combat
                .." combat_units="..(diagnostics.combatCount or 0)
                .." producers_busy="..tostring(diagnostics.productionBusy)
                .." roster_limited="..tostring(diagnostics.productionCapped)
                .."; response_tier="..adaptation.tier.." opponent_victories="..adaptation.opponentVictories
                .." counter="..adaptation.mode.." visible_enemies="..adaptation.visible.." visible_material="..adaptation.material
                .." metal="..math.floor(Spring.GetTeamResources(teamID,"metal") or 0)
                .." energy="..math.floor(Spring.GetTeamResources(teamID,"energy") or 0)
                .." debt="..math.ceil(debt).." sales_ordered="..salesOrdered
                .." peak_debt="..math.ceil(peakDebt)
                .." walker_fines="..math.ceil(caution.fines).." last_offender="..(caution.lastOffender or "none")
                .." last_fine="..math.ceil(caution.lastFine or 0).." withdrawals="..caution.withdrawals.." resting="..diagnostics.resting
                .." stalled_jobs="..caution.stalled.." last_stalled="..(caution.lastStalled or "none")
                .." reserve_metal="..(diagnostics.reserveMetal or 0).." reserve_energy="..(diagnostics.reserveEnergy or 0))
        end
    end
    function S.UnitCreated(id,defID,t,builder)
        local p=pending[builder]
        if p and UnitDefs[defID] and UnitDefs[defID].name==p.target then
            if p.house or p.smuggler then blockedSites[p.house or p.smuggler]=nil end
            pending[builder]=nil
        end
    end
    function S.UnitFinished() end -- inventory reconciliation covers delayed spawn, reload and transfers
    local function eventFrame() return Spring.GetGameFrame and Spring.GetGameFrame() or frame end
    function S.UnitDamaged(id,defID,t,damage,paralyzer,weapon,projectile,attacker,attackerDef,attackerTeam)
        adaptation.Damaged(id,damage,paralyzer,attackerTeam,eventFrame())
        local def=UnitDefs[defID]
        if def and attackerTeam and attackerTeam~=teamID and not Spring.AreTeamsAllied(attackerTeam,teamID) then
            security.Damaged(id,def.name,damage,attacker,eventFrame())
        end
    end
    function S.EnemyDestroyed(id,defID,t,attacker,attackerDef,attackerTeam)
        security.Forget(id)
        caution.Forget(id)
        containment.Invalidate(id)
        local house=productionIntel.Forget(id)
        if house then
            for _,raid in pairs(raidJobs) do
                if raid.target==house then raid.expires=frame end
            end
        end
        adaptation.EnemyDestroyed(id,attackerTeam,eventFrame())
    end
    function S.UnitTaken(id)
        security.Forget(id)
        caution.Forget(id)
        containment.Invalidate(id)
        productionIntel.Forget(id)
        adaptation.Forget(id)
        travel.Forget(id)
        pending[id],orders[id],settings[id],missions[id],raidJobs[id]=nil,nil,nil,nil,nil
    end
    function S.UnitDestroyed(id,defID)
        -- Losing the responder is evidence of an ambush. Do not feed the
        -- same cache more agents. A recycled ID has a different deadline.
        local cache=orders[id] and orders[id].cache
        if cache then visited["drop"..cache.id]=cache.expires end
        security.Forget(id)
        caution.Forget(id)
        containment.Invalidate(id)
        productionIntel.Forget(id)
        adaptation.Lost(id,UnitDefs[defID or 0],eventFrame())
        travel.Forget(id)
        pending[id],orders[id],settings[id],missions[id],raidJobs[id]=nil,nil,nil,nil,nil
    end
    function S.GetDiagnostics() diagnostics.adaptation=adaptation;return diagnostics end
    return S
end
