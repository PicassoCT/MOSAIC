include "lib_mosaic.lua"
include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"

TablesOfPiecesGroups = {}
local GameConfig = getGameConfig()
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitHealth = Spring.GetUnitHealth
local publicRevealProgress = 0.8
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetUnitTransporter = Spring.GetUnitTransporter
local spGetUnitPieceMap = Spring.GetUnitPieceMap
local spUnitAttach = Spring.UnitAttach

local TruckTypeTable = getCultureUnitModelTypes(GameConfig.game.culture, "truck", UnitDefs)
local LoadableTruckTypeTable = getLoadAbleTruckTypes(UnitDefs, GameConfig.game.culture)
local aerosolAffectableUnits = getChemTrailInfluencedTypes(UnitDefs)
local myTeamID = Spring.GetUnitTeam(unitID)
local gaiaTeamID = Spring.GetGaiaTeamID()
local automationPayloadDisabledType = getAutomationPayloadDisabledType(UnitDefs)
local automationPayloadDestroyedType = getAutomationPayloadDestroyedType(UnitDefs)
launcherDefID = UnitDefNames["launcher"].id
boolIsAITeam = isTeamAITeam(Spring.GetUnitTeam(unitID))
BaseRotor = piece"BaseRotor1"

 function attachPayload(payLoadID, id)
    if payLoadID and Spring.GetUnitRulesParam(payLoadID, "standoff_mounted") ~= 1 then
       pieceMap = Spring.GetUnitPieceMap(id)
       assert(pieceMap["attachPoint"], "Truck has no attachpoint")
       Spring.UnitAttach(id, payLoadID, pieceMap["attachPoint"])
       return payLoadID
    end
end

function moveAItoLauncher()
    if not waitTillComplete(unitID) then return end
	goal = unitID
	truckID  = createUnitAtUnit(myTeamID, randDict(TruckTypeTable) , unitID)
	while true do
	Sleep(1000)
	if not truckID then
		truckID = unitID
	end

		while goal == unitID do
		smallestDistance = math.huge
		foreach(Spring.GetTeamUnitsByDefs(myTeamID,launcherDefID),
							function(id)
								dist = distanceUnitToUnit(id, truckID)
								if dist < smallestDistance then 
									smallestDistance = dist
									goal = id
									return id
								end
							end
				)

		Sleep(250)
		end

		attachPayload(unitID, truckID)
		goalV= {}

		while goal ~= unitID and doesUnitExistAlive(goal) do

			goalV.x,goalV.y,goalV.z = Spring.GetUnitPosition(goal)
			Command(truckID, "go", goalV)		
			Sleep(1000)
		end
	end
end

function prepareDeformCraterTable(size, height, minimum)
    cent = math.ceil(size / 2)
    T = {}
    for o = 1, size, 1 do
        T[o] = {}
        for i = 1, size, 1 do
            --default
            T[o][i] = 0
            distcent = math.sqrt((cent - i) ^ 2 + (cent - o) ^ 2)

            if distcent < cent - 1 then
                T[o][i] = math.max(((cent - distcent) * height), minimum)
            end
        end
    end

    return T
end


