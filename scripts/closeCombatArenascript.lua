include "createCorpse.lua"
include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"
--include "lib_Build.lua"

-- The shared header maps Y/Z for authored Z-up actors. This S3O arena
-- uses engine-native Y-up coordinates, including its transport matrices.
local x_axis, y_axis, z_axis = 1, 2, 3
local MeleeExchanges = include("animations_melee_exchanges.lua")
local Environment = include('lib_melee_environment.lua')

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
local vehicleTypes = getTruckTypeTable(UnitDefs)
local environment
local environmentRunning=false
local spGetGameFrame=Spring.GetGameFrame
local spSetUnitRulesParam=Spring.SetUnitRulesParam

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
end

function randomMove()
    while not environmentRunning do Sleep(100) end
    local nextGoal=0
    while environmentRunning do
        local frame=spGetGameFrame()
        if frame>=nextGoal then environment:Seek(frame);nextGoal=frame+120 end
        environment:Step(frame)
        Sleep(33)
    end
end

function script.Killed(recentDamage, _)
    environmentRunning=false
    if environment then environment:Stop() end
 -- echo("Close Combat Arena ended")
    -- createCorpseCUnitGeneric(recentDamage)
    return 1
end


center = piece"center"

local function environmentalImpact(contact,attacker,epoch,tempo,separation)
    if not environment:Valid(contact) then environment:Release();return false end
    environment:Hold(contact)
    StopSpin(arena,y_axis,0)
    for axis=1,3 do Turn(center,axis,0,4) end
    local front,_,right=Spring.GetUnitVectors(unitID)
    local defender=attacker==fighterOne and fighterTwo or fighterOne
    -- fighterOne is carried by attach2; fighterTwo by attach1.
    local sign=defender==fighterOne and 1 or -1
    local dx,dz=-contact.nx*sign,-contact.nz*sign
    local lx,lz=-right[1]*dx-right[3]*dz,front[1]*dx+front[3]*dz
    Turn(arena,y_axis,math.atan2(-lz,lx),6)
    local function place(move,rot,attach,side)
        local offset={0,0,0}
        for _,p in ipairs({move,rot,attach})do
            local info=Spring.GetUnitPieceInfo(unitID,p)
            for axis=1,3 do offset[axis]=offset[axis]+info.offset[axis] end
        end
        Move(move,x_axis,side*separation*.38-offset[1],60)
        Move(move,y_axis,-offset[2],60)
        Move(move,z_axis,-offset[3],60)
        Turn(rot,x_axis,0,4);Turn(rot,y_axis,math.rad(-side*90),6);Turn(rot,z_axis,0,4)
    end
    place(move1,turn1,attach1,-1);place(move2,turn2,attach2,1)
    local style=contact.kind=='car' and 23 or 22
    local started=spGetGameFrame()
    spSetUnitRulesParam(unitID,'melee_start_frame',started)
    spSetUnitRulesParam(unitID,'melee_style',style)
    spSetUnitRulesParam(unitID,'melee_attacker',attacker)
    spSetUnitRulesParam(unitID,'melee_speed',tempo)
    spSetUnitRulesParam(unitID,'melee_exchange',epoch)
    spSetUnitRulesParam(unitID,'melee_environment_target',contact.id,{public=true})
    spSetUnitRulesParam(unitID,'melee_environment_kind',contact.kind,{public=true})
    local impact=false
    while spGetGameFrame()-started<math.ceil(54/tempo) do
        if not currentFighter(attacker) or not currentFighter(defender) or not environment:Valid(contact) then break end
        if not impact and spGetGameFrame()-started>=math.ceil(18/tempo) then
            impact=true
            spSetUnitRulesParam(unitID,'melee_environment_impact',spGetGameFrame(),{public=true})
            spawnCegAtPieceGround(unitID,defender==fighterOne and move2 or move1,'melee_footstep',0)
        end
        Sleep(33)
    end
    environment:Release()
    spSetUnitRulesParam(unitID,'melee_environment_target',-1,{public=true})
    return true
end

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
            local contact=environment and environment:Contact()
            if contact then
                local attacker=initivativeSign == -1 and fighterOne or fighterTwo
                exchange=exchange+1
                environmentalImpact(contact,attacker,exchange,MeleeExchanges.tempo(attacker),separation)
            end
            -- Both participants observe the same beat/role; shared synced RNG
            -- gives varied but replayable exchanges, with no immediate repeat.
            local attacker = initivativeSign == -1 and fighterOne or fighterTwo
            local style = MeleeExchanges.chooseStyle(attacker, previousStyle)
            local tempo = MeleeExchanges.tempo(attacker)
            local beatStarted = spGetGameFrame()
            previousStyle = style
            exchange = exchange + 1
            spSetUnitRulesParam(unitID, "melee_style", style)
            spSetUnitRulesParam(unitID, "melee_speed", tempo)
            spSetUnitRulesParam(unitID, "melee_attacker", initivativeSign == -1 and fighterOne or fighterTwo)
            spSetUnitRulesParam(unitID, "melee_exchange", exchange)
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
           local remaining = MeleeExchanges.duration(style)/tempo - (spGetGameFrame()-beatStarted)*1000/30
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
        environment=Environment.new(Spring,GG,UnitDefs,unitID,vehicleTypes,{Game.mapSizeX,Game.mapSizeZ})
        environment:Start(fighterOne,fighterTwo,{[fighterOne]=attach2,[fighterTwo]=attach1})
        environmentRunning=true
        environment:Step(spGetGameFrame())
        StartThread(randomMove)
        StartThread(fightAnimation)
        repeat
            sapHealth(fighterOne, amount)
            sapHealth(fighterTwo, amount)
            Sleep(500)
        until not currentFighter(fighterOne) or not currentFighter(fighterTwo)
    end
    environmentRunning=false
    if environment then environment:Stop() end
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
