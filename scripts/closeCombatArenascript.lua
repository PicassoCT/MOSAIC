include "createCorpse.lua"
include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"
--include "lib_Build.lua"

-- The shared header maps Y/Z for authored Z-up actors. This S3O arena
-- uses engine-native Y-up coordinates, including its transport matrices.
local x_axis, y_axis, z_axis = 1, 2, 3
local MeleeExchanges = include("animations_melee_exchanges.lua")

local TablesOfPiecesGroups = {}
TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
local move1 = TablesOfPiecesGroups["move"][1]
local turn1 = TablesOfPiecesGroups["rot"][1]
local move2 = TablesOfPiecesGroups["move"][2]
local turn2 = TablesOfPiecesGroups["rot"][2]
local arena = piece "arena"
boolStartFight = false
local fighterOne 
local fighterTwo 
local GameConfig = getGameConfig()
local houseTypeTable = getCultureUnitModelTypes(GameConfig.game.culture, "house", UnitDefs)

attach1 = piece"attach1"
attach2 = piece"attach2"

local manualPickup = false
local function currentFighter(id)
    if not id or not doesUnitExistAlive(id) then return false end
    if manualPickup then return Spring.GetUnitTransporter(id) == unitID end
    return GG.CloseCombatInvolved[id] == unitID
end

function script.HitByWeapon(x, z, weaponDefID, damage)
    attackerID = Spring.GetUnitLastAttacker(unitID)
    if attackerID then
        teamID = Spring.GetUnitTeam(attackerID)
        if currentFighter(fighterOne) and teamID == Spring.GetUnitTeam(fighterOne) then
            sapHealth(fighterTwo, damage)
            return 0
        end

        if currentFighter(fighterTwo) and teamID == Spring.GetUnitTeam(fighterTwo) then
            sapHealth(fighterOne, damage)
            return 0
        end
    end

    myHp = Spring.GetUnitHealth(unitID)
    sapHealth(fighterTwo, damage / 2)
    sapHealth(fighterOne, damage / 2)
    return 0
end

function script.Create()
    --echo("CloseCombatArena Created")
    hideAll(unitID)
    Spring.SetUnitAlwaysVisible(unitID, true)
    Spring.SetUnitBlocking(unitID, false)
    
    --Spring.MoveCtrl.Enable(unitID, true)
    StartThread(combatHealthOS)
    StartThread(randomMove)
end

function randomMove()
    while true do
        x,y,z =Spring.GetUnitPosition(unitID)
        x,z = x + math.random(0,GameConfig.city.buildings.sizeX*2)*randSign(), z+ math.random(0,GameConfig.city.buildings.sizeX*2)*randSign()

        houses = foreach(
                    getAllInCircle(x,z, GameConfig.city.buildings.sizeX),
                    function(id)
                        if houseTypeTable[Spring.GetUnitDefID(id)] then return id end
                    end
                    )

        if #houses == 0 then
            Command(unitID, "go", {x,y,z}, {})
        end
        Sleep(4000)
    end
end

function script.Killed(recentDamage, _)
 -- echo("Close Combat Arena ended")
    -- createCorpseCUnitGeneric(recentDamage)
    return 1
end


center = piece"center"

