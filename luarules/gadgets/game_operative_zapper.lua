function gadget:GetInfo()
    return {name="Operative zapper", desc="Covert electrical sabotage of enemy military machines",
        author="MOSAIC contributors", license="GPL3", layer=0, enabled=true}
end

VFS.Include("luarules/configs/commandsIDs.lua")
local ZAP = CMD_OPERATIVE_ZAPPER
local cursor = "icexuick_200/cursorzapper"
local soundEvent = "MosaicZapperContact"

if not gadgetHandler:IsSyncedCode() then
    local function contact(_, x, y, z)
        local _,fullView = Spring.GetSpectatingState()
        if fullView or Spring.IsPosInLos(x,y,z,Spring.GetMyAllyTeamID()) then
            Spring.PlaySoundFile("sounds/air/copter/electricbulletsImpact.ogg",0.7,x,y,z,"sfx")
        end
    end
    function gadget:Initialize()
        Spring.AssignMouseCursor("Zapper",cursor,true,false)
        Spring.SetCustomCommandDrawData(ZAP,"Zapper",{0.35,0.88,1,0.85})
        gadgetHandler:AddSyncAction(soundEvent,contact)
    end
    function gadget:Shutdown()
        gadgetHandler:RemoveSyncAction(soundEvent)
    end
    return
end

local range, seconds = 180, 20
local fps = Game.gameSpeed or 30
local readyParam = "zapper_ready_frame"
local allied = {allied=true}
local reloading, agents, shocked = {}, {}, {}
local deathParam, attackerParam = "zapper_death_frame", "zapper_attacker"
local stunFrames = 3*fps
local scanInterval = 6
local operatives, machines = {}, {}
local function registerNames(set,names)
    for _,name in ipairs(names) do
        local def = UnitDefNames[name]
        if def then set[def.id] = true end
    end
end
registerNames(operatives,{"operativeasset","operativeinvestigator","operativepropagator"})
-- Explicit military chassis only. Disguises, ordinary traffic, strategic
-- buildings, missiles and their payloads are never candidates.
registerNames(machines,{
    "air_copter_mg","air_copter_antiarmor","air_copter_ssied","air_copter_scoutlett",
    "air_parachut_dropdrone","air_copter_blackhawk","air_copter_aerosol_orgyanyl",
    "air_copter_aerosol_wanderlost","air_copter_aerosol_tollwutox","air_copter_aerosol_depressol",
    "ground_turret_mg","ground_turret_mortar","ground_turret_sniper","ground_turret_rocket",
    "ground_turret_antiarmor","ground_turret_ssied","ground_turret_dronegrenade",
    "ground_turret_cm_airstrike","ground_turret_cm_transport","ground_turret_cm_antiarmor",
    "ground_turret_cm_airtransport","ground_walker_mg","ground_walker_drone","ground_walker_flame",
    "ground_tank_day","ground_tank_night","ground_truck_mg","ground_truck_mortar",
    "ground_truck_rocket","ground_truck_antiarmor","ground_truck_ssied",
    "civilian_truck_mg","civilian_truck_mortar","civilian_truck_rocket","civilian_truck_ssied",
})

local gaia = Spring.GetGaiaTeamID()
local spGetGameFrame = Spring.GetGameFrame
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitAllyTeam = Spring.GetUnitAllyTeam
local spAreTeamsAllied = Spring.AreTeamsAllied
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitIsStunned = Spring.GetUnitIsStunned
local spGetUnitIsCloaked = Spring.GetUnitIsCloaked
local spGetUnitTransporter = Spring.GetUnitTransporter
local spGetUnitLosState = Spring.GetUnitLosState
local spValidUnitID = Spring.ValidUnitID
local spClearUnitGoal = Spring.ClearUnitGoal
local spSetUnitMoveGoal = Spring.SetUnitMoveGoal
local spFindUnitCmdDesc = Spring.FindUnitCmdDesc
local spEditUnitCmdDesc = Spring.EditUnitCmdDesc
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local spGetUnitStates = Spring.GetUnitStates
local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
local spGetUnitsInSphere = Spring.GetUnitsInSphere
local spGetUnitHealth = Spring.GetUnitHealth
local spSetUnitHealth = Spring.SetUnitHealth
local spDestroyUnit = Spring.DestroyUnit
local spSpawnCEG = Spring.SpawnCEG
local mathMax = math.max
local mathCeil = math.ceil
local mathSqrt = math.sqrt

