function gadget:GetInfo()
    return {name="Mass Surveillance", desc="Courtyard cameras interrupt hostile production",
        author="MOSAIC contributors", license="GPL3", layer=-10, enabled=true}
end
if not gadgetHandler:IsSyncedCode() then return false end

VFS.Include("scripts/lib_UnitScript.lua")
VFS.Include("scripts/lib_mosaic.lua")
local cfg=VFS.Include("luarules/configs/mass_surveillance.lua")
local config=getGameConfig()
local reward=config.police.checkpoints.propagandaCostMoney*cfg.checkpointShare
local towerDef=UnitDefNames.masssurveillance.id
local producers=getAllSafeHouseUpgradeTypeTable(UnitDefs)
for def in pairs(getSafeHouseTypeTable(UnitDefs)) do producers[def]=true end
producers[UnitDefNames.armsdealersmuggleroutpost.id]=true
local people=getCultureUnitModelTypes(config.game.culture,"civilian",UnitDefs)
local gaia=Spring.GetGaiaTeamID()
local spGetUnitTeam=Spring.GetUnitTeam
local spGetUnitDefID=Spring.GetUnitDefID
local spGetUnitPosition=Spring.GetUnitPosition
local spGetUnitIsStunned=Spring.GetUnitIsStunned
local spGetUnitTransporter=Spring.GetUnitTransporter
local spGetUnitIsCloaked=Spring.GetUnitIsCloaked
local spGetUnitsInCylinder=Spring.GetUnitsInCylinder
local spSetUnitRulesParam=Spring.SetUnitRulesParam
local spSetUnitSensorRadius=Spring.SetUnitSensorRadius
local spAreTeamsAllied=Spring.AreTeamsAllied
local spGetTeamInfo=Spring.GetTeamInfo
local spGetTeamList=Spring.GetTeamList
local allied={allied=true}
local towers,buildings,paused={},{},{}
local inside,seen={},{}
local shutdownSq=cfg.shutdown^2

-- Stationary producers and poles only. No spatial poll for hidden buildings.
-- Publish the state on the affected building, never on a camera or its team.
local function refresh(id,b)
    local covered=false
    for _,t in pairs(towers) do
        if t.active and (t.x-b.x)^2+(t.z-b.z)^2<=shutdownSq and not spAreTeamsAllied(t.team,b.team) then
            covered=true
            break
        end
    end
    if covered~=b.covered then
        b.covered=covered
        paused[id]=covered or nil
        spSetUnitRulesParam(id,"surveillance_paused",covered and 1 or 0,allied)
        if GG.MaterialEconomy and GG.MaterialEconomy.SurveillanceChanged then
            GG.MaterialEconomy.SurveillanceChanged(id,covered)
        end
    end
end
local function refreshAll()
    for id,b in pairs(buildings) do refresh(id,b) end
end

-- The unit script framework installs GetScriptEnv after this gadget loads.
-- Resolve the live script on demand so script reloads never leave stale callbacks.
local function sweep(id,frame,list,count)
    local scripts=Spring.UnitScript
    local env=scripts and scripts.GetScriptEnv and scripts.GetScriptEnv(id)
    if env and env.surveillanceSweep then
        scripts.CallAsUnit(id,env.surveillanceSweep,frame,list,count)
    end
end

local function setActive(id,t,active)
    if active==t.active then return end
    if not active then sweep(id) end
    t.active=active
    t.new=active
    local sight=active and cfg.sight or 0
    spSetUnitSensorRadius(id,"los",sight)
    spSetUnitSensorRadius(id,"airLos",sight)
    refreshAll()
end

local function track(id,def,team)
    if def~=towerDef and not producers[def] then return end
    local x,_,z=spGetUnitPosition(id)
    if not x then return end
    if def==towerDef then
        local t={team=team,x=x,z=z}
        towers[id]=t
        local stunned,_,building=spGetUnitIsStunned(id)
        setActive(id,t,not stunned and not building and GG.MaterialEconomy and GG.MaterialEconomy.Side(team)=="protagon" or false)
    elseif team~=gaia then
        local b={team=team,x=x,z=z}
        buildings[id]=b
        refresh(id,b)
    end
end

function gadget:Initialize()
    GG.SurveillancePaused=paused
    for _,id in ipairs(Spring.GetAllUnits()) do track(id,spGetUnitDefID(id),spGetUnitTeam(id)) end
end
function gadget:UnitCreated(id,def,team) track(id,def,team) end
function gadget:UnitFinished(id,def,team)
    if def==towerDef then track(id,def,team) end
end
function gadget:UnitGiven(id,def,team)
    if buildings[id] or towers[id] then
        buildings[id],paused[id]=nil,nil
        spSetUnitRulesParam(id,"surveillance_paused",0,allied)
    end
    track(id,def,team)
end
function gadget:UnitStunned(id,def,team,stunned)
    local t=towers[id]
    if t then
        if stunned then setActive(id,t,false) else track(id,def,team) end
    end
end
function gadget:UnitDestroyed(id)
    if towers[id] then towers[id]=nil;refreshAll() end
    buildings[id],paused[id],inside[id],seen[id]=nil,nil,nil,nil
end
function gadget:AllowUnitCreation(def,builder)
    if paused[builder] then return false,false end
    return true
end
function gadget:AllowUnitBuildStep(builder,team,id,def,part)
    return part<=0 or not paused[builder]
end

-- Count crossings of the union. One pedestrian in three overlapping views
-- generates one entry. Seed a new camera without farming a stationary crowd.
local passers={}
local function sample(frame)
    local payouts={}
    for id,t in pairs(towers) do
        local stunned,_,building=spGetUnitIsStunned(id)
        local active=not stunned and not building and GG.MaterialEconomy.Side(t.team)=="protagon"
        if active~=t.active then setActive(id,t,active) end
        if active then
            local count=0
            for _,u in ipairs(spGetUnitsInCylinder(t.x,t.z,cfg.sight,gaia) or {}) do
                if people[spGetUnitDefID(u)] and not spGetUnitTransporter(u) and not spGetUnitIsCloaked(u) then
                    count=count+1
                    passers[count]=u
                    if not (GG.DisguiseCivilianFor and GG.DisguiseCivilianFor[u]) then
                        if not inside[u] and not t.new and (not seen[u] or id<seen[u]) then
                            seen[u]=id
                        elseif not seen[u] then seen[u]=false end
                    end
                end
            end
            sweep(id,frame,passers,count)
            t.new=false
        end
    end
    for u,source in pairs(seen) do
        if source then
            local owner=towers[source].team
            payouts[owner]=(payouts[owner] or 0)+reward
        end
        seen[u]=true
    end
    for u in pairs(inside) do inside[u]=nil end
    inside,seen=seen,inside
    for owner,amount in pairs(payouts) do
        for _,team in ipairs(spGetTeamList()) do
            local _,_,dead=spGetTeamInfo(team,false)
            if team~=gaia and not dead and not spAreTeamsAllied(owner,team)
                and GG.MaterialEconomy.Side(team)=="antagon" then
                -- A propaganda credit only. Never send civilian coordinates.
                GG.Bank:TransferToTeam(amount,team)
            end
        end
    end
end
function gadget:GameFrame(frame)
    if frame%cfg.sampleFrames==0 and (next(towers) or next(inside)) then sample(frame) end
end
function gadget:Shutdown()
    if GG.SurveillancePaused==paused then GG.SurveillancePaused=nil end
end
