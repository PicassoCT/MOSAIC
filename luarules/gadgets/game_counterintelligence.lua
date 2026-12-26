function gadget:GetInfo()
    return {name="Counterintelligence", desc="Hub subversion and operative investigations",
        author="Mosaic contributors", license="GPL3", layer=2, enabled=true}
end
if not gadgetHandler:IsSyncedCode() then return false end
VFS.Include("scripts/lib_UnitScript.lua")
VFS.Include("scripts/lib_mosaic.lua")
VFS.Include("luarules/configs/commandsIDs.lua")
local cfg = VFS.Include("luarules/configs/counterintelligence.lua")
local replaceUnit = VFS.Include("scripts/lib_unit_replacement.lua")
local INVESTIGATE, ACTIVATE = CMD_BUILD_INVESTIGATION, CMD_ACTIVATE_NETWORK
local investigationDef = UnitDefNames.icon_investigation.id
local BUILD = -investigationDef
local operatives, safehouses = getOperativeTypeTable(UnitDefs), getSafeHouseTypeTable(UnitDefs)
-- Militia can be compromised and investigated, but cannot lead investigations.
local investigators = {
    [UnitDefNames.operativeinvestigator.id] = true,
    [UnitDefNames.operativepropagator.id] = true,
    [UnitDefNames.operativeasset.id] = true,
}
local factories, hubs = {}, {}
for def in pairs(safehouses) do hubs[def]=true end
for _, name in ipairs(cfg.factories) do
    local def = UnitDefNames[name]
    if def then factories[def.id]=true;hubs[def.id]=true end
end
local markerDef = UnitDefNames.doubleagent.id
local markerSensors={"los","airLos","radar","sonar","seismic","radarJammer","sonarJammer"}
local gaia = Spring.GetGaiaTeamID()
local allied = {allied=true}
-- rosters include every surviving descendant, even after an intermediate builder
-- dies. Only actual builder IDs establish provenance; never choose a nearby hub.
local rosters, ancestors, parents = {}, {}, {}
local networks, markers, burned, secured, morphing = {}, {}, {}, {}, {}
local orphans = {} -- surviving members reference a detached record, never a dead unit ID
local jobs, actorJobs = {}, {}
local investigations = {} -- physical buildable hologram -> locked suspect
local creatingInvestigation = false
local internal = false
local api = {}
-- Cache API functions used by callbacks in this scope.
local mathAbs = math.abs
local mathMin = math.min
local spAddTeamResource = Spring.AddTeamResource
local spAreTeamsAllied = Spring.AreTeamsAllied
local spClearUnitGoal = Spring.ClearUnitGoal
local spCreateUnit = Spring.CreateUnit
local spDestroyUnit = Spring.DestroyUnit
local spEditUnitCmdDesc = Spring.EditUnitCmdDesc
local spFindUnitCmdDesc = Spring.FindUnitCmdDesc
local spGetAllUnits = Spring.GetAllUnits
local spGetTeamInfo = Spring.GetTeamInfo
local spGetTeamList = Spring.GetTeamList
local spGetUnitAllyTeam = Spring.GetUnitAllyTeam
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitHealth = Spring.GetUnitHealth
local spGetUnitHeight = Spring.GetUnitHeight
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitIsStunned = Spring.GetUnitIsStunned
local spGetUnitLosState = Spring.GetUnitLosState
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitRadius = Spring.GetUnitRadius
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitTransporter = Spring.GetUnitTransporter
local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
local spGiveOrderToUnit = Spring.GiveOrderToUnit
local spInsertUnitCmdDesc = Spring.InsertUnitCmdDesc
local spRemoveUnitCmdDesc = Spring.RemoveUnitCmdDesc
local spSendMessageToTeam = Spring.SendMessageToTeam
local spSetUnitBlocking = Spring.SetUnitBlocking
local spSetUnitCloak = Spring.SetUnitCloak
local spSetUnitHealth = Spring.SetUnitHealth
local spSetUnitMoveGoal = Spring.SetUnitMoveGoal
local spSetUnitNeutral = Spring.SetUnitNeutral
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local spSetUnitSensorRadius = Spring.SetUnitSensorRadius
local spUseUnitResource = Spring.UseUnitResource
local spValidUnitID = Spring.ValidUnitID
local tableRemove = table.remove
local tableSort = table.sort

