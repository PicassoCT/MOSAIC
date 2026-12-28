function gadget:GetInfo()
    return {name="Game_Police",desc="Delayed incident response and fallible police searches",
        author="Picasso, Mosaic contributors",license="GPL3",layer=3,enabled=true}
end
if not gadgetHandler:IsSyncedCode() then return end
VFS.Include("scripts/lib_UnitScript.lua")
VFS.Include("scripts/lib_mosaic.lua")

local config = getGameConfig()
local scanner = VFS.Include("luarules/gadgets/include/police_scanner_reports.lua").New()
local cfg = config.police
local gaia = Spring.GetGaiaTeamID()
local ally = Spring.GetTeamAllyTeamID(gaia)
local policeTypes = getPoliceTypes(UnitDefs)
local responseTypes = getPoliceTypes(UnitDefs)
local safehouseTypes = getSafeHouseTypeTable(UnitDefs)
local cyberDef = UnitDefNames.icon_cybercrime.id
local civilians = getMobileCivilianDefIDTypeTable(UnitDefs)
local walking = getCultureUnitModelTypes(config.game.culture,"civilian",UnitDefs)
local trucks = getCultureUnitModelTypes(config.game.culture,"truck",UnitDefs)
local houses = getCultureUnitModelTypes(config.game.culture,"house",UnitDefs)
local scraps = getScrapheapTypeTable(UnitDefs)
local incidents, officers = {}, {}
local revealedSafehouses = {}
local bribery, hostages, patrols, emergency, nearMisses, carChase, waterSearch
local damageToPolice = 0
local reportDelay = cfg.dispatch.reportDelayFrames or 240
local escapeTime = cfg.pursuit.escapeFrames or 900
local searchTime = cfg.pursuit.searchFrames or 1350
local sightRange = cfg.pursuit.sightRange or 650
local searchRadius = cfg.pursuit.searchRadius or 600
GG.PoliceInPursuit = GG.PoliceInPursuit or {}
GG.PoliceExposureUntil = GG.PoliceExposureUntil or {}

-- Cache API functions used by callbacks in this scope.
local mathCos = math.cos
local mathMax = math.max
local mathMin = math.min
local mathRandom = math.random
local mathSin = math.sin
local spCreateUnit = Spring.CreateUnit
local spDestroyUnit = Spring.DestroyUnit
local spGetAllUnits = Spring.GetAllUnits
local spGetGameFrame = Spring.GetGameFrame
local spGetGroundHeight = Spring.GetGroundHeight
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitHealth = Spring.GetUnitHealth
local spGetUnitIsCloaked = Spring.GetUnitIsCloaked
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitLosState = Spring.GetUnitLosState
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitRadius = Spring.GetUnitRadius
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetUnitStates = Spring.GetUnitStates
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
local spGiveOrderToUnit = Spring.GiveOrderToUnit
local spSetUnitCloak = Spring.SetUnitCloak
local spSetUnitNeutral = Spring.SetUnitNeutral
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local spTestMoveOrder = Spring.TestMoveOrder
local spValidUnitID = Spring.ValidUnitID
local tableSort = table.sort

-- Buildings can be armed, and some turrets also carry BUILDING. Classify
-- combatants once instead of relying on the engine's target priorities.
local combatants = getOperativeTypeTable(UnitDefs)
local combatantNames = {
    "civilian_suicidebomber", "ground_tank_day", "ground_tank_night",
    "ground_walker_mg", "ground_walker_drone", "ground_walker_flame",
    "ground_truck_mg", "ground_truck_mortar", "ground_truck_rocket",
    "ground_truck_antiarmor", "ground_truck_ssied",
    "civilian_truck_mg", "civilian_truck_mortar", "civilian_truck_rocket", "civilian_truck_ssied",
    "ground_turret_mg", "ground_turret_mortar", "ground_turret_rocket",
    "ground_turret_sniper", "ground_turret_antiarmor", "ground_turret_ssied",
    "ground_turret_dronegrenade", "ground_turret_cm_airstrike", "ground_turret_cm_transport",
    "ground_turret_cm_antiarmor", "ground_turret_cm_airtransport",
    "air_copter_mg", "air_copter_antiarmor", "air_copter_ssied", "air_copter_blackhawk",
    "air_plane_artillery", "air_plane_fighterjet", "air_plane_rocket", "air_plane_sniper",
    "air_copter_aerosol_depressol", "air_copter_aerosol_orgyanyl",
    "air_copter_aerosol_tollwutox", "air_copter_aerosol_wanderlost",
}
for _,name in ipairs(combatantNames) do
    local def = UnitDefNames[name]
    if def then combatants[def.id] = true end
