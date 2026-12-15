-- Isolated actors reuse authored banks without starting city, cloak or AI jobs.
include 'lib_OS.lua'
include 'lib_Animation.lua'
local Melee = include 'animations_melee_exchanges.lua'
local Idle = include 'lib_civilian_idle_pose.lua'
local Gathering = include 'animations_civilian_gatherings.lua'
local CoverRun = include 'animations_civilian_cover_run.lua'
local CoverCarry = include 'animations_civilian_cover_carry.lua'
local Throw = include 'animations_civilian_throw.lua'
local Inventory = include 'lib_combat_preview_inventory.lua'
local Ground = include 'lib_combat_preview_ground.lua'
local Parametric = include 'animations_melee_parametric.lua'
local GroundStory = include 'animations_melee_ground_story.lua'
local Breath = include 'lib_combat_preview_breath.lua'
local profiles = {
    combat_motion_civilian = {civilian=true, bank='animations_civilian_female.lua'},
    combat_motion_asset = {bank='animation_assasin_male.lua',fightingStyle='asset'},
    combat_motion_propagator = {bank='animation_operativepropagator_male.lua',fightingStyle='survivor',hands=true,
        visible={CoatStanding=true,HeadDeco2=true}},
    combat_motion_investigator = {bank='animation_operativeinvestigator_female.lua',fightingStyle='military',hands=true,
        visible={HeadDeco1=true,jaw=true}},
}
local profile = assert(profiles[UnitDefs[unitDefID].name])
local legacyAssetFight=profile.fightingStyle=='asset' and include('animations_melee_legacy_asset.lua').new(unitID)
local spGetUnitPieceMap = Spring.GetUnitPieceMap
local spGetUnitPieceInfo = Spring.GetUnitPieceInfo
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spValidUnitID = Spring.ValidUnitID
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetGameFrame = Spring.GetGameFrame
local spGetPieceRotation = Spring.UnitScript.GetPieceRotation
local pieces = spGetUnitPieceMap(unitID)
local breath=Breath.new(pieces)
local inventory = Inventory.new(unitID,pieces)
previewGroundHeight = Ground.new(unitID,pieces)
local combatModes={melee=true,draw=true}
local fullBodyStyles={[9]=true,[10]=true,[15]=true,[16]=true,[17]=true,[18]=true,[19]=true,[20]=true,[21]=true,
    [30]=true,[31]=true,[32]=true,[33]=true,[34]=true,[35]=true,[36]=true}
local parametric=Parametric.new(unitID,{torso=profile.civilian and 'UpBody' or 'Torso',
    head=profile.civilian and 'Head1' or 'Head',hands=profile.civilian or profile.hands})
-- Bind-space reach excludes hats, props and other model-height outliers.
local function armReach(side)
    local upper = {Spring.GetUnitPieceMatrix(unitID,pieces['UpArm'..side])}
    local lower = {Spring.GetUnitPieceMatrix(unitID,pieces['LowArm'..side])}
    local hand = pieces['Hand'..side] and {Spring.GetUnitPieceMatrix(unitID,pieces['Hand'..side])}
    if not hand then
        local bounds=spGetUnitPieceInfo(unitID,pieces['LowArm'..side])
        hand={}
        for axis=1,3 do
            hand[12+axis]=lower[12+axis]
            for col=1,3 do
                hand[12+axis]=hand[12+axis]+lower[(col-1)*4+axis]*(bounds.min[col]+bounds.max[col])*.5
            end
        end
    end
    local upperLength,lowerLength=0,0
    for axis=13,15 do
        upperLength=upperLength+(upper[axis]-lower[axis])^2
        lowerLength=lowerLength+(lower[axis]-hand[axis])^2
    end
    return math.sqrt(upperLength)+math.sqrt(lowerLength)
