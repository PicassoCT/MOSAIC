function gadget:GetInfo()
    return {
        name = "on Fire",
        desc = "Apply temporary burn damage and civilian panic",
        author = "zwzsg",
        date = "3rd of May 2010",
        license = "Free",
        layer = 0,
        version = 1,
        enabled = true,
        hidden = true
    }
end


if (gadgetHandler:IsSyncedCode()) then
    local spSpawnCEG = Spring.SpawnCEG
    local spGetPosition = Spring.GetUnitPosition
    local spIsUnitDead = Spring.GetUnitIsDead
    local spAddUnitDamage = Spring.AddUnitDamage
    local spGetGroundNormal =Spring.GetGroundNormal

    VFS.Include("scripts/lib_UnitScript.lua", nil, VFSMODE)
    VFS.Include("scripts/lib_mosaic.lua", nil, VFSMODE)
    local tickFrames = 7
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

    local function removeBurn(id)
        local record = GG.OnFire and GG.OnFire[id]
        if not record then return end
        GG.OnFire[id] = nil
        -- The order list can be in use by GameFrame when damage causes death.
        record.id = nil
    end

    function gadget:UnitDestroyed(id)
        removeBurn(id)
    end

    local function updateBurn(burn, frame)
        local id = burn.id
        if not id then return end
        if spIsUnitDead(id) ~= false then
            removeBurn(id)
            return
        end
        if burn.heat < 0 then
            removeBurn(id)
            if burn.panic then
                spSetUnitNoSelect(id, false)
                setCivilianUnitInternalStateMode(id, STATE_ENDED, "fire")
            end
            return
        end

        burn.heat = burn.heat - tickFrames
        if burn.panic == nil then burn.panic = isPanicAble[spGetUnitDefID(id)] ~= nil end
        local x, y, z = spGetPosition(id)
        if not x then return end
        if burn.panic then
            spSetUnitNoSelect(id, true)
            spSetUnitMoveGoal(id, x + mathRandom(-20, 20), y, z + mathRandom(-20, 20))
        end
        local height = mathRandom(3, 9)
        local offsetX, offsetZ = mathRandom(0, 4), mathRandom(0, 4)
        local signX, signZ = mathRandom(-1, 1), mathRandom(-1, 1)
        local dx, dy, dz = spGetGroundNormal(x + offsetX * signX, z + offsetZ * signZ, true)
        spSpawnCEG("flames", x + offsetX * signX, y + height, z + offsetZ * signZ, dx, dy, dz, 50, 0)
        if frame % 3 == 0 then
            spSpawnCEG("vortflames", x + offsetX * signX, y + height, z + offsetZ * signZ, 0, 1, 0, 50, 0)
        end
        spAddUnitDamage(id, fireDamagePerFrame)
    end

    function gadget:GameFrame(frame)
        if frame % tickFrames ~= 0 then return end
        local order = GG.BurningOrder
        if not order or #order == 0 then return end
        local count, kept = #order, 0
        for i = 1, count do
            local burn = order[i]
            updateBurn(burn, frame)
            if burn.id then
                kept = kept + 1
                order[kept] = burn
            end
        end
        -- Damage callbacks can ignite new units. Keep them for the next tick.
        for i = count + 1, #order do
            kept = kept + 1
            order[kept] = order[i]
        end
        for i = kept + 1, #order do order[i] = nil end
    end
end