end

local function policeTarget(target,state)
    local defID = target and spGetUnitDefID(target)
    if state and state.emergency then
        return combatants[defID] ~= nil and emergency.Target(state.emergency,target)
    end
    if combatants[defID] then return true end
    -- Reports about property or crime icons still dispatch a response.
    -- Only a suspect on foot or in traffic can become a target this way.
    return incidents[target] ~= nil and (walking[defID] or trucks[defID]) ~= nil
end

-- Return fire and queued engine attacks can bypass automatic target selection.
-- Check at firing time too. Never filter damage from a shot already in flight.
local function blockPoliceShot(id,target)
    local state = officers[id]
    return state ~= nil and not policeTarget(target,state)
end

local function alive(id)
    return id and spValidUnitID(id) and not spGetUnitIsDead(id)
end
local function position(id)
    if not alive(id) then return end
    local x,y,z = spGetUnitPosition(id)
    if x then return {x=x,y=y,z=z} end
end
local function move(id,p)
    spGiveOrderToUnit(id,CMD.MOVE,{p.x,spGetGroundHeight(p.x,p.z),p.z},{})
end
local function expose(id,frame)
    if alive(id) then GG.PoliceExposureUntil[id] = frame+escapeTime end
end
local function canSee(officer, target)
    local p,t = position(officer),position(target)
    local los = t and spGetUnitLosState(target,ally)
    return p and t and not spGetUnitIsCloaked(target) and
        (p.x-t.x)^2+(p.z-t.z)^2 <= sightRange^2 and los and los.los
end
bribery = VFS.Include("luarules/gadgets/include/police_bribery.lua").New(config, officers, position, move, canSee)
for defID in pairs(bribery.types) do policeTypes[defID] = true end

local function revealSafehouses(incidentUnit, frame)
    local p = position(incidentUnit)
    if not p then return end
    for _, id in ipairs(spGetUnitsInCylinder(p.x,p.z,config.espionage.bribe.safehouseRevealRange)) do
        if safehouseTypes[spGetUnitDefID(id)] then
            local previous = revealedSafehouses[id]
            local states = spGetUnitStates(id) or {}
            revealedSafehouses[id] = {untilFrame = frame+config.espionage.bribe.safehouseRevealFrames,
                restore = previous and previous.restore or states.cloak == true or states.cloak == 1}
            spSetUnitCloak(id,false)
        end
    end
end
local function report(victim,attacker,kind)
    local p = position(victim)
    if not p or not alive(attacker) then return end
    local frame = spGetGameFrame()
    local incident = incidents[attacker]
    if not incident then
        incident = {attacker=attacker,due=frame+reportDelay}
        incidents[attacker] = incident
    end
    -- The caller reports the victim's location, not the shooter's live coordinates.
    incident.location,incident.expires = p,frame+reportDelay+searchTime
    incident.kind = kind or "violence"
    scanner.Report(incident.kind, p)
    expose(attacker,frame)
    bribery.Witness(attacker)
    GG.PoliceActionSoundInterVallStartFrame = frame
end