end
local measuredReach=(armReach(1)+armReach(2))*.5
local bank = include(profile.bank)
local calibration
if profile.civilian then
    calibration = Idle.calibrate(Spring, unitID, UnitDefs[unitDefID].modelname)
    Gathering.register(bank, Idle.conversationRest(calibration))
    Idle.correctAnimationAxes(bank, calibration)
    -- Retargeted arm angles already describe this rig's native bind matrices.
    local meleeBank = {}
    Melee.register(meleeBank, unitID, {torso='UpBody', hands=true,contactReactions=true})
    local aliases = {Torso='UpBody', Head='Head1'}
    for name,clip in pairs(meleeBank) do
        for _,frame in ipairs(clip) do
            for _,cmd in ipairs(frame.commands) do cmd.p = aliases[cmd.p] or cmd.p end
        end
        bank[name] = clip
    end
else
    Melee.register(bank, unitID, {contactReactions=true,hands=profile.hands,fightingStyle=profile.fightingStyle})
end

local offsets = {}
local function skeleton(id, parentOffset)
    local info = spGetUnitPieceInfo(unitID, id)
    local offset = {}
    for axis=1,3 do offset[axis] = parentOffset[axis] + info.offset[axis] end
    offsets[id] = offset
    for _,name in ipairs(info.children or {}) do skeleton(pieces[name], offset) end
