function gadget:GetInfo()
    return {name = "Treason and Betrayal Gadget", desc = "Visible defections and recoverable intelligence",
        author = "Picasso, contributors", date = "2026", license = "GPL3", layer = 1, enabled = true}
end
if not gadgetHandler:IsSyncedCode() then return false end

VFS.Include("scripts/lib_UnitScript.lua")
VFS.Include("scripts/lib_mosaic.lua")
local cfg = VFS.Include("luarules/configs/betrayal.lua")
local replaceUnit = VFS.Include("scripts/lib_unit_replacement.lua")
local fieldOperatives = {}
for _, name in ipairs(cfg.fieldOperatives) do
    local def = UnitDefNames[name]
    if def then fieldOperatives[def.id] = true end
end
local nextExpiry = math.huge
local operatives = getOperativeTypeTable(UnitDefs)
local safehouses = getSafeHouseTypeTable(UnitDefs)
local houses = getHouseTypeTable(UnitDefs)
local interrogatable = getInterrogateAbleTypeTable(UnitDefs)
local gaia = Spring.GetGaiaTeamID()
local runners, defectors, drops, pending, executions = {}, {}, {}, {}, {}
local escapeReady = {}
local roots, contacts, replacing = {}, {}, false
local walkingDef
for def in pairs(operatives) do if not walkingDef or def < walkingDef then walkingDef=def end end
local internalOrder = false
local public = {public = true}
local PRIVATE = {private = true}
-- Cache API functions used by callbacks in this scope.
local mathAbs = math.abs
local mathCos = math.cos
local mathMax = math.max
local mathMin = math.min
local mathSin = math.sin
local mathSqrt = math.sqrt
local spAreTeamsAllied = Spring.AreTeamsAllied
local spCreateUnit = Spring.CreateUnit
local spDestroyUnit = Spring.DestroyUnit
local spGetAllUnits = Spring.GetAllUnits
local spGetAllyTeamList = Spring.GetAllyTeamList
local spGetGameFrame = Spring.GetGameFrame
local spGetGroundHeight = Spring.GetGroundHeight
local spGetTeamUnits = Spring.GetTeamUnits
local spGetUnitCollisionVolumeData = Spring.GetUnitCollisionVolumeData
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitHealth = Spring.GetUnitHealth
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitTransporter = Spring.GetUnitTransporter
local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
local spGiveOrderToUnit = Spring.GiveOrderToUnit
local spSetUnitAlwaysVisible = Spring.SetUnitAlwaysVisible
local spSetUnitCloak = Spring.SetUnitCloak
local spSetUnitLosMask = Spring.SetUnitLosMask
local spSetUnitLosState = Spring.SetUnitLosState
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local spSetUnitStealth = Spring.SetUnitStealth
local spSetUnitTooltip = Spring.SetUnitTooltip
local spTestMoveOrder = Spring.TestMoveOrder
local spValidUnitID = Spring.ValidUnitID
local tableSort = table.sort

local function alive(id)
    return id and spValidUnitID(id) and not spGetUnitIsDead(id)