local tooltip = "Select a visible enemy drone, turret, walker, tank or armed vehicle. Approach within "
    ..range.." to stun it for 3 seconds, then destroy it. Manual while cloaked, automatic when exposed"
    .." unless holding fire. Does not break disguise. Reloads in "..seconds.." seconds."
local command = {id=ZAP,type=CMDTYPE.ICON_UNIT,name="Zapper",action="zapper",cursor="Zapper",
    texture="anims/"..cursor.."_0.png",tooltip=tooltip}

local function display(id, remaining)
    local index = spFindUnitCmdDesc(id,ZAP)
    if not index then return end
    local suffix = remaining > 0 and (" "..remaining.."s") or ""
    spEditUnitCmdDesc(id,index,{name="Zapper"..suffix,tooltip=tooltip..
        (remaining > 0 and (" Ready in"..suffix..".") or "")})
end

function gadget:UnitCreated(id,def)
    if machines[def] then
        local deadline = spGetUnitRulesParam(id,deathParam)
        if deadline then shocked[id] = {deadline=deadline, attacker=spGetUnitRulesParam(id,attackerParam)} end
        return
    end
    if not operatives[def] then return end
    agents[id] = def
    if not spFindUnitCmdDesc(id,ZAP) then Spring.InsertUnitCmdDesc(id,command) end
    -- Reconnect on LuaRules reload and carry a cooldown through ownership replacement.
    local previous = GG.UnitReplacement and GG.UnitReplacement.oldID
    local ready = spGetUnitRulesParam(previous or id,readyParam) or 0
    local frame = spGetGameFrame()
    if ready > frame then
        reloading[id] = ready
        if previous then spSetUnitRulesParam(id,readyParam,ready,allied) end
    end
    display(id,mathCeil((ready-frame)/fps))
end

function gadget:Initialize()
    gadgetHandler:RegisterCMDID(ZAP)
    for _,id in ipairs(Spring.GetAllUnits()) do self:UnitCreated(id,spGetUnitDefID(id)) end
end

function gadget:UnitDestroyed(id)
    reloading[id], shocked[id] = nil, nil
    if not agents[id] then return end
    agents[id] = nil
    -- A reused unit ID must never inherit credit for the delayed kill.
    for target,hit in pairs(shocked) do
        if hit.attacker == id then
            hit.attacker = nil
            spSetUnitRulesParam(target,attackerParam,nil)
        end
    end
end

local function validOrder(id,def,team,target)
    if not operatives[def] or type(target) ~= "number" or target < 0 or target >= Game.maxUnits
        or target % 1 ~= 0 or not spValidUnitID(target) or spGetUnitIsDead(target)
        or shocked[target] or not machines[spGetUnitDefID(target)] then return false end
    local other = spGetUnitTeam(target)
    if not other or other == gaia or spAreTeamsAllied(team,other)
        or spGetUnitTransporter(id) or spGetUnitTransporter(target)
        or spGetUnitIsCloaked(target) or (GG.RaidersActive and GG.RaidersActive[id])
        or (GG.HumanShield and (GG.HumanShield.HasShield(id) or GG.HumanShield.IsHostage(id))) then
        return false
    end
    local los = spGetUnitLosState(target,spGetUnitAllyTeam(id))
    return los and los.los == true
end

