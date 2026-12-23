include "createCorpse.lua"
include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"
include "lib_mosaic.lua"

GameConfig = getGameConfig()
TablesOfPiecesGroups = {}



function script.HitByWeapon(x, z, weaponDefID, damage) end
fireTruck = piece("container031")
EMT = piece("container032")
GarbageTruck = piece("container39")

myTeamID = Spring.GetUnitTeam(unitID)
gaiaTeamID = Spring.GetGaiaTeamID()
boolIsFortNoxTruck = Spring.GetUnitDefID(unitID) == UnitDefNames["truckpayloadfortnox"]

function attachPayload(payLoadID, id)
    if payLoadID then
       Spring.SetUnitAlwaysVisible(payLoadID,true)
       Spring.UnitAttach(id, payLoadID, TablesOfPiecesGroups["RefugeeDeco"][math.random(1,#TablesOfPiecesGroups["RefugeeDeco"])])
       return payLoadID
    end
end
boolIsFireTruckOrEMT = false
displayedPiece = center
busPieces = {}

function getMeatName(id)
	meats = {"Seitan", "Cow", "Chicken", "Pig", "Soylentils", "Tofu", "Mystery", "Recycled", "Gutter", "Farmer Tod" }
	return meats[(id % #meats) +1]
end

function getStreetName(id)
    if GG.CityRoadNetwork then
        local x, _, z = Spring.GetUnitPosition(id)
        if x then
            local service = GG.CityAddressService
            local road
            if service and service.NearestRoad then
                road = service.NearestRoad(x, z)
            else
                road = VFS.Include('scripts/lib_city_roads.lua').nearest(GG.CityRoadNetwork, x, z)
            end
            if road then return road.road.name end
        end
    end
    local names = {}
    for name in pairs(GG.UsedStreetNameCounterDict or {}) do names[#names+1] = name end
    table.sort(names)
    if #names > 0 then return names[1] end
    return "Mainstreet"
end

function getShippingContainerCompany(id)
	cont = {"Maersk", "Evergreen", "TransOrbital", "NewUsa", "Mr Lees LittleHongKong", "Luna", "Hanse", "Mistral", "Loyds", "MOSAIC"}
	return cont[(id % #cont) +1]
end

function getLiquid(id)
	cont = {"Hydrogen", "Ethanol", "Sulphuric Accid", "Fluorine", "Oil", "Water", "Hydrogenperoxide", "Yeast", "Gasoline"}
	return cont[(id % #cont) +1]
end

function getBales(id)
	cont = {"Cotton", "Flax", "Hemp", "Hey", "Textiles", "GunCotton"}
	return cont[(id % #cont) +1]
end

function getProduce(id)
	cont = {"Soybeans", "Algea", "Locusts", "Worms"}
	return cont[(id % #cont) +1]
end
function getBusName(id, streetName)
	busName = {"Matatu", "Taxi", "Bus", "Greyhound", "Oldsmobile", "Minibus"}
	return busName[(id % #busName) +1].. " to ".. (streetName or getStreetName(id))
end

function getElPresidenteResidentePraise(unitID)
	Slogan = {"Long live ", "Viva la", "Everyone loves ", "President of the people ", "Vote for ", "Sees all ", "Knows all"}
	President = {}

end

function getSetPayLoadDescription(payLoadPieceId)
	pieceID_Content =	{}
	pieceID_Content[TablesOfPiecesGroups["container"] [1]]	=  getShippingContainerCompany(unitID).." Shipping Container"
	pieceID_Content[TablesOfPiecesGroups["container"] [2]]	= "Construction site spoil"
	pieceID_Content[TablesOfPiecesGroups["container"] [3]]	=  getShippingContainerCompany(unitID).." Shipping Container"
	pieceID_Content[TablesOfPiecesGroups["container"] [4]]	= "Construction material"
	pieceID_Content[TablesOfPiecesGroups["container"] [5]]	= "Cloned Fruit Limited"
	pieceID_Content[TablesOfPiecesGroups["container"] [6]]	= "Vatcloned Grains"
	pieceID_Content[TablesOfPiecesGroups["container"] [7]]	=  getMeatName(unitID) .. " Meat (certified fresh)"
	pieceID_Content[TablesOfPiecesGroups["container"] [8]]	= "Cereal"
	pieceID_Content[TablesOfPiecesGroups["container"] [9]]	= "IronOxide"
	pieceID_Content[TablesOfPiecesGroups["container"] [10]]	= "Synthwood Veneerplastics"
	pieceID_Content[TablesOfPiecesGroups["container"] [11]]	= "Gravell"
	pieceID_Content[TablesOfPiecesGroups["container"] [12]]	= "Debris & Rubble"
	pieceID_Content[TablesOfPiecesGroups["container"] [13]]	= "Rock & Rolls"
	pieceID_Content[TablesOfPiecesGroups["container"] [14]]	=  getProduce(unitID)
	pieceID_Content[TablesOfPiecesGroups["container"] [15]]	= "medical gasses"
	pieceID_Content[TablesOfPiecesGroups["container"] [16]]	= "Concrete Mixer"
	pieceID_Content[TablesOfPiecesGroups["container"] [17]]	=  getLiquid(unitID) .." tanker"
	pieceID_Content[TablesOfPiecesGroups["container"] [18]]	=  "Bales of" .. getBales(unitID)
	pieceID_Content[TablesOfPiecesGroups["container"] [19]]	=  "Bales of" .. getBales(unitID)
	pieceID_Content[TablesOfPiecesGroups["container"] [20]]	=  "Bales of" .. getBales(unitID)
	pieceID_Content[TablesOfPiecesGroups["container"] [21]]	=  "Wood"
	pieceID_Content[TablesOfPiecesGroups["container"] [22]]	=  "Unknown Payload"
	pieceID_Content[TablesOfPiecesGroups["container"] [23]]	=  "Pipes"
	pieceID_Content[TablesOfPiecesGroups["container"] [24]]	=  "Superconduct cooled energy transport"
	pieceID_Content[TablesOfPiecesGroups["container"] [25]]	=  "Empty"
	pieceID_Content[TablesOfPiecesGroups["container"] [26]]	=  "Nada"
	pieceID_Content[TablesOfPiecesGroups["container"] [27]]	=  "Nil"
	pieceID_Content[TablesOfPiecesGroups["container"] [28]]	=  "Nihil"
	pieceID_Content[TablesOfPiecesGroups["container"] [29]]	=  "Nothing"
	pieceID_Content[TablesOfPiecesGroups["container"] [30]]	=  "Void"
	pieceID_Content[TablesOfPiecesGroups["container"] [31]]	=  "Firetruck"
	pieceID_Content[TablesOfPiecesGroups["container"] [32]]	=  "Emergency Transport"
	-- All six labels use this payload's current location. Recompute on
	-- the next description so moving trucks can change destinations.
	local streetName = getStreetName(unitID)
	local busLabel = getBusName(unitID, streetName) .. " to " .. streetName
	pieceID_Content[TablesOfPiecesGroups["container"] [33]]	=  busLabel
	pieceID_Content[TablesOfPiecesGroups["container"] [34]]	=  busLabel
	pieceID_Content[TablesOfPiecesGroups["container"] [35]]	=  busLabel
	pieceID_Content[TablesOfPiecesGroups["container"] [36]]	=  getLiquid(unitID) .." tanker"
	pieceID_Content[TablesOfPiecesGroups["container"] [37]]	=  getLiquid(unitID) .." tanker"
	pieceID_Content[TablesOfPiecesGroups["container"] [38]]	=  getLiquid(unitID) .." tanker"
	pieceID_Content[TablesOfPiecesGroups["container"] [38]]	=  "Garbagetruck"
	pieceID_Content[TablesOfPiecesGroups["container"] [39]]	=  busLabel
	pieceID_Content[TablesOfPiecesGroups["container"] [40]]	=  busLabel
	pieceID_Content[TablesOfPiecesGroups["container"] [41]]	=  busLabel
	pieceID_Content[TablesOfPiecesGroups["container"] [42]]	=  getElPresidenteResidentePraise(unitID)
	pieceID_Content[TablesOfPiecesGroups["container"] [43]]	=  getElPresidenteResidentePraise(unitID)
	pieceID_Content[TablesOfPiecesGroups["container"] [44]]	=  getElPresidenteResidentePraise(unitID)
	pieceID_Content[TablesOfPiecesGroups["container"] [45]]	=  getElPresidenteResidentePraise(unitID)
	pieceID_Content[TablesOfPiecesGroups["container"] [46]]	= "Decontamination"



	for i=1, #TablesOfPiecesGroups["container"] do
		if not pieceID_Content[TablesOfPiecesGroups["container"] [i]] then
			pieceID_Content[TablesOfPiecesGroups["container"] [i]] = "VAT ID:" .. math.random(10000,99999)
		end
	end

	if not pieceID_Content[payLoadPieceId] then echo("No payload defined for :" ..toString(getPieceName(unitID, payLoadPieceId))); return "Error" end

	payLoad = pieceID_Content[payLoadPieceId]
	assert(payLoad, payLoadPieceId)
	illegalPayloads =
	{
		"Anti-Matter",
		"Amphetamines",
		"biotech",
		"Counterfeit clothing",
		"Explosives",
		"Heroin",
		"Opiates",
		"Khat",
		"Information",
		"Immigrants",
		"Illicit AI",
		"Homespun chips",
		"Neuralnetwork pearls",
		"BackUps",
		"Gogols",
		"Warzone harvested organs",
		"Mercenaries",
		"Infiltration teams",
		"Sexworkers",
		"Open source software",
		"Neophytes",
		"Weapons",
		"Uranium",
		"Refugees"
	}
	assert(illegalPayloads[(unitID % #illegalPayloads) + 1] )
	if unitID % 3 == 0 then
		payLoad = payLoad .. " smuggling: ["..illegalPayloads[(unitID % #illegalPayloads) + 1] .." ]"
	end

	Spring.SetUnitTooltip(unitID, payLoad)
	return payLoad
end


transportingParent = nil
function delayedParentDetection()
	-- Payload creation and transport attachment can happen in different frames.
	while doesUnitExistAlive(unitID) do
		local parent = Spring.GetUnitTransporter(unitID)
		if parent then
			transportingParent = parent
			return
		end
		Sleep(100)
	end
end
function script.Create()
    -- generatepiecesTableAndArrayCode(unitID)
    Spring.SetUnitNeutral(unitID,true)
    Spring.SetUnitBlocking(unitID,false)
    Spring.SetUnitAlwaysVisible(unitID,true)
    Spring.SetUnitNoSelect(unitID,true)
    StartThread(delayedParentDetection)
    x,y,z = Spring.GetUnitPosition(unitID)

    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
    busPieces[TablesOfPiecesGroups["container"][41]] = TablesOfPiecesGroups["container"][41]
    busPieces[TablesOfPiecesGroups["container"][42]] = TablesOfPiecesGroups["container"][42]
    busPieces[TablesOfPiecesGroups["container"][40]] = TablesOfPiecesGroups["container"][40]
    busPieces[TablesOfPiecesGroups["container"][35]] = TablesOfPiecesGroups["container"][35]
    busPieces[TablesOfPiecesGroups["container"][34]] = TablesOfPiecesGroups["container"][34]
    busPieces[TablesOfPiecesGroups["container"][33]] = TablesOfPiecesGroups["container"][33]
    hideAll(unitID)

    if unitDefID == UnitDefNames["truckpayloadrefugee"].id then
        if GG.CivilianVehicles then GG.CivilianVehicles.SetPayload(unitID,'legacy','refugee') end
     	refugeeTruckBehaviour()
    else
    	if randChance(2) and isFairOnMap(x, z, "moneytransport") then
    		displayedPiece = piece("FortNox")
            if GG.CivilianVehicles then GG.CivilianVehicles.SetPayload(unitID,'legacy','FortNox') end
    		StartThread(delayedSetParentDescription, "Fort Nox - Dont even try it")
    		Show(displayedPiece)
    	else
  		selectPayloadPiece()
	end
    end
end

function selectPayloadPiece()
      displayedPiece =  showOnePiece(TablesOfPiecesGroups["container"])
      if GG.CivilianVehicles then
          for index, selected in pairs(TablesOfPiecesGroups['container']) do
              if selected == displayedPiece then GG.CivilianVehicles.SetPayload(unitID,'legacy',index); break end
          end
      end
      description = getSetPayLoadDescription(displayedPiece)
	  StartThread(delayedSetParentDescription, description)
	  if (displayedPiece == fireTruck or displayedPiece == EMT) then StartThread(FireTruckEmergencyBehaviour) end
	  if displayedPiece == GarbageTruck then StartThread(GarbageTruckBehaviour) end
	  if busPieces[displayedPiece] then
	  	GG.BusesTable = GG.BusesTable or {}
	  	GG.BusesTable[unitID] = unitID
	  end
end

function refugeeTruckBehaviour()
   showOnePiece(TablesOfPiecesGroups["RefugeePayload"])
    if randChance(10) then
    	StartThread(delayedAttachCivilianLoot)
	end
    for i=1, #TablesOfPiecesGroups["RefugeeDeco"] do
        if maRa() == true then
            Show(TablesOfPiecesGroups["RefugeeDeco"][i] )
        end
    end
end

function delayedSetParentDescription(payloadDescription)
	Sleep(1000)
	  transporterID = Spring.GetUnitTransporter(unitID)
      if transporterID then
      	oldToolTip = Spring.GetUnitTooltip ( transporterID ) 
      	Spring.SetUnitTooltip( transporterID, oldToolTip.." transporting "..payloadDescription)
      end
  end
function rewardAudacity()
	local parent = Spring.GetUnitTransporter(unitID) or transportingParent
	local attackerID = parent and Spring.GetUnitLastAttacker(parent)
	attackerID = attackerID or Spring.GetUnitLastAttacker(unitID)
	if attackerID then
		attackerTeam = Spring.GetUnitTeam(attackerID)
		GG.Bank:TransferToTeam(GameConfig.economy.rewards.fortKnoxDestructionMoney, attackerTeam, unitID)
	end
end

fortNox = piece("FortNox")
function script.Killed(recentDamage, _)
	if displayedPiece == fortNox then
		rewardAudacity()
	end
    return 1
end

function getEmergency()
	if GG.EmergencyPositions then
		index = 0
		if #GG.EmergencyPositions == 1 then index = 1 end
		if #GG.EmergencyPositions > 1 then index = math.random(1,  #GG.EmergencyPositions) end
		if index > 0 then
			x, z = GG.EmergencyPositions[index].x,  GG.EmergencyPositions[index].z
			local copy = GG.EmergencyPositions
			GG.EmergencyPositions = table.remove(copy, index)
			return x, z
		end
	end
end

function GarbageTruckBehaviour()
	Sleep(50)
	garbageID = nil
	ox,_, oz = Spring.GetUnitPosition(unitID)
	while true do
		gx,gz = GetCurrentMoveGoal(unitID)
		if gx and  gx ~= ox and gz ~= oz then
			ox, oz = gx,gz
			if garbageID and doesUnitExistAlive(garbageID)then
				Spring.DestroyUnit(garbageID, false, true)
			end
			garbageID = Spring.CreateUnit("trashbin",gaiaTeamID ,gx, 0, gz, math.random(0,4))
		end
		Sleep(5000)
	end
end

local corpsePrideTable = {[FeatureDefNames["bodybag"].id] = true}
function FireTruckEmergencyBehaviour()
	Sleep(50)
	while true do
		intervallTime = GameConfig.civilians.emergency.locationLifetimeMs
		x, z = getEmergency()
		if x and Spring.GetUnitTeam(unitID) == gaiaTeamID then
		 local transporterID = Spring.GetUnitTransporter(unitID)
		 local registration = transporterID and GG.CivilianTable and GG.CivilianTable[transporterID]
		 local function ownsTraffic()
			return registration and GG.CivilianTable[transporterID] == registration
				and Spring.GetUnitTeam(unitID) == gaiaTeamID
				and Spring.GetUnitTransporter(unitID) == transporterID
				and Spring.GetUnitTeam(transporterID) == gaiaTeamID
		 end
		 if ownsTraffic() then
			while ownsTraffic() and doesUnitExistAlive(transporterID) and intervallTime > 0 do
				Command(transporterID, "go", transporterID, {x=x,y=0, z=z})
				Sleep(2500)
				intervallTime = intervallTime -2500
			end
			if ownsTraffic() and displayedPiece == EMT then
				T= getFeaturesInCircleAroundUnit(unitID, 50)
				if T then
					foreach(T,
						function(id)
							if corpsePrideTable[Spring.GetFeatureDefID(id)] then
								Spring.DestroyFeature(id)
							end
						end
						)
				end
			end
		 end
		end
		Sleep(5000)
	end
end

function delayedAttachCivilianLoot()
    Sleep(500)
    --Spring.Echo("createUnitAtUnit ".."truckPayloadScript.lua") 
    civilianLootID = createUnitAtUnit(Spring.GetUnitTeam(unitID), "civilianloot", unitID)
    attachPayload(civilianLootID, unitID)
end
