-- Inspect the generated tracks, not only the stage's cue labels. These checks
-- catch mirrored lower bodies and recoil that anticipates a heavy impact.
local function include(name)return dofile('scripts/'..name)end
local function retarget(_,upper,lower)
    local function degrees(v)return {v[1]*90,v[2]*90,v[3]*90}end
    return degrees(upper),degrees(lower)
end
local bank={}
local story=include('animations_melee_ground_story.lua')
story.register(bank,retarget,{1,2,3})
-- At least one partner stays down throughout each interval, including the
-- transfer of advantage. A midpoint with two standing bodies caused the
-- visible pop upright between the fall and the recovery.
for i=2,#story.ground do
    local prior,cue=story.ground[i-1],story.ground[i]
    assert(prior.ar[1]<=-65 and cue.ar[1]<=-65 or prior.dr[1]<=-65 and cue.dr[1]<=-65,
        'ground exchange passes through two upright postures')
end
for _,cue in ipairs(story.recover)do
    if cue.time<=45 then assert(cue.ar[1]<=-80,'recovery rises before the roll and floor counter') end
end
include('animations_melee_heavy_impacts.lua').register(bank,retarget,{1,2,3})
local function angle(frame,piece,axis)
    for _,command in ipairs(frame.commands)do
        if command.p==piece and command.a==axis then return math.deg(command.t)end
    end
    error('missing pose channel: '..piece)
end
local attack,defend=bank.MELEE_GROUND_ATTACK,bank.MELEE_GROUND_DEFEND
local unequalLegs,unequalArms=0,0
for beat=1,#attack-1 do
    assert(attack[beat].time==defend[beat].time,'partners lost their shared timeline')
    if math.abs(angle(attack[beat],'UpLeg1',1)-angle(defend[beat],'UpLeg1',1))>25 then unequalLegs=unequalLegs+1 end
    if math.abs(angle(attack[beat],'LowArm1',2)-angle(defend[beat],'LowArm1',2))>20 then unequalArms=unequalArms+1 end
