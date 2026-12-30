function gadget:GetInfo()
    return {
        name = "Projectiles",
        desc = "This gadget handles projectileimpacts",
        author = "Picasso",
        date = "Sep. 2008",
        license = "GNU GPL, v2 or later",
        layer = math.huge,
        enabled = true
    }
end

if (gadgetHandler:IsSyncedCode()) then
    VFS.Include("scripts/lib_OS.lua")
    VFS.Include("scripts/lib_UnitScript.lua")
    VFS.Include("scripts/lib_mosaic.lua")
    VFS.Include("scripts/lib_staticstring.lua")
    local raidExposure = VFS.Include("luarules/gadgets/include/raid_exposure.lua")(Spring, GG)

    local swimmingPolicy = VFS.Include("scripts/lib_operative_swimming.lua")
    local defusalExposure = VFS.Include("luarules/gadgets/include/raid_exposure.lua")(Spring, GG, true)
    local swimmingDefs = {}
    for defID, def in pairs(UnitDefs) do
        if swimmingPolicy.names[def.name] then swimmingDefs[defID] = true end
    end

    function gadget:AllowUnitCloak(id)
        return not GG.RaidersActive[id] and not (GG.DefusersActive and GG.DefusersActive[id]) and not (swimmingDefs[Spring.GetUnitDefID(id)] and swimmingPolicy.CloakBlocked(id))
    end

    function gadget:AllowCommand(id, defID, teamID, command, params)
        return not (command == CMD.CLOAK and params[1] ~= 0 and
            (GG.RaidersActive[id] or (GG.DefusersActive and GG.DefusersActive[id]) or (swimmingDefs[defID] and swimmingPolicy.CloakBlocked(id))))
    end

    if not GG.AerosolAffectedCivilians then GG.AerosolAffectedCivilians = {} end
    --boolDebugProjectile = false
    local UnitDamageFuncT = {}
    local UnitDefNames = getUnitDefNames(UnitDefs)
    local GameConfig = getGameConfig()
    local civilianWalkingTypeTable = getCultureUnitModelTypes(
                                         GameConfig.game.culture,
                                         "civilian", UnitDefs)
    local loudLongRangeWeaponTypes = getLoudLongRangeWeaponTypes(WeaponDefs)
    
    local isCloseCombatCapabaleType = getCloseCombatAbleTypes(UnitDefs)
    local houseTypeTable = getCultureUnitModelTypes(GameConfig.game.culture,
                                                    "house", UnitDefs)

    local turnCoatFactoryType = getTurnCoatFactoryType(UnitDefs)

    local spGetGameFrame = Spring.GetGameFrame
    local spGetUnitCurrentCommand = Spring.GetUnitCurrentCommand
    local spGetUnitIsDead = Spring.GetUnitIsDead
    local spGetUnitDefID = Spring.GetUnitDefID
    local spGetUnitTeam = Spring.GetUnitTeam
    local spGetProjectileTeamID = Spring.GetProjectileTeamID
    local spGetProjectileDefID = Spring.GetProjectileDefID
    local spDestroyUnit = Spring.DestroyUnit
    local spSetUnitAlwaysVisible = Spring.SetUnitAlwaysVisible
    local spGiveOrderToUnit = Spring.GiveOrderToUnit
    local spGetTeamList = Spring.GetTeamList
    local spSpawnCEG = Spring.SpawnCEG
    local spEcho =  Spring.Echo
    local GaiaTeamID = Spring.GetGaiaTeamID()

    local function humanShieldProtects(unitID, attackerID, attackerTeam, weaponDefID)
        local shield = GG.HumanShield
        if not shield then return false end
        local team = attackerTeam or (attackerID and spGetUnitTeam(attackerID))
        if shield.IsProtected(unitID, team, weaponDefID) then return true end
        local suspectID = (GG.DisguiseCivilianFor or {})[unitID]
        return suspectID and shield.IsProtected(suspectID, team, weaponDefID) or false
    end
    local MobileInterrogateAbleType = getMobileInterrogateAbleTypeTable(UnitDefs)
    if GameConfig.game.culture == "arabic" then
        assert(MobileInterrogateAbleType[UnitDefNames["civilian_arab0"].id] ~= nil)
    end
    local RaidAbleType = getRaidAbleTypeTable(UnitDefs)
    local houseOccupantDefs = getSafeHouseTypeTable(UnitDefs)
    for defID in pairs(getAllSafeHouseUpgradeTypeTable(UnitDefs)) do houseOccupantDefs[defID] = true end
    -- Set Watch Weapon
    local targetLaserWeaponDefID = WeaponDefNames["targetlaser"].id
    Script.SetWatchWeapon(targetLaserWeaponDefID, true)  
    local closeCombatWeaponDefID = WeaponDefNames["closecombat"].id
    Script.SetWatchWeapon(closeCombatWeaponDefID, true)  
    local godRodMarkerWeaponDefID = WeaponDefNames["godrodmarkerweapon"].id
    Script.SetWatchWeapon(godRodMarkerWeaponDefID, true)  
    local impactorWeaponDefID = WeaponDefNames["godrod"].id
    Script.SetWatchWeapon(impactorWeaponDefID, true)
    local raidWeaponDefID = WeaponDefNames["raidarrest"].id
    Script.SetWatchWeapon(raidWeaponDefID, true)
    local stunpistoldWeaponDefID = WeaponDefNames["stunpistol"].id
    Script.SetWatchWeapon(stunpistoldWeaponDefID, true)
    local nimrodRailungDefID = WeaponDefNames["railgun"].id
    Script.SetWatchWeapon(nimrodRailungDefID, true)
    local molotowDefID = WeaponDefNames["molotow"].id
    Script.SetWatchWeapon(molotowDefID, true)   
    local antiscoutlettWeaponDefID = WeaponDefNames["antiairkamikaze"].id
    Script.SetWatchWeapon(antiscoutlettWeaponDefID, true)   

    local FireWeapons = {
        [molotowDefID] = true
    }
   
    RaidExternalAbort = {}

    function getWeapondefByName(name)
        return WeaponDefs[WeaponDefNames[name].id]
    end

    SSied_Def = getWeapondefByName("ssied")
    ak47_Def = getWeapondefByName("ak47")
    pistol_Def = getWeapondefByName("pistol")
    tankcannon_Def = getWeapondefByName("tankcannon")
    railgun_Def = getWeapondefByName("railgun")
    local stunContainerUnitTimePeriodInSeconds = 10.0

    if not GG.houseHasSafeHouseTable then GG.houseHasSafeHouseTable = {} end

    local aftermath = VFS.Include('luarules/gadgets/include/strike_aftermath.lua')(
        Spring, GG, getObjectiveTypes(UnitDefs), houseTypeTable, houseOccupantDefs)
    function gadget:Shutdown()
        if GG.StrikeAftermath == aftermath then GG.StrikeAftermath = nil end
    end
    function gadget:Initialize()
        GG.StrikeAftermath = aftermath
        conditionalEcho(boolDebugProjectile,GetInfo().name .. " Initialization started")
        GG.WarheadDefusal = VFS.Include("luarules/gadgets/include/warhead_defusal.lua")(
            Spring, GG, defusalExposure, getDefusalCapableTypeTable(UnitDefs), swimmingPolicy, isInterrogatingAttacker)
        if not GG.houseHasSafeHouseTable then
            GG.houseHasSafeHouseTable = {}
        end 
        if not GG.InterrogationTable then
            GG.InterrogationTable = {}
        end
    
     --raidinitialization
      if not GG.raidStatus  then GG.raidStatus = {} end
      if not GG.HouseRaidIconMap  then GG.HouseRaidIconMap = {} end

        --conditionalEcho(boolDebugProjectile,GetInfo().name .. " Initialization ended")
    end

    local panicWeapons = {
        [WeaponDefNames["godrod"].id] = {damage = 1000, range = 2000},
        [WeaponDefNames["ssied"].id] = {damage = 500, range = SSied_Def.range},
        [WeaponDefNames["ak47"].id] = {damage = 100, range = ak47_Def.range},
        [WeaponDefNames["pistol"].id] = {damage = 75, range = pistol_Def.range},
        [WeaponDefNames["tankcannon"].id] = {
            damage = 250,
            range = tankcannon_Def.range
        },
        [WeaponDefNames["railgun"].id] = {
            damage = 300,
            range = railgun_Def.range
        }
    }


    -- Watched Weapons Weapons
    for wId, wRange in pairs(panicWeapons) do
        Script.SetWatchWeapon(wId, true)
    end



    -- ===========Explosion Functions ====================================================


  local explosionFunc = {
  
    [impactorWeaponDefID] =  function(weaponDefID, px, py, pz, AttackerID, projectileID)
            aftermath.Impact(projectileID, px, py, pz)
            local id = Spring.CreateUnit("impactor", px, py, pz, 1, GaiaTeamID)
            if id then Spring.SetUnitBlocking(id, false) end
    end,
    [antiscoutlettWeaponDefID] =  function(weaponDefID, px, py, pz, AttackerID)
        if doesUnitExistAlive(AttackerID) then
            spDestroyUnit(AttackerID, false, true)
            return true
        end
    end
  }

    function makeHouseVisible(houseID)
        env = Spring.UnitScript.GetScriptEnv(houseID)
        if env and env.showHouse then
            Spring.UnitScript.CallAsUnit(houseID, env.showHouse)
        end
    end

    moltowSmokeCegs= {
        "glowsmoke",
        "vehsmokepillar"
           }

    -- Cache API functions used by callbacks in this scope.
    local mathRandom = math.random
    local spCreateUnit = Spring.CreateUnit
    local spGetFeaturePosition = Spring.GetFeaturePosition
    local spGetGroundNormal = Spring.GetGroundNormal
    local spGetProjectilePosition = Spring.GetProjectilePosition
    local spGetProjectileTarget = Spring.GetProjectileTarget
    local spGetUnitHeight = Spring.GetUnitHeight
    local spGetUnitPosition = Spring.GetUnitPosition
    local spGetUnitRotation = Spring.GetUnitRotation
    local spGetUnitsInCylinder = Spring.GetUnitsInCylinder
    local spSetUnitHealth = Spring.SetUnitHealth
    local spSetUnitNoSelect = Spring.SetUnitNoSelect
    local spSetUnitRotation = Spring.SetUnitRotation
    local spValidUnitID = Spring.ValidUnitID
    local stringFormat = string.format
    local tableRemove = table.remove

    function molotowEventStream(weaponDefID, x, y, z)

            fireFunction = function(evtID, frame, persPack, startFrame)
            -- Setup
            if not persPack.startFrame then
                persPack.startFrame = spGetGameFrame()
            end

            if persPack.lifetimeFrames <= 0 then
                return 
            end
            
            function setInternalStateMachineToStarted(id)
                if civilianWalkingTypeTable[spGetUnitDefID(id)] then
                    env = Spring.UnitScript.GetScriptEnv(id)
                    if env and env.setCivilianUnitInternalStateMode then
                        Spring.UnitScript.CallAsUnit(id,
                                                     env.setCivilianUnitInternalStateMode,
                                                     id,
                                                    "STARTED")
                    end
                end
            end
            
            additional = mathRandom(3, 9)
            addx = mathRandom(0, 4)
            xd = randSign()
            zd = randSign()
            addz = mathRandom(0, 4)
            local x,y,z = persPack.px, persPack.py, persPack.pz
            dx,dy,dz= spGetGroundNormal(persPack.px, persPack.pz, true)
            -- FlamePainter and radiance are restored from the combat-fire snapshot.
            -- Keep smoke and all synced ignition/gameplay timing here.
            if maRa() == true and maRa() == true then
                spSpawnCEG(moltowSmokeCegs[mathRandom(1,#moltowSmokeCegs)],
                    x + addx * xd, y + additional, z + addz * zd, 0, 1, 0, 50, 0)
            end

            foreach(getAllInCircle(persPack.px, persPack.pz, persPack.range),
                    function(id)
                        if id then
                            setInternalStateMachineToStarted(id)
                            setUnitOnFire(id)
                        end
                    end
                    )

            persPack.lifetimeFrames = persPack.lifetimeFrames - persPack.updateIntervall
            return frame + persPack.updateIntervall, persPack
        end

        GG.EventStream:CreateEvent(fireFunction, {
                            -- persistance Pack
                            weaponDefID = weaponDefID,
                            updateIntervall = 9,
                            px = x,
                            py = y,
                            pz = z,
                            lifetimeFrames = 15 * (Game.gameSpeed or 30),
                            range=tonumber(WeaponDefs[weaponDefID].customParams.spill_radius) or 50
                        }, spGetGameFrame() + mathRandom(1,18)% 3 )
    end

    function gadget:Explosion(weaponDefID, px, py, pz, AttackerID, projectileID)
 
        if explosionFunc[weaponDefID] then explosionFunc[weaponDefID](weaponDefID, px, py, pz, AttackerID, projectileID) 
            return true
        end

        if FireWeapons[weaponDefID] then
            molotowEventStream(weaponDefID, px, py, pz)
        end
    end

    -- ===========UnitDamaged Functions ====================================================
    function currentlyInterrogationRunning(suspectID, interrogatorID)
        if not GG.InterrogationTable[suspectID] or
            not GG.InterrogationTable[suspectID][interrogatorID] then
            return false
        end

        if GG.InterrogationTable[suspectID][interrogatorID] and
            GG.InterrogationTable[suspectID][interrogatorID] == false then
            return false
        end

        return true
    end

    GG.CloseCombatInvolved = {}
    local fightersByArena = {}
    function initiateCloseCombat(DamagedUnitID, AttackerID)
        --echo("No Attacker"); 
        if not DamagedUnitID or not AttackerID then 
            return 
        end

        --echo("Self attack"); 
        if DamagedUnitID == AttackerID then 
            return 
        end
        
        if not doesUnitExistAlive(DamagedUnitID) or not doesUnitExistAlive(AttackerID) then
           -- echo("Unit is dead - no close combat")
            return 
        end

        --no interrogation running
        if currentlyInterrogationRunning(AttackerID, DamagedUnitID) or  currentlyInterrogationRunning(DamagedUnitID,AttackerID) then
            return 
        end 

        --make sure none of the two is alreay in Closed Combat
        if  GG.CloseCombatInvolved[DamagedUnitID] or GG.CloseCombatInvolved[AttackerID] then return end

        local px,py,pz = spGetUnitPosition(DamagedUnitID)

        --create closeCombatArena
        local arenaID = spCreateUnit("closecombatarena", px,py,pz, 0, GaiaTeamID)
        if not arenaID then return end
        fightersByArena[arenaID] = {[DamagedUnitID] = true, [AttackerID] = true}
        rx,ry,rz = spGetUnitRotation(DamagedUnitID)
        spSetUnitRotation(arenaID, rx, ry, rz)
        GG.CloseCombatInvolved[DamagedUnitID] = arenaID
        GG.CloseCombatInvolved[AttackerID] = arenaID

        -- Only a successfully created fight commits either participant.
        local victimRaid = GG.RaidersActive and GG.RaidersActive[DamagedUnitID]
        local attackerRaid = GG.RaidersActive and GG.RaidersActive[AttackerID]
        if victimRaid then victimRaid.interrupt("close_combat") end
        if attackerRaid then attackerRaid.interrupt("close_combat") end
        if GG.WarheadDefusal then
            GG.WarheadDefusal.Interrupt(DamagedUnitID)
            GG.WarheadDefusal.Interrupt(AttackerID)
        end
        if GG.ReportCloseCombat then GG.ReportCloseCombat(px, py, pz) end
        
        env = Spring.UnitScript.GetScriptEnv(arenaID)        
        if env and env.addCloseCombatants then
            Spring.UnitScript.CallAsUnit(arenaID, env.addCloseCombatants,  AttackerID, DamagedUnitID)
        end     

        --call into both to inform about - nolonger disguised, engaged in close combat
        env = Spring.UnitScript.GetScriptEnv(AttackerID)        
        if env and env.isNowInCloseCombat then
            Spring.UnitScript.CallAsUnit(AttackerID, env.isNowInCloseCombat,  arenaID)
        end
        env = Spring.UnitScript.GetScriptEnv(DamagedUnitID)       
        if env and env.isNowInCloseCombat then
            Spring.UnitScript.CallAsUnit(DamagedUnitID, env.isNowInCloseCombat,  arenaID)
        end
    end

    -----------------------------------------------------------------------------------------------------------------------
    -----------------------------------------------------------------------------------------------------------------------
    -- Interrogation
    -----------------------------------------------------------------------------------------------------------------------
    -----------------------------------------------------------------------------------------------------------------------
    function isEngagedInAnotherRaidAlready(attackerID, currentVictimID)
        local InterrogationTable =  GG.InterrogationTable 
        for victimID, raiders in pairs(InterrogationTable) do
            if victimID ~= currentVictimID then
                for raiderID, boolActive in pairs(raiders) do
                    if raiderID == attackerID and boolActive then  return true end
                end
            end
        end
        return false
    end

    function isInterrogatingAttacker(possibleAttackerID)
        local InterrogationTable =  GG.InterrogationTable
        for victim, attackerTable in pairs( GG.InterrogationTable) do
            if attackerTable then
                for attackerID, boolActive in pairs( attackerTable) do
                    if attackerID == possibleAttackerID and boolActive then return true end
                end
            end
        end
        return false
    end


    -- victim -- interrogator -- boolInerrogationOngoing

    local civilianWalkingTypeTable = getCultureUnitModelTypes(
                                         GameConfig.game.culture,
                                         "civilian", UnitDefs)
    raidStates = getRaidStates()
    raidResultStates = getRaidResultStates()
    local innocentCivilianTypeTable = getPanicableCiviliansTypeTable(UnitDefs)

   raidEventStreamFunction = function(raidedSafeHouseOrHouse_ID, unitDefID, unitTeam, damage,
                                       paralyzer, weaponDefID, attackerID,
                                       attackerDefID, attackerTeam,
                                       iconUnitTypeName, civilianHouseID)
        local boolRaidedEmptyHouse = (raidedSafeHouseOrHouse_ID == civilianHouseID )

        conditionalEcho(boolDebugProjectile,"Raid: EventStream  Called")

        local postRaidCleanup = function(persPack, reason)
                                    if persPack.boolRaidHasEnded then return end
                                    persPack.boolRaidHasEnded = true
                                    raidExposure.End(persPack.interrogatorID)
                                   spEcho(stringFormat("[Raid] end target=%s house=%s raider=%s body=%s icon=%s reason=%s",
                                        tostring(persPack.raidedSafeHouseOrHouse_ID), tostring(persPack.civilianHouseID),
                                        tostring(persPack.interrogatorID), tostring(persPack.visibleRaiderID),
                                        tostring(persPack.IconID), reason or "resolved"))

                                    if doesUnitExistAlive(persPack.civilianHouseID) == true then
                                        spSetUnitHealth (persPack.civilianHouseID, {paralyze= 0})
                                        spSetUnitNoSelect(persPack.civilianHouseID, false)
                                        makeHouseVisible(persPack.civilianHouseID)
                                    end

                                    -- Drop a standing raid order, preserving a new combat order.
                                    if doesUnitExistAlive(persPack.attackerID) then
                                        if reason == "fired_back" or reason == "close_combat" then
                                            local cmd, _, tag, target = spGetUnitCurrentCommand(persPack.attackerID)
                                            if cmd == CMD.ATTACK and tag and (target == persPack.civilianHouseID
                                                or target == persPack.raidedSafeHouseOrHouse_ID) then
                                                spGiveOrderToUnit(persPack.attackerID, CMD.REMOVE, {tag}, 0)
                                            end
                                        else
                                            Command(persPack.attackerID, "stop")
                                        end
                                    end

                                    if persPack.basePlateID then GG.myParent[persPack.basePlateID] = nil end
                                    if persPack.basePlateID and doesUnitExistAlive(persPack.basePlateID) then
                                       spDestroyUnit(persPack.basePlateID, false, true)
                                    end

                                    if persPack.IconID and doesUnitExistAlive(persPack.IconID) == true then
                                        spDestroyUnit(persPack.IconID, false, true)
                                    end
                                    if persPack.IconID then GG.raidStatus[persPack.IconID] = nil end

                                    GG.InterrogationTable[persPack.raidedSafeHouseOrHouse_ID] = nil
                                    GG.HouseRaidIconMap[persPack.civilianHouseID] = nil
                                end
                                

        --check if the attacker is not already engaged in another raid
        if isEngagedInAnotherRaidAlready(attackerID, raidedSafeHouseOrHouse_ID) == true then
            conditionalEcho(boolDebugProjectile,"Raid: raidEventStream Aborted, previous Raid in Progress"..raidedSafeHouseOrHouse_ID)
            return
        end

        if GG.InterrogationTable[raidedSafeHouseOrHouse_ID] == nil then
            GG.InterrogationTable[raidedSafeHouseOrHouse_ID] = {}
        else
            --check if there are previous raids active
            for raiders, boolRaidOngoing in pairs(GG.InterrogationTable[raidedSafeHouseOrHouse_ID]) do
                if boolRaidOngoing == true then
                    conditionalEcho(boolDebugProjectile, "Raid: House already has raid ongoing aborting")
                    return
                end
            end
        end
        
        if GG.InterrogationTable[raidedSafeHouseOrHouse_ID][attackerID] == nil then
            GG.InterrogationTable[raidedSafeHouseOrHouse_ID][attackerID] = false
        end

        if GG.InterrogationTable[raidedSafeHouseOrHouse_ID][attackerID] == false then
            if GG.WarheadDefusal then GG.WarheadDefusal.Interrupt(attackerID) end
            GG.InterrogationTable[raidedSafeHouseOrHouse_ID][attackerID] = true
            local raidFunction = function(persPack)
            if persPack.boolRaidHasEnded then return true, persPack end
            boolDebugProjectile = true
           -- conditionalEcho(boolDebugProjectile,"raidEventStream  Ongoing")

                -- These checks must run even after an actor is destroyed.
                if not doesUnitExistAlive(persPack.raidedSafeHouseOrHouse_ID)
                    or not doesUnitExistAlive(persPack.civilianHouseID) then
                    conditionalEcho(boolDebugProjectile,"Raid: failed check Target is still existing ")
                    if persPack.IconID and GG.raidStatus[persPack.IconID] then
                        GG.raidStatus[persPack.IconID].state = raidStates.Aborted
                        GG.raidStatus[persPack.IconID].boolInterogationComplete = true
                    end
                    postRaidCleanup(persPack, "target_or_host_destroyed")
                    return true, persPack
                end

                if spGetUnitTeam(persPack.raidedSafeHouseOrHouse_ID) ~= persPack.targetTeam then
                    postRaidCleanup(persPack, "target_owner_changed")
                    return true, persPack
                end

                -- check wether the interrogator is still alive
                if false == doesUnitExistAlive(persPack.interrogatorID) then
                    conditionalEcho(boolDebugProjectile,"Raid: failed   check wether the interrogator is still alive")
                    if persPack.IconID and GG.raidStatus[persPack.IconID] then
                        GG.raidStatus[persPack.IconID].state = raidStates.Aborted
                        GG.raidStatus[persPack.IconID].boolInterogationComplete = true
                    end
                    postRaidCleanup(persPack, "raider_destroyed")
                    return true, persPack
                end

                -- A disguised operative has two units. Require the visible body
                -- to stay at the raid too, rather than accepting its hidden parent.
                local body = persPack.interrogatorID
                for disguise, agent in pairs(GG.DisguiseCivilianFor or {}) do
                    if agent == persPack.interrogatorID and not (GG.DiedPeacefully or {})[disguise] then
                        body = disguise
                        break
                    end
                end
                persPack.visibleRaiderID = body
                if not doesUnitExistAlive(body) then
                    postRaidCleanup(persPack, "raider_body_destroyed")
                    return true, persPack
                end
                if persPack.IconID and not doesUnitExistAlive(persPack.IconID) then
                    postRaidCleanup(persPack, "icon_destroyed")
                    return true, persPack
                end

                -- Both the operative and its visible representation must be in range.
                if distanceUnitToUnit(persPack.interrogatorID, persPack.raidedSafeHouseOrHouse_ID) > GameConfig.espionage.raids.range
                    or distanceUnitToUnit(body, persPack.raidedSafeHouseOrHouse_ID) > GameConfig.espionage.raids.range then
                    conditionalEcho(boolDebugProjectile,"Raid: failed check distance is still okay5 ")
                    if persPack.IconID and GG.raidStatus[persPack.IconID] then
                        GG.raidStatus[persPack.IconID].state = raidStates.Aborted
                        GG.raidStatus[persPack.IconID].boolInterogationComplete = true
                    end
                    postRaidCleanup(persPack, "raider_out_of_range")
                    return true, persPack
                end
                
                --Raid has ended
                if persPack.boolRaidHasEnded == true then 
                    return true, persPack 
                end
                
                if not persPack.basePlateID then
                     persPack.basePlateID = createUnitAtUnit(
                                  spGetUnitTeam(persPack.interrogatorID),--teamID
                                  "raidiconbaseplate", --typeID
                                  persPack.civilianHouseID,  --otherID
                                  0,0,0,  -- ox, oy, oz
                                  0)   --orientation 
                end
                
                -- check if the icon is still there
                if not persPack.IconID then
                    --(teamID, typeID, otherID, ox, oy, oz, orientation, parentID)
                    persPack.IconID = createUnitAtUnit(
                                          spGetUnitTeam(persPack.interrogatorID),--teamID
                                          iconUnitTypeName, --typeID
                                          persPack.civilianHouseID,  --otherID
                                          0,0,0,  -- ox, oy, oz
                                          0)   --orientation 
                    conditionalEcho(boolDebugProjectile, "Raid: create Icon "..  persPack.IconID  .." at Unit "..persPack.civilianHouseID)

                    if persPack.IconID then
                        GG.HouseRaidIconMap[persPack.civilianHouseID] =  persPack.IconID
           
                        conditionalEcho(boolDebugProjectile,"Raid: create BaseplateIcon "..persPack.basePlateID .." at "..persPack.civilianHouseID )      
                        GG.myParent[persPack.basePlateID] = persPack.IconID

                        conditionalEcho(boolDebugProjectile,"Raid: Registering RaidIcon to raidedSafeHouseOrHouse_ID "..persPack.raidedSafeHouseOrHouse_ID )

                        assert(GG.HouseRaidIconMap[persPack.civilianHouseID])
                        Spring.SetUnitRulesParam(persPack.IconID, "raid_house_id", persPack.civilianHouseID, {public=true})

                        GG.raidStatus[persPack.IconID] = GG.raidStatus[persPack.IconID] or {}
                        GG.raidStatus[persPack.IconID].boolInterogationComplete = false
                        spEcho(stringFormat("[Raid] start target=%s house=%s raider=%s body=%s icon=%s",
                            tostring(persPack.raidedSafeHouseOrHouse_ID), tostring(persPack.civilianHouseID),
                            tostring(persPack.interrogatorID), tostring(persPack.visibleRaiderID), tostring(persPack.IconID)))
                    else
                        conditionalEcho(boolDebugProjectile,"Raid: No IconID")
                        postRaidCleanup(persPack)
                        return true, persPack
                    end
                end
  
                --check 
                if GG.raidStatus[persPack.IconID] and GG.raidStatus[persPack.IconID].boolAnimationComplete then

                    local allTeams = spGetTeamList()
                    local raidStateLocal = GG.raidStatus[persPack.IconID]
                    --echo("Animation completed")
                    --Aborted or EmptyHouse
                    if raidStateLocal.result == raidResultStates.HouseEmpty then
                        if  persPack.houseTypeTable[persPack.suspectDefID] then
                            conditionalEcho(boolDebugProjectile,"Raided empty house")
                            -- Propandapunishment for Unjust Raids & Interrogations: Remember Guantanamo
                            assert(persPack.attackerTeam)
                            GG.Bank:TransferToTeam(
                                -GameConfig.espionage.interrogation.propagandaPriceMoney,
                                persPack.attackerTeam, persPack.attackerID)
                            for i = 1, #allTeams, 1 do
                                if allTeams[i] ~= persPack.attackerTeam then
                                    GG.Bank:TransferToTeam(
                                        GameConfig.espionage.interrogation.propagandaPriceMoney,
                                        allTeams[i], persPack.raidedSafeHouseOrHouse_ID)
                                end
                            end
                        end
                        postRaidCleanup(persPack)
                        persPack.boolRaidHasEnded = true
                        return true, persPack
                    end


                    if (raidStateLocal.state == raidStates.Aborted) or 
                        not allTeams or #allTeams <= 1 then 
                        -- Simulation mode
                        conditionalEcho(boolDebugProjectile,"Raid: Aborted ")
                        postRaidCleanup(persPack)
                        persPack.boolRaidHasEnded = true
                        return true, persPack
                    end 

                    -- Defender victories (including the hidden armed citizen)
                    -- are terminal and require no target reveal/destruction.
                    if raidStateLocal.state == raidStates.VictoryStateSet and
                        raidStateLocal.result == raidResultStates.DefenderWins then
                        conditionalEcho(boolDebugProjectile, "Raid: defender held the location")
                        postRaidCleanup(persPack)
                        persPack.boolRaidHasEnded = true
                        return true, persPack
                    end

                    --wait for uplink completed (set by the icon)
                    if raidStateLocal.state == raidStates.VictoryStateSet and
                        raidStateLocal.result == raidResultStates.AggressorWins       
                        then
                        conditionalEcho(boolDebugProjectile,"Raid: was succesfull - childs of " .. persPack.raidedSafeHouseOrHouse_ID .. " are revealed")
                        local unitTeam = spGetUnitTeam(persPack.raidedSafeHouseOrHouse_ID)
                        local children = getChildrenOfUnit(unitTeam, persPack.raidedSafeHouseOrHouse_ID)
                        local parent = getParentOfUnit(unitTeam, persPack.raidedSafeHouseOrHouse_ID)
                        GG.OperativesDiscovered = GG.OperativesDiscovered or {}
                        registerRevealedUnitLocation(persPack.raidedSafeHouseOrHouse_ID, true)
                        GG.Bank:TransferToTeam(
                            GameConfig.espionage.interrogation.propagandaPriceMoney,
                            persPack.attackerTeam, persPack.attackerID)
                        for childID, v in pairs(children) do
                            if doesUnitExistAlive(childID) == true then
                                spGiveOrderToUnit(childID, CMD.CLOAK, {}, {})
                                GG.OperativesDiscovered[childID] = true
                                spSetUnitAlwaysVisible(childID, true)
                            end
                        end

                        if doesUnitExistAlive(parent) == true then
                            spGiveOrderToUnit(parent, CMD.CLOAK, {}, {})
                            GG.OperativesDiscovered[parent] = true
                            spSetUnitAlwaysVisible(parent, true)
                        end                    
                        if GG.SafehouseTrace then
                            GG.SafehouseTrace.Removal(persPack.raidedSafeHouseOrHouse_ID, "raid_lost",
                                {raider=persPack.attackerID,raider_team=persPack.attackerTeam})
                        end
                        spDestroyUnit(persPack.raidedSafeHouseOrHouse_ID, false, true)
                        postRaidCleanup(persPack, "aggressor_won")
                        return true, persPack
                    end
                end

         return false, persPack
        end
        
            echo("Starting Raid Event Stream")
            -- The target, host and raider exist now. Bind the temporary
            -- pieces once created so their IDs cannot be reused by an old raid.
            local raidPack = {
                interrogatorID = attackerID,
                raidedSafeHouseOrHouse_ID = raidedSafeHouseOrHouse_ID,
                suspectDefID = unitDefID,
                targetTeam = unitTeam,
                attackerTeam = attackerTeam,
                attackerID = attackerID,
                houseTypeTable = houseTypeTable,
                civilianHouseID = civilianHouseID,
                boolRaidedEmptyHouse = boolRaidedEmptyHouse
            }
            local raidEventID
            raidExposure.Begin(attackerID, function(reason)
                if raidPack.boolRaidHasEnded then return end
                if raidEventID then GG.EventStream:DeactivateEvent(raidEventID) end
                local status = raidPack.IconID and GG.raidStatus[raidPack.IconID]
                if status then
                    status.state = raidStates.Aborted
                    status.boolInterogationComplete = true
                end
                postRaidCleanup(raidPack, reason)
            end)
            raidEventID = GG.EventStream:CreateEvent(function(eventID, frame, pack)
                local ok, done = pcall(raidFunction, pack)
                if not ok then
                    spEcho("[Raid] callback failed: "..tostring(done))
                    postRaidCleanup(pack, "script_error")
                    return nil
                end
                if done then return nil end
                if not pack.boundIcon and pack.IconID and GG.EventStream.BindUnit then
                    GG.EventStream:BindUnit(eventID, pack.IconID)
                    GG.EventStream:BindUnit(eventID, pack.basePlateID)
                    pack.boundIcon = true
                end
                return frame + 31, pack
            end, raidPack, spGetGameFrame() + 1, {attackerID, raidedSafeHouseOrHouse_ID, civilianHouseID},
            function(pack, deadID)
                local reason = "target_or_host_destroyed"
                if deadID == pack.attackerID then reason = "raider_destroyed"
                elseif deadID == pack.IconID then reason = "icon_destroyed"
                elseif deadID == pack.basePlateID then reason = "baseplate_destroyed" end
                if pack.IconID and GG.raidStatus[pack.IconID] then
                    GG.raidStatus[pack.IconID].state = raidStates.Aborted
                    GG.raidStatus[pack.IconID].boolInterogationComplete = true
                end
                postRaidCleanup(pack, reason)
            end)
        end

        -- on Complete Raid/Interrogation
        -- Transfer Units into No Longer Cloakable table
        -- SetAlwaysVisible
        -- Set Uncloak
    end

    function postInterrogationCleanUp(victimID, interrogatorID, iconID)
        if interrogatorID and doesUnitExistAlive(interrogatorID) then
           setSpeedEnv(interrogatorID, 1.0)
        end  

        if victimID and doesUnitExistAlive(victimID) then
            spSetUnitHealth (victimID, {paralyze= 0})
           setSpeedEnv(victimID, 1.0)
           updateInterrogatedStatus(victimID, false)
        end

        if iconID then
            GG.raidStatus[iconID] = nil
            if doesUnitExistAlive(iconID) then spDestroyUnit(iconID, true, false) end
        end

        GG.InterrogationTable[victimID] = nil
    end

   interrogationEventStreamFunction = function(unitID, unitDefID, unitTeam,
                                                damage, paralyzer, weaponDefID,
                                                attackerID, attackerDefID,
                                                attackerTeam, iconUnitTypeName)

        if humanShieldProtects(unitID, attackerID, attackerTeam) then return end
         --check if the attacker is not already engaged in another raid
        if isEngagedInAnotherRaidAlready(attackerID, unitID) == true then
            --conditionalEcho(boolDebugProjectile,"Interogation: raidEventStream Aborted, previous Raid in Progress"..unitID)
            return
        end

        if GG.InterrogationTable[unitID] == nil then
            GG.InterrogationTable[unitID] = {}
        end
        if GG.InterrogationTable[unitID][attackerID] == nil then
            GG.InterrogationTable[unitID][attackerID] = false
        end

        if GG.InterrogationTable[unitID][attackerID] == false then
            GG.InterrogationTable[unitID][attackerID] = true

            -- Stun
            interrogationFunction = function(persPack)
          
                -- check Target is still existing
                if false == doesUnitExistAlive(persPack.unitID) then
                    --conditionalEcho(boolDebugProjectile,"Interogation End: Target died")
                    postInterrogationCleanUp(persPack.unitID, persPack.interrogatorID, persPack.IconID)
                    return true, persPack
                end

                -- check wether the interrogator is still alive
                if false == doesUnitExistAlive(persPack.interrogatorID) then
                    --conditionalEcho(boolDebugProjectile,"Interrogation End: Interrogator died")
                    postInterrogationCleanUp(persPack.unitID, persPack.interrogatorID, persPack.IconID)
                    return true, persPack
                end

                -- Recheck live protection before advancing an existing interrogation.
                if humanShieldProtects(persPack.unitID, persPack.interrogatorID) then
                    postInterrogationCleanUp(persPack.unitID, persPack.interrogatorID, persPack.IconID)
                    return true, persPack
                end

                -- check for external abort
                if RaidExternalAbort[persPack.interrogatorID] == true then                    
                    --conditionalEcho(boolDebugProjectile,"Interrogation End: Interrogator was shot at")
                    RaidExternalAbort[persPack.interrogatorID] = nil                    
                    postInterrogationCleanUp(persPack.unitID, persPack.interrogatorID, persPack.IconID)
                    return true, persPack
                end

                -- check distance is still okay
                if distanceUnitToUnit(persPack.interrogatorID, persPack.unitID) >
                    GameConfig.espionage.interrogation.range then
                    --conditionalEcho(boolDebugProjectile,"Interogation End: Interrogator distance to big ")
                    postInterrogationCleanUp(persPack.unitID, persPack.interrogatorID, persPack.IconID)                        
                    return true, persPack
                end

                -- check if the icon is still there
                if not persPack.IconID then
                    --conditionalEcho(boolDebugProjectile,"createUnitAtUnit ".."game_ProjectileImpacts.lua")   
                    --teamID, typeID, otherID, ox, oy, oz, orientation, parentID)   
                    persPack.IconID = createUnitAtUnit(
                                          spGetUnitTeam(persPack.interrogatorID),
                                          iconUnitTypeName, 
                                          persPack.unitID,
                                          0, 0, 0,
                                          0)                         
                    
                    if not persPack.IconID then
                          --conditionalEcho(boolDebugProjectile,"Creating InterrogationIcon failed")
                        postInterrogationCleanUp(persPack.unitID, persPack.interrogatorID)
                        return true, persPack
                    end
            
                    GG.EventStream:BindUnit(persPack.eventID, persPack.IconID)
                    if not GG.raidStatus[persPack.IconID] then
                        GG.raidStatus[persPack.IconID] =
                            {
                                countDown =  (spGetGameFrame() - persPack.startFrame) / GameConfig.espionage.interrogation.durationFrames,
                                boolInterogationComplete = false,
                                winningTeam = nil
                            }
                    end
                end

                if GG.raidStatus[persPack.IconID].boolInterogationComplete == true then
                    --conditionalEcho(boolDebugProjectile,"InterogationCompleted")
               
                    if not GG.raidStatus[persPack.IconID].winningTeam then
                        -- succesfull interrogation
                        local allTeams = spGetTeamList()
                        if not allTeams or #allTeams <= 1 then
                            -- Simulation mode
                            --conditionalEcho(boolDebugProjectile, "Interrogation: Aborting because no oponnent - sandbox or simulation mode")
                            postInterrogationCleanUp(persPack.unitID, persPack.interrogatorID, persPack.IconID)        
                            return true, persPack
                        end

                        -- of a innocent person / innocent house
                        if innocentCivilianTypeTable[persPack.suspectDefID] or
                            persPack.houseTypeTable[persPack.suspectDefID] then
                            --conditionalEcho(boolDebugProjectile,"Interrogated innocent - paying the price")
                            -- Propandapunishment for Unjust Raids & Interrogations: Remember Guantanamo
                            assert(persPack.attackerTeam)
                            GG.Bank:TransferToTeam(
                                -GameConfig.espionage.interrogation.propagandaPriceMoney,
                                persPack.attackerTeam, persPack.attackerID)

                            for i = 1, #allTeams, 1 do
                                if allTeams[i] ~= persPack.attackerTeam then
                                    GG.Bank:TransferToTeam(
                                        GameConfig.espionage.interrogation.propagandaPriceMoney,
                                        allTeams[i], persPack.unitID)
                                end
                            end

                            Command(persPack.interrogatorID, "stop", {"shift"})
                            Command(persPack.interrogatorID, "stop", {})
                            say("Innocent", 2500, { r = 1.0, g = 0.0, b = 0.0 }, { r = 1.0, g = 0.0, b = 0.0 }, "", persPack.unitID)
                            postInterrogationCleanUp(persPack.unitID, persPack.interrogatorID, persPack.IconID)     
                            return true, persPack
                        end
                    end

                    --conditionalEcho(boolDebugProjectile,"Interrogation was succesfull - childs of " .. persPack.unitID .. " are revealed")
                    unitTeam = spGetUnitTeam(persPack.unitID)
                    local children = getChildrenOfUnit(unitTeam, persPack.unitID)
                    local parent = getParentOfUnit(unitTeam, persPack.unitID)
                   -- if not children then conditionalEcho(boolDebugProjectile,"Unit "..persPack.unitID.. " has no children") end
                   -- if not parent then conditionalEcho(boolDebugProjectile,"Unit "..persPack.unitID.. " has no parent") end
                    GG.Bank:TransferToTeam(
                        GameConfig.espionage.interrogation.propagandaPriceMoney,
                        persPack.attackerTeam, persPack.attackerID)
                        registerRevealedUnitLocation(persPack.unitID)

                    for childID, v in pairs(children) do
                        --conditionalEcho(boolDebugProjectile,"Interrogation: Reavealing child " .. childID)
                        if doesUnitExistAlive(childID) == true then
                            spGiveOrderToUnit(childID, CMD.CLOAK, {}, {})
                            GG.OperativesDiscovered[childID] = true
                            spSetUnitAlwaysVisible(childID, true)
                        end
                    end

                    if doesUnitExistAlive(parent) == true then
                        --conditionalEcho(boolDebugProjectile,"Interrogation: Reavealing parent " .. parent)
                        spGiveOrderToUnit(parent, CMD.CLOAK, {}, {})
                        GG.OperativesDiscovered[parent] = true
                        spSetUnitAlwaysVisible(parent, true)
                    end

                    --if unit is a assembly, tranfer all produced units to other team
                    if turnCoatFactoryType[spGetUnitDefID(persPack.unitID)] then
                        setAssemblyProducedUnitsToTeam(assemblyID, spGetUnitTeam(persPack.interrogatorID))
                    end

                    -- out of time to interrogate
                    for disguiseID, agentID in pairs(GG.DisguiseCivilianFor) do
                        if persPack.unitID == agentID then
                            GG.DisguiseCivilianFor[disguiseID] = nil
                            spDestroyUnit(disguiseID, false, true)
                        end
                    end
                   
                    spDestroyUnit(persPack.unitID, false, true)
                    spDestroyUnit(persPack.IconID, false, true)
                    -- The completion handler releases the entire interrogation record.
                    --conditionalEcho(boolDebugProjectile,"Interrogation ended successfuly")

                    postInterrogationCleanUp(persPack.unitID, persPack.interrogatorID, persPack.IconID)     
                    return true, persPack
                end

                return false, persPack
            end

            --conditionalEcho(boolDebugProjectile,"Starting Interrogation Event Stream")
            createStreamEvent(unitID, interrogationFunction, 31, {
                interrogatorID = attackerID,
                unitID = unitID,
                suspectDefID = unitDefID,
                attackerTeam = attackerTeam,
                attackerID = attackerID,
                houseTypeTable = houseTypeTable
            }, {unitID, attackerID}, function(pack)
                postInterrogationCleanUp(pack.unitID, pack.interrogatorID, pack.IconID)
            end)
        end

        -- on Complete Raid/Interrogation
        -- Transfer Units into No Longer Cloakable table
        -- SetAlwaysVisible
        -- Set Uncloak
    end

    UnitDamageFuncT[stunpistoldWeaponDefID] =
        function(unitID, unitDefID, unitTeam, damage, paralyzer, weaponDefID,
                 attackerID, attackerDefID, attackerTeam,projectileID)
            -- stupidity edition
            conditionalEcho(boolDebugProjectile,"Hit by interrogation weapon")
            if attackerID == unitID then
                --conditionalEcho(boolDebugProjectile,"Interrogation:Aborted: attackerID == unitID")
                return damage
            end

            -- stupidity edition same team
            if attackerTeam == unitTeam then
                --conditionalEcho(boolDebugProjectile,"Interrogation:Aborted: attackerTeam == unitTeam")
                return damage
            end

            -- React on the visible civilian before resolving an operative disguise.
            -- Repeated weapon hits during the same interrogation do not replay it.
            local suspectID = (GG.DisguiseCivilianFor and GG.DisguiseCivilianFor[unitID]) or unitID
            if civilianWalkingTypeTable[unitDefID] and
               not currentlyInterrogationRunning(suspectID, attackerID) then
                local civilianEnv = Spring.UnitScript.GetScriptEnv(unitID)
                if civilianEnv and civilianEnv.startInterrogationStun then
                    Spring.UnitScript.CallAsUnit(unitID, civilianEnv.startInterrogationStun)
                end
            end

            if unitID ~= attackerID then stunUnit(unitID, 2.0) end

            -- make disguise civilians transparent
            if civilianWalkingTypeTable[unitDefID] and
               GG.DisguiseCivilianFor[unitID] then
                stunUnit(unitID, stunContainerUnitTimePeriodInSeconds)
                unitID = GG.DisguiseCivilianFor[unitID]
                unitDefID = spGetUnitDefID(unitID)
                unitTeam = spGetUnitTeam(unitID)
            end

            if MobileInterrogateAbleType[unitDefID] and
                currentlyInterrogationRunning(unitID, attackerID) == false and
                attackerID ~= unitID then
                --conditionalEcho(boolDebugProjectile,"Interrogation: Start with " .. UnitDefs[unitDefID].name.."->"..unitID)
                stunUnit(unitID, stunContainerUnitTimePeriodInSeconds)
                setSpeedEnv(attackerID, 0.0)
                RaidExternalAbort[attackerID] = false
                updateInterrogatedStatus(unitID, true)
                interrogationEventStreamFunction(unitID, unitDefID, unitTeam,
                                                 damage, paralyzer, weaponDefID,
                                                 attackerID, attackerDefID,
                                                 attackerTeam,
                                                 "interrogationIcon")
                return damage
            end
        end

    -----------------------------------------------------------------------------------------------------------------------
    -----------------------------------------------------------------------------------------------------------------------
    -- Raid
    -----------------------------------------------------------------------------------------------------------------------
    -----------------------------------------------------------------------------------------------------------------------
    filterUnitDamageEvents = {}
    local spAreTeamsAllied = Spring.AreTeamsAllied
    local spGetUnitLastAttacker = Spring.GetUnitLastAttacker
    UnitDamageFuncT[raidWeaponDefID] = function(unitID, unitDefID, unitTeam,
                                                damage, paralyzer, weaponDefID,
                                                attackerID, attackerDefID,
                                                attackerTeam,projectileID)

        attackerID = attackerID or spGetUnitLastAttacker(unitID)
        if not attackerID or attackerID == unitID or not houseTypeTable[unitDefID] then return damage end
        -- A raid projectile can still be in flight when a fight starts.
        if GG.CloseCombatInvolved and GG.CloseCombatInvolved[attackerID] then return damage end

        local houseID = unitID
        local occupant = GG.houseHasSafeHouseTable[houseID]
        if occupant then
            -- Discard a stale impact before it can stun the host, consume the
            -- cooldown or count as a deliberate raid on an empty house.
            if not doesUnitExistAlive(occupant) then
                GG.houseHasSafeHouseTable[houseID] = nil
                return damage
            end
            unitTeam = spGetUnitTeam(occupant)
            if unitTeam == attackerTeam or spAreTeamsAllied(unitTeam, attackerTeam) then return damage end
            unitID = occupant
            unitDefID = spGetUnitDefID(occupant)
        end

        local _, filtered = filterEventsUniqueByTime(filterUnitDamageEvents, houseID, 100*30)
        if filtered then return end

        if occupant then
            stunUnit(houseID, stunContainerUnitTimePeriodInSeconds)
            stunUnit(occupant, stunContainerUnitTimePeriodInSeconds)
        end

        -- Interrogation -- and not already Interrogated
        if ( RaidAbleType[unitDefID]) and
            currentlyInterrogationRunning(unitID, attackerID) == false then
            conditionalEcho(boolDebugProjectile,"Raid of " .. UnitDefs[unitDefID].name.. " id: ".. unitID)
            stunUnit(unitID, 2.0)
            raidEventStreamFunction(unitID, unitDefID, unitTeam,
                                             damage, paralyzer, weaponDefID,
                                             attackerID, attackerDefID,
                                             attackerTeam, 
                                             "icon_raid", 
                                             houseID)
            return damage
        end
    end

    function makeDisguiseUnitTransparent(unitID, unitDefID)
        if civilianWalkingTypeTable[unitDefID] then
            if GG.DisguiseCivilianFor then
                id =   GG.DisguiseCivilianFor[unitID]
                if id then
                    if doesUnitExistAlive(id) == true then
                          return id, spGetUnitDefID(id)
                    end
                end
            end
        end
        return unitID, unitDefID
    end

    UnitDamageFuncT[closeCombatWeaponDefID] = function(unitID, unitDefID, unitTeam,
        damage, paralyzer, weaponDefID,
        attackerID, attackerDefID,
        attackerTeam,projectileID)

        if unitID == attackerID then return 0 end

        if GG.DisguiseCivilianFor[unitID] and GG.DisguiseCivilianFor[unitID] == attackerID then
            return 0
        end

        unitID, unitDefID = makeDisguiseUnitTransparent(unitID, unitDefID)

        if isCloseCombatCapabaleType[unitDefID] and isCloseCombatCapabaleType[attackerDefID] then
            initiateCloseCombat(unitID, attackerID)
        end
    end

    UnitDamageFuncT[nimrodRailungDefID] = function(unitID, unitDefID, unitTeam,
                                                damage, paralyzer, weaponDefID,
                                                attackerID, attackerDefID,
                                                attackerTeam,projectileID)

                                            if houseTypeTable[unitDefID] then return 0 end
                                        end

    UnitDamageFuncT[godRodMarkerWeaponDefID] =   function(unitID, unitDefID, unitTeam,
                                                damage, paralyzer, weaponDefID,
                                                attackerID, attackerDefID,
                                                attackerTeam,projectileID)

    end

    
    function gadget:UnitDamaged(unitID, unitDefID, unitTeam, damage, paralyzer,
                                weaponDefID, projectileID, attackerID,
                                attackerDefID, attackerTeam)
        -- Absorbed hits can still reach UnitDamaged. Prevent their scripted stun,
        -- close-combat and fire effects before resolving civilian disguises.
        if humanShieldProtects(unitID, attackerID, attackerTeam, weaponDefID) then return 0 end
        if weaponDefID == impactorWeaponDefID and not paralyzer and damage > 0 then
            aftermath.Hit(unitID, unitDefID)
        end
        if weaponDefID and WeaponDef and WeaponDef[weaponDefID] then
            conditionalEcho(boolDebugProjectile,"UnitDamaged called with weapon"..WeaponDef[weaponDefID].name)
        end

        -- Only interrogations break on incoming damage. Raiders still need
        -- weapon dispatch below, particularly when attacked in close combat.
        if not (GG.RaidersActive and GG.RaidersActive[unitID]) and isInterrogatingAttacker(unitID)
            and not (GG.InterrogationTable[attackerID] and GG.InterrogationTable[attackerID][unitID]) then
            RaidExternalAbort[unitID] = true
            return damage
        end

        if UnitDamageFuncT[weaponDefID] then
            resultDamage = UnitDamageFuncT[weaponDefID](unitID, unitDefID,
                                                        unitTeam, damage,
                                                        paralyzer, weaponDefID,
                                                        attackerID,
                                                        attackerDefID,
                                                        attackerTeam,
                                                        projectileID)
            if resultDamage then return resultDamage end
        end
        
    


        if FireWeapons[weaponDefID] then
            setUnitOnFire(unitID)
        end
    end

    -- ===========Projectile Persistence Functions ====================================================
    local ProjectileCreatedFunc={}

    function startInternalBehaviourOfState(unitID, name, ...)
    local arg = arg;
    if (not arg) then
        arg = {...};
        arg.n = #arg
    end

    env = Spring.UnitScript.GetScriptEnv(unitID)
    if env and env.setOverrideAnimationState then
        Spring.UnitScript.CallAsUnit(unitID, 
                                     env[name],
                                     arg[1] or nil,
                                     arg[2] or nil,
                                     arg[3] or nil,
                                     arg[4] or nil
                                     )
    end
    end    

    function updateInterrogatedStatus(unitID, boolInterrogatedExternally)
        env = Spring.UnitScript.GetScriptEnv(unitID)
        if env and env.setBoolInterrogatedExternally then
            Spring.UnitScript.CallAsUnit(unitID,  env.setBoolInterrogatedExternally, boolInterrogatedExternally)
        end
    end


    -- One FIFO shared by shooting-triggered gulls and ravens. Keep it across
    -- gadget reloads; naturally expired swarms release their slots immediately.
    local MAX_SHOT_BIRD_SWARMS = 10
    GG.ShotBirdSwarms = GG.ShotBirdSwarms or {}
    local shotBirdSwarms = GG.ShotBirdSwarms

    function gadget:UnitDestroyed(unitID, unitDefID)
        if GG.StrikeAftermath then GG.StrikeAftermath.Destroyed(unitID) end
        if GG.WarheadDefusal then GG.WarheadDefusal.Remove(unitID) end
        RaidExternalAbort[unitID] = nil
        filterUnitDamageEvents[unitID] = nil
        local arena = GG.CloseCombatInvolved[unitID]
        if arena and fightersByArena[arena] then fightersByArena[arena][unitID] = nil end
        GG.CloseCombatInvolved[unitID] = nil
        local fighters = fightersByArena[unitID]
        if fighters then
            fightersByArena[unitID] = nil
            for fighter in pairs(fighters) do
                if GG.CloseCombatInvolved[fighter] == unitID then
                    GG.CloseCombatInvolved[fighter] = nil
                end
            end
        end
        -- The civilian host can survive its occupant. Look up only the dying
        -- ID so an ownership replacement already attached to it stays intact.
        if unitDefID and houseOccupantDefs[unitDefID] then
            local houseID = getInternalModulesHouse(unitID)
            if houseID then GG.houseHasSafeHouseTable[houseID] = nil end
        end
        raidExposure.End(unitID)
        for i = #shotBirdSwarms, 1, -1 do
            if shotBirdSwarms[i] == unitID then tableRemove(shotBirdSwarms, i) end
        end
    end

    local function registerShotBirdSwarm(swarm)
        for i = #shotBirdSwarms, 1, -1 do
            local id = shotBirdSwarms[i]
            if id == swarm or not spValidUnitID(id) or spGetUnitIsDead(id) then
                tableRemove(shotBirdSwarms, i)
            end
        end
        shotBirdSwarms[#shotBirdSwarms + 1] = swarm
        while #shotBirdSwarms > MAX_SHOT_BIRD_SWARMS do
            local oldest = tableRemove(shotBirdSwarms, 1)
            spDestroyUnit(oldest, false, true)
        end
    end

    function gadget:ProjectileCreated(proID, proOwnerID, projWeaponDefID)

        if ProjectileCreatedFunc[projWeaponDefID] then 
            ProjectileCreatedFunc[projWeaponDefID](proID, proOwnerID, projWeaponDefID) 
        end


        if panicWeapons[projWeaponDefID] then
            foreach(getAllNearUnit(proOwnerID,
                                   panicWeapons[projWeaponDefID].range,
                                   GaiaTeamID),
                    function(id)
                        if  civilianWalkingTypeTable[spGetUnitDefID(id)] and
                            GG.GlobalGameState == "normal" and
                            not GG.DisguiseCivilianFor[id] and                       
                            not GG.AerosolAffectedCivilians[id] then
                                startInternalBehaviourOfState(id,"startFleeing", proOwnerID)
                            return id
                        end
            end)
        end
        if loudLongRangeWeaponTypes[projWeaponDefID] and GG.GlobalGameState == "normal" then
            local x,y,z = spGetProjectilePosition(proID)
            if not x then return end
            local frame = spGetGameFrame()
            local nearest, best
            for _, house in ipairs(spGetUnitsInCylinder(x,z,1024,GaiaTeamID) or {}) do
                if houseTypeTable[spGetUnitDefID(house)] and
                    frame >= (civilianBuildingBirdTimer[house] or 0) then
                    local hx,hy,hz = spGetUnitPosition(house)
                    local d = (hx-x)^2 + (hz-z)^2
                    if not best or d < best or (d == best and house < nearest) then
                        nearest, best = house, d
                    end
                end
            end
            if nearest then
                local hx,hy,hz = spGetUnitPosition(nearest)
                local low, high = getExtremasInArea(hx-768,hz-768,hx+768,hz+768,512)
                local birdType = low.value <= 1 and high.value < 50 and "gullswarm" or "ravenswarm"
                local height = spGetUnitHeight(nearest) or 200
                local swarm = spCreateUnit(birdType,hx,hy+height,hz,0,GaiaTeamID)
                if swarm then
                    registerShotBirdSwarm(swarm)
                    civilianBuildingBirdTimer[nearest] = frame + coolDownTimerCrowsInFrame
                    genericCallUnitFunctionPassArgs(swarm, "setShotNearby",
                        {x=x,y=y,z=z, height=hy+height})
                end
            end
        end
    end
    coolDownTimerCrowsInFrame = 8*60*30
    civilianBuildingBirdTimer = {}


    local projectileDestroyedFunctions = {}

    function gadget:ProjectileDestroyed(proID)
        aftermath.RemoveProjectile(proID)
        defid = spGetProjectileDefID(proID)
        if projectileDestroyedFunctions[defID] then
            return projectileDestroyedFunctions[defID](proID, defID,
                                                       spGetProjectileTeamID(
                                                           proID))
        end
    end

    local GROUND = string.byte("g")
    local UNIT = string.byte("u")
    local FEATURE = string.byte("f")
    local PROJECTILE = string.byte("p")

    function getProjectileTargetXYZ(proID)
        targetTypeInt, target = spGetProjectileTarget(proID)

        if targetTypeInt == GROUND then
         --   echo("ProjectileTarget:", target[1], target[2], target[3])
            return target[1], target[2], target[3], targetTypeInt, target
        end
        if targetTypeInt == UNIT then
            ux, uy, uz = spGetUnitPosition(target)
            return ux, uy, uz, targetTypeInt, target
        end
        if targetTypeInt == FEATURE then
            fx, fy, fz = spGetFeaturePosition(target)
            return fx, fy, fz, targetTypeInt, target
        end
        if targetTypeInt == PROJECTILE then
            px, py, pz = spGetProjectilePosition(target)
            return px, py, pz, targetTypeInt, target
        end
    end

    -- Keep callbacks registered; gate only the bird effect by game state.
    for weaponID in pairs(loudLongRangeWeaponTypes) do
        Script.SetWatchWeapon(weaponID, true)
    end

end

