include "createCorpse.lua"
include "lib_UnitScript.lua"
include "lib_mosaic.lua"
local newConfiscator = VFS.Include('scripts/lib_checkpoint_confiscation.lua')
local confiscationPolicy = VFS.Include('luarules/configs/material_economy.lua').checkpointConfiscation
--Changes within this file are not displayed
TablesOfPiecesGroups = {}
function script.HitByWeapon(x, z, weaponDefID, damage)
end

-- center = piece "center"
-- left = piece "left"
-- right = piece "right"
-- aimpiece = piece "aimpiece"
SIG_LIGHT = 1
local myTeamID = Spring.GetUnitTeam(unitID)

function hideShowLamps(stage)
	Signal(SIG_LIGHT)
	SetSignalMask(SIG_LIGHT)

	hideT(TablesOfPiecesGroups["Lamp"])
	if stage == "off" then
		Show(TablesOfPiecesGroups["Lamp"][1])	
		Show(TablesOfPiecesGroups["Lamp"][6])	
	elseif stage == "good" then
		Show(TablesOfPiecesGroups["Lamp"][2])	
		Show(TablesOfPiecesGroups["Lamp"][4])	
	elseif stage == "bad" then
		Show(TablesOfPiecesGroups["Lamp"][5])	
		Show(TablesOfPiecesGroups["Lamp"][3])	
	end

	Sleep(3000)
	hideT(TablesOfPiecesGroups["Lamp"])
	Show(TablesOfPiecesGroups["Lamp"][1])	
	Show(TablesOfPiecesGroups["Lamp"][6])	
end

function script.Create()
	Spring.SetUnitBlocking(unitID, false)
    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
    StartThread(hideShowLamps,"off")
    StartThread(revelioThread)
end

boolActive = true
function revelioThread()
	Sleep(100)
	waitTillComplete(unitID)

	local spGetUnitTeam = Spring.GetUnitTeam
	local spGetUnitDefID = Spring.GetUnitDefID
	local cachedNonInterest={}
	local gameConfig = getGameConfig()
	local civilianTypeTable = getCivilianTypeTable(UnitDefs)
	local confiscator = newConfiscator(Spring, GG, UnitDefNames, unitID,
		getCultureUnitModelTypes(Cultures.international, 'truck', UnitDefs),
		confiscationPolicy, gameConfig.police.checkpoints.revealRange)

	local gaiaTeamID = Spring.GetGaiaTeamID()
	local houseTypeTable = getHouseTypeTable(UnitDefs, getCultureName())

	local spGetGameFrame = Spring.GetGameFrame
	if not GG.DisguiseCivilianFor then GG.DisguiseCivilianFor = {} end

	while true do
			if boolActive == true then
			local owner = spGetUnitTeam(unitID)
			if owner ~= myTeamID then myTeamID = owner; cachedNonInterest = {} end
			local confiscating = confiscator.Active()
			local evacuationExit = GG.RefugeeEvacuation and GG.RefugeeEvacuation.IsExit(unitID)
			foreach(
				 getAllNearUnit(unitID, gameConfig.police.checkpoints.revealRange),
				 function(id)
				 	if id == unitID then return end
					-- Cargo inspection is independent of the ordinary fee budget
					-- and its cache, so crisis onset takes effect immediately.
					if confiscating and confiscator.Take(id) > 0 then
						StartThread(hideShowLamps, 'bad')
						cachedNonInterest[id] = spGetGameFrame()
						return
					end

					if not cachedNonInterest[id] or cachedNonInterest[id] + 30*30 < spGetGameFrame() then
				 		return id 
				 	end
				 end,
				 function(id) 	
				 	if spGetUnitTeam(id) == myTeamID then
				 		cachedNonInterest[id] = spGetGameFrame()
				 		return
				 	end
				 	return id
				 end,
				 function(id)
				 	if not GG.DisguiseCivilianFor then GG.DisguiseCivilianFor = {} end
					 if GG.DisguiseCivilianFor[id] and spGetUnitTeam(GG.DisguiseCivilianFor[id]) == myTeamID then
					 	return
					 end
					return id
				 end,
				 function(id)
                    -- Evacuees earn rescue income; do not charge the owner the
                    -- ordinary propaganda/fine transaction for those civilians.
                    if evacuationExit and GG.RefugeeEvacuation.IsProtected(id) then
                        StartThread(hideShowLamps,"good")
                        cachedNonInterest[id] = spGetGameFrame()
                        return
                    end
                    if  not hasFunding(myTeamID, gameConfig.police.checkpoints.propagandaCostMoney, "m") then return end
				 	
				 	defID = spGetUnitDefID(id)
				 	if houseTypeTable[defID] then return end
				 
				 	if defID and civilianTypeTable[defID] then
				 		--if DisguiseCivilianFor	
				 		if GG.DisguiseCivilianFor[id]  then -- Disguised Unit 
   							StartThread(hideShowLamps,"bad")
				 			disguisedUnitID = GG.DisguiseCivilianFor[id] --make transparent
 							if not GG.OperativesDiscovered then  GG.OperativesDiscovered = {} end
 							GG.OperativesDiscovered[disguisedUnitID] = true
 							cachedNonInterest[id] = spGetGameFrame()
				 		else --pay a annoyanceFine
				 				StartThread(hideShowLamps,"good")
				 			sparedTeams = {[gaiaTeamID] = true }
							transferFromTeamToAllTeamsExceptAtUnit(id, 
								 myTeamID,
								 gameConfig.police.checkpoints.propagandaCostMoney,
								sparedTeams
								 )
							cachedNonInterest[id] = spGetGameFrame()
				 		end
				 	end
				 end

				)
			end
		Sleep(250)
	end
end



function script.Killed(recentDamage, _)
    return 1
end


function script.Activate()
	boolActive = true
    return 1
end

function script.Deactivate()
	boolActive = false
    return 0
end
