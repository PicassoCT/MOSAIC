-- Native S3O arena axes: the usual actor header swaps Y/Z for Z-up DAEs.
local X,Y,Z = 1,2,3
local CoverRun = include 'animations_civilian_cover_run.lua'
local GroundStory = include 'animations_melee_ground_story.lua'
local FightingStyles = include 'lib_melee_fighting_styles.lua'
local Carrier = include 'lib_combat_preview_carrier.lua'
local Parametric = include 'animations_melee_parametric.lua'
local Environment = include 'lib_melee_environment.lua'
local previewVehicles=Environment.previewVehicles(UnitDefs)
local previewFocus=(UnitDefs[unitDefID].customParams or {}).combat_motion_focus
local focusedSequenceModes={finishers=true,execution=true,hurt=true}
local finisherUses={}
local spCreateUnit, spDestroyUnit = Spring.CreateUnit, Spring.DestroyUnit
local spValidUnitID, spGetUnitIsDead = Spring.ValidUnitID, Spring.GetUnitIsDead
local spSetUnitRulesParam, spGetUnitRulesParam = Spring.SetUnitRulesParam, Spring.GetUnitRulesParam
local spGetUnitPieceInfo = Spring.GetUnitPieceInfo
local spGetGameFrame = Spring.GetGameFrame
local spGetUnitPosition = Spring.GetUnitPosition
local spCallAsUnit = Spring.UnitScript.CallAsUnit
local spGetScriptEnv = Spring.UnitScript.GetScriptEnv
local spGetPieceTranslation = Spring.UnitScript.GetPieceTranslation
local spGetUnitPieceMatrix = Spring.GetUnitPieceMatrix
local spGetUnitVectors = Spring.GetUnitVectors
local map = Spring.GetUnitPieceMap(unitID)
local slots = {
    {move=map.move1, turn=map.rot1, attach=map.attach1},
    {move=map.move2, turn=map.rot2, attach=map.attach2},
}
local actors, request, exchange = {}, 0, 0
local exchangeStart=0
local groundAnchor=0
local sharedAngles={0,0,0}
local encounterActive=false
local executionActive=false
local encounterSpeed=1
local settleResult
local supportUntil
local environment
local engineSleep=Sleep
local function Sleep(milliseconds)
    engineSleep(milliseconds/(encounterActive and encounterSpeed or 1))
end
local styles = {'jab','cross','hook','elbow','shove','body','clinch','original fight',
    'chokehold','throw','elbow check',[18]='heavy hook',[19]='driving kick',
    [20]='head check',[21]='knee check'}
local exchanges = {
    {reach=1.35,push=.9,rock=7}, {reach=1.35,push=1.2,rock=10},
    {reach=.95,push=1.1,rock=12}, {reach=.82,push=.8,rock=13},
    {reach=1.14,push=2.8,rock=18}, {reach=1.04,push=1.1,rock=10},
    {reach=1.02,push=1.8,rock=17}, {reach=1.25,push=1.8,rock=12},
    {reach=.92,push=.7,rock=10}, {reach=.84,push=2,rock=16},
    {reach=.88,push=.7,rock=9},
    [18]={reach=.60,push=4.8,rock=28,contactFrame=15,catchFrames=6},
    [19]={reach=1.38,push=8,rock=34,contactFrame=18,catchFrames=9},
    [20]={reach=.55,push=2.8,rock=24,contactFrame=12,catchFrames=6},
    [21]={reach=.70,push=3.5,rock=26,contactFrame=15,catchFrames=6},
}
local SIG_CYCLE,SIG_GROUND = 1,2
local function alive(id) return id and spValidUnitID(id) and not spGetUnitIsDead(id) end
local function cleanup()
    if environment then environment:Stop();environment=nil end
    encounterActive=false
    executionActive=false
    supportUntil=nil
    Signal(SIG_GROUND)
    for _,slot in ipairs(slots)do
        slot.grounded=false;slot.contactLock=false;slot.contact=nil;slot.posture=nil;slot.clearance=0
    end
    for _,id in ipairs(actors) do if alive(id) then spDestroyUnit(id,false,true) end end
    actors = {}
end
local function stopExecution()
    executionActive=false
    for _,id in ipairs(actors) do
        if alive(id) then
            local env=spGetScriptEnv(id)
            spCallAsUnit(id,env.previewStopExecution)
        end
    end
end
local function finishEncounter(winner,reason)
    if not encounterActive or not alive(winner) then return false end
    if winner~=actors[1] and winner~=actors[2] then return false end
    encounterActive=false
    if environment then environment:Stop();environment=nil end
    for _,id in ipairs(actors)do
        if alive(id) then
            local env=spGetScriptEnv(id)
            spCallAsUnit(id,env.previewResolve,id==winner,reason)
        end
    end
    settleResult(winner,reason=='finisher')
    spSetUnitRulesParam(unitID,'combat_motion_winner',winner,{public=true})
    return true
end
function previewResolveEncounter(winner,reason)
    if not alive(winner) or (winner~=actors[1] and winner~=actors[2]) then return false end
    if executionActive then
        Signal(SIG_CYCLE+SIG_GROUND)
        stopExecution()
        return true
    end
    if not encounterActive or not alive(winner) or (winner~=actors[1] and winner~=actors[2]) then return false end
    Signal(SIG_CYCLE+SIG_GROUND)
    return finishEncounter(winner,reason or 'interrupted')