local wanted = {[ZAP]=true,[CMD.INSERT]=true}
function gadget:AllowCommand_GetWantedCommand() return wanted end
function gadget:AllowCommand(id,def,team,cmd,params)
    local slot = 1
    if cmd == CMD.INSERT then
        if params[2] ~= ZAP then return true end
        slot = 4
    elseif cmd ~= ZAP then return true end
    return #params == slot and validOrder(id,def,team,params[slot])
        and (reloading[id] or 0) <= spGetGameFrame()
end

local function sparks(target)
    local _,_,_,x,y,z = spGetUnitPosition(target,true)
    if x then spSpawnCEG("zapper_sparks",x,y,z,0,1,0) end
end

local function zap(id,target,frame)
    local _,maxHP,paralyze = spGetUnitHealth(target)
    if not maxHP then return end
    local ready = frame+seconds*fps
    reloading[id] = ready
    spSetUnitRulesParam(id,readyParam,ready,allied)
    display(id,seconds)

    local deadline = frame+stunFrames
    shocked[target] = {deadline=deadline,attacker=id}
    spSetUnitRulesParam(target,deathParam,deadline)
    spSetUnitRulesParam(target,attackerParam,id)
    -- Keep native paralysis above the stun threshold through EMP decay.
    spSetUnitHealth(target,{paralyze=mathMax(paralyze,maxHP*2)})
    sparks(target)
    local x,y,z = spGetUnitPosition(target)
    spSpawnCEG("interrogation_stun",x,y+10,z,0,1,0)
    SendToUnsynced(soundEvent,x,y,z)
end

-- Never interrupt movement or start an approach for an automatic shot.
local function autoFire(id,def,frame)
    if spGetUnitIsCloaked(id) or spGetUnitIsStunned(id) or spGetUnitTransporter(id)
        or spGetUnitStates(id,false) == 0 or spGetUnitCurrentCommand(id) == ZAP then return end
    local x,y,z = spGetUnitPosition(id)
    local team = spGetUnitTeam(id)
    local best, distance = nil, range*range
    for _,target in ipairs(spGetUnitsInSphere(x,y,z,range)) do
        if machines[spGetUnitDefID(target)] and validOrder(id,def,team,target) then
            local tx,ty,tz = spGetUnitPosition(target)
            local d = (tx-x)^2+(ty-y)^2+(tz-z)^2
            if d < distance or (d == distance and (not best or target < best)) then
                best,distance = target,d
            end
        end
    end
    if best then zap(id,best,frame) end
end

function gadget:GameFrame(frame)
    for id,ready in pairs(reloading) do
        local left = ready-frame
        if left <= 0 then
            reloading[id] = nil
            display(id,0)
        elseif left % fps == 0 then
            display(id,left/fps)
        end
    end
    for target,hit in pairs(shocked) do
        local left = hit.deadline-frame
        if left <= 0 then
            shocked[target] = nil
            spDestroyUnit(target,false,false,hit.attacker)
        elseif left % 9 == 0 then
            sparks(target)
        end
    end
    for id,def in pairs(agents) do
        if not reloading[id] and (frame+id) % scanInterval == 0 then autoFire(id,def,frame) end
    end
end

function gadget:CommandFallback(id,def,team,cmd,params)
    if cmd ~= ZAP then return false end
    local target = params[1]
    if #params ~= 1 or not validOrder(id,def,team,target) then
        spClearUnitGoal(id)
        return true,true
    end
    local frame = spGetGameFrame()
    if (reloading[id] or 0) > frame or spGetUnitIsStunned(id) then return true,false end
    local x,y,z = spGetUnitPosition(id)
    local tx,ty,tz = spGetUnitPosition(target)
    if not x or not tx then return true,true end
    local horizontal = range*range-(ty-y)^2
    if horizontal <= 0 then
        spClearUnitGoal(id)
        return true,true
    end
    if (tx-x)^2+(tz-z)^2 > horizontal then
        spSetUnitMoveGoal(id,tx,ty,tz,mathSqrt(horizontal)*0.8)
        return true,false
    end
    spClearUnitGoal(id)
    zap(id,target,frame)
    return true,true
end