local function alive(id)
    return type(id)=="number" and id==id and spValidUnitID(id) and not spGetUnitIsDead(id)
end
local function sorted(t)
    local out={};for id in pairs(t or {}) do out[#out+1]=id end;tableSort(out);return out
end
local function complete(id)
    if not alive(id) then return false end
    local hp,_,_,_,built = spGetUnitHealth(id)
    return hp and hp>0 and (built or 1)>=1
end
local function productionUnit(def)
    local ud=UnitDefs[def]
    if not ud or def==markerDef then return false end
    if hubs[def] or operatives[def] then return true end
    local cp=ud.customParams or {}
    local categories=ud.modCategories or {}
    return cp.baseclass~="Abstract" and not categories.abstract and not categories.notarget
        and not ud.name:find("_morph_",1,true)
end
-- Physical units that can carry production provenance may be investigated;
-- effects, morph placeholders and hidden abstract markers are not suspects.
local investigationTargets={}
for def in pairs(UnitDefs) do
    if productionUnit(def) then investigationTargets[def]=true end
end

local function order(id,cmd,p)
    internal=true;spGiveOrderToUnit(id,cmd,p or {},{});internal=false
end
local function message(team,text) spSendMessageToTeam(team,"Counterintelligence: "..text) end
local function targets(root,n)
    local out={}
    local owner=n.activated and not n.blocked and n.beneficiary or n.owner
    if alive(root) and spGetUnitTeam(root)==owner and not secured[root] then out[root]=true end
    if n.mass then
        for id in pairs(n.survivors or rosters[root] or {}) do
            if alive(id) and spGetUnitTeam(id)==owner and not secured[id] then out[id]=true end
        end
    end
    return out
end
local function compromise(id)
    if secured[id] or not alive(id) then return end
    if networks[id] and (not networks[id].activated or networks[id].blocked) and spGetUnitTeam(id)==networks[id].owner then return id,networks[id] end
    for _,root in ipairs(sorted(ancestors[id])) do
        local n=networks[root]
        if n and n.mass and (not n.activated or n.blocked) and spGetUnitTeam(id)==n.owner then return root,n end
    end
    local n=orphans[id]
    if n and (not n.activated or n.blocked) and spGetUnitTeam(id)==n.owner then return nil,n end
end
local function detachOrphan(id)
    local n=orphans[id]
    if n then n.survivors[id]=nil;orphans[id]=nil end
end
local function bindMarkers(root,n)
    GG.DoubleAgents[root]=nil
    for _,trigger in ipairs(n.triggers) do
        if trigger.icon then
            markers[trigger.icon]=root
            GG.DoubleAgents[root]=GG.DoubleAgents[root] or trigger.icon
        end
    end
end
local function removeMarkers(root,n)
    GG.DoubleAgents[root]=nil
    for _,trigger in ipairs(n.triggers) do
        local icon=trigger.icon
        if icon then
            markers[icon]=nil
            if alive(icon) then spDestroyUnit(icon,false,true) end
        end
    end
    n.triggers={}
end
local function removeNetwork(root)
    local n=networks[root]
    if n then removeMarkers(root,n);networks[root]=nil end
end
local function burnUnit(id)
    if not alive(id) then return end
    burned[id]=true
    spSetUnitRulesParam(id,"ci_production_disabled",1,allied)
    order(id,CMD.STOP)
    if hubs[spGetUnitDefID(id)] then order(id,CMD.ONOFF,{0}) end
end
local function burnNetwork(root,n)
    n.blocked=true -- deliberately do not change the handler's icon or notify them
    for _,id in ipairs(sorted(targets(root,n))) do burnUnit(id) end
end
local function buildPose(actor, building)
    local env = Spring.UnitScript.GetScriptEnv(actor)
    local fn = env and env.script and env.script[building and "StartBuilding" or "StopBuilding"]
    if fn and env.StartThread then Spring.UnitScript.CallAsUnit(actor, env.StartThread, fn, 0, 0) end
end
local function finishJob(target)
    local job=jobs[target]
    if not job then return end
    jobs[target]=nil;actorJobs[job.actor]=nil
    if job.icon then
        investigations[job.icon]=nil
        if alive(job.icon) then spDestroyUnit(job.icon,false,true) end
    end
    if alive(job.actor) then
        buildPose(job.actor,false)
        spSetUnitRulesParam(job.actor,"ci_investigating",0,allied)
        spSetUnitRulesParam(job.actor,"ci_progress",0,allied)
        spClearUnitGoal(job.actor)
    end
end
local function rewardOpposition(team)
    local enemies={}
    for _,other in ipairs(spGetTeamList()) do
        local _,_,dead=spGetTeamInfo(other,false)
        if other~=gaia and not dead and not spAreTeamsAllied(team,other) then enemies[#enemies+1]=other end
    end
    tableSort(enemies)
    for _,other in ipairs(enemies) do
        spAddTeamResource(other,"metal",cfg.falseAccusationReward/#enemies)
    end
end
local function recovery(target,team)
    if secured[target] or not factories[spGetUnitDefID(target)] then return end
    local current=spGetUnitTeam(target)
    local function eligible(n)
        return n and (n.activated or n.used) and n.owner==team
            and (current==team or current==n.beneficiary)
    end
    local n=networks[target]
    if eligible(n) then return n end
    for _,root in ipairs(sorted(ancestors[target])) do
        n=networks[root]
        if eligible(n) then return n end
    end
    n=orphans[target]
    if eligible(n) then return n end
end
local function validTarget(actor,target,team)
    if actor==target or not complete(actor) or not complete(target) then return false end
    if GG.HumanShield and GG.HumanShield.IsProtected(target,team) then return false end
    if not investigators[spGetUnitDefID(actor)] then return false end
    local def=spGetUnitDefID(target)
    if not investigationTargets[def] then return false end
    if spGetUnitRulesParam(actor,"betrayal_runner")==1 or spGetUnitRulesParam(actor,"betrayal_pending")==1
        or spGetUnitRulesParam(target,"betrayal_runner")==1 or spGetUnitRulesParam(target,"betrayal_pending")==1 then return false end
    if spGetUnitTeam(actor)~=team then return false end
    if spGetUnitTeam(target)~=team then
        if not recovery(target,team) then return false end
        local los=spGetUnitLosState(target,spGetUnitAllyTeam(actor))
        if not los or not los.los then return false end
    end
    return true
end
local function placementTarget(actor,team,p)
    if not p then return end
    if #p==1 then return validTarget(actor,p[1],team) and p[1] or nil end
    if #p~=3 and #p~=4 then return end
    for _,v in ipairs(p) do
        if type(v)~="number" or v~=v or mathAbs(v)==math.huge then return end
    end
    local best,bestDistance
    for _,id in ipairs(spGetUnitsInCylinder(p[1],p[3],cfg.placementRange)) do
        if validTarget(actor,id,team) then
            local x,_,z=spGetUnitPosition(id)
            local distance=(x-p[1])^2+(z-p[3])^2
            if not bestDistance or distance<bestDistance or (distance==bestDistance and id<best) then
                best,bestDistance=id,distance
            end
        end
    end
    return best
end
local function hoverInvestigation(target,job)
    local x,y,z=spGetUnitPosition(target)
    Spring.MoveCtrl.SetPosition(job.icon,x,y+(spGetUnitHeight(target) or 0)+cfg.markerHeight,z)
end
local function factoryCleanup(target,team,n)
    local sourceRoot, sourceNetwork=compromise(target)
    local group={[target]=true}
    for id in pairs(rosters[target] or {}) do group[id]=true end
    -- Returning an activated factory is an ownership restoration, not an execution.
    -- Keep unfinished restorations retryable when the receiving team is at its cap.
    local pending, humanRemainder=false,false
    for _,id in ipairs(sorted(group)) do
        if alive(id) then
            local current=spGetUnitTeam(id)
            if current==team or (n and current==n.beneficiary) then
                local def=spGetUnitDefID(id)
                if operatives[def] or safehouses[def] then
                    -- Rekeying machinery cannot reset human loyalty. This matters
                    -- when a compromised safehouse was morphed into a factory.
                    if current==team then humanRemainder=true;burnUnit(id) end
                else
                local restored=id
                local wasBurned=burned[id]
                if current~=team then restored=replaceUnit(id,team,{reason="counterintelligence_restoration"}) end
                if restored then
                    detachOrphan(restored)
                    secured[restored]=true;burned[restored]=nil
                    spSetUnitRulesParam(restored,"ci_production_disabled",0,allied)
                    spSetUnitRulesParam(restored,"ci_secured",1,allied)
                    if wasBurned and hubs[def] then order(restored,CMD.ONOFF,{1}) end
                    if restored==target or (id==target and restored~=id) then target=restored end
                else pending=true end
                end
            end
        end
    end
    if humanRemainder and sourceNetwork then burnNetwork(sourceRoot,sourceNetwork)
    elseif humanRemainder and networks[target] then networks[target].blocked=true
    elseif not pending then removeNetwork(target) end
    return not pending,target,humanRemainder
end
local function resolve(target,job)
    local root,n=compromise(target)
    local recovered=recovery(target,job.team)
    local def=spGetUnitDefID(target)
    if factories[def] then
        if n or recovered or burned[target] then
            local done,_,humanRemainder=factoryCleanup(target,job.team,recovered)
            if not done then
                message(job.team,"Some units could not be restored at the unit limit. Free capacity and investigate again.")
            else
                message(job.team,humanRemainder and "Factory software secured. Historical human recruits remain under suspicion and cannot build."
                    or "Factory software secured; its surviving products are no longer subject to the backdoor.")
            end
        else message(job.team,"Factory audit complete. No subversion found.") end
    elseif n then
        burnNetwork(root,n)
        if operatives[def] then
            GG.StartBetrayalRunner(target,n.beneficiary)
            message(job.team,"Double agent exposed. The compromised network is disabled; the suspect is fleeing.")
        else
            message(job.team,"Compromised network disabled. Its handler has not been notified. Production is shut down.")
        end
    elseif operatives[def] then
        rewardOpposition(job.team)
        message(job.team,"The accusation was unfounded. The opposition gains "..cfg.falseAccusationReward.." money.")
    else message(job.team,"Investigation complete. No subversion found.") end
end
function api.Register(root,handler,carry)
    if not alive(root) or secured[root] then return false end
    local def=spGetUnitDefID(root)
    local owner=spGetUnitTeam(root)
    if (not hubs[def] and not operatives[def]) or handler==nil or handler==gaia
        or owner==gaia or spAreTeamsAllied(owner,handler) then return false end
    -- Inherited suspicion from a builder must not discard the site's triggers.
    if not carry then
        local _,existing=compromise(root)
        if existing then return true end
    end
    local triggers=carry and carry.triggers or {}
    local known=false
    for _,trigger in ipairs(triggers) do
        if trigger.team==handler then known=true;break end
    end
    if not known then triggers[#triggers+1]={team=handler} end
    networks[root]={owner=owner,triggers=triggers,beneficiary=carry and carry.beneficiary or handler,
        mass=hubs[def] or false}
    bindMarkers(root,networks[root])
    return true
end
-- The safehouse script calls these on either side of synchronous destruction.
-- Move the live triggers, never a chain of dead unit IDs. Ordinary destruction
-- still removes all icons. The old hub's surviving products become orphans.
function api.BeginOverbuild(displaced)
    local n=networks[displaced]
    if not n or n.blocked or n.activated or n.owner~=spGetUnitTeam(displaced) then return end
    local carry={beneficiary=n.beneficiary,triggers=n.triggers}
    n.triggers={}
    return carry
end
function api.EndOverbuild(displaced,handler,carry,replacement)
    if alive(displaced) then
        if carry then networks[displaced].triggers=carry.triggers end
        return
    end
    if replacement and api.Register(replacement,handler,carry) then return end
    if carry then removeMarkers(displaced,carry) end
end
function api.IsProductionDisabled(id) return burned[id]==true end
function api.AdoptRecruit(id,builder)
    -- Recruitment establishes a new cover identity under the actual recruiter.
    removeNetwork(id)
    detachOrphan(id)
    for root in pairs(ancestors[id] or {}) do if rosters[root] then rosters[root][id]=nil end end
    ancestors[id]={};parents[id]=nil
    if alive(builder) and spGetUnitTeam(builder)==spGetUnitTeam(id) then
        if orphans[builder] then orphans[id]=orphans[builder];orphans[id].survivors[id]=true end
        parents[id]=builder
        for root in pairs(ancestors[builder] or {}) do ancestors[id][root]=true end
        if hubs[spGetUnitDefID(builder)] then ancestors[id][builder]=true end
        for root in pairs(ancestors[id]) do
            rosters[root]=rosters[root] or {};rosters[root][id]=true
        end
    end
end
function api.UnitReplaced(oldID,newID)
    -- Explicit migration is the only way a new ID inherits an old identity.
    local lineage=ancestors[oldID] or {}
    local orphan=orphans[oldID]
    if orphan then
        orphans[oldID]=nil;orphans[newID]=orphan
        orphan.survivors[oldID]=nil;orphan.survivors[newID]=true
    end
    ancestors[oldID]=nil;ancestors[newID]=lineage
    for root in pairs(lineage) do
        if rosters[root] then rosters[root][oldID]=nil;rosters[root][newID]=true end
    end
    local roster=rosters[oldID]
    if roster then
        rosters[oldID]=nil;rosters[newID]=roster
        for child in pairs(roster) do
            local a=ancestors[child]
            if a then a[oldID]=nil;a[newID]=true end
        end
    end
    parents[newID]=parents[oldID];parents[oldID]=nil
    for child,parent in pairs(parents) do if parent==oldID then parents[child]=newID end end
    local n=networks[oldID]
    if n then
        networks[oldID]=nil;networks[newID]=n
        GG.DoubleAgents[oldID]=nil
        bindMarkers(newID,n)
    end
    secured[newID]=secured[oldID];secured[oldID]=nil
    local wasBurned=burned[oldID];burned[oldID]=nil
    if wasBurned then burnUnit(newID) end
    finishJob(oldID)
    if actorJobs[oldID] then finishJob(actorJobs[oldID]) end
end
function api.BeginMorph(id) morphing[id]=true end
function api.EndMorph(oldID,newID)
    morphing[oldID]=nil
    if not newID then gadget:UnitDestroyed(oldID);return end
    if oldID~=newID then api.UnitReplaced(oldID,newID) end
    if hubs[spGetUnitDefID(newID)] then rosters[newID]=rosters[newID] or {} end
    if networks[newID] then networks[newID].mass=hubs[spGetUnitDefID(newID)] or false end
    if burned[newID] then burnUnit(newID) end
end
local function activate(root,n,handler)
    if n.activated or n.activating then return end
    n.activating=true
    if n.blocked then
        -- Consume the handler's signal normally; no secret-state warning is sent.
        removeMarkers(root,n);n.activated=true;return
    end
    local _,_,dead=spGetTeamInfo(n.beneficiary,false)
    if n.owner==n.beneficiary or dead then
        -- The original side already owns the site, or can no longer receive it.
        removeNetwork(root)
        return
    end
    local list=sorted(targets(root,n))
    -- Replace the hub last, after its production roster has migrated.
    for i=#list,1,-1 do if list[i]==root then tableRemove(list,i);break end end
    list[#list+1]=root
    local failed=false
    for _,id in ipairs(list) do
        if complete(id) and spGetUnitTeam(id)==n.owner and not secured[id] and not burned[id] then
            local newID=replaceUnit(id,n.beneficiary,{reason="sleeper_activation"})
            if not newID then failed=true else n.used=true;if id==root then root=newID end end
        end
    end
    if failed then
        n.activating=nil
        message(handler,"Some sleepers could not change sides at the unit limit. Signal again when capacity is available.")
    else removeMarkers(root,n);n.activated=true end
end
local function refreshTrigger(root,n,trigger,x,y,z,text,launcher)
    local icon=trigger.icon
    if not alive(icon) then
        icon=spCreateUnit("doubleagent",x,y+cfg.markerHeight,z,0,trigger.team)
        if not icon then return end -- retry just this handler at its unit cap
        trigger.icon=icon
        trigger.description=nil
        markers[icon]=root
        GG.DoubleAgents[root]=GG.DoubleAgents[root] or icon
        Spring.MoveCtrl.Enable(icon)
        spSetUnitCloak(icon,true)
        local cloak=spFindUnitCmdDesc(icon,CMD.CLOAK)
        if cloak then spRemoveUnitCmdDesc(icon,cloak) end
        spInsertUnitCmdDesc(icon,{id=ACTIVATE,type=CMDTYPE.ICON,name="Turn network",
            action="activatesleepernetwork",tooltip="Activate this hub's sleeper network, or turn this individual agent."})
    end
    Spring.MoveCtrl.SetPosition(icon,x,y+cfg.markerHeight,z)
    if launcher and GG.MaterialEconomy then
        local observer=spGetUnitAllyTeam(icon)
        if observer then GG.MaterialEconomy.RevealUnit(launcher,n.owner,observer) end
    end
    if text~=trigger.description then
        trigger.description=text
        local index=spFindUnitCmdDesc(icon,ACTIVATE)
        if index then spEditUnitCmdDesc(icon,index,{name=n.mass and "Turn network" or "Turn agent",tooltip=text}) end
    end
end
local function refreshMarker(root,n)
    if n.activated or not complete(root) then return end
    local x,y,z=spGetUnitPosition(root)
    local list=sorted(targets(root,n))
    local description={}
    local launcher
    for _,id in ipairs(list) do
        if complete(id) then
            local def=UnitDefs[spGetUnitDefID(id)]
            description[#description+1]=(def.humanName or def.name).." #"..id
            if def.name=="launcher" then launcher=def.id end
        end
    end
    local text="Turn "..#description.." surviving units:\n"..table.concat(description,"\n")
    for _,trigger in ipairs(n.triggers) do
        refreshTrigger(root,n,trigger,x,y,z,text,launcher)
    end
end
function gadget:UnitCreated(id,def,team,builder)
    if def==markerDef then
        -- Keep ownership/selectability for Turn network, but contribute no
        -- detection or jamming. Neutral excludes this abstract unit from the
        -- engine's proximity-decloak query, including for mobile double agents.
        spSetUnitNeutral(id,true)
        for _,sensor in ipairs(markerSensors) do spSetUnitSensorRadius(id,sensor,0) end
        return
    end
    if investigators[def] then
        local old=spFindUnitCmdDesc(id,CMD_INVESTIGATE)
        if old then spRemoveUnitCmdDesc(id,old) end
        local desc={id=BUILD,type=CMDTYPE.ICON_MAP,name="Investigation",params={},
            action="buildunit_icon_investigation",cursor="Build",
            texture="unitpics/interrogationicon.png",
            tooltip="Place the Investigation hologram over one of your units. 30 seconds; 300 money, or 2000 money + 1000 supply for factories. False operative accusations pay opponents 500 money."}
        local index=spFindUnitCmdDesc(id,BUILD)
        if index then spEditUnitCmdDesc(id,index,desc) else spInsertUnitCmdDesc(id,desc) end
    end
    if GG.UnitReplacement or morphing[id] or team==gaia or not productionUnit(def) then return end
    if hubs[def] then rosters[id]=rosters[id] or {} end
    ancestors[id]={}
    if alive(builder) and spGetUnitTeam(builder)==team then
        if secured[builder] then secured[id]=true end
        if orphans[builder] and not secured[id] then
            orphans[id]=orphans[builder];orphans[id].survivors[id]=true
        end
        parents[id]=builder
        for root in pairs(ancestors[builder] or {}) do
            if alive(root) then ancestors[id][root]=true end
        end
        if hubs[spGetUnitDefID(builder)] then ancestors[id][builder]=true end
        for root in pairs(ancestors[id]) do
            rosters[root]=rosters[root] or {};rosters[root][id]=true
        end
    end
end
function gadget:UnitDestroyed(id)
    if morphing[id] then return end
    if investigations[id] then
        local target=investigations[id]
        local actor=jobs[target].actor
        finishJob(target)
        if alive(actor) then order(actor,CMD.STOP) end
    end
    if markers[id] then
        local root=markers[id];markers[id]=nil
        local n=networks[root]
        if n then
            for _,trigger in ipairs(n.triggers) do
                if trigger.icon==id then trigger.icon=nil;break end
            end
            bindMarkers(root,n)
        end
    end
    local n=networks[id]
    if n then
        -- The channel dies with the hub; surviving guilt does not disappear.
        n.survivors=targets(id,n)
        n.survivors[id]=nil
        for member in pairs(n.survivors) do
            if not orphans[member] then orphans[member]=n
            else n.survivors[member]=nil end
        end
    end
    removeNetwork(id)
    detachOrphan(id)
    for root in pairs(ancestors[id] or {}) do if rosters[root] then rosters[root][id]=nil end end
    for child in pairs(rosters[id] or {}) do if ancestors[child] then ancestors[child][id]=nil end end
    rosters[id],ancestors[id],parents[id],burned[id],secured[id]=nil,nil,nil,nil,nil
    for child,parent in pairs(parents) do if parent==id then parents[child]=nil end end
    finishJob(id);if actorJobs[id] then finishJob(actorJobs[id]) end
end
function gadget:UnitGiven(id)
    if investigations[id] then finishJob(investigations[id]) end
    finishJob(id);if actorJobs[id] then finishJob(actorJobs[id]) end
    -- Giving/capturing a unit never makes it eligible to steal from an unrelated team.
    if networks[id] and spGetUnitTeam(id)~=networks[id].owner then removeNetwork(id) end
end
function gadget:AllowCommand(id,def,team,cmd,p,options)
    if internal then return true end
    if cmd==CMD_INVESTIGATE then return false end -- retired action-button command
    if cmd==BUILD then
        local target=not burned[id] and placementTarget(id,team,p)
        if target then spGiveOrderToUnit(id,INVESTIGATE,{target},options or {}) end
        return false -- construction is placed over a unit, never a blocking ground footprint
    end
    if cmd==ACTIVATE then
        local root=markers[id]
        if root and networks[root] then activate(root,networks[root],team) end
        return false
    end
    if markers[id] then return false end
    if cmd==INVESTIGATE then
        return not burned[id] and p and #p==1 and validTarget(id,p[1],team) and (not jobs[p[1]] or jobs[p[1]].actor==id)
    end
    if burned[id] and (cmd<0 or cmd==CMD.REPAIR or cmd==CMD.ONOFF or cmd==CMD_STICKY_BUILD) then return false end
    if cmd==CMD.INSERT and p and type(p[2])=="number" then
        if p[2]==CMD_INVESTIGATE then return false end
        if p[2]==BUILD then
            local placement={};for i=4,#p do placement[#placement+1]=p[i] end
            local target=not burned[id] and placementTarget(id,team,placement)
            if target then spGiveOrderToUnit(id,CMD.INSERT,{p[1],INVESTIGATE,p[3],target},options or {}) end
            return false
        end
        if p[2]==INVESTIGATE then return not burned[id] and #p==4 and validTarget(id,p[4],team) end
        if burned[id] and (p[2]<0 or p[2]==CMD.REPAIR or p[2]==CMD.ONOFF or p[2]==CMD_STICKY_BUILD) then return false end
    end
    return cmd~=ACTIVATE
end
function gadget:CommandFallback(id,def,team,cmd,p)
    if cmd~=INVESTIGATE then return false end
    local target=p and p[1]
    if burned[id] or not validTarget(id,target,team) then
        if actorJobs[id] then finishJob(actorJobs[id]) end
        return true,true
    end
    if jobs[target] and jobs[target].actor~=id then return true,true end
    local x,y,z=spGetUnitPosition(id)
    local tx,ty,tz=spGetUnitPosition(target)
    local range=cfg.range+(spGetUnitRadius(target) or 0)
    if (x-tx)^2+(y-ty)^2+(z-tz)^2>range^2 then
        spSetUnitMoveGoal(id,tx,ty,tz,range-8);return true,false
    end
    spClearUnitGoal(id)
    if not jobs[target] then
        if actorJobs[id] then finishJob(actorJobs[id]) end
        creatingInvestigation=true
        local icon=spCreateUnit("icon_investigation",tx,ty,tz,0,team,true,false,nil,id)
        creatingInvestigation=false
        if not icon then return true,false end
        spSetUnitHealth(icon,{build=0,health=1})
        jobs[target]={actor=id,team=team,icon=icon,progress=0,factory=factories[spGetUnitDefID(target)] or false}
        investigations[icon]=target
        actorJobs[id]=target
        Spring.MoveCtrl.Enable(icon)
        spSetUnitBlocking(icon,false,false,false,false,false,false,false)
        spSetUnitRulesParam(icon,"ci_target",target,allied)
        hoverInvestigation(target,jobs[target])
        if GG.HumanShield then GG.HumanShield.Release(id) end
        spSetUnitCloak(id,false)
        buildPose(id,true)
        spSetUnitRulesParam(id,"ci_investigating",target,allied)
    end
    return true,false
end
function gadget:AllowUnitCreation(def,builder)
    if def==investigationDef and not creatingInvestigation then return false end
    return not burned[builder]
end
function gadget:AllowUnitBuildStep(builder,team,id,def,part)
    if markers[id] or investigations[id] then return false end
    if part>0 then return not burned[builder] and not ((burned[id] or burned[parents[id]]) and not complete(id)) end
    return true
end
function gadget:AllowUnitTransfer(id) return not markers[id] and not investigations[id] end
function gadget:AllowUnitDecloak(id) return not markers[id] end
function gadget:UnitPreDamaged(id,def,team,damage)
    if markers[id] then return 0,0 end
    return damage
end
function gadget:GameFrame(frame)
    if frame%cfg.updateFrames~=0 then return end
    for _,root in ipairs(sorted(networks)) do
        local n=networks[root]
        if not alive(root) then removeNetwork(root) else refreshMarker(root,n) end
    end
    for _,target in ipairs(sorted(jobs)) do
        local job=jobs[target]
        local cmd,_,_,commandTarget=spGetUnitCurrentCommand(job.actor)
        if cmd~=INVESTIGATE or commandTarget~=target or burned[job.actor]
            or not alive(job.icon) or not validTarget(job.actor,target,job.team) then
            finishJob(target)
        else
            hoverInvestigation(target,job)
            local x,y,z=spGetUnitPosition(job.actor)
            local tx,ty,tz=spGetUnitPosition(target)
            local range=cfg.range+(spGetUnitRadius(target) or 0)
            local stunned=spGetUnitIsStunned(job.actor)
            local targetStunned=spGetUnitIsStunned(target)
            if not stunned and not targetStunned and not spGetUnitTransporter(job.actor)
                and not spGetUnitTransporter(target) and (x-tx)^2+(y-ty)^2+(z-tz)^2<=range^2 then
                local duration=cfg.investigationFrames
                local increment=mathMin(cfg.updateFrames/duration,1-job.progress)
                local money=job.factory and cfg.factoryMoney or cfg.investigationMoney
                local supply=job.factory and cfg.factorySupply or cfg.investigationSupply
                if spUseUnitResource(job.actor,{m=money*increment,e=supply*increment}) then
                    job.progress=job.progress+increment
                    spSetUnitRulesParam(job.actor,"ci_progress",job.progress,allied)
                    spSetUnitRulesParam(job.icon,"ci_progress",job.progress,allied)
                    local health,maxHealth=spGetUnitHealth(job.icon)
                    spSetUnitHealth(job.icon,{build=job.progress,
                        health=mathMin(maxHealth,health+maxHealth*increment)})
                    if job.progress>=1-1e-9 then
                        finishJob(target)
                        order(job.actor,CMD.STOP)
                        resolve(target,job)
                    end
                end
            end
        end
    end
end
function gadget:Initialize()
    GG.DoubleAgents={};GG.Counterintelligence=api
    gadgetHandler:RegisterCMDID(INVESTIGATE);gadgetHandler:RegisterCMDID(ACTIVATE)
    for _,id in ipairs(spGetAllUnits()) do
        if spGetUnitDefID(id)==investigationDef then spDestroyUnit(id,false,true)
        else self:UnitCreated(id,spGetUnitDefID(id),spGetUnitTeam(id)) end
    end
end
function gadget:Shutdown()
    for _,target in ipairs(sorted(jobs)) do finishJob(target) end
    GG.Counterintelligence=nil;GG.DoubleAgents=nil
end
