-- Shared dramatic cues keep carrier motion and both actor tracks in phase.
-- ATTACK/DEFEND identify the original roles; the defender takes over halfway.
local M={}
local parts={'Torso','Head','UpArm1','UpArm2','LowArm1','LowArm2',
    'UpLeg1','UpLeg2','LowLeg1','LowLeg2'}
local grips={
    hold={{.20,-.90,.32},{-.35,-.84,.42}},
    cover={{.22,-.38,-.72},{-.12,-.24,.96}},
    check={{.30,-.85,.35},{-.18,.20,.96}},
    reach={{.18,-.94,-.28},{-.08,-.98,-.10}},
    post={{.48,-.35,-.80},{.12,-.40,-.90}},
    tuck={{.25,-.30,-.90},{-.14,-.82,.54}},
    blade={{.28,-.60,-.75},{-.12,-.86,.49}},
    collar={{.20,-.50,.84},{-.30,-.82,.48}},
    frame={{.48,-.62,-.42},{-.10,-.95,.18}},
    wrist={{.35,-.65,-.48},{-.24,-.92,.30}},
    rest={{.15,-.08,-.98},{-.12,-.12,-.98}},
    headHold={{.22,-.72,.65},{-.20,-.94,.26}},
    headTurn={{.42,-.65,.63},{-.48,-.83,.24}},
    clutch={{.26,-.46,.85},{-.14,-.94,.30}},
    gunDown={{.16,-.72,-.68},{-.06,-.70,-.71}},
    gunRecoil={{.16,-.84,-.52},{-.06,-.82,-.57}},
    faceGuard={{.22,-.12,-.97},{-.12,-.22,.97}},
    soreAbdomen={{.18,-.22,-.96},{-.45,-.75,.30}},
    soreRibs={{.20,-.12,-.97},{-.70,-.35,.62}},
    soreCheek={{.18,-.04,-.96},{-.08,-.12,.99}},
    lowStrike={{.20,-.75,-.60},{-.10,-.96,-.20}},
}
-- Each silhouette has distinct arms and legs, including a supporting limb.
-- Legs: upper-left, upper-right, lower-left, lower-right (pitch, yaw, roll).
local poses={
    press={torso={24,0,-12},head={-8,0,9},arms={'check','hold'},
        legs={{-70,0,18},{-18,0,-15},{108,0,0},{32,0,0}}},
    drive={torso={34,0,18},head={-12,0,-10},arms={'reach','hold'},
        legs={{-54,0,22},{-14,0,-9},{94,0,0},{25,0,0}}},
    shell={torso={-8,0,21},head={22,0,-12},arms={'cover','hold'},
        legs={{-72,0,24},{-26,0,-17},{102,0,0},{38,0,0}}},
    recoil={torso={-18,0,-24},head={29,0,18},arms={'cover','check'},
        legs={{-32,0,30},{-80,0,-12},{46,0,0},{110,0,0}}},
    post={torso={18,0,-24},head={-6,0,16},arms={'cover','post'},
        legs={{-84,0,16},{-22,0,-23},{116,0,0},{38,0,0}}},
    scramble={torso={30,0,26},head={-8,0,-18},arms={'check','post'},
        legs={{-32,0,25},{-88,0,-8},{54,0,0},{118,0,0}}},
    turn={torso={12,0,-32},head={8,0,20},arms={'check','hold'},
        legs={{-90,0,28},{-24,0,-18},{112,0,0},{36,0,0}}},
    spill={torso={-12,0,32},head={18,0,-22},arms={'post','cover'},
        legs={{-18,0,12},{-76,0,-32},{24,0,0},{106,0,0}}},
    rise={torso={28,0,-16},head={-8,0,11},arms={'check','hold'},
        legs={{-62,0,9},{-12,0,-11},{102,0,0},{28,0,0}}},
    stagger={torso={-10,0,18},head={16,0,-12},arms={'cover','hold'},
        legs={{-12,0,16},{-48,0,-12},{28,0,0},{82,0,0}}},
    advance={torso={16,0,-16},head={-6,0,8},arms={'reach','hold'},
        legs={{-26,0,6},{8,0,-8},{36,0,0},{14,0,0}}},
    guard={torso={10,0,8},head={5,0,-5},arms={'cover','frame'},
        legs={{-26,0,16},{8,0,-14},{42,0,0},{20,0,0}}},
    sag={torso={38,0,-26},head={24,0,16},arms={'frame','collar'},
        legs={{-58,0,26},{10,0,-20},{86,0,0},{26,0,0}}},
    brace={torso={8,0,32},head={12,0,-20},arms={'frame','clutch'},
        legs={{14,0,22},{-62,0,-24},{24,0,0},{92,0,0}}},
    inhale={torso={18,0,-12},head={10,0,8},arms={'clutch','collar'},
        legs={{-34,0,18},{-8,0,-20},{52,0,0},{34,0,0}}},
    resist={torso={10,0,-30},head={18,0,20},arms={'frame','collar'},
        legs={{12,0,24},{-56,0,-22},{28,0,0},{84,0,0}}},
    pull={torso={12,0,-24},head={-8,0,12},arms={'hold','check'},
        legs={{-32,0,18},{-12,0,-10},{54,0,0},{24,0,0}}},
    hip={torso={38,0,30},head={-12,0,-18},arms={'hold','reach'},
        legs={{-54,0,16},{-28,0,-14},{86,0,0},{48,0,0}}},
    choke={torso={18,0,-18},head={-9,0,14},arms={'check','hold'},
        legs={{-18,0,10},{-30,0,-12},{34,0,0},{48,0,0}}},
    peel={torso={-6,0,24},head={18,0,-16},arms={'check','cover'},
        legs={{-36,0,16},{-12,0,-16},{54,0,0},{28,0,0}}},
    defeated={torso={2,0,8},head={12,0,-18},arms={'rest','tuck'},
        legs={{-12,0,10},{-28,0,-16},{24,0,0},{48,0,0}}},
    floorChamber={torso={20,0,-12},head={12,0,8},arms={'cover','post'},
        legs={{-94,0,10},{-44,0,-18},{128,0,0},{82,0,0}}},
    floorKick={torso={14,0,-18},head={8,0,12},arms={'cover','post'},
        legs={{-82,0,6},{-52,0,-20},{12,0,0},{94,0,0}}},
    floorSweep={torso={26,0,32},head={10,0,-18},arms={'cover','post'},
        legs={{-18,0,64},{-74,0,-12},{18,0,0},{112,0,0}}},
    coil={torso={38,0,18},head={18,0,-10},arms={'cover','post'},
        legs={{-100,0,12},{-82,0,-14},{128,0,0},{118,0,0}}},
    plant={torso={34,0,-18},head={-12,0,8},arms={'cover','post'},
        legs={{-88,0,18},{-28,0,-24},{108,0,0},{92,0,0}}},
    pushUp={torso={28,0,-12},head={-10,0,8},arms={'cover','frame'},
        legs={{-56,0,18},{8,0,-20},{82,0,0},{42,0,0}}},
    escapeStep={torso={12,0,14},head={-4,0,-8},arms={'cover','frame'},
        legs={{10,0,20},{-38,0,-18},{24,0,0},{58,0,0}}},
    finishGrip={torso={12,0,-8},head={-5,0,6},arms={'headHold','headHold'},
        legs={{-34,0,14},{-10,0,-18},{58,0,0},{24,0,0}}},
    finishResist={torso={-8,0,16},head={8,0,-8},arms={'clutch','clutch'},
        legs={{-24,0,18},{-48,0,-12},{42,0,0},{76,0,0}}},
    finishPull={torso={24,0,16},head={-8,0,-8},arms={'headHold','headTurn'},
        legs={{-56,0,18},{-16,0,-12},{90,0,0},{32,0,0}}},
    finishFightBack={torso={4,0,-24},head={4,0,14},arms={'clutch','check'},
        legs={{-52,0,10},{-18,0,-22},{86,0,0},{36,0,0}}},
    finishSag={torso={12,0,12},head={22,0,-16},arms={'clutch','rest'},
        legs={{-64,0,20},{-38,0,-16},{110,0,0},{74,0,0}}},
    finishTurn={torso={18,0,32},head={-6,0,-14},arms={'headTurn','headHold'},
        legs={{-44,0,18},{-18,0,-14},{72,0,0},{36,0,0}}},
    finishTurned={torso={-8,0,-16},head={12,36,-32},arms={'clutch','rest'},
        legs={{-58,0,14},{-24,0,-22},{98,0,0},{52,0,0}}},
    finishRelease={torso={24,0,12},head={8,0,-8},arms={'reach','rest'},
        legs={{-54,0,14},{-16,0,-12},{90,0,0},{32,0,0}}},
    finishDown={torso={2,0,8},head={12,20,-18},arms={'rest','rest'},
        legs={{-12,0,10},{-28,0,-16},{24,0,0},{48,0,0}}},
    executionAim={torso={8,0,-6},head={20,0,4},arms={'gunDown','rest'},
        legs={{-14,0,12},{-8,0,-12},{24,0,0},{18,0,0}}},
    executionRecoil={torso={4,0,-8},head={18,0,4},arms={'gunRecoil','rest'},
        legs={{-14,0,12},{-8,0,-12},{24,0,0},{18,0,0}}},
    executionHit={torso={-6,0,14},head={22,22,-24},arms={'rest','rest'},
        legs={{-8,0,12},{-24,0,-18},{20,0,0},{44,0,0}}},
    executionLower={torso={2,0,-4},head={12,0,4},arms={'rest','rest'},
        legs={{-14,0,12},{-8,0,-12},{24,0,0},{18,0,0}}},
    hurtReady={torso={8,0,-8},head={8,0,4},arms={'faceGuard','faceGuard'},
        legs={{-26,0,14},{6,0,-14},{42,0,0},{22,0,0}}},
    hurtAbdomen={torso={30,0,-14},head={24,0,6},arms={'soreAbdomen','faceGuard'},
        legs={{-42,0,14},{-10,0,-18},{66,0,0},{34,0,0}}},
    hurtFace={torso={-6,0,18},head={8,0,-22},arms={'soreCheek','faceGuard'},
        legs={{-14,0,18},{-32,0,-14},{28,0,0},{52,0,0}}},
    hurtRibs={torso={22,0,24},head={18,0,-14},arms={'soreRibs','faceGuard'},
        legs={{-34,0,18},{-12,0,-14},{56,0,0},{30,0,0}}},
    punishLoad={torso={12,0,-24},head={-4,0,12},arms={'tuck','faceGuard'},
        legs={{-32,0,14},{8,0,-14},{52,0,0},{24,0,0}}},
    punishBody={torso={22,0,24},head={-6,0,-12},arms={'lowStrike','faceGuard'},
        legs={{-46,0,12},{14,0,-12},{72,0,0},{28,0,0}}},
    punishCheck={torso={18,0,24},head={-6,0,-10},arms={'check','faceGuard'},
        legs={{-42,0,14},{10,0,-12},{68,0,0},{26,0,0}}},
    punishRecoil={torso={-20,0,-24},head={32,0,18},arms={'faceGuard','faceGuard'},
        legs={{-18,0,24},{-54,0,-16},{32,0,0},{84,0,0}}},
}
-- Carrier tuples: pitch, roll, contact X/Z in arm lengths, contact hand.
-- Negative pitch lays the pressured fighter back while the pursuer stays low.
M.ground={
    {time=0, cue='fall',a='press',d='shell', ar={18,-12,-.10,0,2},dr={-72,28,.10,0,2}},
    {time=9, cue='pressure',a='drive',d='recoil', ar={24,-18,.10,0,2},dr={-84,35,.25,.06,2}},
    {time=15,cue='cover',a='press',d='shell', ar={18,-9,.12,.02,2},dr={-76,42,.28,.10,2}},
    {time=30,cue='retreat',a='drive',d='post', ar={32,12,.48,.12,2},dr={-74,58,.65,.25,1}},
    {time=42,cue='failed rise',a='press',d='recoil', ar={20,-15,.62,.12,2},dr={-80,23,.78,.20,2}},
    {time=51,cue='turn under pressure',a='drive',d='turn', ar={42,28,.42,-.10,2},dr={-82,72,.54,.32,2}},
    {time=60,cue='roll across the grip',a='spill',d='turn', ar={-70,-58,.24,-.10,2},dr={-76,62,.32,.20,2}},
    {time=66,cue='reversal',a='spill',d='scramble', ar={-86,-45,.14,-.12,2},dr={28,18,.04,.12,1}},
    {time=78,cue='counter pressure',a='shell',d='drive', ar={-88,-24,-.18,-.04,2},dr={22,-12,-.30,.04,2}},
    {time=90,cue='chase the recovery',a='post',d='press', ar={-80,-48,-.48,.10,1},dr={16,10,-.62,.02,2}},
    {time=105,cue='keep contact',a='shell',d='press', ar={-84,-22,-.60,.04,1},dr={18,-8,-.72,0,2}},
}
M.recover={
    {time=0, cue='cover the escape',a='shell',d='press',ar={-84,-22,-.55,0},dr={18,-8,.50,0}},
    {time=9, cue='roll off line',a='shell',d='advance',ar={-88,-62,-.70,.30},dr={12,4,.48,0}},
    {time=18,cue='chamber floor counter',a='floorChamber',d='press',ar={-86,-18,-.70,.25},dr={14,-3,.45,0}},
    {time=24,cue='floor counter contact',a='floorKick',d='press',ar={-82,-12,-.65,.20},dr={14,-3,.45,0}},
    {time=33,cue='force the pursuer back',a='floorChamber',d='recoil',ar={-86,-24,-.85,.15},dr={-16,12,.95,0}},
    {time=45,cue='roll into space',a='coil',d='stagger',ar={-88,65,-1.10,-.15},dr={-8,6,1.05,0}},
    {time=57,cue='plant hand and foot',a='plant',d='guard',ar={-48,28,-1.22,-.10},dr={3,0,1.15,0}},
    {time=69,cue='push off the planted foot',a='pushUp',d='advance',ar={-12,8,-1.30,-.10},dr={8,0,1.20,0}},
    {time=81,cue='spring upright',a='escapeStep',d='advance',ar={4,-4,-1.68,0,0,.4},dr={8,0,1.20,0}},
    {time=93,cue='land outside reach',a='guard',d='guard',ar={0,0,-1.65,0},dr={0,0,1.05,0}},
}
-- A contested lull: weight hangs on the other actor, breathing is staggered,
-- a pull-away fails, and a short check restarts the exchange. No idle reset.
M.exhausted={
    {time=0,cue='cling',a='sag',d='resist',ar={8,-3,0,0,2},dr={-4,3,.12,0,1}},
    {time=18,cue='catch breath',a='inhale',d='brace',ar={3,-6,0,0,2},dr={14,8,.12,0,2}},
    {time=42,cue='guard the pause',a='sag',d='peel',ar={20,-12,.12,.08,2},dr={-12,16,.24,.08,1}},
    {time=57,cue='try to separate',a='resist',d='inhale',ar={-14,-18,-.16,.10,1},dr={14,10,-.04,.10,2}},
    {time=66,cue='deny separation',a='brace',d='press',ar={-18,-12,-.24,-.08,1},dr={22,-14,-.12,-.08,2}},
    {time=84,cue='last breath',a='sag',d='brace',ar={16,12,.04,.06,2},dr={-12,-14,.16,.06,1}},
    {time=93,cue='break the clinch',a='check',d='stagger',ar={10,-4,.04,0,2},dr={-10,6,.22,0,2}},
    {time=105,cue='reengage',a='guard',d='guard',ar={0,0,0,0,2},dr={0,0,.14,0,2}},
}
poses.check=poses.press
-- A grip, resisted load and shared rotation precede the fall. The last pose
-- is the first ground-struggle pose, so neither partner resets between them.
M.throw={
    {time=0,cue='secure the arm',a='guard',d='guard',ar={0,0,0,0,2},dr={0,0,.12,0,2}},
    {time=9,cue='resist the pull',a='pull',d='brace',ar={8,-4,0,0,2},dr={-8,4,.12,0,2}},
    {time=18,cue='load the hip',a='hip',d='peel',ar={20,-6,.12,0,2},dr={-14,6,.24,0,2}},
    {time=27,cue='turn the pair',a='hip',d='turn',ar={26,-8,.25,0,2},dr={-40,12,.37,0,2}},
    {time=36,cue='break the fall',a='drive',d='spill',ar={22,-8,.32,0,2},dr={-78,16,.44,0,1}},
    {time=48,cue='follow to ground',a='press',d='recoil',ar={18,-6,.20,0,2},dr={-82,14,.32,0,2}},
    {time=66,cue='keep the hold',a='press',d='shell',ar={18,-12,-.10,0,2},dr={-72,28,.10,0,2}},
}
M.choke={
    {time=0,cue='frame the neck',a='guard',d='guard',ar={0,0,0,0,2},dr={0,0,.10,0,1}},
    {time=9,cue='close the hold',a='choke',d='peel',ar={8,-4,0,0,2},dr={-6,4,.10,0,1}},
    {time=18,cue='peel the wrist',a='brace',d='peel',ar={-5,-4,-.08,0,2},dr={8,4,.02,0,1}},
    {time=30,cue='drag off balance',a='pull',d='stagger',ar={12,-5,-.16,0,2},dr={-12,5,-.06,0,1}},
    {time=42,cue='drive the elbow',a='recoil',d='press',ar={-10,4,-.12,0,2},dr={14,-4,-.02,0,1}},
    {time=54,cue='deny the turn',a='choke',d='resist',ar={8,-4,0,0,2},dr={-5,4,.10,0,1}},
    {time=66,cue='break the hold',a='guard',d='guard',ar={0,0,.04,0,2},dr={0,0,.14,0,1}},
}
M.resolve={{time=0,a='guard',d='shell'},{time=24,a='guard',d='defeated'}}
-- Cinematic terminal duets: contact, resisted motion, collapse, then release.
-- Neither participant returns to a guard after the defeated track goes limp.
M.strangle={
    {time=0,cue='finisher approach',a='guard',d='guard',ar={0,0,0,0},dr={0,0,.12,0}},
    {time=18,cue='finisher grip',a='finishGrip',d='finishResist',ar={8,-5,0,0},dr={-6,6,.12,0}},
    {time=36,cue='finisher resistance',a='finishPull',d='finishFightBack',ar={16,8,-.08,.04},dr={-10,-12,.04,.04}},
    {time=54,cue='finisher last struggle',a='finishGrip',d='finishResist',ar={8,-8,.04,-.04},dr={-8,10,.16,-.04}},
    {time=72,cue='finisher grip holds',a='finishPull',d='finishFightBack',ar={18,6,-.04,0},dr={-12,-8,.08,0}},
    {time=96,cue='finisher strength fades',a='finishPull',d='finishSag',ar={26,-6,.04,0},dr={-40,14,.18,.04}},
    {time=114,cue='finisher collapse',a='finishRelease',d='finishDown',ar={24,-8,.08,0},dr={-78,20,.26,.08},release=true},
    {time=132,cue='finisher release',a='guard',d='finishDown',ar={8,-4,-.32,0},dr={-90,24,.32,.08},release=true},
    {time=150,cue='finisher settled',a='guard',d='finishDown',ar={0,0,-.55,0},dr={-90,24,.32,.08},release=true},
}
M.neckTwist={
    {time=0,cue='finisher approach',a='guard',d='guard',ar={0,0,0,0},dr={0,0,.12,0}},
    {time=18,cue='finisher grip',a='finishGrip',d='finishResist',ar={8,-5,0,0},dr={-6,6,.12,0}},
    {time=30,cue='finisher resistance',a='finishPull',d='finishFightBack',ar={12,-10,.04,0},dr={-8,10,.16,0}},
    {time=36,cue='finisher turn starts',a='finishPull',d='finishFightBack',ar={12,-10,.04,0},dr={-8,10,.16,0}},
    {time=42,cue='finisher sharp turn',a='finishTurn',d='finishTurned',ar={18,20,-.04,.04},dr={-18,-20,.08,.04}},
    {time=60,cue='finisher collapse',a='finishRelease',d='finishDown',ar={24,-8,.08,0},dr={-78,20,.26,.08},release=true},
    {time=78,cue='finisher release',a='guard',d='finishDown',ar={8,-4,-.32,0},dr={-90,24,.32,.08},release=true},
    {time=96,cue='finisher settled',a='guard',d='finishDown',ar={0,0,-.55,0},dr={-90,24,.32,.08},release=true},
}
-- The gun variant first ends the struggle. Only after victory restores the
-- firearm does the separate, cancellable execution animation start.
M.gunTakedown={
    {time=0,cue='finisher approach',a='guard',d='guard',ar={0,0,0,0},dr={0,0,.12,0}},
    {time=12,cue='finisher grip',a='pull',d='finishResist',ar={8,-4,0,0},dr={-8,8,.12,0}},
    {time=24,cue='finisher knockdown',a='drive',d='recoil',ar={24,-8,.10,0},dr={-42,18,.24,.04}},
    {time=42,cue='finisher collapse',a='finishRelease',d='finishDown',ar={24,-8,.08,0},dr={-78,20,.26,.08},release=true},
    {time=60,cue='finisher settled',a='guard',d='finishDown',ar={0,0,-.55,0},dr={-90,24,.32,.08},release=true},
}
M.executionShotFrame=42
M.execution={
    {time=0,a='guard',d='finishDown'},
    {time=18,a='executionAim',d='finishDown'},
    {time=36,a='executionAim',d='finishDown'},
    {time=M.executionShotFrame,a='executionAim',d='finishDown'},
    {time=45,a='executionRecoil',d='executionHit'},
    {time=54,a='executionAim',d='finishDown'},
    {time=72,a='executionLower',d='finishDown'},
    {time=90,a='executionLower',d='finishDown'},
}
M.finisherOrders={default={30,31,32},survivor={30,32,31},military={31,30,32},asset={31,32,30}}
M.finishers={
    [30]={name='strangling finish',track=M.strangle,rolls={0,2,-4,4,-3,6,10,4,0}},
    [31]={name='neck-twist finish',track=M.neckTwist,rolls={0,2,-4,-4,12,10,4,0}},
    [32]={name='gun execution finish',track=M.gunTakedown,rolls={0,2,10,6,0},execution=true},
}
local variants={GROUND={track='ground'},GROUND_KNIFE={track='ground',knife=true},
    GROUND_EVADE={track='ground',evade=true},RECOVER={track='recover'},EXHAUSTED={track='exhausted'},
    THROW={track='throw'},CHOKEHOLD={track='choke',choke=true},RESOLVE={track='resolve'},
    RECOVER_SWEEP={track='recover',sweep=true},
    FINISH_STRANGLE={track='strangle'},FINISH_NECK_TWIST={track='neckTwist'},
    FINISH_GUN_TAKEDOWN={track='gunTakedown'},FINISH_EXECUTION={track='execution'}}
