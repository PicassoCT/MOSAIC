function gadget:GetInfo()
    return {
        name = "CruiseMissile Management",
        desc = "SetProjectileTarget etc",
        author = "PicassoCT", --and the mangificent knorke before that
        date = "Mar 2020",
        license = "later horses dont be mean.",
        layer = 0,
        enabled = true --      loaded by default?
    }
end

if (not gadgetHandler:IsSyncedCode()) then return end

VFS.Include("scripts/lib_OS.lua")
VFS.Include("scripts/lib_UnitScript.lua")
--VFS.Include("scripts/lib_Animation.lua")
--VFS.Include("scripts/lib_Build.lua")
VFS.Include("scripts/lib_mosaic.lua")

local GameConfig = getGameConfig()
local cruiseMissileWeapons = {}
local CruiseMissileTransportWDefID = WeaponDefNames["cm_transport"].id
local CruiseMissileAirTransportWDefID = WeaponDefNames["cm_airtransport"].id
local CruiseMissileAirstrikeWDefID = WeaponDefNames["cm_airstrike"].id
local CruiseMissileAntiArmorWDefID = WeaponDefNames["cm_antiarmor"].id

 cruiseMissileWeapons[CruiseMissileTransportWDefID] = true
 cruiseMissileWeapons[CruiseMissileAirstrikeWDefID] = true
 cruiseMissileWeapons[CruiseMissileAntiArmorWDefID] = true
 cruiseMissileWeapons[CruiseMissileAirTransportWDefID] = true
 

local TruckTypeTable = getTruckTypeTable(UnitDefs)
-- Cache engine entry points used by guidance and payload callbacks.
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitDefID = Spring.GetUnitDefID
local spGetFeaturePosition = Spring.GetFeaturePosition
local spGetGameFrame = Spring.GetGameFrame
local spGetProjectilePosition = Spring.GetProjectilePosition
local spSetProjectileTarget = Spring.SetProjectileTarget
local spGetGroundHeight = Spring.GetGroundHeight
local spGetProjectileOwnerID = Spring.GetProjectileOwnerID
local spCreateUnit = Spring.CreateUnit
local spGetUnitTeam = Spring.GetUnitTeam
local spSetUnitMoveGoal = Spring.SetUnitMoveGoal
local spGetProjectileTeamID = Spring.GetProjectileTeamID
local spGetUnitIsCloaked = Spring.GetUnitIsCloaked
local spSpawnProjectile = Spring.SpawnProjectile
local spSetProjectileAlwaysVisible = Spring.SetProjectileAlwaysVisible
local spGetProjectileDefID = Spring.GetProjectileDefID
local spGetSmoothMeshHeight = Spring.GetSmoothMeshHeight
local spGetProjectileTarget = Spring.GetProjectileTarget
local spMoveCtrlEnable = Spring.MoveCtrl.Enable
local spMoveCtrlSetPosition = Spring.MoveCtrl.SetPosition
local spMoveCtrlDisable = Spring.MoveCtrl.Disable
local mathRandom = math.random
local mathMin = math.min
local mathMax = math.max
local mathCeil = math.ceil

local UNIT_TARGETTYPE = string.byte('u')
local GROUND_TARGETTYPE = string.byte('g')
local FEATURE_TARGETTYPE = string.byte('f')
local PROJECTILE_TARGETTYPE = string.byte('p')

onImpact = {
    [CruiseMissileAirstrikeWDefID] = function(projID, tx, ty, tz)
        spSetProjectileTarget(projID, tx, spGetGroundHeight(tx, tz), tz)
    end,

    [CruiseMissileTransportWDefID] = function(projID, tx, ty, tz)     
        px, py, pz = spGetProjectilePosition(projID)
        projectileParent = spGetProjectileOwnerID (projID)
        if projectileParent and  GG.CruiseMissileTransport and  GG.CruiseMissileTransport[projectileParent]  then
                stat = GG.CruiseMissileTransport[projectileParent]
                stat.pos.x = px
                stat.pos.y = py 
                stat.pos.z = pz

            transportID = reconstituteUnitFromTable(stat)
 
            if  transportID and doesUnitExistAlive(transportID) then  
                spMoveCtrlEnable(transportID)
                spMoveCtrlSetPosition(transportID, px, py + 100, pz)
                spMoveCtrlDisable(transportID)
                giveParachutToUnit(transportID, px, py + 50, pz, true)
                GG.CruiseMissileTransport[projectileParent] = nil
             else
                echo("game_cruisemissiles: Error to reconstituteUnitFromTable")
            end           
        else
            if projectileParent then
                spCreateUnit("air_parachut_dropdrone",px,py+50,pz, 0, spGetUnitTeam(projectileParent))
                spCreateUnit("air_parachut_dropdrone",px,py+50,pz, 0, spGetUnitTeam(projectileParent))
            end
        end
        spSetProjectileTarget(projID, tx, spGetGroundHeight(tx, tz)+ 2000, tz)
        delayedKillProjectile(projID, 1000)    
    end,

    [CruiseMissileAntiArmorWDefID] = function(projID, tx, ty, tz)
        spSetProjectileTarget(projID, tx, spGetGroundHeight(tx, tz),  tz)
    end,
}