end
local function announce(label)
    spSetUnitRulesParam(unitID,'combat_motion_phase',label,{public=true})
    Spring.Echo(string.format('[Combat motion test %d] %s',unitID,label))
end
local function position(slot, x, z, degrees, seconds, pitch, roll, height)
    if seconds and encounterActive then seconds=seconds/encounterSpeed end
    local offset = {0,0,0}
    for _,id in ipairs({slot.move,slot.turn,slot.attach}) do
        local info = spGetUnitPieceInfo(unitID,id)
        for axis=1,3 do offset[axis] = offset[axis]+info.offset[axis] end
    end
    local targets={x-offset[X],(height or 0)-offset[Y],z-offset[Z]}
    slot.targets=slot.targets or targets
    for axis=1,3 do
        if not slot.contactLock and (axis~=Y or not slot.grounded) then
            local speed=seconds and math.max(.01,math.abs(targets[axis]-slot.targets[axis])/seconds) or 0
            if not seconds then Move(slot.move,axis,targets[axis],1) end
            Move(slot.move,axis,targets[axis],speed)
        else targets[axis]=slot.targets[axis] end
    end
    slot.targets=targets
    slot.angles=slot.angles or {0,0,0}
    if slot.posture then return end -- the support job converts the ground-relative pose
    for axis,angle in ipairs({pitch or 0,degrees,roll or 0}) do
        if not seconds then Turn(slot.turn,axis,math.rad(angle),1) end
        local delta=math.rad(angle-slot.angles[axis])
        delta=(delta+math.pi)%(2*math.pi)-math.pi
        Turn(slot.turn,axis,math.rad(angle),seconds and math.max(.01,math.abs(delta)/seconds) or 0)
        slot.angles[axis]=angle
    end
end
local function spawn(kind,count)
    announce('Changing preview actors')
    cleanup()
    local x,y,z = spGetUnitPosition(unitID)
    for index=1,count do
        local id = spCreateUnit(kind,x,y,z,0,Spring.GetUnitTeam(unitID))
        if not id then cleanup(); error('Could not create combat preview actor: '..kind) end
        actors[index] = id
        spSetUnitRulesParam(id,'combat_motion_parent',unitID,{public=true})
        Spring.SetUnitBlocking(id,false,false,false)
        Spring.SetUnitNeutral(id,true)
        Spring.UnitAttach(unitID,id,slots[index].attach)
        assert(Spring.GetUnitTransporter(id)==unitID,'Combat preview actor failed to attach')
    end
    local deadline = spGetGameFrame()+150
    for _,id in ipairs(actors) do
        while alive(id) and spGetUnitRulesParam(id,'combat_motion_ready')~=1 and spGetGameFrame()<deadline do Sleep(33) end
        assert(alive(id) and spGetUnitRulesParam(id,'combat_motion_ready')==1,'Combat preview actor did not initialize')
    end
end
local function startMotion(id,mode,speed,target,loadout)
    request = request+1
    local env = spGetScriptEnv(id)
    assert(env and env.previewMotion,'Combat preview actor has no animation interface')
    spCallAsUnit(id,env.previewMotion,mode,unitID,speed,target,request,loadout)
    return request
end
local function waitMotion(id,token)
    local deadline = spGetGameFrame()+600
    while alive(id) and spGetUnitRulesParam(id,'combat_motion_done')~=token and spGetGameFrame()<deadline do Sleep(33) end
    assert(alive(id) and spGetUnitRulesParam(id,'combat_motion_done')==token,'Combat preview animation timed out')
end
local function weapon(index)
    return spGetUnitRulesParam(actors[index],'combat_motion_weapon') or 'unarmed'
end
local function dropWeapon(index)
    local env=spGetScriptEnv(actors[index])
    spCallAsUnit(actors[index],env.previewDropWeapon)
    spSetUnitRulesParam(unitID,'melee_knife_present',(weapon(1)=='knife' or weapon(2)=='knife') and 1 or 0,{public=true})
end
local function beginExchange(style,attacker,label,mode)
    exchange=exchange+1
    exchangeStart=spGetGameFrame()
    spSetUnitRulesParam(unitID,'melee_start_frame',exchangeStart,{public=true})
    spSetUnitRulesParam(unitID,'melee_style',style,{public=true})
    spSetUnitRulesParam(unitID,'melee_attacker',actors[attacker],{public=true})
    spSetUnitRulesParam(unitID,'melee_defender',actors[3-attacker],{public=true})
    spSetUnitRulesParam(unitID,'melee_exchange',exchange,{public=true})
    spSetUnitRulesParam(unitID,'melee_knife_present',(weapon(1)=='knife' or weapon(2)=='knife') and 1 or 0,{public=true})
    announce(label)
    return startMotion(actors[1],mode or 'melee'),startMotion(actors[2],mode or 'melee')
end
local function waitBeat(frame)
    local remaining=exchangeStart+math.ceil(frame/encounterSpeed)-spGetGameFrame()
    if remaining>0 then engineSleep(remaining*34) end
end
local function finishExchange(one,two)
    waitMotion(actors[1],one);waitMotion(actors[2],two)