function createCrater(x,y,z,defID)
    if GG.DynDefMap == nil then GG.DynDefMap = {} end
    if GG.DynRefMap == nil then GG.DynRefMap = {} end
    GG.DynDefMap[#GG.DynDefMap + 1] = { creator=UnitDefs[defID].name, 
    x = x / 8, z = z / 8, 
	Size = 1024,
	blendType = "sub", 
	filterType = "borderblur" }
    GG.DynRefMap[#GG.DynRefMap + 1] = prepareDeformCraterTable(1024, -8, -4)
    GG.boolForceLandLordUpdate = true
end

local detonated=false
local function payloadCloudAtUnit(id, preset, yOffset)
    local x,y,z=Spring.GetUnitPosition(id)
    if x and GG.CloudVolume then GG.CloudVolume.Burst(preset,x,y+(yOffset or 0),z) end
    if x and preset=='electric' and GG.PrioritySFX then
        GG.PrioritySFX.Burst('emp',x,y+(yOffset or 0),z,id)
    end
end

function mightyBadaBoom(lastAttackerTeam)
if detonated then return end
detonated=true

if UnitDefs[unitDefID].name == "physicspayload" then
 	x,y,z = Spring.GetUnitPosition(unitID)

	             -- Detonation has a world-space visual; there is no projectile ID here.
	             protagonT = getAllTeamsOfType("protagon", UnitDefs)
	             antagonT = getAllTeamsOfType("antagon", UnitDefs)
	             local rubbleDefID = UnitDefNames["gcscrapheap"].id
	             x, y, z = Spring.GetUnitPosition(unitID)
                payloadCloudAtUnit(unitID, 'nuclear')
                createCrater(x,y,z, unitDefID)
	             foreach(getAllNearUnit(unitID, GameConfig.military.payloads.destructionRange ),
                    function(id)
                        local defID = spGetUnitDefID(id)
                        if defID and defID ~= rubbleDefID and UnitDefs[defID].name ~= "icon_honeypot" then
                            if GG.StrikeAftermath then GG.StrikeAftermath.Mark(id, defID, 10) end
                            return id
                        end
                    end,
				   function(id)						   		
	                    for tid, _ in pairs(protagonT) do
	                        GG.Bank:TransferToTeam(GameConfig.military.warheads.defusalPenaltyMoney, tid, id, {r=255,g=0,b=0})
	                    end
               		  GG.UnitsToKill:PushKillUnit(id, true, false)
					end
					)
	              local decalID = createUnitAtUnit(gaiaTeamID, "nukedecalfactory", unitID)
	              if decalID then Spring.SetUnitAlwaysVisible(decalID, true) end

end

if UnitDefs[unitDefID].name == "biopayload" then
	local AerosolTypes = getChemTrailTypes()

    foreach(getAllNearUnit(unitID, GameConfig.military.payloads.destructionRange),
                        function(id)
                             if aerosolAffectableUnits[Spring.GetUnitDefID(id)] and
                                    not GG.AerosolAffectedCivilians[id] then -- you can only get infected once
                                if setAerosolCivilianBehaviour(id,  AerosolTypes.wanderlost) == true then
                                GG.AerosolAffectedCivilians[id] = AerosolTypes.wanderlost
                                payloadCloudAtUnit(id, 'bio', 10)

								return id
                              end
                            end
                        end)
end

if UnitDefs[unitDefID].name == "informationpayload" then
	
 	foreach(Spring.GetAllUnits(),
                        function(id)
                        	defID = Spring.GetUnitDefID(id)
                        	 if houseTypeTable[defID] then
                        	 	distance = distanceUnitToUnit(unitID, id)
                               stunUnit(id, GameConfig.military.warheads.automationStunTimeSeconds)
                        	   genericCallUnitFunctionPassArgs(unitID, "stunHouse", 30000, math.max(1000, math.ceil(distance)))
                        	end	

                             if automationPayloadDisabledType[defID] then
                                stunUnit(id, GameConfig.military.warheads.automationStunTimeSeconds)
                                payloadCloudAtUnit(id, 'electric', 50)
                              end  
								
							 if automationPayloadDestroyedType[defID] then
								payloadCloudAtUnit(id, 'electric')
							 	GG.UnitsToKill:PushKillUnit(id, false, true)                             
                              end
                        	end)

end


						Spring.DestroyUnit(unitID, false, true)
end

--Explode on Impact
function script.HitByWeapon(x, z, weaponDefID, damage) 
    local hp, maxHp, _, _, buildProgress = spGetUnitHealth(unitID)
    -- Construction health is below maximum health; it does not mean an
    -- unfinished warhead is armed or damaged enough to detonate.
    if not hp or not maxHp or not buildProgress or buildProgress < 1 then
        return damage
    end
        if hp - damage < maxHp/2 then
           local lastAttacker = Spring.GetUnitLastAttacker(unitID)
           local attackerTeam = lastAttacker and Spring.GetUnitTeam(lastAttacker)
           mightyBadaBoom(attackerTeam)
        end
return damage
end


local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitDefID = Spring.GetUnitDefID
local center = piece("center")

typeDependentTable = {
	["potemkinpayload"] = { piece("PhysicsPayload")},
	["biopayload"] = { piece("BioPayload")},
	["physicspayload"] = { piece("PhysicsPayload")},
	["informationpayload"] = { piece("InfoPayload")},
}

function showTypeDependantWarhead()
	Hide(center)
	showTypeDependent(unitID, typeDependentTable)
end


RepairDefuseRod = piece"RepairDefuseRod"
HereBeDragons = piece"HereBeDragons"

-- Until the final fifth of production, only normal scouting gives the payload away.
local function revealPayload()
    while true do
        local _, _, _, _, progress = spGetUnitHealth(unitID)
        if not progress then return end
        if progress >= publicRevealProgress then break end
        Sleep(250)
    end

    Spring.SetUnitAlwaysVisible(unitID, true)
    if GG.PoliceEmergency then GG.PoliceEmergency.Payload(unitID) end
    if GG.MaterialEconomy then
        GG.MaterialEconomy.RevealUnit(unitDefID, spGetUnitTeam(unitID))
    end
    StartThread(PlaySoundByUnitDefID, unitDefID, "sounds/icons/warhead_created.ogg", 1, 500, 2)
end

function script.Create()
    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
    showTypeDependantWarhead()
    StartThread(revealPayload)
    StartThread(defuseStateMachine)
    hideT(TablesOfPiecesGroups["ProgressBars"])
    hideT(TablesOfPiecesGroups["BaseRotor"])
    -- Prometheus buys its own carrier and chooses an approach to the launcher.
    -- The legacy thread would spawn a second truck and overwrite its orders.
    if boolIsAITeam and Spring.GetTeamLuaAI(myTeamID) ~= "Prometheus" then
        StartThread(moveAItoLauncher)
    end
end

local realRadii = {}

lastFrame = Spring.GetGameFrame()

local function GetUnitDefRealRadius(udid)
  local radius = realRadii[udid]
  if (radius) then
    return radius
  end

  local ud = UnitDefs[udid]
  if (ud == nil) then return nil end

  local dims = Spring.GetUnitDefDimensions(udid)
  if (dims == nil) then return nil end

  local scale = ud.hitSphereScale -- missing in 0.76b1+
  scale = ((scale == nil) or (scale == 0.0)) and 1.0 or scale
  radius = dims.radius / scale
  realRadii[udid] = radius
  return radius
end

function registerBombLocationAndProducer(unitID)
                local Location = {}
                Location.x, Location.y, Location.z = Spring.GetUnitBasePosition(unitID)
                Location.teamID = Spring.GetUnitTeam(unitID)
                Location.radius = GetUnitDefRealRadius(spGetUnitDefID(unitID))

                local revealedUnits = {}
				if GG.PayloadParents then
					parent = GG.PayloadParents[unitID]
					if parent and doesUnitExistAlive(parent) then
						revealedUnits[parent] = {defID = Spring.GetUnitDefID(parent), boolIsParent = true}
					end
                end

                Location.revealedUnits = revealedUnits 	
				Location.endFrame = Spring.GetGameFrame()+ GG.GameConfig.espionage.raids.revealedGraphLifetimeFrames

                if not GG.RevealedLocations then GG.RevealedLocations = {} end
                GG.RevealedLocations[#GG.RevealedLocations + 1] = Location
            end


function displayProgressBar(timeInMs)
  -- display the Progressbars		
  		Show(BaseRotor)																						
        progressBarIndex = math.ceil(#TablesOfPiecesGroups["ProgressBars"]* (timeInMs/GameConfig.military.warheads.defusalTimeMs))
        hideT(TablesOfPiecesGroups["ProgressBars"])
        showT(TablesOfPiecesGroups["ProgressBars"], 1, math.max(1,progressBarIndex))
end

openDistance = 500
local SIG_OPEN = 1
function openWarHeadDefusalRepair()
    Signal(SIG_OPEN)
    SetSignalMask(SIG_OPEN)
	for i=2, #TablesOfPiecesGroups["WarHead"] do
		Move(TablesOfPiecesGroups["WarHead"][i], y_axis, openDistance, 500)
	end
	WaitForMoves(TablesOfPiecesGroups["WarHead"])
	Show(RepairDefuseRod)
end

function closeWarhead()
    Signal(SIG_OPEN)
	Hide(RepairDefuseRod)
	resetT(TablesOfPiecesGroups["WarHead"], 500)	
end



function showDefusalIcon()
	hideAllLogos()
	StartThread(openWarHeadDefusalRepair)
	showT(TablesOfPiecesGroups["DefuseRotor"])
	spinT(TablesOfPiecesGroups["DefuseRotor"],y_axis, 25, 5, 25)
end

function hideAllLogos()
	hideT(TablesOfPiecesGroups["DefuseRotor"])
	hideT(TablesOfPiecesGroups["RepairRotor"])
	hideT(TablesOfPiecesGroups["DamagedRotor"])
	hideT(TablesOfPiecesGroups["DormantRotor"])
	Hide(BaseRotor)
end

function showRepairIcon()
	hideAllLogos()
	Show(BaseRotor)	
	StartThread(openWarHeadDefusalRepair)
	showT(TablesOfPiecesGroups["RepairRotor"],y_axis, 25, 5, 25)
	spinT(TablesOfPiecesGroups["RepairRotor"],y_axis, 25, 5, 25)
end

function showDormantIcon()
	hideAllLogos()
	closeWarhead()
	showT(TablesOfPiecesGroups["DormantRotor"])
	spinT(TablesOfPiecesGroups["DormantRotor"],y_axis, 25, 5, 25)
	Hide(BaseRotor)
	hideT(TablesOfPiecesGroups["ProgressBars"])
end

function showDamagedIcon()
	hideAllLogos()
	Show(BaseRotor)	
    StartThread(openWarHeadDefusalRepair)
	showT(TablesOfPiecesGroups["DamagedRotor"])
	spinT(TablesOfPiecesGroups["DamagedRotor"],y_axis, 25, 5, 25)
end


local indicators = {
    dormant = showDormantIcon,
    kaputt = showDamagedIcon,
    repair_in_progress = showRepairIcon,
    defuse_in_progress = showDefusalIcon,
}

-- The synced service owns worker lifetimes even when a loaded payload is
-- destroyed without script.Killed. The script owns presentation and rewards.
function updateDefusal(pack)
    local full = GameConfig.military.warheads.defusalTimeMs
    local nearby = getAllNearUnit(unitID, GameConfig.military.warheads.defusalStartRange)
    local state, remaining, actor = GG.WarheadDefusal.Update(unitID, myTeamID, nearby, full)
    if state == "defused" then
        -- Resolve a mounted standoff before destruction reaches UnitDestroyed.
        if GG.EyeForAnEye then GG.EyeForAnEye.Defused(unitID, actor) end
        registerBombLocationAndProducer(unitID)
        GG.Bank:TransferToTeam(GameConfig.military.payloads.defusedRewardMoney,
            spGetUnitTeam(actor), actor, {r=255,g=255,b=255})
        Spring.DestroyUnit(unitID, false, true)
        return true
    end

    local indicator = state
    if state == "contested" then indicator = remaining < full and "kaputt" or "dormant" end
    if pack.indicator ~= indicator then
        pack.indicator = indicator
        StartThread(indicators[indicator])
    end
    if remaining ~= pack.remaining and remaining < full then displayProgressBar(remaining) end
    pack.remaining = remaining
    if remaining == full then pack.soundStart = false end
    if state == "defuse_in_progress" and not pack.soundStart and remaining < 12000 then
        pack.soundStart = true
        StartThread(PlaySoundByUnitDefID, unitDefID, "sounds/icons/warhead_defusal"..math.random(1,2)..".ogg",
            1, 25000, 2)
    end
end

function defuseStateMachine()
    StartThread(showDormantIcon)
    -- An unfinished payload cannot be disarmed, loaded or mounted.
    if not waitTillComplete(unitID) then return end
    local pack = {indicator = "dormant"}
    while true do
        myTeamID = spGetUnitTeam(unitID)
        if updateDefusal(pack) then return end
        Sleep(100)
        -- Damaged cargo can still be evacuated for repair.
        if spGetUnitRulesParam(unitID, "standoff_mounted") ~= 1 and not spGetUnitTransporter(unitID) then
            local trucks = getAllNearUnit(unitID, 75, spGetUnitTeam(unitID))
            for i = 1, #trucks do
                local id = trucks[i]
                if LoadableTruckTypeTable[spGetUnitDefID(id)] then
                    local pieceMap = spGetUnitPieceMap(id)
                    assert(pieceMap.attachPoint, "Truck has no attachPoint "..getUnitName(id))
                    spUnitAttach(id, unitID, pieceMap.attachPoint)
                    break
                end
            end
        end
    end
end

function script.Killed(recentDamage, _)
    return 1
end



function script.StartMoving() end

function script.StopMoving() end

function script.Activate() return 1 end

function script.Deactivate() return 0 end

-- function script.QueryBuildInfo()
-- return center
-- end

-- Spring.SetUnitNanoPieces(unitID, { center })
