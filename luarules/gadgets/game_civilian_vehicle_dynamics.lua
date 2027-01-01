function gadget:GetInfo()
    return {name='Civilian vehicle dynamics', desc='Model/load driving profiles and identity-preserving theft',
        author='MOSAIC contributors', license='GPL3', layer=5, enabled=true}
end
if not gadgetHandler:IsSyncedCode() then return false end
local config = VFS.Include('luarules/configs/civilian_vehicle_dynamics.lua')
local carriers,payloads,dirty,parents,ownership,hijacks,builders = {},{},{},{},{},{},{}
local capturable,boarding = {},{}
local loadedPassengers = {}
local policeSpeed = {}
local warheads, walkingSpeed = {}, nil
local forwardOnly = {}
local gaia = Spring.GetGaiaTeamID()
local private = {private=true}
local iconDef = UnitDefNames.stealvehicleicon.id
local refugeePayloadDef = UnitDefNames.truckpayloadrefugee.id
local refugeeByTruck, detachedLoads = {}, {}
-- Cache API functions used by callbacks in this scope.
local spDestroyUnit = Spring.DestroyUnit
local spGetAllUnits = Spring.GetAllUnits
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitIsTransporting = Spring.GetUnitIsTransporting
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetUnitSeparation = Spring.GetUnitSeparation
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitTransporter = Spring.GetUnitTransporter
local spGiveOrderToUnit = Spring.GiveOrderToUnit
local spSetUnitAlwaysVisible = Spring.SetUnitAlwaysVisible
local spSetUnitNeutral = Spring.SetUnitNeutral
local spSetUnitNoSelect = Spring.SetUnitNoSelect
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local spTransferUnit = Spring.TransferUnit
local spValidUnitID = Spring.ValidUnitID
local tableSort = table.sort