end
local function keepOnGround()
    SetSignalMask(SIG_GROUND)
    while not supportUntil or spGetGameFrame()<supportUntil do
        if environment then environment:Step(spGetGameFrame()) end
        local parent={spGetUnitPieceMatrix(unitID,map.arena)}
        local front,up,right=spGetUnitVectors(unitID)
        local ux,uy,uz=spGetUnitPosition(unitID)
        local parentColumns={{},{},{}}
        for col=1,3 do for axis=1,3 do
            parentColumns[col][axis]=-right[axis]*parent[(col-1)*4+1]+up[axis]*parent[(col-1)*4+2]+front[axis]*parent[(col-1)*4+3]
        end end
        -- GetUnitPiecePosDir returns a mesh emitter vertex, not the origin
        -- used by UnitAttach. Its offset rotated the support plane with the rig.
        local anchorX,_,anchorZ=Carrier.origin(parent,ux,uy,uz,front,up,right)
        if alive(actors[1]) or alive(actors[2]) then
            local x1,_,z1=Carrier.origin({spGetUnitPieceMatrix(unitID,slots[1].attach)},ux,uy,uz,front,up,right)
            local x2,_,z2=Carrier.origin({spGetUnitPieceMatrix(unitID,slots[2].attach)},ux,uy,uz,front,up,right)
            local dx,dz=x2-x1,z2-z1
            local localX=parentColumns[1][1]*dx+parentColumns[1][3]*dz
            local localZ=parentColumns[3][1]*dx+parentColumns[3][3]*dz
            for i,slot in ipairs(slots)do
                local sign=i==1 and 1 or -1
                if slot.posture then
                    local pitch,roll=Carrier.sample(slot.posture,spGetGameFrame())
                    local fx,fz=sign*dx,sign*dz
                    if slot.contactLock then fx,fz=sign*parentColumns[1][1],sign*parentColumns[1][3] end
                    local previous={math.rad(slot.angles[1]),math.rad(slot.angles[2]),math.rad(slot.angles[3])}
                    local angles={Carrier.angles(parentColumns,fx,fz,math.rad(pitch),math.rad(roll),previous)}
                    for axis=1,3 do
                        Turn(slot.turn,axis,angles[axis],1);Turn(slot.turn,axis,angles[axis],0)
                        slot.angles[axis]=math.deg(angles[axis])
                    end
                elseif not slot.contactLock then
                    local angle=math.atan2(sign*localX,sign*localZ)
                    Turn(slot.turn,Y,angle,12)
                    slot.angles[Y]=math.deg(angle)
                end
            end
        end
        local supported={}
        for i,id in ipairs(actors)do
            if alive(id) and slots[i].grounded then
                local env=spGetScriptEnv(id)
                -- Predict the attached orientation from today's arena matrix;
                -- the passenger's unit vectors can still be one tick behind.
                local m={spGetUnitPieceMatrix(unitID,slots[i].attach)}
                local columns={{},{},{}}
                for col=1,3 do for axis=1,3 do
                    columns[col][axis]=-right[axis]*m[(col-1)*4+1]+up[axis]*m[(col-1)*4+2]+front[axis]*m[(col-1)*4+3]
                end end
                local basis={columns[3],columns[2],{-columns[1][1],-columns[1][2],-columns[1][3]}}
                local x,currentHeight,z=Carrier.origin(m,ux,uy,uz,front,up,right)
                local ax,az
                if slots[i].contactLock then
                    local c=slots[i].contact or {0,0,2}
                    local shift,side=groundAnchor+c[1],c[2]
                    ax=anchorX+parentColumns[1][1]*shift+parentColumns[3][1]*side
                    az=anchorZ+parentColumns[1][3]*shift+parentColumns[3][3]*side
                end
                local desired,nx,nz=spCallAsUnit(id,env.previewGroundHeight,basis,x,z,ax,az,
                    slots[i].contact and slots[i].contact[3])
                supported[i]={height=desired,x=nx-x,z=nz-z,currentHeight=currentHeight}
            end
        end
        for i,support in pairs(supported)do
                -- A grip may guide horizontal position, but cannot lift an
                -- entire body off its supporting knee, hip, shoulder or foot.
                local desired=support.height+(slots[i].clearance or 0)
                local delta={support.x,desired-support.currentHeight,support.z}
                local distance=math.sqrt(delta[X]^2+delta[Z]^2)
                if distance>2.5 then delta[X]=delta[X]*2.5/distance;delta[Z]=delta[Z]*2.5/distance end
                local offset={spGetPieceTranslation(slots[i].move)}
                for axis=1,3 do
                    if axis==Y or slots[i].contactLock then
                        local c=parentColumns[axis]
                        local target=offset[axis]+c[1]*delta[1]+c[2]*delta[2]+c[3]*delta[3]
                        Move(slots[i].move,axis,target,1);Move(slots[i].move,axis,target,0)
                        slots[i].targets[axis]=target
                    end
                end
        end
        Sleep(33)
    end
end
local function sharedTurn(angles,seconds)
    seconds=seconds/encounterSpeed
    for axis,angle in ipairs(angles)do
        local delta=(math.rad(angle-sharedAngles[axis])+math.pi)%(2*math.pi)-math.pi
        Turn(map.center,axis,math.rad(angle),math.max(.01,math.abs(delta)/seconds))
        sharedAngles[axis]=angle
    end
