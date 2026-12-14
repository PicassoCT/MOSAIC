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
    guard={torso={7,0,6},head={5,0,-5},arms={'cover','hold'},
        legs={{-10,0,5},{-6,0,-5},{18,0,0},{16,0,0}}},
    sag={torso={25,0,-13},head={21,0,12},arms={'tuck','hold'},
        legs={{-24,0,8},{-8,0,-10},{36,0,0},{20,0,0}}},
    brace={torso={15,0,19},head={12,0,-16},arms={'hold','cover'},
        legs={{-8,0,12},{-32,0,-7},{18,0,0},{48,0,0}}},
    inhale={torso={19,0,-10},head={12,0,8},arms={'cover','hold'},
        legs={{-20,0,8},{-10,0,-10},{32,0,0},{23,0,0}}},
    resist={torso={21,0,24},head={17,0,-18},arms={'check','cover'},
        legs={{-12,0,14},{-36,0,-9},{22,0,0},{52,0,0}}},
}
-- Carrier tuples: pitch, roll, contact X/Z in arm lengths, contact hand.
-- Negative pitch lays the pressured fighter back while the pursuer stays low.
M.ground={
    {time=0, cue='fall',a='press',d='shell', ar={18,-12,-.10,0,2},dr={-72,28,.10,0,2}},
    {time=9, cue='pressure',a='drive',d='recoil', ar={24,-18,.10,0,2},dr={-84,35,.25,.06,2}},
    {time=15,cue='cover',a='press',d='shell', ar={18,-9,.12,.02,2},dr={-76,42,.28,.10,2}},
    {time=30,cue='retreat',a='drive',d='post', ar={32,12,.48,.12,2},dr={-48,58,.65,.25,1}},
    {time=42,cue='failed rise',a='press',d='recoil', ar={20,-15,.62,.12,2},dr={-80,23,.78,.20,2}},
    {time=51,cue='turn under pressure',a='drive',d='turn', ar={42,28,.42,-.10,2},dr={-38,72,.54,.32,2}},
    {time=66,cue='reversal',a='spill',d='scramble', ar={-68,-45,.14,-.12,2},dr={28,18,.04,.12,1}},
    {time=78,cue='counter pressure',a='shell',d='drive', ar={-82,-24,-.18,-.04,2},dr={22,-12,-.30,.04,2}},
    {time=90,cue='chase the recovery',a='post',d='press', ar={-42,-48,-.48,.10,1},dr={16,10,-.62,.02,2}},
    {time=105,cue='keep contact',a='scramble',d='rise', ar={-24,-22,-.60,.04,1},dr={8,-8,-.72,0,2}},
}
M.recover={
    {time=0, cue='keep contact',a='scramble',d='rise', ar={-24,-22,-.60,.04,1},dr={8,-8,-.72,0,2}},
    {time=9, cue='one knee',a='post',d='advance', ar={-18,-16,-.72,.05,1},dr={6,-5,-.88,0,2}},
    {time=18,cue='rising under pressure',a='stagger',d='press', ar={-8,-10,-.84,0,2},dr={12,4,-1.0,0,2}},
    {time=24,cue='checked rise',a='recoil',d='advance', ar={-18,-7,-.90,0,2},dr={8,-4,-1.06,0,2}},
    {time=36,cue='follow through',a='stagger',d='guard', ar={-5,-3,-.96,0,2},dr={3,2,-1.10,0,2}},
    {time=45,cue='standing pressure',a='guard',d='guard', ar={0,0,-.96,0,2},dr={0,0,-1.10,0,2}},
}
-- A contested lull: weight hangs on the other actor, breathing is staggered,
-- a pull-away fails, and a short check restarts the exchange. No idle reset.
M.exhausted={
    {time=0,cue='cling',a='sag',d='brace',ar={8,-7,0,0,2},dr={-4,9,.12,0,1}},
    {time=18,cue='catch breath',a='inhale',d='sag',ar={5,-5,0,0,2},dr={7,5,.12,0,2}},
    {time=42,cue='guard the pause',a='sag',d='brace',ar={10,-8,.04,0,2},dr={-3,10,.16,0,1}},
    {time=57,cue='try to separate',a='resist',d='inhale',ar={-5,-12,-.10,.04,1},dr={6,4,.12,0,2}},
    {time=66,cue='deny separation',a='brace',d='press',ar={-8,-7,-.16,.02,1},dr={12,-5,-.04,0,2}},
    {time=84,cue='last breath',a='sag',d='brace',ar={8,-7,-.06,0,2},dr={-4,9,.06,0,1}},
    {time=93,cue='break the clinch',a='check',d='stagger',ar={10,-4,.04,0,2},dr={-10,6,.22,0,2}},
    {time=105,cue='reengage',a='guard',d='guard',ar={0,0,0,0,2},dr={0,0,.14,0,2}},
}
poses.check=poses.press
local variants={GROUND={track='ground'},GROUND_KNIFE={track='ground',knife=true},
    GROUND_EVADE={track='ground',evade=true},RECOVER={track='recover'},EXHAUSTED={track='exhausted'}}
local function actorPose(name,retarget,variant)
    local source=poses[name]
    local pose={Torso=source.torso,Head=source.head}
    for arm=1,2 do
        local grip=grips[source.arms[arm]]
        if arm==1 and variant.knife then grip=grips.blade
        elseif arm==1 and variant.evade then grip=grips.cover end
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