local function alive(id) return id and spValidUnitID(id) and not spGetUnitIsDead(id) end
local function sorted(t)
    local ids={};for id in pairs(t) do ids[#ids+1]=id end;tableSort(ids);return ids
end
for id,def in pairs(UnitDefs) do
    carriers[id]=config.models[def.name]
    forwardOnly[id]=config.forwardOnlyModels[def.name]
    capturable[id]=carriers[id] or config.hijackExtraNames[def.name]
    local cargo=config.payloadDefaults[def.name]
    if cargo then payloads[id]=config.cargoMass[cargo] end
    warheads[id]=config.warheadCargo[def.name]
end
local function param(id,key) return spGetUnitRulesParam(id,'vehicle_'..key) end
local function save(id,key,value) spSetUnitRulesParam(id,'vehicle_'..key,value,private) end
local function carrier(id) return alive(id) and carriers[spGetUnitDefID(id)] end
local function stealable(id) return alive(id) and capturable[spGetUnitDefID(id)] end
local function mark(id)
    while alive(id) do
        if carriers[spGetUnitDefID(id)] then dirty[id]=true end
        id=parents[id] or spGetUnitTransporter(id)
    end
end
local function mass(id)
    local result=0
    for _,child in ipairs(spGetUnitIsTransporting(id) or {}) do
        local fallback=payloads[spGetUnitDefID(child)]
        if fallback then result=result+(param(child,'cargo_mass') or fallback)+mass(child) end
    end
    return result
end
local function hasWarhead(id)
    for _, child in ipairs(spGetUnitIsTransporting(id) or {}) do
        if alive(child) and (warheads[spGetUnitDefID(child)] or hasWarhead(child)) then return true end
    end
    return false
end
local function update(id)
    local default=carrier(id)
    if not default then return end
    local profile=config.profiles[param(id,'profile')] or config.profiles[default]
    if not param(id,'profile') then save(id,'profile',default) end
    local cargoMass=mass(id)
    local factor=param(id,'speed_factor') or 1
    -- Police events never overwrite bus stops, parade pace or other speed changes.
    local event=policeSpeed[id]
    if event then
        local limit=event.factor
        if limit<1 then factor=math.min(factor,limit)
        elseif factor==1 then factor=limit end
    end
    local data,speed=config.Calculate(profile,cargoMass,factor)
    if hasWarhead(id) then
        data.maxSpeed=math.min(data.maxSpeed,walkingSpeed)
        data.maxReverseSpeed=math.min(data.maxReverseSpeed,data.maxSpeed*config.reverseSpeedFraction)
    end
    if forwardOnly[spGetUnitDefID(id)] then data.maxReverseSpeed=0 end
    Spring.MoveCtrl.SetGroundMoveTypeData(id,data)
    save(id,'base_speed',speed)
    save(id,'total_mass',profile.mass+cargoMass)
end
local api={}
function api.SetModel(id,profile)
    if not carrier(id) or not config.profiles[profile] then return end
    save(id,'profile',profile);dirty[id]=true
end
function api.SetLongBody(id,index)
    api.SetModel(id,config.longBodies[index])
end
function api.SetPayload(id,family,variant)
    local choices=config.payloadVariants[family]
    if not alive(id) or not choices then return end
    local cargo=choices[variant] or 'medium'
    save(id,'cargo_mass',config.cargoMass[cargo])
    local vendors=config.mealVendors[family]
    save(id,'meal_vendor',vendors and vendors[variant] and 1 or 0)
    local parent=spGetUnitTransporter(id)
    if parent then mark(parent) end
end
function api.ScaleSpeed(id,factor)
    if not carrier(id) then return false end
    save(id,'speed_factor',factor)
    -- Calls are already event-driven (bus stops, parade pace); no motion loop.
    update(id)
    return true
end
function api.HasPoliceSpeed(id) return policeSpeed[id] ~= nil end
-- A registration identifies this particular trip even if the unit ID is reused.
function api.SetPoliceSpeed(id,record,factor)
    if factor then
        if policeSpeed[id] or not carrier(id) or spGetUnitTeam(id)~=gaia then return false end
        policeSpeed[id]={record=record,factor=factor}
    else
        if not policeSpeed[id] or policeSpeed[id].record~=record then return false end
        policeSpeed[id]=nil
    end
    update(id)
    return true
end
function api.RequestHijack(id,icon,range)
    if not stealable(id) or not alive(icon) or spGetUnitDefID(icon)~=iconDef
        or spGetUnitTeam(id)~=gaia or spGetUnitTeam(icon)==gaia or hijacks[icon]
        or type(range)~='number' or range<=0 then return false end
    hijacks[icon]={id=id,range=range}
    return true
end
local function transferCargo(id,team)
    for _,child in ipairs(spGetUnitIsTransporting(id) or {}) do
        if alive(child) and payloads[spGetUnitDefID(child)] then
            if spGetUnitTeam(child)~=team then spTransferUnit(child,team,false) end
            spSetUnitAlwaysVisible(child,team==gaia)
            spSetUnitNoSelect(child,true)
            transferCargo(child,team)
        end
    end
end
-- Refugee cargo is a visual part of its truck. The engine can detach it
-- before UnitDestroyed. Allow same-frame transfers to acquire a new parent.
local function setRefugeeTruck(payload, truck)
    local previous = parents[payload]
    if previous and refugeeByTruck[previous] == payload then refugeeByTruck[previous] = nil end
    if truck then
        refugeeByTruck[truck] = payload
        detachedLoads[payload] = nil
    else
        detachedLoads[payload] = true
    end
end

local function removeDetachedLoads()
    for _,id in ipairs(sorted(detachedLoads)) do
        if detachedLoads[id] then
            detachedLoads[id] = nil
            if alive(id) and spGetUnitDefID(id) == refugeePayloadDef and not alive(spGetUnitTransporter(id)) then
                spDestroyUnit(id, false, true)
            end
        end
    end
end

function gadget:Initialize()
    walkingSpeed=UnitDefs[UnitDefNames.civilian_arab0.id].speed
        * GG.GameConfig.civilians.movement.walkingSpeedFactor
    GG.CivilianVehicles=api
    for _,id in ipairs(spGetAllUnits()) do
        local def=spGetUnitDefID(id)
        if carriers[def] then dirty[id]=true end
        if payloads[def] or warheads[def] then parents[id]=spGetUnitTransporter(id) end
        if def == refugeePayloadDef then setRefugeeTruck(id, parents[id]) end
    end
end
function gadget:UnitCreated(id,def,team,builder)
    if carriers[def] then dirty[id]=true end
    if def==iconDef then builders[id]=builder end
    if def == refugeePayloadDef then detachedLoads[id] = true end
end
function gadget:UnitLoaded(id,def,team,transport)
    if def == refugeePayloadDef then setRefugeeTruck(id, transport) end
    loadedPassengers[id] = true
    parents[id]=transport;mark(transport)
end
function gadget:UnitUnloaded(id,def,team,transport)
    if def == refugeePayloadDef then setRefugeeTruck(id, nil) end
    loadedPassengers[id] = nil
    parents[id]=nil;mark(transport)
end
function gadget:UnitDestroyed(id)
    policeSpeed[id]=nil
    loadedPassengers[id] = nil
    local payload = refugeeByTruck[id]
    if payload then
        refugeeByTruck[id] = nil
        parents[payload] = nil
        detachedLoads[payload] = true
    end
    local parent = parents[id]
    if parent and refugeeByTruck[parent] == id then refugeeByTruck[parent] = nil end
    detachedLoads[id] = nil
    if parent then mark(parent) end
    parents[id],dirty[id],ownership[id],hijacks[id],builders[id]=nil,nil,nil,nil,nil
    boarding[id]=nil
end
function gadget:UnitGiven(id,def,newTeam)
    policeSpeed[id]=nil
    if capturable[def] then ownership[id]=newTeam end
end
-- A boarding callback can run inside another unit script. Start passenger
-- animation in its own unit context once attachment has settled.
local function wakePassengers()
    local pending = loadedPassengers
    loadedPassengers = {}
    for _,id in ipairs(sorted(pending)) do
        if alive(id) and spGetUnitTransporter(id) then
            local env = Spring.UnitScript.GetScriptEnv(id)
            if env and env.onCivilianBoarded then
                Spring.UnitScript.CallAsUnit(id,env.onCivilianBoarded)
            end
        end
    end
end

function gadget:GameFrame()
    if next(loadedPassengers) then wakePassengers() end
    if next(detachedLoads) then removeDetachedLoads() end
    if not next(boarding) and not next(hijacks) and not next(ownership) and not next(dirty) then return end
    -- Never transfer units or run boarding callbacks inside CommandFallback,
    -- UnitGiven or UnitLoaded. Ownership changes retain the original IDs/scripts.
    local passengers=boarding;boarding={}
    for _,id in ipairs(sorted(passengers)) do
        local passenger=passengers[id]
        if alive(id) and alive(passenger) and spGetUnitTeam(id)==spGetUnitTeam(passenger) then
            local env=Spring.UnitScript.GetScriptEnv(id)
            local pickup=env and ((env.script and env.script.TransportPickup) or env.TransportPickup)
            if pickup then Spring.UnitScript.CallAsUnit(id,pickup,passenger) end
        end
    end
    local requests=hijacks;hijacks={}
    for _,icon in ipairs(sorted(requests)) do
        local request=requests[icon]
        local id=request.id
        local distance=alive(icon) and alive(id) and spGetUnitSeparation(icon,id,true)
        if distance and distance<=request.range and stealable(id) and spGetUnitTeam(id)==gaia then
            local team=spGetUnitTeam(icon)
            spTransferUnit(id,team,false)
            if alive(id) and spGetUnitTeam(id)==team then
                spSetUnitNoSelect(id,false)
                spSetUnitAlwaysVisible(id,false)
                spSetUnitNeutral(id,false)
                -- Model pieces and attached cargo never get recreated.
                transferCargo(id,team)
                if GG.CivilianLife then GG.CivilianLife:Interrupt(id) end
                spGiveOrderToUnit(id,CMD.STOP,{},{})
                api.ScaleSpeed(id,1)
                boarding[id]=builders[icon]
                spDestroyUnit(icon,false,true)
            end
        end
    end
    local changes=ownership;ownership={}
    for _,id in ipairs(sorted(changes)) do
        if stealable(id) then
            local team=spGetUnitTeam(id)
            transferCargo(id,team)
            spSetUnitAlwaysVisible(id,team==gaia)
            if team~=gaia then spSetUnitNoSelect(id,false) end
            api.ScaleSpeed(id,1)
        end
    end
    local updates=dirty;dirty={}
    for _,id in ipairs(sorted(updates)) do update(id) end
end
function gadget:Shutdown()
    for _,id in ipairs(sorted(policeSpeed)) do api.SetPoliceSpeed(id,policeSpeed[id].record,nil) end
    if GG.CivilianVehicles==api then GG.CivilianVehicles=nil end
end