M.hurtProfiles={
    [34]={name='abdomen check punished',bank='HURT_ABDOMEN',hurt='hurtAbdomen',counter='punishBody'},
    [35]={name='cheek check punished',bank='HURT_FACE',hurt='hurtFace',counter='punishCheck'},
    [36]={name='rib check punished',bank='HURT_RIBS',hurt='hurtRibs',counter='punishBody'},
}
for _,profile in pairs(M.hurtProfiles) do
    local inspect={}
    for part,values in pairs(poses[profile.hurt]) do
        inspect[part]={unpack(values)}
    end
    inspect.torso[1]=inspect.torso[1]+4
    inspect.head[1]=inspect.head[1]-4
    local inspectName=profile.hurt..'Inspect'
    poses[inspectName]=inspect
    profile.track={
        {time=0,a='hurtReady',d='hurtReady'},
        {time=9,a='punishLoad',d=profile.hurt},
        {time=18,a='punishLoad',d=inspectName},
        {time=24,a=profile.counter,d=inspectName},
        {time=30,a=profile.counter,d='punishRecoil'},
        {time=39,a='advance',d='hurtReady'},
        {time=48,a='hurtReady',d='hurtReady'},
    }
    M[profile.bank]=profile.track
    variants[profile.bank]={track=profile.bank}