end
local sharedGroundRoll={0,8,12,24,16,42,64,76,46,24,10}
local sharedRecoveryRoll={10,8,12,8,0,-12,-6,-2,0,0}
local sharedClinchRoll={0,6,-8,12,-10,8,-6,0}
local sharedThrowRoll={0,0,4,16,30,18,0}
local sharedChokeRoll={0,2,-3,4,-4,2,0}
local function groundPosture(slot,pitch,roll,frames)
    local frame=spGetGameFrame()
    local fromPitch,fromRoll=0,0
    if slot.posture then fromPitch,fromRoll=Carrier.sample(slot.posture,frame) end
    slot.posture={start=frame,duration=math.ceil(frames/(encounterActive and encounterSpeed or 1)),
        fromPitch=fromPitch,fromRoll=fromRoll,pitch=pitch,roll=roll}
end
local function storyTrack(timeline,rolls,attacker,reach,loseKnife,travel)
    local direction=attacker==1 and 1 or -1
    for beat=1,#timeline-1 do
        local cue=timeline[beat+1]
        local frames=cue.time-timeline[beat].time
        local seconds=frames*.033
        if travel and environment then
            local point=travel[beat]
            environment:Goal(point[1],point[2],point[3]*encounterSpeed)
        end
        spSetUnitRulesParam(unitID,'combat_motion_beat',cue.cue,{public=true})
        for _,role in ipairs({'ar','dr'})do
            local index=role=='ar' and attacker or 3-attacker
            local angles=cue[role]
            groundPosture(slots[index],angles[1],direction*angles[2],frames)
          if timeline==GroundStory.recover or cue.release then
            slots[index].contactLock=false;slots[index].contact=nil
            slots[index].clearance=angles[6] or 0
            spSetUnitRulesParam(actors[index],'combat_motion_ground_phase',role=='ar' and cue.time<81 and 1 or 0,{public=true})
            position(slots[index],groundAnchor+direction*angles[3]*reach,direction*angles[4]*reach,
                index==1 and 90 or -90,seconds,angles[1],direction*angles[2])
          else
            local reversed=timeline==GroundStory.ground and cue.time>=66
                or timeline==GroundStory.exhausted and cue.time>42 and cue.time<=84
            local controlling=(role=='ar')~=reversed
            local headContact=timeline==GroundStory.choke or timeline==GroundStory.strangle
                or timeline==GroundStory.neckTwist or timeline==GroundStory.exhausted
            local contact=controlling and 2 or (headContact and 'head' or 'torso')
            slots[index].contact={direction*angles[3]*reach,direction*angles[4]*reach,contact}
            position(slots[index],0,0,index==1 and 90 or -90,seconds)
          end
        end
        -- This is a shared tumble around the coupled grip, not two mirrored
        -- spins about the actors' feet. The support job keeps that grip joined.
        sharedTurn({direction*rolls[beat+1]*.2,0,direction*rolls[beat+1]},seconds)
        if loseKnife and cue.cue=='turn under pressure' then dropWeapon(loseKnife) end
        waitBeat(cue.time)
    end
end
local function couplePair(drift)
    groundAnchor=drift
    for _,slot in ipairs(slots)do slot.contactLock=true end
    for _,id in ipairs(actors)do spSetUnitRulesParam(id,'combat_motion_ground_phase',1,{public=true}) end
    if not slots[1].grounded then
        for i,slot in ipairs(slots)do
            slot.grounded=true
            spSetUnitRulesParam(actors[i],'combat_motion_grounded',1,{public=true})
        end
        StartThread(keepOnGround)
    end
end
local function releasePair()
    for _,slot in ipairs(slots)do
        slot.contactLock=false;slot.contact=nil;slot.clearance=0;slot.posture=nil
    end
    for _,id in ipairs(actors)do if alive(id) then spSetUnitRulesParam(id,'combat_motion_ground_phase',0,{public=true}) end end
end
settleResult=function(winner,preserveDefeat)
    local previousPostures={slots[1].posture,slots[2].posture}
    releasePair()
    Signal(SIG_GROUND)
    supportUntil=spGetGameFrame()+60
    for axis=1,3 do Turn(map.center,axis,0,2);sharedAngles[axis]=0 end
    local reach=spGetUnitRulesParam(winner,'combat_motion_reach') or 10
    for i,slot in ipairs(slots)do
      if alive(actors[i]) then
        local won=actors[i]==winner
        slot.grounded=true
        spSetUnitRulesParam(actors[i],'combat_motion_grounded',1,{public=true})
        spSetUnitRulesParam(actors[i],'combat_motion_ground_phase',won and 0 or 1,{public=true})
        slot.posture=previousPostures[i]
        if won or not preserveDefeat then groundPosture(slot,won and 0 or -90,won and 0 or 24,18) end
        -- A completed finisher already placed the loser on the floor. Keep
        -- that landing spot instead of dragging the body back to a home slot.
        if won or not preserveDefeat then
            position(slot,(i==1 and -1 or 1)*reach*.85,0,i==1 and 90 or -90,.6)
        end
      else slot.grounded=false end
    end
    StartThread(keepOnGround)
end
local function linkedGrapple(style,label,attacker,reach,drift)
    couplePair(drift)
    local timeline=style==10 and GroundStory.throw or GroundStory.choke
    local rolls=style==10 and sharedThrowRoll or sharedChokeRoll
    local one,two=beginExchange(style,attacker,label..' — '..styles[style]..' — attacker '..attacker)
    storyTrack(timeline,rolls,attacker,reach)
    finishExchange(one,two)
    if style~=10 then releasePair() end
