-- Run both real preview scripts in a unit-scoped coroutine scheduler. This
-- checks orchestration and release timing, not rendered contact/pose quality.
local units, threads, announcements, projectiles = {}, {}, {}, {}
local previewDefinitions
local now, current, nextThread, nextUnit = 0, nil, 0, 100
local deleted, lastThrowStart = {}, nil
local shared = {}
local armNames = {UpArm1=true,UpArm2=true,LowArm1=true,LowArm2=true}
local carryNames = {UpArm1=true,UpArm2=true,LowArm1=true,LowArm2=true,
    Hand1=true,Hand2=true,ak47=true,molotow=true}
local coverRequests = {}
local tumbles,sharedTumbles = 0,0
local storyBeats={}
local weaponDrops,withKnives={},false
local winnerRestorations=0
local impactClocks=0
local impactFrames={[18]=15,[19]=18,[20]=12,[21]=15}
for style,frame in pairs({[24]=21,[25]=24,[26]=24,[27]=18,[28]=24,[29]=27}) do impactFrames[style]=frame end
local exhaustedTravel=0
local executionShots=0
local unpack = unpack or table.unpack
local function finite(n) return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function overlap(a,b)
    while a>0 and b>0 do
        if a%2==1 and b%2==1 then return true end
        a,b=math.floor(a/2),math.floor(b/2)
    end
    return false
end
local function resume(t)
    local previous=current; current=t
    local ok,delay=coroutine.resume(t.co); assert(ok,delay)
    if coroutine.status(t.co)=='dead' then threads[t.id]=nil else t.wake=now+(delay or 0) end
    current=previous
end
local function runUntil(predicate)
    local count=0
    while not predicate() do
        local next
        for _,t in pairs(threads) do
            if not next or t.wake<next.wake or t.wake==next.wake and t.id<next.id then next=t end
        end
        assert(next,'preview unexpectedly stopped')
        now=next.wake; resume(next); count=count+1
        assert(count<100000,'preview did not make progress')
    end
end
local defs={combat_motion_test=1,combat_motion_civilian=2,combat_motion_asset=3,
    combat_motion_propagator=4,combat_motion_investigator=5}
local unitDefs={
    [1]={name='combat_motion_test',modelname='closeCombatArena.s3o'},
    [2]={name='combat_motion_civilian',modelname='civilian0_western.dae'},
    [3]={name='combat_motion_asset',modelname='operative_asset.dae'},
    [4]={name='combat_motion_propagator',modelname='operative_propagator.dae'},
    [5]={name='combat_motion_investigator',modelname='operative_investigator.DAE'},
}
local create
local function destroy(id)
    assert(units[id],'destroyed an unrelated unit')
    local parent=units[id].parent and units[units[id].parent]
    if parent then parent.capacityUsed=parent.capacityUsed-2 end
    deleted[id]=true; units[id]=nil
    for tid,t in pairs(threads) do if t.owner==id then threads[tid]=nil end end
end
local function loadIn(path,env)
    local fn
    if setfenv then fn=assert(loadfile(path)); setfenv(fn,env)
    else fn=assert(loadfile(path,'t',env)) end
    return fn()
