-- Lua 5.1: real definitions, registry, unit script, objective gadget.
local function loadIn(path,env)
    local fn=assert(loadfile(path));setfenv(fn,env);return fn()
end
local function count(t) local n=0;for _ in pairs(t) do n=n+1 end;return n end
local specs=dofile('luarules/configs/civic_objectives.lua')
assert(#specs==8)
local e=setmetatable({GG={InstanceCulture='asian'},Spring={},Game={mapName='test',mapSizeX=4096,mapSizeZ=4096,gameSpeed=30},
    UnitDefs={},UnitDefNames={},count=count,unitCanBuild=function() return {} end}, {__index=_G})
local src=assert(io.open('scripts/lib_mosaic.lua')):read('*a')
local function def(name)
    if not e.UnitDefNames[name] then
        local d={id=#e.UnitDefs+1,name=name,buildOptions={}}
        e.UnitDefs[d.id]=d;e.UnitDefNames[name]=d
    end
    return e.UnitDefNames[name].id
end
for name in src:gmatch('UnitDefNames%["([^"]+)"%]') do def(name) end
for _,s in ipairs(specs) do def(s.name) end
e.UnitDefs[def('ground_truck_mg')].metalCost=750
e.UnitDefs[def('ground_truck_mg')].speed=60
e.UnitDefs[def('ground_tank_day')].metalCost=5000
loadIn('scripts/lib_mosaic.lua',e)
local registry=e.getObjectiveTypes(e.UnitDefs)
for _,s in ipairs(specs) do assert(registry[def(s.name)]=='land',s.name) end
assert(registry[def('objective_factoryship')]=='water')

e.VFS={Include=function(path)
    if path=='luarules/configs/civic_objectives.lua' then return specs end
    if path=='luarules/gadgets/include/objective_income.lua' then return loadIn(path,e) end
    if path=='luarules/gadgets/include/objective_security.lua' then return loadIn(path,e) end
    if path=='luarules/gadgets/include/objective_restoration.lua' then return loadIn(path,e) end
end}
e.Building={New=function(_,t) return t end};e.lowerkeys=function(t)return t end
local defs=loadIn('units/neutral/objective_civic.lua',e)
assert(count(defs)==8)
for _,s in ipairs(specs) do
    local d=assert(defs[s.name]);assert(d.maxDamage==15000 and not d.builder and not d.canAttack)
    assert(d.customparams.normaltex=='unittextures/house_asian_normal.dds')
    assert(#d.yardMap==d.footprintX*d.footprintZ)
    assert(d.collisionVolumeOffsets=='0 '..(s.height/2)..' 0')
    local metadata=loadIn('objects3d/'..d.objectName..'.lua',e)
    assert(metadata.height==s.height and metadata.tex2=='house_asian_selfilu_reflection.png')
    assert(io.open('unitpics/'..d.buildPic))
end

local light,visible
e.unitID=101;e.script={};e.piece=function(n)assert(n=='facades');return 3 end
e.include=function(n)return loadIn('scripts/'..n,e)end
e.Spring.SetUnitAlwaysVisible=function(_,v)visible=v end
e.GG.SetObjectiveRadiancePieceVisible=function(id,p,on,mode)
    assert(id==101 and p==3);light=on and mode or nil
end
loadIn('scripts/objective_civic_script.lua',e)
e.script.Create();assert(visible and light=='material')
assert(e.script.Killed()==0 and light==nil)

-- Exercise normal Gaia lifecycle and reward reversal using the actual gadget.
local units,nextID,frame={},1000,0
local rates={}
local rewards={}
e.gadget={};e.gadgetHandler={IsSyncedCode=function()return true end}
e.echo=function()end;e.toString=tostring
e.UnitDefs[def('propagandaserver')].metalMake=5
e.getAllTeamsOfType=function(side)return {[side=='protagon' and 1 or 2]=true}end
e.getManualObjectiveSpawnMapNames=function()return true end
e.detectMapControlledPlacementComplete=function()end
e.Spring.GetGaiaTeamID=function()return 0 end
e.Spring.GetTeamAllyTeamID=function(id)return id end
e.Spring.GetGameFrame=function()return frame end
e.Spring.GetTeamInfo=function(id)return id,nil,false end
e.Spring.GetTeamStartPosition=function(id)return id==1 and 0 or 4096,10,2048 end
e.Spring.AreTeamsAllied=function(a,b)return a==b end
e.Spring.GetUnitHealth=function()return 15000,15000,0,0,1 end
e.Spring.GetUnitBuildFacing=function(id)return units[id].facing end
e.Spring.GetUnitCollisionVolumeData=function()return 124,60,124,0,30,0 end
local objectiveState={}
local policy=e.getGameConfig().objectives.restoration
e.Spring.SetUnitRulesParam=function(id,key,rate)
    if key=='objective_income' then assert(rate>0 and rate<=12);rates[id]=rate
    elseif key=='objective_restore_radius' then assert(rate==policy.radius)
    elseif key=='objective_restore_progress' then assert(rate>=0 and rate<=1)
    elseif key=='objective_restore_remaining' then assert(rate>=0 and rate<=policy.metalCost)
    elseif key=='objective_restore_workers' then assert(rate==0 or rate==1)
    else
        assert(key=='objective_protagon' or key=='objective_destroyed')
        assert(rate==0 or rate==1)
        objectiveState[id]=objectiveState[id] or {};objectiveState[id][key]=rate
    end
end
e.Spring.GetUnitDefID=function(id)return units[id] and units[id].def end
e.Spring.GetUnitTeam=function(id)return units[id] and units[id].team end
-- One nearby mobile contributor pays for restoration. Destruction is
-- delivered after GameFrame, before the next pending-site retry.
local worker,funds,destroyed=900,0,nil
e.Spring.GetUnitsInCylinder=function(x,z,radius)
    assert(radius==policy.radius)
    return units[worker] and {worker} or {}
end
e.Spring.GetUnitIsDead=function(id)return not units[id] end
e.Spring.GetUnitTransporter=function()return nil end
e.Spring.GetUnitRulesParam=function()return nil end
e.Spring.GetTeamResources=function(team,key)
    assert(team==units[worker].team and key=='metal')
    return funds
end
e.Spring.UseTeamResource=function(team,key,amount)
    assert(team==units[worker].team and key=='metal' and amount==math.min(policy.metalPerUnitSecond,funds))
    funds=funds-amount
    return true
end
e.Spring.DestroyUnit=function(id)assert(not destroyed);destroyed=id end
e.Spring.GetUnitPosition=function(id)local u=units[id];return u.x,u.y,u.z end
e.Spring.GetUnitTooltip=function(id)return units[id].tooltip or '' end
e.Spring.SetUnitTooltip=function(id,t)units[id].tooltip=t end
e.Spring.GetGroundHeight=function()return 10 end
local failNext=false
e.Spring.CreateUnit=function(name,x,y,z,facing,team)
    if failNext then failNext=false;return nil end
    nextID=nextID+1
    units[nextID]={def=type(name)=='number' and name or def(name),team=team,x=x,y=y,z=z,facing=facing}
    local id=nextID;e.gadget:UnitCreated(id,units[id].def);return id
end
e.doesUnitExistAlive=function(id)return units[id]~=nil end
e.GG.Bank={TransferToTeam=function(_,amount,team,id)rewards[#rewards+1]={amount,team,id}end}
loadIn('luarules/gadgets/game_objective.lua',e)
local function step(f)frame=f;e.gadget:GameFrame(f)end
local function restore(marker)
    local record=assert(e.GG.DeadObjectives[marker])
    assert((record.restorationPaid or 0)==0 and not record.restorationComplete)
    units[worker]={team=record.boolProProtagon and 2 or 1,def=def('ground_truck_mg')}
    funds=policy.metalCost
    for i=1,math.ceil(policy.metalCost/policy.metalPerUnitSecond) do step(frame+e.Game.gameSpeed) end
    assert(funds==0 and destroyed==marker and record.restorationComplete)
    e.gadget:UnitDestroyed(marker)
    units[worker],units[marker],destroyed=nil,nil,nil
end
e.gadget:Initialize();step(1)
e.GG.MapCompletedBuildingPlacement=true;step(2)
local ids={}
for _,s in ipairs(specs) do ids[#ids+1]=e.Spring.CreateUnit(s.name,200,10,200,2,0) end
assert(count(e.GG.Objectives)==8)
step(300);assert(#rewards==8)
local totalMoney=0
for _,r in ipairs(rewards) do assert(r[1]>0 and r[1]<=120);totalMoney=totalMoney+r[1]end
assert(math.abs(totalMoney-12*(300-2)/30)<1e-6)
for i,id in ipairs(ids) do
    local old=e.GG.Objectives[id]
    e.gadget:UnitDestroyed(id);units[id]=nil
    assert(e.GG.Objectives[id]==nil)
    local marker=nextID;local dead=assert(e.GG.DeadObjectives[marker])
    assert(dead.siteID==old.siteID)
    assert(dead.defID==def(specs[i].name) and dead.boolProProtagon~=old.boolProProtagon)
    rewards={}
    -- The actual bank swaps its queue. A cached reference would lose payment.
    e.GG.Bank={TransferToTeam=function(_,amount,team,uid)rewards[#rewards+1]={amount,team,uid}end}
    step(math.floor(frame/300+1)*300)
    local found=false
    for _,r in ipairs(rewards) do if r[3]==marker then assert(r[2]==(dead.boolProProtagon and 1 or 2));found=true end end
    assert(found)
    restore(marker)
    assert(e.GG.DeadObjectives[marker]==nil)
    assert(#e.GG.ObjectiveRestores==1 and e.GG.ObjectiveRestores[1].siteID==old.siteID)
    step(frame+30)
    local restored=nextID
    assert(e.GG.Objectives[restored].boolProProtagon==old.boolProProtagon)
    assert(units[restored].facing==2 and #e.GG.ObjectiveRestores==0)
    assert(e.GG.Objectives[restored].income.pressure==0)
    assert(e.GG.Objectives[restored].siteID==old.siteID)
end
local playerOwned=e.Spring.CreateUnit(specs[1].name,200,10,200,0,1)
assert(not e.GG.Objectives[playerOwned])

-- Failed marker creation and failed restoration both retry without income.
local id=next(e.GG.Objectives);local old=e.GG.Objectives[id]
failNext=true;e.gadget:UnitDestroyed(id);units[id]=nil
assert(#e.GG.ObjectiveRestores==1 and e.GG.ObjectiveRestores[1].marker)
step(frame+30);local marker=nextID
assert(e.GG.DeadObjectives[marker].boolProProtagon~=old.boolProProtagon)
restore(marker)
failNext=true;step(frame+30);assert(#e.GG.ObjectiveRestores==1)
step(frame+30);assert(#e.GG.ObjectiveRestores==0)
assert(e.GG.Objectives[nextID].boolProProtagon==old.boolProProtagon)
assert(e.GG.Objectives[nextID].siteID==old.siteID)

-- Distinct sites survive engine unit-ID reuse; queued and live versions of
-- one site never appear twice in the allocation.
local currentMaxID=nextID
nextID=ids[1]-1
local reused=e.Spring.CreateUnit(specs[1].name,200,10,200,0,0)
assert(reused==ids[1])
local seen={}
for _,r in pairs(e.GG.Objectives)do assert(not seen[r.siteID]);seen[r.siteID]=true end
nextID=currentMaxID
rates={};step(math.floor(frame/300+1)*300)
local totalRate=0;for _,rate in pairs(rates)do totalRate=totalRate+rate end
assert(math.abs(totalRate-12)<1e-6)

-- Reload preserves states and the pending income clock.
local oldTable=e.GG.Objectives;local total=count(oldTable)
e.gadget={};loadIn('luarules/gadgets/game_objective.lua',e);e.gadget:Initialize()
step(frame+30);assert(e.GG.Objectives==oldTable and count(oldTable)==total)

-- Actual damage wiring starts security on a live objective, while attacking
-- the destroyed marker cannot trigger security or fund restoration.
local objective=next(e.GG.Objectives)
local record=e.GG.Objectives[objective]
e.gadget:UnitDamaged(objective,record.defID,0,10,false,nil,nil,999,nil,2)
assert(e.GG.ObjectiveSecurity.sites[record.siteID])
e.gadget:UnitDestroyed(objective);units[objective]=nil
local marker=nextID
local security=e.GG.ObjectiveSecurity.sites[record.siteID]
local expires=security.expires
frame=frame+1
e.gadget:UnitDamaged(marker,nil,0,10,false,nil,nil,999,nil,2)
assert(security.expires==expires and (e.GG.DeadObjectives[marker].restorationPaid or 0)==0)

assert(e.gadget:UnitPreDamaged(marker,nil,0,5000)==0)
local prior=e.GG.DeadObjectives[marker]
prior.restorationPaid=100
 e.gadget:UnitDestroyed(marker);units[marker]=nil
step(frame+(30-frame%30))
assert(e.GG.DeadObjectives[nextID] and e.GG.DeadObjectives[nextID].restorationPaid==100,'external marker removal must preserve paid work, not restore for free')
assert(e.GG.DeadObjectives[nextID].boolProProtagon==prior.boolProProtagon)

-- The palace unit script runs before the objective gadget, including for spectators.
local palaceID = nextID + 1
local palaceDef = def('objective_presidentialpalace')
units[palaceID]={def=palaceDef,team=0,x=3125,y=10,z=4235,facing=0}
local function noop() end
local palace=setmetatable({
    unitID=palaceID, script={}, include=noop, piece=noop, hideAll=noop, StartThread=noop,
    Spring={SetUnitAlwaysVisible=noop,SetUnitBlocking=noop,SetUnitTooltip=e.Spring.SetUnitTooltip},
    getPieceTableByNameGroups=function() return {} end,
    getDetermenisticMapHash=function() return 1 end,
    getDeterministicStationaryUnitHash=function() return 2 end,
    getCountryByCulture=function() return "Testland" end,
    getDeterministicCultureNames=function() return "El", "Presidente" end,
},{__index=e})
loadIn('scripts/objective_presidentialpalacescript.lua', palace)
palace.buildShowUnit=noop
palace.script.Create()
local title=units[palaceID].tooltip
assert(title:find("Testlands Supreme Sovereign") and title:find("El Presidente"))
e.gadget:UnitCreated(palaceID,palaceDef,0)
local tooltip=units[palaceID].tooltip
assert(tooltip:find(title,1,true) and tooltip:find('<Objective>') and tooltip:find('must defend') and tooltip:find('must destroy'),
    'Palace must retain both its generated title and objective orders')
print('Civic objectives: definitions, radiance, Gaia lifecycle, rewards, restoration and palace title PASS')