end
local function groundStruggle(label,attacker,reach,drift,loseKnife)
    couplePair(drift)
    local one,two=beginExchange(15,attacker,label..' — ground struggle — attacker '..attacker)
    storyTrack(GroundStory.ground,sharedGroundRoll,attacker,reach,loseKnife)
    finishExchange(one,two)
    -- Keep original track identities: their poses have already reversed the
    -- advantage. Swapping the tracks here would undo the dramatic reversal.
    spSetUnitRulesParam(unitID,'melee_recovery_type',attacker==1 and 'kick' or 'sweep',{public=true})
    one,two=beginExchange(16,attacker,label..' — ground recovery — attacker '..(3-attacker))
    storyTrack(GroundStory.recover,sharedRecoveryRoll,attacker,reach)
    finishExchange(one,two)
    releasePair()
end
local function exhaustedClinch(label,attacker,reach,drift)
    couplePair(drift)
    environment=Environment.new(Spring,GG,UnitDefs,unitID,previewVehicles,{Game.mapSizeX,Game.mapSizeZ})
    environment:Start(actors[1],actors[2],{[actors[1]]=slots[1].attach,[actors[2]]=slots[2].attach})
    local x,_,z=spGetUnitPosition(unitID)
    local direction=math.random(0,1)==0 and -1 or 1
    local scale=reach*math.random(90,115)/100
    local travel={}
    -- Uncontrolled shared stumbling dominates travel during the lull. Long
    -- pulls, short reversals and another surge keep the partners entangled.
    for i,point in ipairs({{.7,.3,24},{1.4,-.4,22},{1.9,.4,30},{1.2,.9,28},
        {2.3,1.4,30},{1.8,2.1,26},{2.5,2.4,20}}) do
        travel[i]={x+direction*scale*point[1],z+scale*point[2],point[3]}
    end
    local one,two=beginExchange(17,attacker,label..' — exhausted clinch')
    storyTrack(GroundStory.exhausted,sharedClinchRoll,attacker,reach,nil,travel)
    finishExchange(one,two)
    environment:Stop();environment=nil
    releasePair()
end
local function armedOpening(label,reach)
    for i,id in ipairs(actors)do
        local env=spGetScriptEnv(id)
        spCallAsUnit(id,env.previewEquip,i)
    end
    position(slots[1],-reach*1.8,0,90)
    position(slots[2],reach*1.8,0,-90)
    for i,slot in ipairs(slots)do
        slot.grounded=true
        spSetUnitRulesParam(actors[i],'combat_motion_grounded',1,{public=true})
    end
    StartThread(keepOnGround)
    local one,two=beginExchange(12,1,label..' — firearm rush and disarm')
    position(slots[1],-reach*.58,0,90,12*.033)
    position(slots[2],reach*.58,0,-90,12*.033)
    waitBeat(18);dropWeapon(2)
    waitBeat(24);dropWeapon(1)
    finishExchange(one,two)
    local hasKnife=spGetUnitRulesParam(actors[1],'combat_motion_has_knife')==1 or spGetUnitRulesParam(actors[2],'combat_motion_has_knife')==1
    if not hasKnife then return end
    announce(label..' — retained knife draw')
    spSetUnitRulesParam(unitID,'melee_start_frame',spGetGameFrame(),{public=true})
    one,two=startMotion(actors[1],'draw'),startMotion(actors[2],'draw')
    finishExchange(one,two)
    for round=1,5 do
        if weapon(1)~='knife' and weapon(2)~='knife' then break end
        local attacker=round%2==1 and 1 or 2
        local disarm=round==3 or round==5
        if disarm and weapon(3-attacker)~='knife' then attacker=3-attacker end
        if round==4 then
            local armed=weapon(1)=='knife' and 1 or 2
            groundStruggle(label,armed,reach,0,armed)
        else
            local defender=3-attacker
            one,two=beginExchange(disarm and 14 or 13,attacker,
                label..(disarm and ' — knife loss' or ' — knife pressure and evasion')..' — attacker '..attacker)
            local sign=attacker==1 and 1 or -1
            position(slots[attacker],-sign*reach*.66,0,90*sign,.2,6)
            position(slots[defender],sign*reach*.83,sign*reach*.18,-90*sign,.2,-8)
            waitBeat(18)
            if disarm then dropWeapon(defender) end
            position(slots[attacker],-sign*reach*.8,0,90*sign,.25,-4)
            position(slots[defender],sign*reach*.7,0,-90*sign,.25,4)
            finishExchange(one,two)
        end
    end
end
local function prepareParameters(style,attacker,iteration)
    local identity=FightingStyles.forName(spGetUnitRulesParam(actors[attacker],'combat_motion_kind'))
    local identityProfile=identity and FightingStyles.profiles[identity]
    local variation=identityProfile and identityProfile.parametric or {intensity=1,arc=1}
    local intensity=variation.intensity*math.random(90,110)/100
    local arc=variation.arc*math.random(85,115)/100
    local exhaustion=math.min(.65,.12+iteration*.07)
    local parameters=Parametric.parameters(style,math.random(1,2),intensity,arc,exhaustion)
    if style==27 then
        parameters.drive,parameters.resistance=Parametric.bodyDrive(
            spGetUnitRulesParam(actors[attacker],'combat_motion_mass') or 100,
            spGetUnitRulesParam(actors[3-attacker],'combat_motion_mass') or 100,intensity,exhaustion)
    end
    for name,value in pairs(parameters) do
        spSetUnitRulesParam(unitID,'melee_param_'..name,value,{public=true})
    end
    return parameters