end
assert(unequalLegs>=4,'ground lower bodies became mirrored again')
assert(unequalArms>=3,'ground partners no longer have distinct arm actions')
-- Empty-hand, retained-knife and evasive tracks may swap at any key after a
-- disarm. The new track must retain both role and exact key times.
for _,name in ipairs({'GROUND_KNIFE','GROUND_EVADE'})do
    for _,role in ipairs({'ATTACK','DEFEND'})do
        local clip=bank['MELEE_'..name..'_'..role]
        assert(#clip==#attack)
        for beat=1,#clip do assert(clip[beat].time==attack[beat].time)end
    end
end
local contacts={HEAVY_HOOK=15,DRIVING_KICK=18}
for name,contact in pairs(contacts)do
    local clip=bank['MELEE_'..name..'_DEFEND']
    local reacted=false
    for i,frame in ipairs(clip)do
        if clip[i+1] then
            local recoil=angle(frame,'Head',1)
            if frame.time<contact then assert(recoil==0,'defender flinched before contact')
            elseif recoil>25 then reacted=true end
        end
    end
    assert(reacted,'heavy impact lacks a readable head/body reaction')
end
local kick=bank.MELEE_DRIVING_KICK_ATTACK
assert(angle(kick[2],'LowLeg1',1)-angle(kick[3],'LowLeg1',1)>90,'kick never extends from its chamber')
local exhausted=bank.MELEE_EXHAUSTED_ATTACK
local defended=bank.MELEE_EXHAUSTED_DEFEND
assert(exhausted[#exhausted].time>=90,'exhausted clinch is too brief to read')
for _,name in ipairs({'THROW','CHOKEHOLD','RECOVER'})do
    local a,d=bank['MELEE_'..name..'_ATTACK'],bank['MELEE_'..name..'_DEFEND']
    assert(a and d and #a==#d)
    for i=1,#a do assert(a[i].time==d[i].time,'grapple partners lost the contact clock')end
    assert(a[#a].time>=60,'paired grapple/recovery rushed through its support phase')
    assert(math.abs(angle(a[2],'UpLeg1',1)-angle(d[2],'UpLeg1',1))>5,
        'grapple participants no longer use opposing support legs')
end
local recovery=bank.MELEE_RECOVER_ATTACK
assert(story.recover[7].a=='plant' and story.recover[8].a=='pushUp',
    'recovery lost its separate planted support and push-off phases')
assert(angle(recovery[2],'LowLeg1',1)-angle(recovery[3],'LowLeg1',1)>90,
    'floor counter never extends from its chamber')
local sweep=bank.MELEE_RECOVER_SWEEP_ATTACK
assert(angle(sweep[3],'UpLeg1',3)-angle(recovery[3],'UpLeg1',3)>45,
    'leg sweep is indistinguishable from the floor kick')
for i,frame in ipairs(bank.MELEE_RECOVER_DEFEND)do
    if frame.time<24 and frame.commands[1] then
        assert(angle(frame,'Head',1)<25,'pursuer recoiled before the floor counter landed')
    end
end
assert(math.abs(angle(exhausted[1],'Torso',1)-angle(defended[1],'Torso',1))>3,'breathing became synchronized')
local styles=include('lib_melee_fighting_styles.lua')
assert(styles.forName('operativepropagator')=='survivor')
assert(styles.forName('operativeinvestigator')=='military')
assert(styles.forName('operativeasset')=='asset')
assert(styles.profiles.asset.tempo>styles.profiles.military.tempo)
assert(styles.profiles.military.tempo>styles.profiles.survivor.tempo)
for key in pairs(styles.profiles)do
    for previous=0,8 do
        local choices={}
        -- Enumerate weighted RNG outcomes: preferences must not remove any
        -- legacy move, nor reintroduce immediate repetitions.
        local count
        styles.choose(key,previous,function(_,last)count=last;return 1 end)
        for i=1,count do
            local chosen=styles.choose(key,previous,function()return i end)
            assert(chosen~=previous,'identity repeated its previous move')
            choices[chosen]=true
        end
        for move=1,8 do if move~=previous then assert(choices[move],'style removed a legacy exchange')end end
    end
    local styled={}
    include('animations_melee_ground_story.lua').register(styled,styles.retarget(retarget,key),{1,2,3})
    styles.apply(styled,key,{1,2,3})
    local defended=styled.MELEE_GROUND_DEFEND
    assert(angle(defended[1],'Head',1)>25,'trained identity lost its desperate reaction')
end
print('PASS: asymmetric ground tracks, adaptive knife roles, impact-first recoil, kick extension, contested breathing lull')

for style,name in pairs({[30]='FINISH_STRANGLE',[31]='FINISH_NECK_TWIST'}) do
    local profile=story.finishers[style]
    local a,d=bank['MELEE_'..name..'_ATTACK'],bank['MELEE_'..name..'_DEFEND']
    assert(#a==#d and #a==#profile.track and #a==#profile.rolls)
    for i=1,#a do
        assert(a[i].time==d[i].time and a[i].time==profile.track[i].time,'finisher duet lost shared clock')
        for _,clip in ipairs({a,d}) do for _,command in ipairs(clip[i].commands) do
            assert(command.t==command.t and command.s>0 and command.s<100,'invalid finisher channel')
        end end
    end
    assert(profile.track[#d].dr[1]==-90,'defeated fighter rose at end of finisher')
    assert(profile.track[#d-1].release and profile.track[#d].release,'finisher never lets go')
    for _,part in ipairs({'Torso','Head','UpArm1','UpArm2','LowArm1','LowArm2','UpLeg1','UpLeg2','LowLeg1','LowLeg2'}) do
        for axis=1,3 do
            assert(angle(d[#d-2],part,axis)==angle(d[#d-1],part,axis),'defeated body did not settle')
        end
    end
end
for _,frame in ipairs(bank.MELEE_FINISH_NECK_TWIST_DEFEND) do
    if frame.time<36 then assert(angle(frame,'Head',2)==0,'neck reacted before the paired turn') end
end
assert(story.strangle[#story.strangle].time>story.neckTwist[#story.neckTwist].time,
    'struggling finish lost its longer resistance phase')
print('PASS: synchronized finishers, contact-first turn, release and terminal defeat poses')
local execution=bank.MELEE_FINISH_EXECUTION_DEFEND
for i,frame in ipairs(execution) do
    if frame.time<story.executionShotFrame then
        assert(angle(frame,'Torso',1)==2,'execution victim reacted before the shot')
    end
end
assert(angle(execution[4],'Torso',1)==-6,'execution shot lacks synchronized reaction')
assert(angle(execution[#execution-1],'Torso',1)==2,'execution victim failed to settle')
assert(bank.MELEE_FINISH_EXECUTION_ATTACK[#execution].time==execution[#execution].time)
print('PASS: execution aims before firing and both roles share recoil and settle timing')
for _,sequence in ipairs({{1,11,2,3,18,7,9,4,5,19,10,6},styles.profiles.asset.sequence,
        styles.profiles.survivor.sequence,styles.profiles.military.sequence,{24,25,26}}) do
    local seen={}
    local queue=styles.previewSequence(sequence)
    assert(#queue==2*#sequence,'counter ordering deleted demonstrations')
    for i,duet in ipairs(queue) do
        local key=duet.style..':'..duet.attacker
        seen[key]=(seen[key] or 0)+1
        if i>1 then
            assert(queue[i-1].style~=duet.style,'same move immediately counters itself')
            local hooks={[3]=true,[18]=true,[25]=true}
            assert(not (hooks[queue[i-1].style] and hooks[duet.style]),'hook counters another hook')
        end
    end
    for _,style in ipairs(sequence) do for role=1,2 do
        assert(seen[style..':'..role]==1,'counter ordering lost or duplicated a role/move')
    end end
end
for _,profile in pairs(story.hurtProfiles) do
    local a,d=bank['MELEE_'..profile.bank..'_ATTACK'],bank['MELEE_'..profile.bank..'_DEFEND']
    assert(a[#a].time==48 and d[#d].time==48)
    for i,frame in ipairs(d) do
        assert(frame.time==a[i].time,'hurt/punish partners lost the shared clock')
        if frame.time<24 then assert(angle(frame,'Head',1)<=24,'punishment recoil precedes contact') end
    end
    assert(angle(d[4],'Head',1)==32,'opponent did not punish the exposed opening')
    assert(angle(a[3],'Torso',1)>15,'opponent stood idle while the injured fighter checked the hit')
end
print('PASS: contrasting counters preserve all moves; three hurt checks invite synchronized punishment')