function fightAnimation()
    local intensity = 0
    local time = 0
    local exchange = 0
    local previousStyle
    speed = 2
    scale = 0.1
    -- The arena is an S3O with Y-up offsets, unlike the actors' baked Z-up rigs.
    -- Turning it about Z rolls both attached bodies onto their sides.
    local heightA = Spring.GetUnitHeight(fighterOne) or 28
    local heightB = Spring.GetUnitHeight(fighterTwo) or 28
    local separation = math.max(12, math.min(28, (heightA + heightB) * 0.24))
    local reach = separation * 0.12
    local stride = separation * 0.22
    local function offset(chain, axis)
        local value = 0
        for _,id in ipairs(chain) do value = value + Spring.GetUnitPieceInfo(unitID, id).offset[axis] end
        return value
    end
    local stance1 = -separation/2 - offset({move1, turn1}, 1)
    local stance2 = separation/2 - offset({move2, turn2}, 1)
    Move(move1, y_axis, -offset({move1, turn1, attach1}, 2), 0)
    Move(move2, y_axis, -offset({move2, turn2, attach2}, 2), 0)
    Move(move1, x_axis, stance1, 0)
    Move(move2, x_axis, stance2, 0)
    Turn(turn1, y_axis, math.rad(90), 0)
    Turn(turn2, y_axis, math.rad(-90), 0)
    Move(move1, z_axis, -5, 0)
    Move(move2, z_axis, -5, 0)
    twoZeroOffset = -400
    while true do 
        StartThread(PlaySoundByUnitDefID, unitDefID, "sounds/cqb/cqb"..math.random(1,4)..".ogg", 1.0, 22000, 1)
        initiative = math.random(1, 2)
        initivativeSign = -1
        StopSpin(arena, y_axis, 0.1)
        for k = 0, initiative do
            initivativeSign = initivativeSign * -1
        end
        attackPulses = math.random(1, 5)

        intensityMultiplicator =
            math.max(1, 1 + math.abs(math.cos(intensity * math.pi / 4)) + (math.sin(time / 60000) * 0.5))
        restInterval = math.random(160, 340) + ((intensity % 5) == 4 and 180 or 0)
        for i = 1, attackPulses do
            -- Both participants observe the same beat/role; shared synced RNG
            -- gives varied but replayable exchanges, with no immediate repeat.
            local attacker = initivativeSign == -1 and fighterOne or fighterTwo
            local style = MeleeExchanges.chooseStyle(attacker, previousStyle)
            local tempo = MeleeExchanges.tempo(attacker)
            local beatStarted = Spring.GetGameFrame()
            previousStyle = style
            exchange = exchange + 1
            Spring.SetUnitRulesParam(unitID, "melee_style", style)
            Spring.SetUnitRulesParam(unitID, "melee_speed", tempo)
            Spring.SetUnitRulesParam(unitID, "melee_attacker", initivativeSign == -1 and fighterOne or fighterTwo)
            Spring.SetUnitRulesParam(unitID, "melee_exchange", exchange)
            Spin(arena, y_axis, math.rad(4.2 * randSign()), 0.2)
            if initivativeSign == -1 then
                Move(move2, 
                    x_axis, 
                    stance2 + initivativeSign * i * stride - reach,
                    400 * intensityMultiplicator * speed * scale)
                Sleep(100)
                if i==1 then  spawnCegAtPieceGround(unitID, move2, "melee_footstep", 0); spawnCegAtPieceGround(unitID, move1, "melee_footstep", 0)  end
                Turn(turn1, x_axis, math.rad(-5) * initivativeSign, 70)
                WMove(
                    move1,
                    x_axis,
                    stance1 + initivativeSign * i * stride,
                    400 * intensityMultiplicator * speed * scale*1.4
                )
                val = math.random(-10, 10)
                Turn(turn2, y_axis, math.rad(-90 + val), 4)
                Turn(turn2, z_axis, math.rad(5) * randSign(), 2)
                Turn(turn1, x_axis, math.rad(0) , 6)
                if i==1 then  spawnCegAtPieceGround(unitID, move2, "melee_footstep", 0); spawnCegAtPieceGround(unitID, move1, "melee_footstep", 0)  end
            else
                Move(move1,
                 x_axis, 
                 stance1 + initivativeSign * i * stride + reach,
                 400 * intensityMultiplicator * speed * scale)
                Sleep(100)
                if i==1 then  spawnCegAtPieceGround(unitID, move2, "melee_footstep", 0); spawnCegAtPieceGround(unitID, move1, "melee_footstep", 0)  end
                Turn(turn2, x_axis, math.rad(5) * initivativeSign, 70)
                WMove(
                    move2,
                    x_axis,
                    stance2 + initivativeSign * i * stride,
                    400 * intensityMultiplicator * speed * scale*1.4
                )
                val = math.random(-10, 10)
                Turn(turn1, y_axis, math.rad(90 + val), 4)
                Turn(turn1, z_axis, math.rad(5)*randSign(), 2)
                Turn(turn2, x_axis, math.rad(0) , 6)
                if i==1 then  spawnCegAtPieceGround(unitID, move2, "melee_footstep", 0); spawnCegAtPieceGround(unitID, move1, "melee_footstep", 0)  end
            end
              if i == 1 then 
                stopSpins(center,0.1)
                reset(center, 3)
             end
            Sleep(restInterval)
            if i==1 then  spawnCegAtPieceGround(unitID, move2, "melee_footstep", 0); spawnCegAtPieceGround(unitID, move1, "melee_footstep", 0)  end
           if math.random(1,10) > 9  then spawnCegAtPiece(unitID, move1, "bloodslay") end
           local remaining = MeleeExchanges.duration(style)/tempo - (Spring.GetGameFrame()-beatStarted)*1000/30
           if remaining>0 then Sleep(remaining) end
        end
        Spin(arena, y_axis, math.rad(42 * randSign()), 4.2)
       
        --circling break& catch breath, reset Flee roll, places Change
        -- Keep balance changes grounded; the arena supplies horizontal circling.
        Turn(center, x_axis, math.rad(math.random(-4,4)), 1.5)
        Turn(center, y_axis, math.rad(math.random(-15,15)), 2)
        Turn(center, z_axis, math.rad(math.random(-4,4)), 1.5)
        if initiative == 1 then
            Move(move1, x_axis, stance1, 1500 * scale)
            WMove(move2, x_axis, stance2, 1500 * scale)
        else
            Move(move2, x_axis, stance2, 1500 * scale)
            WMove(move1, x_axis, stance1, 1500 * scale)
        end
      
        Sleep(100)

        time = time + (2000 / (intensity + 1)) * attackPulses + 500 * attackPulses
        time = time + 100
        intensity = intensity + 1
        spawnCegAtUnit(unitID, "melee_footstep")
    end