end
local function parametricExchange(style,attacker,label,reach,drift,iteration)
    local profile=Parametric.profiles[style]
    local parameters=prepareParameters(style,attacker,iteration)
    local baseSpeed=encounterSpeed
    encounterSpeed=baseSpeed*math.random(92,108)/100*(1-parameters.exhaustion*.12)
    spSetUnitRulesParam(unitID,'melee_speed',encounterSpeed,{public=true})
    releasePair()
    local direction=attacker==1 and 1 or -1
    local gap=reach*(style==25 and .65 or .78)
    local home=drift-direction*gap*.5
    local away=drift+direction*gap*.5
    position(slots[attacker],home,0,90*direction,.18)
    position(slots[3-attacker],away,0,-90*direction,.18)
    local one,two=beginExchange(style,attacker,label..' — '..profile.name..' — attacker '..attacker)
    waitBeat(profile.contact)
    local push=direction*reach*(style==26 and .32 or .12)*parameters.intensity
    position(slots[3-attacker],away+push,0,-90*direction,.24)
    position(slots[attacker],home+push*.45,0,90*direction,.30)
    finishExchange(one,two)
    encounterSpeed=baseSpeed
    spSetUnitRulesParam(unitID,'melee_speed',baseSpeed,{public=true})
    return math.max(-6,math.min(6,drift+push*.5))
end
local function groundedAssaults(label,attacker,reach,drift)
    local defender,direction=3-attacker,attacker==1 and 1 or -1
    for _,style in ipairs({28,29}) do
        local parameters=prepareParameters(style,attacker,5)
        local postures={slots[1].posture,slots[2].posture}
        releasePair()
        -- Releasing the horizontal grip must not reset a grounded victim's
        -- interpolation origin to standing between the kick and elbow drop.
        slots[1].posture,slots[2].posture=postures[1],postures[2]
        groundPosture(slots[defender],-80,direction*18,9)
        groundPosture(slots[attacker],style==28 and 0 or 8,-direction*8,9)
        position(slots[attacker],drift-direction*reach*.55,0,90*direction,.3)
        position(slots[defender],drift+direction*reach*.32,0,-90*direction,.3)
        spSetUnitRulesParam(actors[defender],'combat_motion_ground_phase',1,{public=true})
        local one,two=beginExchange(style,attacker,label..' — '..Parametric.profiles[style].name..' — attacker '..attacker)
        if style==29 then
            waitBeat(9)
            slots[attacker].clearance=.7
            groundPosture(slots[attacker],24,-direction*14,9)
            waitBeat(18)
            couplePair(drift)
            slots[attacker].contact={0,0,'elbow'..parameters.lead}
            slots[defender].contact={direction*.08*reach,0,'torso'}
            slots[attacker].clearance=0
            groundPosture(slots[attacker],42,-direction*18,9)
        end
        waitBeat(Parametric.profiles[style].contact)
        groundPosture(slots[defender],-86,direction*32,6)
        if style==29 then groundPosture(slots[attacker],18,-direction*12,18) end
        finishExchange(one,two)
    end
end
local function bodyCheckAssault(label,attacker,reach,drift)
    local parameters=prepareParameters(27,attacker,3)
    local defender,direction=3-attacker,attacker==1 and 1 or -1
    releasePair()
    position(slots[attacker],drift-direction*reach*1.35,0,90*direction,.2)
    position(slots[defender],drift+direction*reach*.35,0,-90*direction,.2)
    local one,two=beginExchange(27,attacker,label..' — body-check assault — attacker '..attacker)
    waitBeat(6)
    position(slots[attacker],drift-direction*reach*.22,0,90*direction,12*.033,18)
    waitBeat(18)
    couplePair(drift)
    slots[attacker].contact={0,0,'shoulder'..parameters.lead}
    slots[defender].contact={direction*.08*reach,0,'torso'}
    groundPosture(slots[attacker],20,-direction*8,9)
    groundPosture(slots[defender],-18,direction*8,9)
    spSetUnitRulesParam(unitID,'combat_motion_beat','resist the body check',{public=true})
    waitBeat(27)
    groundAnchor=drift+direction*reach*.30*parameters.drive
    groundPosture(slots[defender],-48,direction*16,12)
    groundPosture(slots[attacker],32,-direction*12,12)
    sharedTurn({direction*4,0,direction*18},12*.033)
    waitBeat(39)
    groundAnchor=drift+direction*reach*.55*parameters.drive
    groundPosture(slots[defender],-84,direction*26,12)
    groundPosture(slots[attacker],24,-direction*18,12)
    sharedTurn({direction*8,0,direction*32},12*.033)
    spSetUnitRulesParam(unitID,'combat_motion_beat','body check to the dirt',{public=true})
    waitBeat(51)
    groundPosture(slots[attacker],18,-direction*12,9)
    sharedTurn({0,0,0},9*.033)
    finishExchange(one,two)
    drift=math.max(-6,math.min(6,groundAnchor))
    groundedAssaults(label,attacker,reach,drift)
    groundStruggle(label,attacker,reach,drift)
    return drift