end
skeleton(pieces.center, {0,0,0})
local translationScale = profile.civilian and 1 or normalizedMoveScale(pieces.center, .0254)
local sourceToNative = {[x_axis]=x_axis, [y_axis]=z_axis, [z_axis]=y_axis}
for _,clip in pairs(bank) do
    for _,frame in ipairs(clip) do
        local resolved = {}
        for _,cmd in ipairs(frame.commands) do
            local id = pieces[cmd.p]
            if id and (cmd.c ~= 'move' or offsets[id]) then
                if cmd.c == 'move' then
                    cmd.t = cmd.t * translationScale - offsets[id][cmd.a]
                    cmd.s = cmd.s * translationScale
                end
                cmd.p, cmd.a = id, sourceToNative[cmd.a]
                resolved[#resolved+1] = cmd
            end
        end
        frame.commands = resolved
    end
end

-- This clip is already expressed in calibrated native coordinates.
local coverInitial = {}
local throwInitial
local coverLoadouts = {
    unarmed={clip='WALKCYCLE_COVER_RUN'},
    rifle={clip='WALKCYCLE_COVER_RUN_ARMED',piece='ak47'},
    molotow={clip='WALKCYCLE_COVER_RUN_ARMED',piece='molotow'},
}
if profile.civilian then
    bank.WALKCYCLE_COVER_RUN,coverInitial.unarmed = CoverRun.create(unitID,false)
    bank.WALKCYCLE_COVER_RUN_ARMED,coverInitial.armed = CoverRun.create(unitID,true)
    bank.PREVIEW_MOLOTOW_THROW,throwInitial = Throw.create(unitID)
    for loadout,cover in pairs(coverLoadouts) do
        if cover.piece then cover.carry = CoverCarry.create(pieces,loadout) end
    end
end

local bodyNames = {
    root=true, center=true, UpBody=true, Torso=true, Head=true, Head1=true,
    UpArm1=true, UpArm2=true, LowArm1=true, LowArm2=true, Hand1=true, Hand2=true,
    UpLeg1=true, UpLeg2=true, LowLeg1=true, LowLeg2=true, Feet1=true, Feet2=true,
    Eye1=true, Eye2=true, Suit1=true, Suit2=true, Suit3=true, Suit4=true, Suit5=true,
}
local SIG_POSE, SIG_FEET = 1, 2
local commands = {turn=Turn, move=Move}
local idlePieces = {}
local activeMode,activeLoadout
for name,id in pairs(pieces) do idlePieces[name] = id end
local function resetPose()
    for name,id in pairs(pieces) do
        for axis=1,3 do
            -- A zero-speed snap alone leaves the engine's old destination
            -- queued. Replace it first so a previous clip cannot pull back.
            Turn(id,axis,0,1); Turn(id,axis,0,0)
            Move(id,axis,0,1); Move(id,axis,0,0)
        end
        if bodyNames[name] or profile.visible and profile.visible[name] then Show(id) else Hide(id) end
    end
    if profile.civilian then
        Move(pieces.root, y_axis, -3 * calibration.rootScale, 0)
        Idle.apply(idlePieces, unitID, 0, function(id,axis,target)
            Turn(id,axis,target,1);Turn(id,axis,target,0)
        end, calibration, true)
    else
        for _,name in ipairs({'MELEE_JAB_DEFEND','MELEE_BRACE'}) do
            for _,cmd in ipairs(bank[name][1].commands) do
                commands[cmd.c](cmd.p,cmd.a,cmd.t or 0,1)
                commands[cmd.c](cmd.p,cmd.a,cmd.t or 0,0)
            end
        end
    end
end

local function play(name, speed, onFrame, selectClip, startFrame,breathStyle)
    local clip = assert(bank[name], 'Missing preview clip: '..tostring(name))
    speed = speed or 1
    for i,frame in ipairs(clip) do
        if selectClip then
            name=selectClip()
            frame=assert(bank[name][i],'Mismatched adaptive ground timeline')
            spSetUnitRulesParam(unitID,'combat_motion_clip',name,{public=true})
        end
        if onFrame and onFrame(i)==false then return false end
        local sampled=breathStyle and {}
        for _,cmd in ipairs(frame.commands) do
            local offset = 0
            if cmd.r then offset = math.random(-math.floor(cmd.r*100),math.floor(cmd.r*100))/100 end
            if cmd.ru or cmd.rl then
                offset = math.random(math.ceil((cmd.rl or 0)*100),math.floor((cmd.ru or .01)*100))/100
            end
            if sampled then
                local target,rate=(cmd.t or 0)+offset,cmd.s
                if i==1 and cmd.c=='turn' and clip[i+1] then
                    -- The incoming pose belongs to the previous exchange.
                    -- A zero authored guard delta must not leave that pose
                    -- queued at a near-zero speed after the roles change.
                    local angles={spGetPieceRotation(cmd.p)}
                    local delta=(target-angles[cmd.a]+math.pi)%(2*math.pi)-math.pi
                    rate=math.max(.01,math.abs(delta)*30/(clip[i+1].time-frame.time))
                end
                sampled[#sampled+1]={c=cmd.c,p=cmd.p,a=cmd.a,t=target,s=rate}
            else commands[cmd.c](cmd.p,cmd.a,(cmd.t or 0)+offset,cmd.s*speed) end
        end
        if breathStyle and clip[i+1] then
            breath.segment(sampled,startFrame,frame.time,clip[i+1].time,speed,breathStyle,clip[#clip].time)
        elseif clip[i+1] then
            if startFrame then
                -- Round the absolute beat, not each short interval. Otherwise
                -- rapid clips accumulate several frames of contact drift.
                local targetFrame=startFrame+math.ceil(clip[i+1].time/speed)
                local remaining=targetFrame-spGetGameFrame()
                if remaining>0 then Sleep(remaining*34) end
            else Sleep((clip[i+1].time-frame.time)*33/speed) end
        end
    end
    -- Match production playback: keyframe time ends a clip, not completion of
    -- every asynchronous piece command. Coverwalk deliberately leaves slow
    -- head/foot turns in flight; waiting for those can take over a minute and
    -- kill the stage's 20-second request timer. The next clip owns those axes.
    -- The throw's last key starts a .4-second recovery rather than an empty
    -- terminal key, so give that authored recovery its finite interval.
    if name=='UPBODY_EVENT_THROW' then Sleep(400) end
end

local function releaseMolotow(target)
    local x,y,z = Spring.GetUnitPiecePosDir(unitID, pieces.molotow)
    if not x then return end
    local frames = 45
    local gravity = math.abs(Game.gravity or 120)/(Game.gameSpeed or 30)^2
    local projectile = Spring.SpawnProjectile(WeaponDefNames.molotow.id, {
        pos={x,y,z}, speed={(target[1]-x)/frames,
            (target[2]-y)/frames+gravity*(frames+1)*.5,(target[3]-z)/frames},
        gravity=-gravity, owner=unitID, team=Spring.GetUnitTeam(unitID), ttl=180,
    })
    if projectile then
        Hide(pieces.molotow)
        spSetUnitRulesParam(unitID,'combat_motion_projectile',projectile,{public=true})
        Spring.PlaySoundFile('sounds/weapons/molotow/throw.ogg',1,x,y,z)
    end
end

local function playParametric(arena,style,startFrame,speed)
    local attacker=spGetUnitRulesParam(arena,'melee_attacker')
    local defend=attacker~=unitID
    local partner=defend and attacker or spGetUnitRulesParam(arena,'melee_defender')
    local parameters=Parametric.parameters(style,spGetUnitRulesParam(arena,'melee_param_lead'),
        spGetUnitRulesParam(arena,'melee_param_intensity'),spGetUnitRulesParam(arena,'melee_param_arc'),
        spGetUnitRulesParam(arena,'melee_param_exhaustion'),spGetUnitRulesParam(arena,'melee_param_drive'),
        spGetUnitRulesParam(arena,'melee_param_resistance'))
    local move=Parametric.profiles[style]
    local previous
    spSetUnitRulesParam(unitID,'combat_motion_clip','PARAMETRIC_'..style..(defend and '_DEFEND' or '_ATTACK'),{public=true})
    -- Only this finite exchange samples a live target, once per three source
    -- frames. The original banks and their ordinary player remain unchanged.
    for frame=0,move.frames-3,3 do
        if not spValidUnitID(partner) or spGetUnitIsDead(partner) then return end
        local nextFrame=frame+3
        local target=parametric.target(partner,move.target)
        local footTarget=move.groundKick and not defend and parametric.target(partner,move.target,true)
        local values=parametric.pose(parameters,defend,nextFrame,target,footTarget)
        for name,angles in pairs(values) do
            local id=pieces[name]
            if id then for axis=1,3 do
                local angle=math.rad(angles[axis])
                local prior=previous and math.rad(previous[name][axis]) or angle
                local delta=(angle-prior+math.pi)%(2*math.pi)-math.pi
                Turn(id,axis,angle,previous and math.max(.01,math.abs(delta)/(3*.033))*speed or 12*speed)
            end end
        end
        previous=values
        local remaining=startFrame+math.ceil(nextFrame/speed)-spGetGameFrame()
        if remaining>0 then Sleep(remaining*34) end
    end
end

local executionMuzzles={Gun='MuzzleFlashGun',Pistol='MuzzleFlashPistol'}
local function executionShot(arena)
    if inventory.kind()~='firearm' or spGetUnitRulesParam(arena,'combat_motion_winner')~=unitID then return end
    local weapon=spGetUnitRulesParam(unitID,'combat_motion_weapon_piece')
    local muzzle=pieces[executionMuzzles[weapon]] or pieces[weapon]
    if not muzzle then return end
    local x,y,z=Spring.GetUnitPiecePosDir(unitID,muzzle)
    if not x then return end
    local other=spGetUnitRulesParam(arena,'melee_defender')
    if not spValidUnitID(other) or spGetUnitIsDead(other) then return end
    local tx,ty,tz=Spring.GetUnitPosition(other)
    local dx,dy,dz=tx-x,ty-y,tz-z
    local length=math.max(.001,math.sqrt(dx*dx+dy*dy+dz*dz))
    Spring.SpawnCEG(weapon=='Pistol' and 'pistolmuzzle' or 'gunmuzzle',x,y,z,dx/length,dy/length,dz/length)
    Spring.PlaySoundFile('sounds/weapons/pistol/operativepistol1.ogg',1,x,y,z)
    spSetUnitRulesParam(arena,'combat_motion_execution_shot',spGetGameFrame(),{public=true})
end
local function animate(mode, arena, speed, target, request)
    SetSignalMask(SIG_POSE)
    if mode=='cover' then
        play(coverLoadouts[activeLoadout].clip,speed)
    elseif mode=='throw' then
        Show(pieces.molotow)
        play('PREVIEW_MOLOTOW_THROW',1,function(key)
            if key==Throw.releaseKey then releaseMolotow(target) end
        end)
    elseif mode=='melee' or mode=='execution' then
        speed=spGetUnitRulesParam(arena,'melee_speed') or 1
        local startFrame=spGetUnitRulesParam(arena,'melee_start_frame') or spGetGameFrame()
        local clip = Melee.select('FIGHTING',arena,unitID)
        local style=spGetUnitRulesParam(arena,'melee_style')
        local breathStyle=mode=='melee' and Breath.styles[style] and style
        if not breathStyle then breath.clear() end
        local isAttacker=spGetUnitRulesParam(arena,'melee_attacker')==unitID
        if (style==13 or (style==14 and not isAttacker)) and inventory.kind()~='knife' then
            clip='MELEE_KNIFE_EVADE_DEFEND'
        end
        local function groundClip()
            if inventory.kind()=='knife' then
                return 'MELEE_GROUND_KNIFE_'..(isAttacker and 'ATTACK' or 'DEFEND')
            elseif spGetUnitRulesParam(arena,'melee_knife_present')==1 then
                return 'MELEE_GROUND_EVADE_'..(isAttacker and 'ATTACK' or 'DEFEND')
            end
            return 'MELEE_GROUND_'..(isAttacker and 'ATTACK' or 'DEFEND')
        end
        if style==15 then clip=groundClip() end
        if style==16 and spGetUnitRulesParam(arena,'melee_recovery_type')=='sweep' then
            clip='MELEE_RECOVER_SWEEP_'..(isAttacker and 'ATTACK' or 'DEFEND')
        end
        if Parametric.profiles[style] then
            playParametric(arena,style,startFrame,speed)
        else
            if not fullBodyStyles[style] then
                StartThread(function()
                    SetSignalMask(SIG_FEET)
                    local footwork = Melee.footwork(arena,unitID,'MELEE_BRACE')
                    play(footwork,speed,nil,nil,startFrame)
                end)
            end
            local function onExecutionFrame(key)
                local winner=spGetUnitRulesParam(arena,'melee_attacker')
                local loser=spGetUnitRulesParam(arena,'melee_defender')
                if not spValidUnitID(arena) or spGetUnitIsDead(arena)
                    or not spValidUnitID(winner) or spGetUnitIsDead(winner)
                    or not spValidUnitID(loser) or spGetUnitIsDead(loser) then return false end
                if isAttacker and bank[clip][key].time==GroundStory.executionShotFrame then executionShot(arena) end
            end
            if style==8 and legacyAssetFight then
                legacyAssetFight(bank.FIGHTING,speed,startFrame,not isAttacker)
            else
                play(clip,speed,mode=='execution' and onExecutionFrame or nil,style==15 and groundClip or nil,startFrame,breathStyle)
            end
        end
        Signal(SIG_FEET)
    elseif mode=='draw' then
        speed=spGetUnitRulesParam(arena,'melee_speed') or 1
        local startFrame=spGetUnitRulesParam(arena,'melee_start_frame') or spGetGameFrame()
        if inventory.hasKnife() then
            play('MELEE_KNIFE_DRAW_ATTACK',speed,function(key)
                if key==3 then inventory.drawKnife() end
            end,nil,startFrame)
        else play('MELEE_KNIFE_DRAW_EMPTY_DEFEND',speed,nil,nil,startFrame) end
    end
    spSetUnitRulesParam(unitID,'combat_motion_done',request,{public=true})
end

-- Non-yielding entry point, called by the owning stage via CallAsUnit.
function previewMotion(mode, arena, speed, target, request, loadout)
    Signal(SIG_POSE+SIG_FEET)
    loadout = loadout or 'unarmed'
    local cover = mode=='cover' and assert(coverLoadouts[loadout],'Unknown cover loadout')
    -- Consecutive strides share the same end/start pose instead of standing
    -- upright between every step cycle.
    local continuingCover=mode=='cover' and activeMode=='cover' and loadout==activeLoadout
    local continuingMelee=combatModes[mode] and combatModes[activeMode]
    local continuingResult=mode=='execution' and (activeMode=='resolved' or activeMode=='execution')
    if not continuingCover and not continuingMelee and not continuingResult then
        resetPose()
        if mode=='throw' then
            for _,cmd in ipairs(throwInitial) do
                commands[cmd.c](cmd.p,cmd.a,cmd.t,1)
                commands[cmd.c](cmd.p,cmd.a,cmd.t,0)
            end
        end
        if mode=='cover' then
            if cover.piece then
                -- Loadout-specific palms stay on the grips while the armed
                -- gait owns the torso and legs, including on later laps.
                for _,cmd in ipairs(cover.carry) do
                    commands[cmd.c](cmd.p,cmd.a,cmd.t,1)
                    commands[cmd.c](cmd.p,cmd.a,cmd.t,0)
                end
                Show(assert(pieces[cover.piece],'Missing preview weapon'))
            end
            for _,cmd in ipairs(coverInitial[cover.piece and 'armed' or 'unarmed']) do
                commands[cmd.c](cmd.p,cmd.a,cmd.t,1)
                commands[cmd.c](cmd.p,cmd.a,cmd.t,0)
            end
        end
    end
    inventory.restoreVisibility()
    activeMode,activeLoadout = mode,loadout
    spSetUnitRulesParam(unitID,'combat_motion_loadout',loadout,{public=true})
    spSetUnitRulesParam(unitID,'combat_motion_done',0,{public=true})
    StartThread(animate,mode,arena,speed,target,request)
end

function previewEquip(slot)
    inventory.equip(slot)
    breath.reset(slot)
    for _,cmd in ipairs(bank.MELEE_FIREARM_RUSH_DEFEND[1].commands) do
        commands[cmd.c](cmd.p,cmd.a,cmd.t,1)
        commands[cmd.c](cmd.p,cmd.a,cmd.t,0)
    end
end
function previewDropWeapon() return inventory.drop() end
function previewReadyExecution()
    return activeMode=='resolved' and inventory.recoverFirearm()
end
function previewStopExecution()
    Signal(SIG_POSE+SIG_FEET)
    activeMode='resolved'
end
function previewResolve(won,reason)
    Signal(SIG_POSE+SIG_FEET)
    if not inventory.finish(won) then return false end
    -- Preserve the current silhouette and ease into an explicit result pose.
    -- Resetting all channels first queued a return to the bind/T-pose.
    activeMode='resolved'
    local clip=bank[won and 'MELEE_RESOLVE_ATTACK' or 'MELEE_RESOLVE_DEFEND']
    if won or reason~='finisher' then
        for _,cmd in ipairs(clip[1].commands)do
            commands[cmd.c](cmd.p,cmd.a,cmd.t or 0,math.max(4,cmd.s))
        end
    end
    for axis=1,3 do Move(pieces.center,axis,0,12) end
    inventory.restoreVisibility()
    spSetUnitRulesParam(unitID,'combat_motion_resolution',reason,{public=true})
    spSetUnitRulesParam(unitID,'combat_motion_result',won and 'winner' or 'loser',{public=true})
    return true
end

function script.Create()
    Spring.SetUnitBlocking(unitID,false,false,false)
    Spring.SetUnitNeutral(unitID,true)
    Spring.SetUnitNoSelect(unitID,true)
    resetPose()
    spSetUnitRulesParam(unitID,'combat_motion_ready',1,{public=true})
    spSetUnitRulesParam(unitID,'combat_motion_reach',measuredReach,{public=true})
    spSetUnitRulesParam(unitID,'combat_motion_mass',UnitDefs[unitDefID].mass or 100,{public=true})
    spSetUnitRulesParam(unitID,'combat_motion_fighting_style',profile.fightingStyle or 'civilian',{public=true})
    StartThread(function()
        -- Covers reclaim/removal paths which do not invoke script.Killed.
        SetSignalMask(0)
        Sleep(1000)
        local owner = spGetUnitRulesParam(unitID,'combat_motion_parent')
        while owner and spValidUnitID(owner) and not spGetUnitIsDead(owner) do Sleep(500) end
        Spring.DestroyUnit(unitID,false,true)
    end)
end
function script.HitByWeapon() return 0 end
function script.Killed() Signal(SIG_POSE+SIG_FEET); return 0 end
