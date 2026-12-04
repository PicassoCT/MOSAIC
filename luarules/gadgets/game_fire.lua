function gadget:GetInfo()
    return {
        name = "on Fire",
        desc = "Kills the infected ",
        author = "zwzsg",
        date = "3rd of May 2010",
        license = "Free",
        layer = 0,
        version = 1,
        enabled = true,
        hidden = true
    }
end

-- modified the script: only corpses with the customParam "featuredecaytime" will disappear

if (gadgetHandler:IsSyncedCode()) then
    local spSpawnCEG = Spring.SpawnCEG
    local spGetPosition = Spring.GetUnitPosition
    local spIsUnitDead = Spring.GetUnitIsDead
    local spAddUnitDamage = Spring.AddUnitDamage
    local spGetGroundNormal =Spring.GetGroundNormal

    VFS.Include("scripts/lib_UnitScript.lua", nil, VFSMODE)
    VFS.Include("scripts/lib_mosaic.lua", nil, VFSMODE)
    local UnitID = 1
    local Heat = 2
    local disDance = 7
    local STATE_ENDED = "ENDED"
    local GameConfig = getGameConfig()
    local fireDamagePerFrame = GameConfig.military.fire.damagePerFrame
    local isPanicAble = getCultureUnitModelTypes(
                                     GameConfig.game.culture, "civilian",
                                     UnitDefs)

    -- Cache API functions used by callbacks in this scope.
    local mathRandom = math.random
    local spGetUnitDefID = Spring.GetUnitDefID
    local spSetUnitMoveGoal = Spring.SetUnitMoveGoal
    local spSetUnitNoSelect = Spring.SetUnitNoSelect
    local tableGetn = table.getn
    local tableRemove = table.remove

    function gadget:GameFrame(frame)
        if frame % disDance == 0 and GG.OnFire ~= nil and #GG.OnFire > 0 then
            local onFireUpInHere = GG.OnFire
            --- -Spring.Echo("Gfire:Test")
            -- disDance=math.ceil(math.random(60,170))
            for i = 1, tableGetn(onFireUpInHere), 1 do
                --check if not nil
                if onFireUpInHere[i] then
                    if onFireUpInHere[i][UnitID] then
                        if onFireUpInHere[i][Heat] >= 0 then
                            onFireUpInHere[i][Heat] = onFireUpInHere[i][Heat] - disDance

                            if not onFireUpInHere[i].DontPanic then onFireUpInHere[i].DontPanic = (isPanicAble[spGetUnitDefID(onFireUpInHere[i][UnitID])] ~= nil) end
                            if spIsUnitDead(onFireUpInHere[i][UnitID]) == false then

                                x, y, z = spGetPosition(onFireUpInHere[i][UnitID])
                                if onFireUpInHere[i].DontPanic == true then
                                    spSetUnitNoSelect(onFireUpInHere[i][UnitID], true)
                                    spSetUnitMoveGoal(onFireUpInHere[i][UnitID], x + mathRandom(-20, 20), y, z + mathRandom(-20, 20))
                                end
                                additional = mathRandom(3, 9)
                                addx = mathRandom(0, 4)
                                addz = mathRandom(0, 4)
                                xd = mathRandom(-1, 1)
                                zd = mathRandom(-1, 1)

                                dx,dy,dz= spGetGroundNormal(x + addx * xd, z + addz * zd, true)
                                    spSpawnCEG("flames", x + addx * xd, y + additional, z + addz * zd, dx, dy, dz, 50, 0)
                                if frame % 3 == 0 then
                                    spSpawnCEG("vortflames", x + addx * xd, y + additional, z + addz * zd, 0, 1, 0, 50, 0)
                                end
                                spAddUnitDamage(onFireUpInHere[i][UnitID], fireDamagePerFrame)
                            end
                        else
                            spSetUnitNoSelect(onFireUpInHere[i][UnitID], false)
                            setCivilianUnitInternalStateMode(UnitID, STATE_ENDED, "fire")
                            onFireUpInHere[i][UnitID] = nil
                        end
                    end
                end
            end
            GG.OnFire = onFireUpInHere
        end

        if frame % 5000 == 0 and GG.OnFire ~= nil then
            y = tableGetn(GG.OnFire)
            countTen = 0
            for i = 1, y, 1 do
                if GG.OnFire[i] ~= nil and GG.OnFire[i][UnitID] ~= nil and i ~= 1 and y ~= 1 then
                    tableRemove(GG.OnFire, i)
                    i = i - 1
                    y = y - 1
                    countTen = countTen + 1
                end
                if countTen == 10 then break end
            end
        end
    end
end