end
local function gunExecution(label,attacker)
    local env=spGetScriptEnv(actors[attacker])
    if not spCallAsUnit(actors[attacker],env.previewReadyExecution) then return end
    executionActive=true
    spSetUnitRulesParam(unitID,'combat_motion_execution_done',0,{public=true})
    spSetUnitRulesParam(unitID,'combat_motion_execution_shot',0,{public=true})
    local one,two=beginExchange(33,attacker,label..' — regained-gun execution','execution')
    local endFrame=exchangeStart+math.ceil(GroundStory.execution[#GroundStory.execution].time/encounterSpeed)
    supportUntil=endFrame+30
    local completed=false
    while executionActive and alive(actors[1]) and alive(actors[2]) and spGetGameFrame()<endFrame+60 do
        completed=spGetUnitRulesParam(actors[1],'combat_motion_done')==one
            and spGetUnitRulesParam(actors[2],'combat_motion_done')==two
        if completed then break end
        engineSleep(33)
    end
    stopExecution()
    spSetUnitRulesParam(unitID,'combat_motion_execution_done',completed and 1 or -1,{public=true})
end
local function finishingExchange(kind,label,reach,drift)
    local count=finisherUses[kind] or 0
    finisherUses[kind]=count+1
    local identity=FightingStyles.forName(kind)
    local order=GroundStory.finisherOrders[identity] or GroundStory.finisherOrders.default
    local style=previewFocus=='execution' and 32 or order[count%#order+1]
    local attacker=1+count%2
    local profile=GroundStory.finishers[style]
    couplePair(drift)
    spSetUnitRulesParam(unitID,'combat_motion_finisher',style,{public=true})
    spSetUnitRulesParam(unitID,'combat_motion_finish_completed',0,{public=true})
    local one,two=beginExchange(style,attacker,label..' — '..profile.name..' — attacker '..attacker)
    storyTrack(profile.track,profile.rolls,attacker,reach)
    finishExchange(one,two)
    spSetUnitRulesParam(unitID,'combat_motion_finish_completed',1,{public=true})
    finishEncounter(actors[attacker],'finisher')
    if profile.execution then gunExecution(label,attacker) end
end
local function hurtExchange(style,attacker,label,reach,drift)
    local defender,direction=3-attacker,attacker==1 and 1 or -1
    local profile=GroundStory.hurtProfiles[style]
    releasePair()
    local home,away=drift-direction*reach*.65,drift+direction*reach*.50
    position(slots[attacker],home,0,90*direction,.18)
    position(slots[defender],away,0,-90*direction,.18)
    local one,two=beginExchange(style,attacker,label..' — '..profile.name..' — attacker '..attacker)
    spSetUnitRulesParam(unitID,'combat_motion_beat','hurt self-check exposes an opening',{public=true})
    position(slots[attacker],home+direction*reach*.35,0,90*direction,24*.033,8)
    waitBeat(24)
    spSetUnitRulesParam(unitID,'combat_motion_beat','opponent punishes the opening',{public=true})
    position(slots[defender],away+direction*reach*.30,0,-90*direction,.22,-18,direction*12)
    position(slots[attacker],home+direction*reach*.50,0,90*direction,.24,12)
    finishExchange(one,two)
    return math.max(-6,math.min(6,drift+direction*reach*.15))
end
local function paired(kind,label,focused)
    spawn(kind,2)
    for _,id in ipairs(actors) do spSetUnitRulesParam(id,'combat_motion_kind',kind,{public=true}) end
    local identity=FightingStyles.forName(kind)
    local fightingStyle=identity and FightingStyles.profiles[identity]
    encounterSpeed=fightingStyle and fightingStyle.tempo or FightingStyles.defaultTempo
    encounterActive=true
    supportUntil=nil
    spSetUnitRulesParam(unitID,'melee_speed',encounterSpeed,{public=true})
    local reach=(spGetUnitRulesParam(actors[1],'combat_motion_reach')+spGetUnitRulesParam(actors[2],'combat_motion_reach'))*.5
    announce(label..' — setup')
    armedOpening(label,reach)
    local orbit,drift=0,0
    if not focusedSequenceModes[focused] then
        local bodyHurtCount=0
        local sequence=fightingStyle and fightingStyle.sequence or {1,11,2,3,18,7,9,4,5,19,10,6}
        if focused then sequence={} end
        for _,duet in ipairs(FightingStyles.previewSequence(sequence)) do
            local style,attacker=duet.style,duet.attacker
              if style==9 or style==10 then
                linkedGrapple(style,label,attacker,reach,drift)
                if style==10 then groundStruggle(label,attacker,reach,drift) end
                if style==10 and attacker==2 then exhaustedClinch(label,1,reach,drift) end
              else
                local profile=exchanges[style]
                local contact=reach*profile.reach
                local direction=attacker==1 and 1 or -1
                local defender=3-attacker
                local attackerHome=direction*(-contact/2-1)+drift
                local defenderHome=direction*contact/2+drift
                position(slots[attacker],attackerHome,0,90*direction,.18)
                position(slots[defender],defenderHome,0,-90*direction,.18)
                local one,two=beginExchange(style,attacker,label..' — '..styles[style]..' — attacker '..attacker)
                -- Close the gap during the step/strike. Both bodies then move
                -- together on impact; the defender never recoils before contact.
                local contactFrame=profile.contactFrame or 12
                position(slots[attacker],attackerHome+direction,0,90*direction,contactFrame*.033)
                orbit=orbit+direction*(style==7 and 16 or 7)
                Turn(map.arena,Y,math.rad(orbit),.4)
                waitBeat(contactFrame)
                local shift=direction*profile.push
                position(slots[defender],defenderHome+shift,0,-90*direction,.18,-profile.rock,direction*5)
                local follow=profile.catchFrames and .25 or 1
                position(slots[attacker],attackerHome+direction+shift*follow,0,90*direction,.18,4,-direction*4)
                -- Restore the old arena's shared rocking/tumbling without
                -- independently spinning partners away from their contact line.
                Turn(map.center,Z,math.rad(direction*(style==7 and 8 or 4)),.8)
                if profile.catchFrames then
                    waitBeat(contactFrame+profile.catchFrames)
                    position(slots[attacker],attackerHome+direction+shift,0,90*direction,.3,12,-direction*9)
                    position(slots[defender],defenderHome+shift,0,-90*direction,.3,-8,direction*10)
                end
                finishExchange(one,two)
                drift=math.max(-6,math.min(6,drift+shift))
                Turn(map.center,Z,0,.8)
                if style==6 or style==18 then
                    local reaction=35 -- a heavy hook leaves the face/cheek sore
                    if style==6 then
                        bodyHurtCount=bodyHurtCount+1
                        reaction=bodyHurtCount%2==1 and 34 or 36
                    end
                    drift=hurtExchange(reaction,attacker,label,reach,drift)
                end
              end
        end
        local iteration=0
        for _,duet in ipairs(FightingStyles.previewSequence({24,25,26})) do
            iteration=iteration+1
            drift=parametricExchange(duet.style,duet.attacker,label,reach,drift,iteration)
        end
        local mass1=spGetUnitRulesParam(actors[1],'combat_motion_mass') or 100
        local mass2=spGetUnitRulesParam(actors[2],'combat_motion_mass') or 100
        if mass1==mass2 then
            for attacker=1,2 do drift=bodyCheckAssault(label,attacker,reach,drift) end
        else
            drift=bodyCheckAssault(label,mass1>mass2 and 1 or 2,reach,drift)
        end
        if focused then exhaustedClinch(label,1,reach,drift) end
    elseif focused=='hurt' then
        for _,duet in ipairs(FightingStyles.previewSequence({34,35,36})) do
            drift=hurtExchange(duet.style,duet.attacker,label,reach,drift)
        end
    end
    finishingExchange(kind,label,reach,drift)
    announce(label..' — resolved — winner retains weapon')
    Sleep(5000)
    Signal(SIG_GROUND)
    Turn(map.arena,Y,0,1); Turn(map.arena,Y,0,0)
    Turn(map.center,Z,0,1); Turn(map.center,Z,0,0)
end
local function cycle()
    SetSignalMask(SIG_CYCLE)
    while true do
      if not previewFocus then
        spawn('combat_motion_civilian',1)
        for _,loadout in ipairs({'unarmed','rifle','molotow'}) do
            position(slots[1],-2*CoverRun.distance,0,90)
            for directionIndex,speed in ipairs({1,1.6}) do
                local label = loadout=='unarmed' and 'Civilian cover run' or 'Civilian cover run ('..loadout..')'
                announce(label..' — '..speed..'x')
                local direction = directionIndex==1 and 1 or -1
                Turn(slots[1].turn,Y,math.rad(90*direction),0)
                for lap=1,4 do
                    local distance = direction*(-2+lap)*CoverRun.distance
                    local token = startMotion(actors[1],'cover',speed,nil,loadout)
                    -- Travel matches the planted foot's stride, rather than
                    -- sliding a mostly upright actor 70 units in one step cycle.
                    local info = spGetUnitPieceInfo(unitID,slots[1].move)
                    Move(slots[1].move,X,distance-info.offset[X],CoverRun.distance/(CoverRun.frames*.033/speed))
                    waitMotion(actors[1],token)
                    WaitForMove(slots[1].move,X)
                end
            end
            Sleep(5000)
        end
        position(slots[1],0,0,0)
        for repetition=1,3 do
            announce('Civilian Molotow throw — live projectile '..repetition)
            local x,_,z = spGetUnitPosition(unitID)
            local front = spGetUnitVectors(unitID)
            local tx = math.max(1,math.min(Game.mapSizeX-1,x+front[1]*120))
            local tz = math.max(1,math.min(Game.mapSizeZ-1,z+front[3]*120))
            local target = {tx,Spring.GetGroundHeight(tx,tz),tz}
            local token = startMotion(actors[1],'throw',1,target)
            waitMotion(actors[1],token); Sleep(3000)
        end
        Sleep(5000)
      end
        paired('combat_motion_civilian','Civilian close combat',previewFocus)
        paired('combat_motion_asset','Operative asset close combat',previewFocus)
        paired('combat_motion_propagator','Propagator close combat',previewFocus)
        paired('combat_motion_investigator','Investigator close combat',previewFocus)
    end
end
function script.Create()
    for _,id in pairs(map) do Hide(id) end
    -- Hidden arena geometry must not intercept a bottle released inside it.
    -- Path blocking and projectile collision are separate engine flags.
    Spring.SetUnitBlocking(unitID,false,false,false)
    Spring.SetUnitNeutral(unitID,true)
    StartThread(cycle)
end
function script.HitByWeapon() return 0 end
function script.Killed() Signal(SIG_CYCLE); cleanup(); return 0 end