end
local function actorPose(name,retarget,variant)
    if variant.sweep and name=='floorKick' then name='floorSweep' end
    local source=poses[name]
    local pose={Torso=source.torso,Head=source.head}
    for arm=1,2 do
        local grip=grips[source.arms[arm]]
        if arm==1 and variant.knife then grip=grips.blade
        elseif arm==1 and variant.evade then grip=grips.cover end
        if arm==2 and variant.choke then grip=grips.collar end
        local sign=arm==1 and -1 or 1
        pose['UpArm'..arm],pose['LowArm'..arm]=retarget(arm,
            {sign*grip[1][1],grip[1][2],grip[1][3]},
            {sign*grip[2][1],grip[2][2],grip[2][3]})
    end
    for i,part in ipairs({'UpLeg1','UpLeg2','LowLeg1','LowLeg2'})do pose[part]=source.legs[i] end
    return pose
end
function M.register(bank,retarget,axes)
    for name,variant in pairs(variants)do
        for _,role in ipairs({'a','d'})do
            local timeline=M[variant.track]
            local clip={}
            local previous=actorPose(timeline[1][role],retarget,variant)
            for i=1,#timeline-1 do
                local target=actorPose(timeline[i+1][role],retarget,variant)
                local seconds=(timeline[i+1].time-timeline[i].time)*.033
                local commands={}
                for _,part in ipairs(parts)do for axis=1,3 do
                    local value=math.rad(target[part][axis])
                    local delta=(value-math.rad(previous[part][axis])+math.pi)%(2*math.pi)-math.pi
                    commands[#commands+1]={c='turn',p=part,a=axes[axis],t=value,
                        s=math.max(.15,math.abs(delta)/seconds)}
                end end
                clip[#clip+1]={time=timeline[i].time,commands=commands}
                previous=target
            end
            clip[#clip+1]={time=timeline[#timeline].time,commands={}}
            bank['MELEE_'..name..(role=='a' and '_ATTACK' or '_DEFEND')]=clip
        end
    end
end
return M