local function spawnLocation(p)
    local candidates = {}
    for id,data in pairs(GG.BuildingTable or {}) do
        if alive(id) and (data.x-p.x)^2+(data.z-p.z)^2 >= cfg.dispatch.minSpawnDistance^2 then
            candidates[#candidates+1] = id
        end
    end
    tableSort(candidates,function(a,b)
        local pa,pb = GG.BuildingTable[a],GG.BuildingTable[b]
        local da,db = (pa.x-p.x)^2+(pa.z-p.z)^2,(pb.x-p.x)^2+(pb.z-p.z)^2
        return da < db or (da == db and a < b)
    end)
    for _,id in ipairs(candidates) do
        local b = GG.BuildingTable[id]
        local r = (spGetUnitRadius(id) or 100)+80
        for side=0,7 do
            local angle = side*math.pi/4
            local x,z = b.x+mathCos(angle)*r,b.z+mathSin(angle)*r
            if x>0 and z>0 and x<Game.mapSizeX and z<Game.mapSizeZ then
                local y = spGetGroundHeight(x,z)
                if spTestMoveOrder(UnitDefNames.policetruck.id,x,y,z) then
                    return x,y,z
                end
            end
        end
    end
end

hostages = VFS.Include("luarules/gadgets/include/police_hostages.lua").New(config, officers, position, move, spawnLocation, scanner.Report)

local function dispatch(incident,frame)
    local preferred = waterSearch and waterSearch.ReleaseForIncident(incident.location,incident.kind)
    local officer, count = preferred,0
    for id,state in pairs(officers) do
        if not state.patrol then count=count+1 end
        if not preferred and not state.patrol and not state.chase and not state.waterSearch
            and not state.returningToPad and not state.incident and not state.cordon and not state.emergency and not GG.PoliceBribes[id] and alive(id) and
            (not officer or id<officer) then officer=id end
    end
    if not officer and count < cfg.population.maxOfficers then
        local x,y,z = spawnLocation(incident.location)
        if x then
            local name = "policetruck"
            if damageToPolice > 2500 or config.game.states.anarchy == GG.GlobalGameState or
                config.game.states.pacification == GG.GlobalGameState then
                local choices = {}
                for defID in pairs(responseTypes) do choices[#choices+1]=defID end
                tableSort(choices)
                if #choices>0 then name=UnitDefs[choices[mathRandom(#choices)]].name end
                damageToPolice=mathMax(0,damageToPolice-2500)
            end
            -- Creation here returns the exact officer for this incident.
            officer=spCreateUnit(name,x,y,z,0,gaia)
        end
    end
    if not officer then return false end
    officers[officer] = {incident=incident,nextOrder=frame+90,expires=frame+cfg.dispatch.durationFrames}
    incident.officer=officer
    GG.PoliceInPursuit[officer]=incident.attacker
    move(officer,incident.location)
    return true
end

local function releaseOfficer(id,frame)
    local state=officers[id]
    if state and state.incident then state.incident.officer=nil end
    GG.PoliceInPursuit[id]=nil
    if state then
        state.incident=nil
        state.expires=frame+cfg.dispatch.durationFrames
        if not GG.PoliceBribes[id] then spGiveOrderToUnit(id,CMD.STOP,{}, {}) end
    end
end

local function cancelCyberCrime(id)
    local incident = incidents[id]
    if incident and incident.kind == "cybercrime" then
        if incident.officer then releaseOfficer(incident.officer,spGetGameFrame()) end
        incidents[id] = nil
    end
end
local function reportCyberCrime(id, building, due)
    local p = position(building)
    if not p or not alive(id) then return end
    incidents[id] = {attacker=id,location=p,due=due,kind="cybercrime",
        expires=spGetGameFrame()+config.espionage.cybercrime.durationFrames+searchTime}
end

function gadget:UnitFinished(id,defID,team)
    bribery.Finished(id,defID,team)
end
function gadget:AllowCommand(id,defID,team,command,params)
    if command==CMD.ATTACK and #params==1 and blockPoliceShot(id,params[1]) then return false end
    if revealedSafehouses[id] and command==CMD.CLOAK then
        revealedSafehouses[id].restore=params[1]~=0
    end
    return bribery.Command(id,defID,team,command,params)
end
function gadget:AllowWeaponTarget(id,target,weaponNum,weaponDef,priority)
    local state = officers[id]
    if not state then return true,priority end
    return not state.waterSearch and not state.returningToPad and policeTarget(target,state)
        and not hostages.IsHoldingFire(id) and bribery.AllowWeaponTarget(id,target),priority
end
function gadget:AllowUnitCloak(id)
    local exposure = revealedSafehouses[id]
    return not exposure or spGetGameFrame() >= exposure.untilFrame
end
function gadget:UnitTaken(id,defID)
    if emergency then emergency.Removed(id) end
    if waterSearch then waterSearch.Removed(id) end
    if UnitDefNames.house_spinner and defID==UnitDefNames.house_spinner.id then
        spSetUnitRulesParam(id,"police_spinner_retiring",0,{inlos=true})
    end
    if carChase then carChase.Removed(id) end
    hostages.Destroyed(id)
    bribery.Destroyed(id)
    if defID == UnitDefNames.icon_bribe.id and alive(id) then spDestroyUnit(id,false,true) end
    if officers[id] then
        releaseOfficer(id,spGetGameFrame())
        officers[id] = nil
    end
end

function gadget:UnitCreated(id,defID,team,builder)
    local routine = GG.PoliceRoutineSpawn or (GG.PoliceRoutinePatrol and GG.PoliceRoutinePatrol[id])
    bribery.Created(id,defID,builder)
    if policeTypes[defID] and spGetUnitTeam(id)==gaia then
        officers[id]={expires=spGetGameFrame()+cfg.dispatch.durationFrames,patrol=routine,
            waterSearch=GG.PoliceWaterSearchSpawn}
        if UnitDefNames.house_spinner and defID==UnitDefNames.house_spinner.id then
            officers[id].expires=math.huge -- The unit script owns its normal service lifetime and pad landing.
            officers[id].returningToPad=spGetUnitRulesParam(id,"police_spinner_retiring")==1
        end
        if GG.PoliceWaterSearchSpawn then
            spSetUnitRulesParam(id,"police_water_search",1,{inlos=true})
        end
        spSetUnitNeutral(id,false)
    end
    -- Cybercrime reports only after completion, at its building, with a slow response.
    if defID ~= cyberDef and isOffenceIcon(UnitDefs,defID) then report(id,id) end
    if scraps[defID] then
        local x,_,z=spGetUnitPosition(id)
        if x then registerEmergency(x,z) end
    end
end
function gadget:UnitDestroyed(id,defID)
    if emergency then emergency.Removed(id) end
    if waterSearch then waterSearch.Removed(id,true) end
    if carChase then carChase.Removed(id,true) end
    hostages.Destroyed(id)
    bribery.Destroyed(id)
    if officers[id] then
        local incident=officers[id].incident
        if incident then incident.officer=nil end
        officers[id]=nil
        GG.PoliceInPursuit[id]=nil
        if GG.PoliceRoutineBoarding ~= id then
            damageToPolice=damageToPolice+500
        end
    end
    if incidents[id] and incidents[id].officer then
        releaseOfficer(incidents[id].officer,spGetGameFrame())
    end
    incidents[id]=nil
    revealedSafehouses[id]=nil
    GG.PoliceExposureUntil[id]=nil
    if walking[defID] and not (GG.DiedPeacefully and GG.DiedPeacefully[id]) then
        local x,_,z=spGetUnitPosition(id)
        if x then registerEmergency(x,z) end
    end
end
function gadget:UnitDamaged(id,defID,team,damage,paralyzer,weaponID,projectileID,attacker,attackerDef,attackerTeam)
    bribery.Damaged(id,attacker,damage)
    if damage>0 and not paralyzer and weaponID~=WeaponDefNames.closecombat.id and
        (officers[id] or officers[attacker]) then
        revealSafehouses(id,spGetGameFrame())
    end
    if not attackerTeam or attackerTeam==gaia or damage<=0 or paralyzer then return end
    -- The arena reports the start of a fight once. Melee hits do not dispatch police.
    if weaponID==WeaponDefNames.closecombat.id then return end
    if civilians[defID] or trucks[defID] or houses[defID] or policeTypes[defID] then
        report(id,attacker)
    end
end
function gadget:Initialize()
    GG.BlockPoliceShot = blockPoliceShot
    -- Recoil skips AllowWeaponTarget for unwatched weapons. Watch only the
    -- police loadouts, including the spinner and emergency response tank.
    for defID in pairs(policeTypes) do
        for _,slot in ipairs(UnitDefs[defID].weapons or {}) do
            Script.SetWatchAllowTarget(slot.weaponDef, true)
        end
    end
    if cfg.waterSearch then
        waterSearch=VFS.Include("luarules/gadgets/include/police_water_search.lua").New(config,officers,position,spawnLocation)
        GG.PoliceSpinners=waterSearch
    end
    nearMisses = VFS.Include("luarules/gadgets/include/police_near_misses.lua").New(config, position, move)
    patrols = VFS.Include("luarules/gadgets/include/police_patrols.lua").New(config, officers, position, move, trucks)
    if cfg.emergency then
        emergency = VFS.Include("luarules/gadgets/include/police_emergency.lua").New(
            config, officers, position, move, patrols, scanner, canSee)
        GG.PoliceEmergency = emergency
    end
    if cfg.carChase then
        carChase = VFS.Include("luarules/gadgets/include/police_car_chase.lua").New(config, officers, position, move)
    end
    GG.ReportBomberCharge = function(id)
        report(id,id,"bomber")
        scanner.Flush()
    end
    GG.ReportDefusal = function(payload)
        local p = position(payload)
        if not p then return end
        scanner.Flush()
        scanner.Report("defusal", p)
        scanner.Flush()
    end
    GG.ReportCloseCombat = function(x, y, z)
        -- Report the arena once, without starting a pursuit or tracking either fighter.
        scanner.Flush()
        scanner.Report("close_combat", {x=x, y=y, z=z})
        scanner.Flush()
    end
    GG.ReportSwimming = function(id)
        local p = position(id)
        if not p then return false end
        -- This is a public sighting, not a crime or a pursuit. Preserve any
        -- queued incident before publishing this fixed water-entry location.
        scanner.Flush()
        scanner.Report("swimming", p)
        scanner.Flush()
        if waterSearch then waterSearch.Report(p,spGetGameFrame()) end
        return true
    end
    GG.PoliceHostages = hostages
    GG.ReportCyberCrime = reportCyberCrime
    GG.CancelCyberCrimeReport = cancelCyberCrime
    GG.PoliceActionSoundInterVallStartFrame=spGetGameFrame()
    for _,id in ipairs(spGetAllUnits()) do
        if policeTypes[spGetUnitDefID(id)] then self:UnitCreated(id,spGetUnitDefID(id)) end
        local _,_,_,_,progress=spGetUnitHealth(id)
        if progress and progress>=1 then self:UnitFinished(id,spGetUnitDefID(id),spGetUnitTeam(id)) end
    end
end
function gadget:GameFrame(frame)
    if frame%15~=0 then return end
    bribery.Update(frame)
    hostages.Update(frame)
    patrols.Update(frame)
    if emergency then emergency.Update(frame) end
    for attacker,incident in pairs(incidents) do
        if not alive(attacker) or frame>=incident.expires then
            if incident.officer then releaseOfficer(incident.officer,frame) end
            incidents[attacker]=nil
        elseif not incident.officer and frame>=incident.due then
            if incident.kind == "cybercrime" and not incident.scannerReported then
                scanner.Report("cybercrime", incident.location)
                incident.scannerReported = true
            end
            if not dispatch(incident,frame) then incident.due=frame+90 end
        end
    end
    if carChase then carChase.Update(frame) end
    if waterSearch then waterSearch.Update(frame) end
    for id,state in pairs(officers) do
        local incident=state.incident
        if incident and incident.kind=="hostage_death" and
            (not alive(incident.attacker) or frame>=state.expires) then
            releaseOfficer(id,frame);incident=nil
        end
        if state.waterSearch or state.returningToPad then
            -- The airborne search owns a fixed report location and its lifetime.
        elseif state.patrol then
            -- Routine visits have their own route and lifetime, independent of dispatch.
        elseif state.chase then
            -- The chase controller follows civilian traffic without attacking.
        elseif state.emergency then
            -- The emergency detail owns its route, firing rules and lifetime.
        elseif state.cordon then
            -- The containment controller owns road placement and holds fire.
        elseif GG.PoliceBribes[id] then
            -- Movement and target suppression are owned by the active bribe.
        elseif incident and incident.kind=="cybercrime" then
            local p=position(id)
            if p and (p.x-incident.location.x)^2+(p.z-incident.location.z)^2 <= config.espionage.cybercrime.policeInterruptRange^2 then
                if GG.CyberCrime then GG.CyberCrime.Stop(incident.attacker) end
            elseif p and frame>=state.nextOrder then
                move(id,incident.location)
                state.nextOrder=frame+90
            end
        elseif incident then
            -- Seeing a reported building must not renew a pursuit forever.
            local p=position(id)
            local target=policeTarget(incident.attacker) and position(incident.attacker)
            local los=target and spGetUnitLosState(incident.attacker,ally)
            local visible=p and target and not spGetUnitIsCloaked(incident.attacker) and
                (p.x-target.x)^2+(p.z-target.z)^2 <= sightRange^2 and los and los.los
            if visible then
                nearMisses.Cancel(state)
                expose(incident.attacker,frame)
                incident.expires=frame+searchTime
                state.lastSeen={x=target.x,y=target.y,z=target.z}
                if frame>=state.nextOrder then
                    spGiveOrderToUnit(id,CMD.ATTACK,{incident.attacker},{})
                    state.nextOrder=frame+90
                end
                state.wasVisible=true
            elseif nearMisses.Update(id,state,frame) then
                -- A brief fixed drive-by does not reveal or track the disguised suspect.
            elseif p and frame>=state.nextOrder then
                local goal=state.lastSeen or incident.location
                local d=(p.x-goal.x)^2+(p.z-goal.z)^2
                if d<180^2 then state.searching=true end
                if state.searching then
                    local angle=mathRandom()*2*math.pi
                    local r=mathRandom(100,searchRadius)
                    move(id,{x=mathMax(1,mathMin(Game.mapSizeX-1,goal.x+mathCos(angle)*r)),
                        z=mathMax(1,mathMin(Game.mapSizeZ-1,goal.z+mathSin(angle)*r))})
                else move(id,goal) end
                state.nextOrder=frame+150
                state.wasVisible=false
            end
        elseif frame>=state.expires and not (UnitDefNames.house_spinner and spGetUnitDefID(id)==UnitDefNames.house_spinner.id) then
            spDestroyUnit(id,false,true)
        end
    end
    for id,untilFrame in pairs(GG.PoliceExposureUntil) do
        if frame>=untilFrame or not alive(id) then GG.PoliceExposureUntil[id]=nil end
    end
    for id,exposure in pairs(revealedSafehouses) do
        if frame>=exposure.untilFrame or not alive(id) then
            revealedSafehouses[id]=nil
            if alive(id) and exposure.restore then spSetUnitCloak(id,true) end
        end
    end
    scanner.Flush()
end

function gadget:Shutdown()
    GG.BlockPoliceShot = nil
    if emergency then emergency.Shutdown() end
    GG.PoliceEmergency = nil
    if waterSearch then waterSearch.Shutdown() end
    if GG.PoliceSpinners==waterSearch then GG.PoliceSpinners=nil end
    GG.ReportBomberCharge = nil
    GG.ReportDefusal = nil
    GG.ReportCloseCombat = nil
    GG.ReportSwimming = nil
    if carChase then carChase.Shutdown() end
    if patrols then patrols.Shutdown() end
    hostages.Shutdown()
    if GG.PoliceHostages == hostages then GG.PoliceHostages=nil end
    GG.ReportCyberCrime,GG.CancelCyberCrimeReport=nil,nil
    GG.PoliceBribes=nil
end