end
local function environment(id,defID)
    local names
    if defID==1 then names={'root','center','arena','move1','move2','rot1','rot2','attach1','attach2'}
    elseif defID==2 then names={'root','center','UpBody','Head1','UpArm1','UpArm2','LowArm1','LowArm2',
        'Hand1','Hand2','UpLeg1','UpLeg2','LowLeg1','LowLeg2','Feet1','Feet2','Eye1','Eye2','molotow','ak47','Pistol','ShoppingBag','Suit1'}
    else names={'center','Torso','Head','UpArm1','UpArm2','LowArm1','LowArm2',
        'UpLeg1','UpLeg2','LowLeg1','LowLeg2','Eye1','Eye2','Gun','Pistol','Rope1'} end
    if defID>=4 then names[#names+1]='Hand1';names[#names+1]='Hand2' end
    if (withKnives==true or withKnives=='one' and id%2==0) and defID~=1 then names[#names+1]='Knife' end
    local map,reverse={},{}
    for index,name in ipairs(names) do map[name]=index; reverse[index]=name end
    local state={map=map,reverse=reverse,rules={},visible={},turns={},moves={},defID=defID,projectileCollidable=true,
        channels={turns={},moves={}}}
    units[id]=state
    local env=setmetatable({unitID=id,unitDefID=defID,UnitDefs=unitDefs,script={},GG={},
        x_axis=1,y_axis=3,z_axis=2,WeaponDefNames={molotow={id=77}},SFX={FALL=1,NO_HEATCLOUD=32},
        Game={gravity=120,gameSpeed=30,mapSizeX=4096,mapSizeZ=4096},
        GetSharedOneTimeResult=function(key)return shared[key]end,
        SetSharedOneTimeResult=function(key,value)shared[key]=value end,
        normalizedMoveScale=function()return .0254 end,
    },{__index=_G})
    state.env=env
    local function sample(channel)
        if not channel then return 0,0 end
        local remaining=math.max(0,channel.finish-now)
        if remaining==0 then return channel.target,0 end
        local fraction=(now-channel.start)/(channel.finish-channel.start)
        return channel.from+(channel.target-channel.from)*fraction,remaining
    end
    local function motion(kind,piece,axis,value,speed)
        assert(reverse[piece],'invalid piece')
        assert(not state.armLock or not carryNames[reverse[piece]],'armed cover gait broke the weapon grip')
        assert(axis>=1 and axis<=3 and finite(value) and finite(speed) and speed>=0,'invalid motion')
        if kind=='turns' and armNames[reverse[piece]] and speed==0 and value~=0 then
            local queued=state.channels.turns[piece] and state.channels.turns[piece][axis]
            assert(queued and math.abs((queued.target-value+math.pi)%(2*math.pi)-math.pi)<1e-6,
                'zero-speed guard left a different queued arm destination')
        end
        local arena=state.parent and units[state.parent]
        local contact=arena and impactFrames[arena.rules.melee_style]
        if contact and state.previewMode=='melee' and arena.rules.melee_attacker~=id
            and kind=='turns' and axis==1 and (reverse[piece]=='Head' or reverse[piece]=='Head1')
            and value>math.rad(25) then
            local impact=arena.rules.melee_start_frame+math.ceil(contact/arena.rules.melee_speed)
            assert(math.floor(now*.03+1e-6)>=impact,'native frame rounding made recoil precede impact')
            impactClocks=impactClocks+1
        end
        state[kind][piece]=state[kind][piece] or {}; state[kind][piece][axis]=value
        if defID==1 and kind=='turns' and reverse[piece]=='arena' then
            assert(axis==2,'arena circling used actor Z-up alias')
        end
        if defID==1 and kind=='turns' and reverse[piece]:find('rot') and axis==1 and math.abs(value)>1.2 then
            tumbles=tumbles+1
        end
        if defID==1 and kind=='turns' and reverse[piece]=='center' and axis==3 and math.abs(value)>1 then
            sharedTumbles=sharedTumbles+1
        end
        local channels=state.channels[kind]
        channels[piece]=channels[piece] or {}
        local origin=sample(channels[piece][axis])
        local delta=value-origin
        if kind=='turns' then delta=(delta+math.pi)%(2*math.pi)-math.pi end
        local duration=speed==0 and 0 or math.abs(delta)/speed*1000
        channels[piece][axis]={from=origin,target=origin+delta,start=now,finish=now+duration}
    end
    env.Turn=function(...)motion('turns',...)end
    env.Move=function(...)motion('moves',...)end
    env.Hide=function(p)assert(reverse[p]);state.visible[p]=nil end
    env.Show=function(p)
        assert(reverse[p]);assert(state.rules['combat_motion_lost_'..reverse[p]]~=1,'lost weapon reappeared')
        state.visible[p]=true
    end
    env.Explode=function(p,flags)
        assert(state.visible[p],'dropped weapon was not held visibly')
        assert(flags==env.SFX.FALL+env.SFX.NO_HEATCLOUD,'weapon loss caused an explosion')
        weaponDrops[#weaponDrops+1]={owner=id,name=reverse[p]}
    end
    local function wait(kind,piece,axis)
        local channels=state.channels[kind][piece]
        local _,remaining=sample(channels and channels[axis])
        if remaining>0 then return coroutine.yield(remaining) end
    end
    env.WaitForTurn=function(piece,axis)return wait('turns',piece,axis)end
    env.WaitForMove=function(piece,axis)return wait('moves',piece,axis)end
    env.Sleep=function(ms)
        assert(finite(ms) and ms>=0)
        if state.previewMode=='melee' or state.previewMode=='draw' or defID==1 and state.rules.melee_style then
            ms=math.max(1,math.floor(ms*.03+1e-6))*1000/30
        end
        return coroutine.yield(ms)
    end
    env.SetSignalMask=function(mask)assert(current);current.mask=mask end
    env.Signal=function(mask)
        for tid,t in pairs(threads) do if t.owner==id and overlap(t.mask,mask) then threads[tid]=nil end end
    end
    env.StartThread=function(fn,...)
        nextThread=nextThread+1
        local args={...}
        local t={id=nextThread,owner=id,mask=current and current.owner==id and current.mask or 0,wake=now}
        t.co=coroutine.create(function()fn(unpack(args))end);threads[t.id]=t;resume(t)
    end
    env.include=function(file)
        if file=='lib_OS.lua' or file=='lib_Animation.lua' then return end
        return loadIn('scripts/'..file,env)
    end
    env.Spring={
        GetUnitPieceMap=function(who)return units[who].map end,
        GetUnitPieceInfo=function(who,p)
            local s=units[who];local name=s.reverse[p];assert(name)
            local children={}
            if name=='center' then for _,n in ipairs(names)do if n~='center' and n~='root' then children[#children+1]=n end end end
            local offset={0,0,0}
            if name:find('LowArm') or name:find('Hand') then offset={1,0,0} end
            if name:find('UpLeg') then offset={0,0,-2} end
            if name:find('LowLeg') then offset={0,0,-6} end
            if name:find('Feet') then offset={0,0,-8} end
            return {offset=offset,children=children,min={1,0,0},max={2,0,0}}
        end,
        GetUnitPieceMatrix=function(who,p)
            local name=units[who].reverse[p]
            local x=name:find('LowArm') and 4 or name:find('Hand') and 8 or 0
            local y=name:find('Head') and 24 or name:find('UpLeg') and -2 or name:find('LowLeg') and -8 or name:find('Feet') and -16 or 0
            return 1,0,0,0,0,1,0,0,0,0,1,0,x,y,0,1
        end,
        GetUnitPiecePosDir=function(who,p)
            local owner=units[who]
            if owner.defID==1 then
                error('carrier support must use attachment origins, not emitter vertices')
            end
            if owner.previewMode=='execution' then
                assert(owner.rules.combat_motion_result=='winner','loser fired the execution shot')
                assert(owner.rules.combat_motion_weapon=='firearm' and owner.visible[p],'execution firearm was not recovered')
                local arena=units[owner.parent]
                local x,y,z=env.Spring.GetUnitPosition(arena.rules.melee_defender)
                return x,y+20,z,0,-1,0
            end
            assert(p==units[who].map.molotow,'projectile did not originate at held bottle')
            assert(units[who].visible[p],'bottle was hidden before release')
            for axis=1,3 do
                assert(units[who].moves[p][axis]==0,'cover grip offset leaked into the throw')
                assert(units[who].turns[units[who].map.Hand2][axis]==0,'cover wrist pose leaked into the throw')
            end
            return 500,20,500,0,0,1
        end,
        SetUnitRulesParam=function(who,key,value)
            local actor=assert(units[who]);local previous=actor.rules[key];actor.rules[key]=value
            if key=='melee_style' and value>=34 and value<=36 then
                if previous==18 then assert(value==35,'head hook caused an unrelated stomach check') end
                if previous==6 then assert(value==34 or value==36,'body shot caused an unrelated face check') end
            end
            if key=='combat_motion_result' then
                local armAngles=0
                for _,name in ipairs({'UpArm1','UpArm2','LowArm1','LowArm2'})do
                    for _,angle in pairs(actor.turns[actor.map[name]] or {})do armAngles=armAngles+math.abs(angle) end
                end
                assert(armAngles>.5,'resolved fighter returned to the T-pose')
            end
            if key=='combat_motion_beat' then
                storyBeats[value]=true
                if value=='opponent punishes the opening' then
                    assert(math.floor(now*.03)==actor.rules.melee_start_frame+math.ceil(24/actor.rules.melee_speed),
                        'punishment moved away from its shared contact frame')
                end
            end
            if key=='combat_motion_result' and value=='winner' then
                assert(actor.rules.combat_motion_encounter_active==0,'winner restored before encounter ended')
                assert(actor.rules.combat_motion_weapon~='unarmed','winner lost its firearm permanently')
                winnerRestorations=winnerRestorations+1
                if actor.rules.combat_motion_resolution=='finisher' then
                    assert(units[actor.parent].rules.combat_motion_finish_completed==1,
                        'winner restored its weapon before the finisher ended')
                end
            end
            if key=='combat_motion_clip' and value:find('GROUND_KNIFE',1,true) then
                assert(actor.rules.combat_motion_weapon=='knife','lost knife still drove ground attack animation')
            end
            if key=='combat_motion_done' and value~=0 and (actor.previewMode=='melee' or actor.previewMode=='draw') then actor.lastMeleeDone=now end
            if key=='combat_motion_loadout' and actor.previewMode=='cover' then
                assert(not actor.visible[actor.map.ak47] == (value~='rifle'),'incorrect rifle visibility')
                assert(not actor.visible[actor.map.molotow] == (value~='molotow'),'incorrect bottle visibility')
                actor.armLock=value~='unarmed'
                coverRequests[value]=(coverRequests[value] or 0)+1
            end
        end,
        GetUnitRulesParam=function(who,key)return units[who] and units[who].rules[key]end,
        ValidUnitID=function(who)return units[who]~=nil end,
        GetUnitIsDead=function(who)return not units[who]end,
        GetGameFrame=function()return math.floor(now*.03)end,
        GetUnitTeam=function()return 0 end,
        GetUnitPosition=function(who)
            local actor=units[who]
            local parent=actor.parent and units[actor.parent]
            if parent then
                local channel=parent.channels.moves[actor.attachmentMove]
                local height=sample(channel and channel[2])
                return (parent.x or 500),height,(parent.z or 500)
            end
            return actor.x or 500,0,actor.z or 500
        end,
        GetUnitsInRectangle=function()return {}end,
        MoveCtrl={Enable=function(who)units[who].moveControlled=true end,
            Disable=function(who)units[who].moveControlled=false end,
            SetVelocity=function()end,
            SetPosition=function(who,x,y,z)
                local actor=units[who]
                assert(actor.moveControlled,'arena moved without motion ownership')
                assert(actor.rules.melee_style==17,'unexpected travel outside exhausted clinch')
                exhaustedTravel=exhaustedTravel+math.sqrt((x-(actor.x or 500))^2+(z-(actor.z or 500))^2)
                actor.x,actor.z=x,z
            end},
        GetUnitVectors=function()return {0,0,1},{0,1,0},{-1,0,0}end,
        GetUnitHeight=function()return 28 end,
        GetUnitTransporter=function(who)return units[who].parent end,
        GetGroundHeight=function()return 0 end,
        SetUnitBlocking=function(who,blocking,solid,projectiles)
            -- Omitting the fourth argument preserves engine projectile collision.
            if projectiles~=nil then units[who].projectileCollidable=projectiles end
        end,
        SetUnitNeutral=function()end,SetUnitNoSelect=function()end,
        CreateUnit=function(kind)return create(kind)end,
        DestroyUnit=destroy,
        UnitAttach=function(parent,child,p)
            assert(units[parent].map.attach1==p or units[parent].map.attach2==p)
            -- The installed engine consumes two capacity units per fixture
            -- actor; capacity is not simply a passenger count.
            local carrier=units[parent]
            carrier.capacityUsed=carrier.capacityUsed or 0
            if carrier.capacityUsed+2>previewDefinitions.combat_motion_test.transportCapacity then return end
            carrier.capacityUsed=carrier.capacityUsed+2
            units[child].parent=parent
            units[child].attachmentMove=p==carrier.map.attach1 and carrier.map.move1 or carrier.map.move2
        end,
        PlaySoundFile=function(path)
            assert(path=='sounds/weapons/molotow/throw.ogg' or path=='sounds/weapons/pistol/operativepistol1.ogg')
        end,
        SpawnCEG=function(name,x,y,z,dx,dy,dz)
            assert(name=='gunmuzzle' or name=='pistolmuzzle')
            local actor=units[id];local arena=units[actor.parent]
            assert(arena.rules.combat_motion_winner==id and actor.rules.combat_motion_encounter_active==0)
            assert(math.floor(now*.03)==arena.rules.melee_start_frame+math.ceil(42/arena.rules.melee_speed),
                'execution shot drifted from paired recoil')
            assert(dy<0 and finite(dx) and finite(dz),'execution muzzle did not point down')
            executionShots=executionShots+1
        end,
        SpawnProjectile=function(weapon,params)
            assert(weapon==77,'not the real Molotow weapon')
            assert(lastThrowStart and now-lastThrowStart==34*33,'release is not synced to forward throw stroke')
            assert(params.pos[1]==500 and params.pos[2]==20 and params.pos[3]==500)
            assert(params.speed[3]>0 and params.gravity<0 and params.ttl==180)
            for _,v in ipairs(params.speed)do assert(finite(v))end
            -- The real arena has radius 20 and midpoint Y=10. The hand starts
            -- inside it: nonblocking pathfinding alone cannot prevent a hit.
            local x,y,z=unpack(params.pos)
            local vx,vy,vz=unpack(params.speed)
            for frame=0,45 do
                for who,actor in pairs(units) do
                    if who~=params.owner and actor.defID==1 and actor.projectileCollidable then
                        assert((x-500)^2+(y-10)^2+(z-500)^2>20^2,'bottle hit invisible preview arena')
                    end
                end
                if frame==45 then
                    assert(math.abs(y)<.001 and math.abs(z-620)<.001,'bottle missed distant landing point')
                else
                    assert(y>0,'bottle struck ground before completing its arc')
                    vy=vy+params.gravity;x,y,z=x+vx,y+vy,z+vz
                end
            end
            projectiles[#projectiles+1]=params;return #projectiles
        end,
        Echo=function(label)
            announcements[#announcements+1]={text=label,time=now}
            if label:find('Molotow throw',1,true)then lastThrowStart=now end
        end,
        UnitScript={GetScriptEnv=function(who)return units[who].env end,
            GetPieceRotation=function(p)
                local channels=state.channels.turns[p]
                return sample(channels and channels[1]),sample(channels and channels[2]),sample(channels and channels[3])
            end,
            GetPieceTranslation=function(p)
                local channels=state.channels.moves[p]
                return sample(channels and channels[1]),sample(channels and channels[2]),sample(channels and channels[3])
            end,
            CallAsUnit=function(who,fn,...)
                local actor=units[who]
                local args={...}
                if fn==actor.env.previewMotion then
                    actor.previewMode=args[1]
                    if args[1]=='melee' and actor.lastMeleeDone then
                        assert(now-actor.lastMeleeDone<=34,'fighters were given an idle gap between exchanges')
                    end
                    if args[1]~='cover' or args[6]~=actor.rules.combat_motion_loadout then actor.armLock=false end
                end
                return fn(...)
            end},
    }
    return env
end
create=function(kind)
    nextUnit=nextUnit+1;local id=nextUnit
    local defID=assert(defs[kind]);local env=environment(id,defID)
    loadIn('scripts/'..(defID==1 and 'combat_motion_test_script.lua' or 'combat_motion_actor_script.lua'),env)
    env.script.Create();return id
end
previewDefinitions=loadIn('units/shared/combat_motion_test.lua',setmetatable({lowerkeys=function(t)return t end},{__index=_G}))
local stage=create('combat_motion_test')
runUntil(function()
    local cycles=0
    for _,entry in ipairs(announcements) do
        if entry.text:find('Civilian cover run — 1x',1,true) then cycles=cycles+1 end
    end
    return cycles==2
end)
assert(now<480000,'expanded four-style preview cycle took too long')
assert(exhaustedTravel>40,'exhausted clinches failed to carry the arenas across the ground')
assert(#projectiles==3,'expected one real projectile for each of three throws')
local cases={}
for _,entry in ipairs(announcements)do cases[entry.text:match('%] (.*)')]=true end
for _,kind in ipairs({'Civilian','Operative asset','Propagator','Investigator'}) do
    local finish=(kind=='Operative asset' or kind=='Investigator') and 'neck-twist finish' or 'strangling finish'
    assert(cases[kind..' close combat — '..finish..' — attacker 1'],'missing terminal duet')
    for _,name in ipairs({'slipping straight','raking body hook','driving palm','body-check assault','grounded body kick','elbow drop'}) do
        for role=1,2 do assert(cases[kind..' close combat — '..name..' — attacker '..role],'missing parametric duet: '..name) end
    end
    for _,name in ipairs({'jab','cross','hook','elbow','shove','body','clinch','chokehold','throw','elbow check','heavy hook','driving kick'})do
        for role=1,2 do assert(cases[kind..' close combat — '..name..' — attacker '..role])end
    end
end
assert(tumbles>=12,'both rigs must tumble and fight on the ground')
assert(sharedTumbles>=4,'pair never tumbled around its shared grapple pivot')
assert(impactClocks>=16,'missing contact-clock checks across character styles')
for _,cue in ipairs({'retreat','failed rise','reversal','counter pressure','floor counter contact','land outside reach',
    'catch breath','deny separation','break the clinch'})do
    assert(storyBeats[cue],'missing dramatic cue: '..cue)
end
assert(#weaponDrops==8,'each fighter must lose its starting firearm')
for _,kind in ipairs({'Civilian','Operative asset','Propagator','Investigator'}) do
    assert(cases[kind..' close combat — firearm rush and disarm'])
    assert(cases[kind..' close combat — exhausted clinch'])
    for role=1,2 do
        assert(cases[kind..' close combat — ground struggle — attacker '..role])
        assert(cases[kind..' close combat — ground recovery — attacker '..role])
    end
end
assert(cases['Civilian cover run — 1x'] and cases['Civilian cover run — 1.6x'])
for _,loadout in ipairs({'rifle','molotow'}) do
    assert(cases['Civilian cover run ('..loadout..') — 1x'])
    assert(cases['Civilian cover run ('..loadout..') — 1.6x'])
    assert(coverRequests[loadout]==8,'armed cover did not complete all strides')
end
assert(cases['Operative asset close combat — original fight — attacker 1'])
-- Killing the owner immediately removes its current pair, with no strays.
units[stage].env.script.Killed();destroy(stage)
assert(next(units)==nil,'actor leaked after stage death')
assert(next(threads)==nil,'animation thread leaked after death')
-- Installed preview rigs lack knife pieces. Exercise both-knife and mixed
-- inventories with explicit fixture pieces, never with an invisible weapon.
for _,fixture in ipairs({{mode=true,knives=8},{mode='one',knives=4}}) do
    withKnives=fixture.mode
    local firstAnnouncement,firstDrop=#announcements+1,#weaponDrops+1
    local started=now
    local owner=create('combat_motion_test')
    runUntil(function()
        local cycles=0
        for i=firstAnnouncement,#announcements do
            if announcements[i].text:find('Civilian cover run — 1x',1,true) then cycles=cycles+1 end
        end
        return cycles==2
    end)
    assert(now-started<480000,'expanded armed four-style preview cycle stalled')
    local knives,guns=0,0
    for i=firstDrop,#weaponDrops do
        if weaponDrops[i].name=='Knife' then knives=knives+1 else guns=guns+1 end
    end
    assert(knives==fixture.knives and guns==8,'inventory loss did not match actual starting props')
    units[owner].env.script.Killed();destroy(owner)
    assert(next(units)==nil and next(threads)==nil,'armed/ground preview leaked after cleanup')
end
withKnives=false
assert(winnerRestorations==12,'completed preview encounters did not restore their winners')
-- A sniper removes one actor mid-fight; resolve the survivor without waiting
-- for the choreography. Old loss callbacks cannot disarm the winner afterwards.
local interrupted=create('combat_motion_test')
runUntil(function()
    local children={}
    for id,actor in pairs(units)do if actor.parent==interrupted then children[#children+1]=id end end
    if #children~=2 then return false end
    return units[children[1]].rules.combat_motion_weapon=='unarmed'
       and units[children[2]].rules.combat_motion_weapon=='unarmed'
end)
local fighters={}
for id,actor in pairs(units)do if actor.parent==interrupted then fighters[#fighters+1]=id end end
local survivor,casualty=fighters[1],fighters[2]
destroy(casualty)
assert(units[interrupted].env.previewResolveEncounter(survivor,'sniper'))
assert(units[survivor].rules.combat_motion_result=='winner')
assert(units[survivor].rules.combat_motion_weapon~='unarmed')
assert(not units[survivor].env.previewDropWeapon(),'post-fight callback disarmed the winner')
assert(not units[interrupted].env.previewResolveEncounter(survivor,'sniper'),'resolution ran twice')
local settledAt=now+2500
runUntil(function()return now>=settledAt end)
for _,thread in pairs(threads)do
    assert(thread.owner~=interrupted or not overlap(thread.mask or 0,2),
        'resolved arena kept its per-frame ground-support job alive')
end
units[interrupted].env.script.Killed();destroy(interrupted)
assert(next(units)==nil and next(threads)==nil,'interrupted encounter leaked')
-- Reclaim bypasses Killed: the actors must notice the missing owner themselves.
local second=create('combat_motion_test');destroy(second)
runUntil(function()return next(units)==nil end)
assert(next(threads)==nil,'watchdog leaked after owner reclaim')
-- Definitions must remain non-gameplay helpers, and assets must exist.
for name,def in pairs(previewDefinitions)do
    assert(def.category=='NOTARGET' and not def.canAttack and not def.weapons)
    for _,path in ipairs({'objects3d/'..def.objectName,def.customParams.normaltex,'scripts/'..def.script})do
        local f=assert(io.open(path),path);f:close()
    end
end
-- Focused preview enters the new moves immediately. A heavier second actor
-- initiates the tackle, and removing the stage during the travelling clinch
-- relinquishes MoveCtrl and stops every actor/support coroutine.
unitDefs[1].customParams={combat_motion_focus='parametric'}
local focused=create('combat_motion_test')
unitDefs[1].customParams=nil
runUntil(function()return units[focused].rules.melee_style==24 end)
local pair={}
for id,actor in pairs(units)do if actor.parent==focused then pair[#pair+1]=id end end
table.sort(pair)
units[pair[2]].rules.combat_motion_mass=160
runUntil(function()return units[focused].rules.melee_style==27 end)
assert(units[focused].rules.melee_attacker==pair[2],'lighter actor initiated the mass-driven assault')
runUntil(function()return units[focused].rules.melee_style==17 end)
assert(units[focused].moveControlled,'exhausted clinch did not own arena movement')
units[focused].env.script.Killed()
assert(not units[focused].moveControlled,'interrupted clinch retained MoveCtrl')
destroy(focused)
assert(next(units)==nil and next(threads)==nil,'focused preview leaked after interrupted clinch')
assert(previewDefinitions.combat_motion_test_parametric.customParams.combat_motion_focus=='parametric')
assert(previewDefinitions.combat_motion_test_finishers.customParams.combat_motion_focus=='finishers')
assert(storyBeats['hurt self-check exposes an opening'] and storyBeats['opponent punishes the opening'],
    'hurt reactions did not invite a counterattack')
assert(previewDefinitions.combat_motion_test_hurt.customParams.combat_motion_focus=='hurt')
-- Three focused cycles cover all finishes and both winning slots on every rig.
unitDefs[1].customParams={combat_motion_focus='finishers'}
local finishStage=create('combat_motion_test')
unitDefs[1].customParams=nil
local restoredBefore=winnerRestorations
local finishCases={}
runUntil(function()
    local stageState=units[finishStage]
    local style=stageState.rules.melee_style
    if style==30 or style==31 or style==32 then
        local actor=units[stageState.rules.melee_attacker]
        finishCases[actor.defID..':'..style]=true
    end
    return winnerRestorations==restoredBefore+12 and stageState.rules.melee_style==33
        and stageState.rules.combat_motion_execution_done==1
end)
for defID=2,5 do for _,style in ipairs({30,31,32}) do
    assert(finishCases[defID..':'..style],'focused preview skipped a finisher/rig combination')
end end
units[finishStage].env.script.Killed();destroy(finishStage)
assert(next(units)==nil and next(threads)==nil,'finisher preview leaked after cleanup')
assert(executionShots==4,'each rig must fire exactly once in the gun-finisher cycle')
-- A decided fight can cancel its gun animation without awarding victory to
-- the loser or allowing a delayed shot after the shooter has disappeared.
unitDefs[1].customParams={combat_motion_focus='execution'}
local gunStage=create('combat_motion_test')
unitDefs[1].customParams=nil
runUntil(function()return units[gunStage].rules.melee_style==33 end)
local winner=units[gunStage].rules.melee_attacker
local loser=units[gunStage].rules.melee_defender
assert(not units[loser].env.previewReadyExecution(),'loser recovered a firearm')
local shotsBefore=executionShots
destroy(winner)
assert(units[gunStage].env.previewResolveEncounter(loser,'sniper'))
local stoppedAt=now+4000
runUntil(function()return now>=stoppedAt end)
assert(executionShots==shotsBefore,'cancelled execution still fired')
assert(units[loser].rules.combat_motion_result=='loser','execution cancellation revived the defeated actor')
units[gunStage].env.script.Killed();destroy(gunStage)
assert(next(units)==nil and next(threads)==nil,'cancelled execution leaked')
-- External intervention must cancel either finisher, including removal of
-- the apparent winner. No delayed terminal callback may resolve it again.
for _,style in ipairs({30,31}) do
    unitDefs[1].customParams={combat_motion_focus='finishers'}
    local owner=create('combat_motion_test')
    unitDefs[1].customParams=nil
    runUntil(function()return units[owner].rules.melee_style==style end)
    local victim=units[owner].rules.melee_attacker
    local survivor=units[owner].rules.melee_defender
    local before=winnerRestorations
    destroy(victim)
    assert(units[owner].env.previewResolveEncounter(survivor,'sniper'))
    local settle=now+6000
    runUntil(function()return now>=settle end)
    assert(winnerRestorations==before+1,'interrupted finisher resolved more than once')
    assert(units[survivor].rules.combat_motion_result=='winner')
    assert(units[owner].rules.combat_motion_finish_completed==0,'cancelled finisher completed later')
    units[owner].env.script.Killed();destroy(owner)
    assert(next(units)==nil and next(threads)==nil,'interrupted finisher leaked')
end
print('PASS: full/focused cycles, mass-driven tackles, both/mixed knives, grounded assaults, travelling clinch, winner/sniper restoration, bottle flight, cleanup')
unitDefs[1].customParams={combat_motion_focus='hurt'}
local hurtStage=create('combat_motion_test')
unitDefs[1].customParams=nil
local hurtCases={}
runUntil(function()
    local stageState=units[hurtStage]
    local style=stageState.rules.melee_style
    if style and style>=34 and style<=36 then
        hurtCases[style..':'..stageState.rules.melee_attacker]=true
    end
    return stageState.rules.melee_style==30
end)
local count=0
for _ in pairs(hurtCases) do count=count+1 end
assert(count==6,'focused hurt preview skipped a reaction or actor role')
units[hurtStage].env.script.Killed();destroy(hurtStage)
assert(next(units)==nil and next(threads)==nil,'hurt preview leaked after cleanup')
print('PASS: focused hurt reaction zoo covers every reaction for both actors')