end
local function allied(a, b) return a and b and spAreTeamsAllied(a, b) end
local function sortedKeys(t)
    local keys = {}; for id in pairs(t) do keys[#keys + 1] = id end
    tableSort(keys); return keys
end
local function distance(x,z,xx,zz) return mathSqrt((x-xx)^2+(z-zz)^2) end
local function order(id, cmd, params)
    internalOrder = true
    spGiveOrderToUnit(id, cmd, params or {}, {})
    internalOrder = false
end
local function label(id, text) spSetUnitTooltip(id, text) end
local function snapshot(id, team)
    local x,y,z = spGetUnitPosition(id)
    local links = {}
    local parent = getParentOfUnit(team, id)
    if alive(parent) then links[parent] = true end
    for child in pairs(getChildrenOfUnit(team, id) or {}) do
        if alive(child) then links[child] = false end
    end
    return {team = team, sourceID = id, x = x or 0, y = y or 0, z = z or 0, links = links}
end
local function reveal(record, x,y,z, singleContact)
    if record.disclosed then return end
    record.disclosed = true
    local loc = {teamID = record.team, x = x, y = y, z = z, radius = 40, revealedUnits = {},
        endFrame = spGetGameFrame() + ((GG.GameConfig and GG.GameConfig.espionage.raids and
            GG.GameConfig.espionage.raids.revealedGraphLifetimeFrames) or cfg.revealFrames)}
    -- Choose at recovery so a contact killed during the race costs no clue
    -- when another still survives. Stable ID order keeps all clients in sync.
    local chosen
    if singleContact then
        local candidates = sortedKeys(record.links)
        if #candidates==0 then return end
        chosen = candidates[1 + record.sourceID % #candidates]
    end
    for id, isParent in pairs(record.links) do
        if (not chosen or id==chosen) and alive(id) then
            local ux,uy,uz = spGetUnitPosition(id)
            local defID = spGetUnitDefID(id)
            loc.revealedUnits[id] = {pos = {x=ux,y=uy,z=uz}, defID = defID,
                boolIsParent = isParent, name = UnitDefs[defID].humanName or UnitDefs[defID].name}
        end
    end
    GG.RevealedLocations = GG.RevealedLocations or {}
    GG.RevealedLocations[#GG.RevealedLocations+1] = loc
end
local function expose(id)
    spSetUnitCloak(id, false)
    spSetUnitStealth(id, false)
    spSetUnitAlwaysVisible(id, true)
    -- AlwaysVisible only affects drawing; LOS state also permits selection/targeting.
    for _, allyTeam in ipairs(spGetAllyTeamList()) do
        spSetUnitLosMask(id, allyTeam, 15)
        spSetUnitLosState(id, allyTeam, 15)
    end
end
local function eligible(id, oldTeam, receivingTeam)
    if not alive(id) or runners[id] then return false end
    if spGetUnitTransporter(id) then return false end
    local team, def = spGetUnitTeam(id), spGetUnitDefID(id)
    if team == gaia or allied(team, oldTeam) or (receivingTeam and not allied(team, receivingTeam)) then return false end
    if not operatives[def] and not safehouses[def] then return false end
    local hp,_,stun,_,built = spGetUnitHealth(id)
    return hp and hp > 0 and (built or 1) >= 1 and (stun or 0) < hp
end
local function chooseRecipient(oldTeam, x,z, targetDistance, receivingTeam)
    local best, bestScore
    for _, id in ipairs(sortedKeys(contacts)) do
        if eligible(id, oldTeam, receivingTeam) then
            local ux,_,uz = spGetUnitPosition(id)
            -- Prefer a field rendezvous; do not force the route to a secret base.
            local score = mathAbs(distance(x,z,ux,uz)-targetDistance)
            if safehouses[spGetUnitDefID(id)] then score = score + 300 end
            if not bestScore or score < bestScore or (score == bestScore and id < best) then
                best, bestScore = id, score
            end
        end
    end
    return best, bestScore
end
local function groundPoint(x,z,defID)
    local margin = 64
    if x < margin or z < margin or x > Game.mapSizeX-margin or z > Game.mapSizeZ-margin then return end
    local y = spGetGroundHeight(x,z)
    if y < 0 then return end
    if defID and not spTestMoveOrder(defID,x,y,z,0,0,0,true,true,true) then return end
    return x,y,z
end
-- A dead drop is a remote cache. The execution site, a waiting collector
-- and the previous cache in a chain of ambushes must all be out of range.
local function dropPoint(record, casualty)
    local x,z = record.x,record.z
    if casualty then
        local dx,_,dz = spGetUnitPosition(casualty)
        if dx then x,z=dx,dz end
    end
    local excluded = {}
    local function exclude(id,clearance)
        local ux,_,uz = spGetUnitPosition(id)
        if ux then excluded[#excluded+1]={x=ux,z=uz,r2=clearance^2} end
    end
    for id in pairs(contacts) do
        if fieldOperatives[spGetUnitDefID(id)] and alive(id) then exclude(id,cfg.dropOperativeClearance) end
    end
    for id in pairs(drops) do exclude(id,cfg.dropSpacing) end
    local function clear(px,pz)
        if (px-x)^2+(pz-z)^2<cfg.dropDeathClearance^2 or
            (px-record.x)^2+(pz-record.z)^2<cfg.dropDeathClearance^2 then return false end
        for _,q in ipairs(excluded) do
            if (px-q.x)^2+(pz-q.z)^2<q.r2 then return false end
        end
        return true
    end
    -- Start between the two sides. Expand on both banks if the midpoint
    -- is flooded or occupied. Never relax the exclusion distances.
    local recipient = chooseRecipient(record.team,x,z,cfg.minRunDistance)
    local cx,cz = Game.mapSizeX/2,Game.mapSizeZ/2
    if recipient then
        local rx,_,rz=spGetUnitPosition(recipient)
        cx,cz=(x+rx)/2,(z+rz)/2
    end
    local phase = (record.sourceID+spGetGameFrame())%12
    local fallback
    for _,radius in ipairs({160,320,480,640,960,1280,1760,2400,3200,4800}) do
        for sector=0,11 do
            local angle = (sector+phase)*math.pi/6
            local px,pz = cx+mathCos(angle)*radius,cz+mathSin(angle)*radius
            if clear(px,pz) then
                local _,py = groundPoint(px,pz)
                if py then
                    if spTestMoveOrder(walkingDef,px,py,pz,0,0,0,true,true,true) then return px,py,pz end
                    if not fallback then fallback={px,py,pz} end
                end
            end
        end
    end
    -- Preserve the stalled-runner backup on maps with no walkable sample.
    if fallback and not casualty then return fallback[1],fallback[2],fallback[3] end
end
local function createDrop(record, casualty)
    if record.disclosed or record.dropID then return end
    local x,y,z=dropPoint(record,casualty)
    local id = x and spCreateUnit("deaddropicon", x,y,z,0,gaia)
    if not id then
        -- Unit cap/spawn failure must never silently delete compromised evidence.
        reveal(record,x or record.x,y or record.y,z or record.z,casualty)
        return
    end
    record.dropID = id
    local expires = spGetGameFrame()+cfg.dropLifetimeFrames
    drops[id] = {record=record, expires=expires, singleContact=casualty~=nil}
    nextExpiry = mathMin(nextExpiry,expires)
    spSetUnitRulesParam(id,"betrayal_drop",1,public)
    spSetUnitRulesParam(id,"betrayal_drop_expires",expires,public)
    label(id,casualty and "Send an operative to recover one enemy contact or destroy your own evidence."
        or "Send an operative to recover enemy intelligence or destroy your own evidence.")
    expose(id)
end
local function escapeObstacles(source)
    local obstacles = {}
    -- One snapshot per escape, not a scan per candidate or every simulation frame.
    -- Include both sides, third parties and unarmed charges; do not depend on LOS.
    for _, id in ipairs(spGetAllUnits()) do
        if id ~= source and alive(id) then
            local defID = spGetUnitDefID(id)
            local range = UnitDefs[defID].maxWeaponRange or 0
            local clearance = spGetUnitTeam(id) ~= gaia and cfg.escapeUnitClearance or 0
            if contacts[id] then clearance = mathMax(clearance,cfg.escapeContactClearance) end
            if range > 0 then clearance = mathMax(clearance,range+cfg.escapeWeaponBuffer) end
            if clearance > 0 then
                local x,_,z = spGetUnitPosition(id)
                obstacles[#obstacles+1] = {x=x,z=z,clearance=clearance}
            end
        end
    end
    return obstacles
end
local function clearExit(x,z,obstacles)
    for _, obstacle in ipairs(obstacles) do
        if distance(x,z,obstacle.x,obstacle.z) < obstacle.clearance then return false end
    end
    return true
end
local function escapePoint(id, fallbackRecipient, targetDistance, oldTeam, receivingTeam)
    local x,y,z = spGetUnitPosition(id)
    local defID = spGetUnitDefID(id)
    local obstacles = escapeObstacles(id)
    local nearby = spGetUnitsInCylinder(x,z,cfg.escapeSearchRadius)
    tableSort(nearby)
    local best, bestRecipient, bestHouse, score
    -- The house and rendezvous are chosen together. Emergence is at a walkable
    -- edge of a real civilian building, never inside its blocking volume.
    for _, house in ipairs(nearby) do
        local houseDef = spGetUnitDefID(house)
        local occupant = GG.houseHasSafeHouseTable and GG.houseHasSafeHouseTable[house]
        if houses[houseDef] and UnitDefs[houseDef].name ~= "house_ruin" and alive(house)
            and spGetUnitTeam(house) == gaia and not alive(occupant) then
            local hp,_,_,_,built = spGetUnitHealth(house)
            if hp and hp > 0 and (built or 1) >= 1 then
                local hx,_,hz = spGetUnitPosition(house)
                local sx,sy,sz,ox,oy,oz = spGetUnitCollisionVolumeData(house)
                local radius = mathSqrt((sx or 0)^2+(sz or 0)^2)/2
                    + mathSqrt((ox or 0)^2+(oz or 0)^2)
                for ring=0,1 do
                    local exitRadius = radius+cfg.escapeExitMargin+ring*96
                    for sector=0,15 do
                        local a = sector*math.pi/8
                        local px,py,pz = groundPoint(hx+mathCos(a)*exitRadius,
                            hz+mathSin(a)*exitRadius,defID)
                        if px then
                            local displacement = distance(x,z,px,pz)
                            if displacement >= cfg.minEscapeDistance and displacement <= cfg.escapeSearchRadius
                                and clearExit(px,pz,obstacles) then
                                local recipient, runScore = chooseRecipient(oldTeam,px,pz,targetDistance,receivingTeam)
                                if recipient then
                                    local cost = runScore+displacement*0.15
                                    if not score or cost < score then
                                        best,bestRecipient,bestHouse,score = {px,py,pz},recipient,house,cost
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    -- No suitable house: do not invent a building or knowingly teleport into a
    -- trap. The witness flees from here; death/stalling still protects the intel.
    return best or {x,y,z}, bestRecipient or fallbackRecipient, bestHouse
end
local function finishRunner(id, runner)
    local x,y,z = spGetUnitPosition(id)
    reveal(runner.record,x,y,z)
    if alive(runner.contact) then registerChild(runner.team,runner.contact,id) end
    runners[id] = nil
    spSetUnitRulesParam(id,"betrayal_runner",0,public)
    spSetUnitRulesParam(id,"betrayal_delivered",1,public)
    label(id,"Defector: intelligence delivered; permanently exposed")
    order(id,CMD.STOP)
    order(id,CMD.FIRE_STATE,{1})
    -- The new employer may command them now. The blown identity never cloaks again.
end
local function defect(id, record)
    if not alive(id) or defectors[id] then return end
    local defID = spGetUnitDefID(id)
    local speed = UnitDefs[defID].speed or 60
    local targetDistance = mathMax(cfg.minRunDistance,mathMin(cfg.maxRunDistance,speed*cfg.targetRunSeconds))
    local recipient = chooseRecipient(record.team,record.x,record.z,targetDistance,record.receiverTeam)
    if not recipient then
        -- No enemy contact exists. Keep the witness exposed and retry without inventing one.
        pending[id] = record
        spSetUnitRulesParam(id,"betrayal_pending",1,public)
        label(id,"DEFECTOR: exposed and awaiting an opposing contact")
        expose(id)
        return
    end
    local pos, escapeRecipient, escapeHouse = escapePoint(id,recipient,targetDistance,record.team,record.receiverTeam)
    recipient = escapeRecipient
    local team = spGetUnitTeam(recipient)
    -- Recreate cached-team scripts while migrating carried inventory safely.
    replacing = true
    local newID = replaceUnit(id,team,{position=pos,preserveGraph=false,beforeDestroy=function(newID)
        defectors[newID] = true
        runners[newID] = {record=record,team=team,recipient=recipient,escapeHouse=escapeHouse,started=spGetGameFrame(),
            lastProgress=spGetGameFrame(),lastX=pos[1],lastZ=pos[3]}
        spSetUnitRulesParam(newID,"betrayal_defector",1,public)
        spSetUnitRulesParam(newID,"betrayal_runner",1,public)
        spSetUnitRulesParam(newID,"betrayal_origin_team",record.team,public)
        spSetUnitRulesParam(newID,"betrayal_recipient",recipient,PRIVATE)
        expose(newID)
        label(newID,"DEFECTOR: reach a friendly operative or safehouse to deliver intelligence. Cannot cloak.")
        pending[id],executions[id] = nil,nil
    end})
    replacing = false
    if not newID then
        createDrop(record)
        pending[id]=record
        spSetUnitRulesParam(id,"betrayal_pending",1,public)
        label(id,"DEFECTOR: exposed and awaiting an opposing contact")
        expose(id)
        return
    end
    removeUnit(record.team,id)
    order(newID,CMD.FIRE_STATE,{0})
    order(newID,CMD.MOVE_STATE,{0})
    local tx,ty,tz = spGetUnitPosition(recipient)
    order(newID,CMD.MOVE,{tx,ty,tz})
end
function gadget:UnitCreated(id,def,team,builder)
    if operatives[def] or safehouses[def] then contacts[id]=true end
    if replacing or GG.UnitReplacement or team == gaia or not interrogatable[def] then return end
    if builder and alive(builder) then registerChild(team,builder,id); return end
    if operatives[def] and not roots[team] then
        roots[team]=id;registerParent(team,id);return
    end
    -- Stable fallback for script-spawned units. The graph stays parent/direct children.
    for _, other in ipairs(spGetTeamUnits(team)) do
        local d = spGetUnitDefID(other)
        if other~=id and ((operatives[def] and safehouses[d]) or (safehouses[def] and operatives[d])) then
            registerChild(team,other,id);return
        end
    end
    registerParent(team,id)
end
local function deliberateHit(id,team,attacker,attackerTeam)
    if not attacker or attacker==id or attackerTeam~=team then return false end
    local cmd,_,_,target = spGetUnitCurrentCommand(attacker)
    return cmd==CMD.ATTACK and target==id
end
function gadget:UnitPreDamaged(id,def,team,damage,paralyzer,weapon,projectile,attacker,attackerDef,attackerTeam)
    if drops[id] then return 0 end
    -- Protect only the handoff to the next simulation frame. The first hit is
    -- fully applied, including lethal damage; the chase has no damage immunity.
    if escapeReady[id] and spGetGameFrame() <= escapeReady[id] then return 0,0 end
    if damage<=0 or paralyzer or replacing then return damage end
    if deliberateHit(id,team,attacker,attackerTeam) and interrogatable[def] and not defectors[id] then
        pending[id] = pending[id] or snapshot(id,team)
    end
    -- A safehouse can die through its containing neutral house's death script.
    local safe = GG.houseHasSafeHouseTable and GG.houseHasSafeHouseTable[id]
    if safe and alive(safe) and deliberateHit(id,attackerTeam,attacker,attackerTeam)
        and spGetUnitTeam(safe)==attackerTeam then
        pending[safe] = pending[safe] or snapshot(safe,attackerTeam)
    end
    return damage
end
function gadget:UnitDamaged(id,def,team,damage,paralyzer)
    local record = pending[id]
    if record and operatives[def] and not record.escapeScheduled and not paralyzer and alive(id) then
        -- Another damage handler may have absorbed the hit after our snapshot.
        if damage <= 0 then pending[id]=nil;return end
        local hp = spGetUnitHealth(id)
        if hp and hp > 0 then
            record.escapeScheduled = true
            escapeReady[id] = spGetGameFrame()+1
            spSetUnitRulesParam(id,"betrayal_pending",1,public)
            expose(id)
        end
    end
end
function gadget:AllowCommand(id,def,team,cmd,params)
    if internalOrder then return true end
    if runners[id] or (pending[id] and operatives[def]) then
        -- Players choose a rendezvous by moving their contact. The fleeing witness
        -- cannot be turned into a scout, transport passenger, builder or attacker.
        return false
    end
    if defectors[id] and (cmd==CMD.CLOAK or cmd==CMD.SELFD) then return false end
    if cmd==CMD.LOAD_UNITS and params and #params==1 and runners[params[1]] then return false end
    if cmd~=CMD.SELFD or team==gaia or not interrogatable[def] then return true end
    if executions[id] then
        executions[id]=nil
        spSetUnitRulesParam(id,"betrayal_execution_frame",0,public)
        label(id,UnitDefs[def].humanName or UnitDefs[def].name)
    else
        local finish = spGetGameFrame()+cfg.selfDestructFrames
        executions[id] = {frame=finish,record=snapshot(id,team)}
        spSetUnitRulesParam(id,"betrayal_execution_frame",finish,public)
        label(id,"Termination ordered: betrayal in 5 seconds. Ctrl+D again cancels.")
    end
    return false
end
function gadget:AllowUnitCloak(id)
    return not defectors[id] and not pending[id]
end
function gadget:AllowUnitTransport(transporter,transporterDef,transporterTeam,id)
    return not runners[id]
end
function gadget:AllowUnitTransfer(id) return not runners[id] and not pending[id] and not executions[id] end
function gadget:UnitDestroyed(id,def,team,attacker,attackerDef,attackerTeam)
    contacts[id]=nil
    escapeReady[id]=nil
    if not replacing and not GG.UnitReplacement and interrogatable[def] and team~=gaia then
        local runner = runners[id]
        local record = pending[id] or (executions[id] and executions[id].record)
        if runner then
            -- A runner still carries the original employer's evidence.
            createDrop(runner.record,id)
        elseif fieldOperatives[def] then
            -- A delivered defector now has a different employer and contacts.
            -- Never resurrect the old dossier or reward a cancelled build.
            local _,_,_,_,built = spGetUnitHealth(id)
            if not built or built>=1 then createDrop(record or snapshot(id,team),id) end
        elseif not defectors[id] and (record or attackerTeam==team) then
            createDrop(record or snapshot(id,team))
        end
    end
    runners[id],defectors[id],pending[id],executions[id],drops[id]=nil,nil,nil,nil,nil
    if not replacing and interrogatable[def] then removeUnit(team,id) end
    -- Prevent a recycled unit ID from inheriting a dead contact's identity.
    for _, r in pairs(runners) do r.record.links[id]=nil end
    for _, d in pairs(drops) do d.record.links[id]=nil end
    for _, r in pairs(pending) do r.links[id]=nil end
    for _, e in pairs(executions) do e.record.links[id]=nil end
end
function gadget:GameFrame(frame)
    -- Expire before pickup, even between the half-second collection checks.
    if frame>=nextExpiry then
        nextExpiry=math.huge
        for _,id in ipairs(sortedKeys(drops)) do
            local d=drops[id]
            if frame>=d.expires then
                drops[id]=nil
                if alive(id) then spDestroyUnit(id,false,true) end
            else
                nextExpiry=mathMin(nextExpiry,d.expires)
            end
        end
    end
    for _, id in ipairs(sortedKeys(executions)) do
        local execution=executions[id]
        if frame>=execution.frame then
            executions[id]=nil
            if alive(id) then
                execution.record=snapshot(id,spGetUnitTeam(id))
                spSetUnitRulesParam(id,"betrayal_execution_frame",0,public)
                if operatives[spGetUnitDefID(id)] then
                    execution.record.escapeScheduled=true
                    pending[id]=execution.record
                    escapeReady[id]=frame
                else
                    createDrop(execution.record)
                    replacing=true;spDestroyUnit(id,true,false);replacing=false
                    removeUnit(execution.record.team,id)
                end
            end
        end
    end
    local attempted = {}
    for _, id in ipairs(sortedKeys(escapeReady)) do
        if frame >= escapeReady[id] then
            escapeReady[id]=nil
            attempted[id]=true
            if pending[id] then defect(id,pending[id]) end
        end
    end
    if frame % cfg.updateFrames ~= 0 then return end
    for _, id in ipairs(sortedKeys(pending)) do
        if pending[id].escapeScheduled and not attempted[id] and not escapeReady[id]
            and alive(id) and operatives[spGetUnitDefID(id)] then
            defect(id,pending[id])
        end
    end
    for _, id in ipairs(sortedKeys(runners)) do
        local r=runners[id]
        if alive(id) then
            expose(id)
            local x,y,z=spGetUnitPosition(id)
            local contact
            for _, other in ipairs(spGetUnitsInCylinder(x,z,cfg.deliveryRadius)) do
                if other~=id and eligible(other,r.record.team,r.team) then contact=other;break end
            end
            if contact then
                if r.contact~=contact then
                    r.contact=contact;r.contactSince=frame;order(id,CMD.STOP)
                end
                if frame-r.contactSince>=cfg.deliveryFrames then finishRunner(id,r) end
            else
                r.contact,r.contactSince=nil,nil
                if not eligible(r.recipient,r.record.team,r.team) then
                    r.recipient=chooseRecipient(r.record.team,x,z,cfg.minRunDistance,r.team)
                end
                if r.recipient then
                    local tx,ty,tz=spGetUnitPosition(r.recipient)
                    order(id,CMD.MOVE,{tx,ty,tz})
                end
                if distance(x,z,r.lastX,r.lastZ)>32 then
                    r.lastProgress,r.lastX,r.lastZ=frame,x,z
                elseif frame-r.lastProgress>cfg.stalledFrames then
                    -- Failed path / destroyed bridge: publish the backup, never teleport again.
                    createDrop(r.record)
                    r.lastProgress=frame
                end
            end
        end
    end
    for _, id in ipairs(sortedKeys(drops)) do
        local d=drops[id]
        if alive(id) then
            local x,y,z=spGetUnitPosition(id)
            for _, other in ipairs(spGetUnitsInCylinder(x,z,cfg.deliveryRadius)) do
                if fieldOperatives[spGetUnitDefID(other)] and alive(other) and not runners[other]
                    and not spGetUnitTransporter(other) and spGetUnitTeam(other)~=gaia then
                    local hp,_,stun,_,built=spGetUnitHealth(other)
                    if hp and hp>0 and (stun or 0)<hp and (built or 1)>=1 then
                        if not allied(spGetUnitTeam(other),d.record.team) then
                            reveal(d.record,x,y,z,d.singleContact)
                        end
                        drops[id]=nil
                        spDestroyUnit(id,false,true)
                        break
                    end
                end
            end
        else drops[id]=nil end
    end
end
function gadget:Initialize()
    initalizeInheritanceManagement()
    GG.OperativesDiscovered=GG.OperativesDiscovered or {}
    for _,id in ipairs(spGetAllUnits()) do
        local def=spGetUnitDefID(id)
        if operatives[def] or safehouses[def] then contacts[id]=true end
    end
    -- Public lifecycle tables also let other synced systems avoid commandeering runners.
    GG.BetrayalRunners,GG.BetrayalDefectors=runners,defectors
    GG.StartBetrayalRunner = function(id, receiverTeam)
        if not alive(id) or not operatives[spGetUnitDefID(id)] or defectors[id] or pending[id] then return false end
        local record=snapshot(id,spGetUnitTeam(id))
        record.receiverTeam=receiverTeam
        record.escapeScheduled=true
        pending[id]=record;escapeReady[id]=spGetGameFrame()+1
        spSetUnitRulesParam(id,"betrayal_pending",1,public)
        expose(id)
        return true
    end
    GG.BetrayalUnitReplaced = function(oldID,newID,oldTeam,newTeam)
        -- Preserve real graph edges instead of inventing a nearby recruiter.
        local graph=GG.InheritanceTable
        if not graph then return end
        graph[newTeam]=graph[newTeam] or {}
        local children=graph[oldTeam] and graph[oldTeam][oldID]
        if children then graph[oldTeam][oldID]=nil;graph[newTeam][newID]=children end
        for _,parents in pairs(graph) do
            for _,children in pairs(parents) do
                if children[oldID] then children[oldID]=nil;children[newID]=true end
            end
        end
        if roots[oldTeam]==oldID then roots[oldTeam]=nil end
    end
end
function gadget:Shutdown()
    GG.BetrayalRunners,GG.BetrayalDefectors=nil,nil
    GG.StartBetrayalRunner,GG.BetrayalUnitReplaced=nil,nil
end