end

function sapHealth(id, amount)
    if not currentFighter(id) then return false end
    local hp = Spring.GetUnitHealth(id)
    if not hp then return false end
    Spring.SetUnitHealth(id, hp - amount)
    return hp - amount <= 0
end


function combatHealthOS()
    amount = GameConfig.military.closeCombat.healthLossPerSecond/2
   -- echo("Close Combat Arena created")
    while boolStartFight == false do
        Sleep(100)
    end

    if currentFighter(fighterOne) then Spring.UnitAttach(unitID, fighterOne, attach2) end
    Sleep(1)
    if currentFighter(fighterTwo) then Spring.UnitAttach(unitID, fighterTwo, attach1) end
    Sleep(1)

    if currentFighter(fighterOne) and currentFighter(fighterTwo) then
        StartThread(fightAnimation)
        repeat
            sapHealth(fighterOne, amount)
            sapHealth(fighterTwo, amount)
            Sleep(500)
        until not currentFighter(fighterOne) or not currentFighter(fighterTwo)
    end
    local function releaseFighter(id)
        if not currentFighter(id) then return end
        Spring.UnitDetach(id)
        Spring.SetUnitAlwaysVisible(id, false)
    end
    releaseFighter(fighterOne)
    releaseFighter(fighterTwo)
    --echo("Close Combat Arena ending")
    Sleep(10)
    Spring.DestroyUnit(unitID, true, false)
end




function addCloseCombatants(fighterA, fighterB)
   -- echo("Arena Adding close combant involved")
    if doesUnitExistAlive(fighterA) and  doesUnitExistAlive(fighterB)  then
        fighterOne = fighterA
        fighterTwo = fighterB
        --[[Spring.UnitAttach(unitID, fighterA, attach2)  --]]
        Spring.SetUnitAlwaysVisible(fighterA, true)  

        --[[Spring.UnitAttach(unitID, fighterB, attach1)--]]
        Spring.SetUnitAlwaysVisible(fighterB, true)
        boolStartFight = true
        return
    end
end

function script.TransportPickup(passengerID)
   -- Spring.Echo("TransportPickup Unit "..passengerID)
    if currentFighter(fighterTwo) then
        return false
    end

    if fighterOne == nil then
        manualPickup = true
        fighterOne = passengerID
        Spring.UnitAttach(unitID, fighterOne, attach1)    
        env = Spring.UnitScript.GetScriptEnv(fighterOne)       
        if env and env.isNowInCloseCombat then
            Spring.UnitScript.CallAsUnit(fighterOne, env.isNowInCloseCombat,  unitID)
        end
        return true
    end

    if  fighterTwo == nil then
        fighterTwo = passengerID
        Spring.UnitAttach(unitID, fighterTwo, attach2)
        env = Spring.UnitScript.GetScriptEnv(fighterTwo)       
        if env and env.isNowInCloseCombat then
            Spring.UnitScript.CallAsUnit(fighterTwo, env.isNowInCloseCombat,  unitID)
        end

        boolStartFight = true
        return true
    end
end

function script.TransportDrop(passengerID, x, y, z)
 --   Spring.Echo("TransportDrop Unit "..passengerID)
end