onLastPointBeforeImpactSetTargetTo = {
	[CruiseMissileAirTransportWDefID] = function(projID, redirectList) 
		projectileParent = spGetProjectileOwnerID (projID)
		px, py, pz = spGetProjectilePosition(projID)
		id= spCreateUnit("air_plane_rocket",px,py,pz, 0, spGetUnitTeam(projectileParent))
		spSetUnitMoveGoal(id, px + 5, py + 50, pz +5)
		delayedKillProjectile(projID, 100)    
	end,
    [CruiseMissileAirstrikeWDefID] = function(projID, redirectList) 
        spSetProjectileTarget(projID, redirectList.orgX, spGetGroundHeight(redirectList.orgX, redirectList.orgZ) , redirectList.orgZ)
    end,
    [CruiseMissileTransportWDefID] = function(projID, redirectList)
        tx,ty,tz =  getProjectileTargetXYZ(projID)
        spSetProjectileTarget(projID, tx, spGetGroundHeight(tx, tz) + 900, tz)
 
    end,
    [CruiseMissileAntiArmorWDefID] = function(projID, redirectList) 
             tx,ty,tz =  getProjectileTargetXYZ(projID)
             px, py, pz = spGetProjectilePosition(projID)
                    teamID = spGetProjectileTeamID(projID)
                    projectileTeamID = spGetProjectileTeamID(projID)
                    collateralTable = {}
                    allHardTargetsInRange = foreach(
                                            getAllInCircle(tx,tz, GameConfig.military.cruiseMissiles.antiArmorDropletRange),
                                            function(id)
                                                teamID = spGetUnitTeam(id)
                                                if teamID == projectileTeamID then return end
                                                if teamID == gaiaTeamID and GG.GlobalGameState == GameConfig.game.states.normal then
                                                      collateralTable[#collateralTable + 1] = id
                                                      return 
                                                end

                                                defID = spGetUnitDefID(id)
                                               
                                                if UnitDefs[defID].speed > 0 and UnitDefs[defID].weapons and #UnitDefs[defID].weapons > 0 then
                                                    return id
                                                end
                                            end,
                                            function (id)
                                                if not spGetUnitIsCloaked(id) then return id end
                                            end
                                            )

                    v = {x = 0, y = 10, z = 0}
                    targetUnit = nil
                    px,py,pz = tx,ty,tz
                    for i = 1, 4 do
                        if #allHardTargetsInRange > 1 then
                            targetUnit = allHardTargetsInRange[((i-1) % #allHardTargetsInRange)+  1]
                        elseif #allHardTargetsInRange == 1 then
                            targetUnit = allHardTargetsInRange[1]
                        else
                            if #collateralTable > 0 then
                                 if #collateralTable > 1 then
                                    targetUnit = collateralTable[((i-1) % #collateralTable)+  1]
                                elseif #collateralTable > 0 then
                                    targetUnit = collateralTable[1]
                                end
                            else
                                px, py, pz = tx + mathRandom(50,512) * randSign(), 0, tz + mathRandom(50,512) * randSign()
                            end
                        end

                        javelinProjID = spSpawnProjectile(WeaponDefNames["javelinrocket"].id, {
                            pos = {
                                px + mathRandom(-2, 2),
                                py + mathRandom(0, 5),
                                pz + mathRandom(-2, 2)
                                },
                            ["end"] = {tx, ty, tz},
                            spread = {10, 10, 10},
                            speed = { v.x, v.y, v.z },
                            tracks = true,
                            -- owner = pOwner,
                            team = teamID,
                            ttl = 30 * 90,
                            error = {0, 5, 0},
                            maxRange = 1256,
                            trajectoryHeight = 50,
                            gravity = Game.gravity,
                            startAlpha = 1,
                            endAlpha = 1,
                            model = "air_copter_antiarmor_projectile.s3o"
                        })        
                        spSetProjectileAlwaysVisible(javelinProjID, true)
                        if targetUnit then
                            spSetProjectileTarget(javelinProjID, targetUnit, UNIT_TARGETTYPE)
                        else
                            spSetProjectileTarget(javelinProjID, px,py,pz)
                        end
                    end
            end,    
}

function getWeapondefByName(name) return WeaponDefs[WeaponDefNames[name].id] end

local SSied_Def = getWeapondefByName("ssied")
local CM_Def = getWeapondefByName("cm_airstrike")

assert(CM_Def)
assert(CM_Def.range)
assert(CM_Def.projectilespeed)


function gadget:Initialize()
   -- Spring.Echo(GetInfo().name .. " Initialization started")
    for id, boolActive in pairs(cruiseMissileWeapons) do
        Script.SetWatchWeapon(id, true)
    end
    --Spring.Echo(GetInfo().name .. " Initialization ended")
end

cruiseMissileFunction = function(evtID, frame, persPack, startFrame)
    projID = persPack.projID
    px, py, pz = spGetProjectilePosition(projID)

    if not px then
        -- echo("Projectile died")
        return nil, persPack
    end

    -- check if close to next target
    nextTarget = persPack.redirectList[persPack.redirectIndex]
    dist = distance(px, py, pz, nextTarget.targetX, nextTarget.targetY,
                    nextTarget.targetZ)

    -- if close to target
    if dist < 50 then
        -- if lasttarget
        if persPack.redirectIndex == #persPack.redirectList then
            -- if pre last target
            persPack.on_Impact(projID, nextTarget.targetX, nextTarget.targetY,
                               nextTarget.targetZ)
            -- echo("Projectile ready to die")
            return nil, persPack
        elseif persPack.redirectIndex + 1 == #persPack.redirectList then
            persPack.on_LastPointBeforeImpactSetTargetTo(projID,persPack.redirectList)
        end

        persPack.redirectIndex = mathMin(#persPack.redirectList,
                                          persPack.redirectIndex + 1)
        -- echo("Setting next target:" .. frame .. " to target " .. persPack.redirectIndex)
        nextTarget = persPack.redirectList[persPack.redirectIndex]
        dist = distance(px, py, pz, nextTarget.targetX, nextTarget.targetY,
                        nextTarget.targetZ)
    end

    FramesToTarget = mathMax(2, mathCeil(dist / CM_Def.projectilespeed) - 2)
    setTargetTable(projID, persPack.redirectList[persPack.redirectIndex])
    -- echo("game_cruiseMissiles:" .. (FramesToTarget / 30) .. " seconds till waypoint " .. persPack.redirectIndex)
    return frame + FramesToTarget, persPack
end

redirectedProjectiles = {}
function gadget:ProjectileCreated(proID, proOwnerID, proWeaponDefID)
    if (cruiseMissileWeapons[proWeaponDefID] or
        cruiseMissileWeapons[spGetProjectileDefID(proID)]) then
        -- echo("Cruise Missile registered")
        redirectedProjectiles[proID] = proWeaponDefID

        local tx, ty, tz = getProjectileTargetXYZ(proID)
        local x, y, z = spGetUnitPosition(proOwnerID)
        local resolution = 10
        local preCog = 1
        redirectList = {orgX=tx, orgY=ty, orgZ= tz}

        for i = 1, resolution - 1, 1 do
            rx, rz = mix(tx, x, i / resolution), mix(tz, z, i / resolution)
            interpolate_Y = 0
            for add = 0, preCog, 1 do
                it = mathMax(1, mathMin(resolution, i + add))
                ix, iz = mix(tx, x, it / resolution),
                         mix(tz, z, it / resolution)
                interpolate_Y = mathMax(spGetSmoothMeshHeight(ix, iz),
                                         interpolate_Y)
            end
            if #redirectList == 0 then
                 redirectList[#redirectList + 1] =
                                {
                                    targetX = rx,
                                    targetY = spGetGroundHeight(x,z) +
                                        GameConfig.military.cruiseMissiles.heightOverGround +
                                        100,
                                    targetZ = rz,
                                    targetType = GROUND_TARGETTYPE
                                }
            else
                redirectList[#redirectList + 1] =
                    {
                        targetX = rx,
                        targetY = interpolate_Y +
                            GameConfig.military.cruiseMissiles.heightOverGround,
                        targetZ = rz,
                        targetType = GROUND_TARGETTYPE
                    }
            end
        end

        redirectList[#redirectList + 1] =
                    {
                        targetX = tx,
                        targetY = ty,
                        targetZ = tz,
                        targetType = GROUND_TARGETTYPE
                    }

        GG.EventStream:CreateEvent(cruiseMissileFunction, {
            -- persistance Pack
            redirectIndex = 1,
            redirectList = redirectList,
            projID = proID,
            weaponDefID = proWeaponDefID,
            on_Impact = onImpact[proWeaponDefID],
            on_LastPointBeforeImpactSetTargetTo = onLastPointBeforeImpactSetTargetTo[proWeaponDefID]
        }, spGetGameFrame() + 1)

        return true
    end
end

function getProjectileTargetXYZ(proID)
    local targetTypeInt, target = spGetProjectileTarget(proID)
    if targetTypeInt == GROUND_TARGETTYPE then
        return target[1], target[2], target[3]
    end
    if targetTypeInt == UNIT_TARGETTYPE then
        return spGetUnitPosition(target)
    end
    if targetTypeInt == FEATURE_TARGETTYPE then
        return spGetFeaturePosition(target)
    end
    if targetTypeInt == PROJECTILE_TARGETTYPE then
        return spGetProjectilePosition(target)
    end
end


function setTargetTable(proID, targetTable)
    if targetTable.targetType == GROUND_TARGETTYPE then
        spSetProjectileTarget(proID, targetTable.targetX,
                                   targetTable.targetY, targetTable.targetZ)
    else
        spSetProjectileTarget(proID, targetTable.targetID,
                                   targetTable.targetType)
    end
end
