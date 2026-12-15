-- Character identity changes posture and preferred exchanges, not bravery or
-- immunity to pressure. Every style keeps the full legacy move vocabulary.
local M={defaultTempo=1.25}
M.profiles={
    survivor={label='scrappy survivor',tempo=1.275,lean=9,twist=1.30,guardSpread=1.18,
        parametric={intensity=1.18,arc=1.15},
        guardLift=.12,stagger=1.25,stance=1.22,
        preferred={5,3,7,6,4},
        sequence={5,3,18,7,20,1,11,9,4,19,10,6,2,8}},
    military={label='experienced military',tempo=1.40,lean=4,twist=.85,guardSpread=.90,
        parametric={intensity=1.05,arc=.95},
        guardLift=.05,stagger=1.05,stance=1.08,
        preferred={1,2,4,5,7},
        sequence={1,2,11,21,5,7,10,4,3,9,19,18,6,8}},
    asset={label='precise asset',tempo=1.60,lean=3,twist=.72,guardSpread=.80,
        parametric={intensity=.98,arc=.82},
        guardLift=.08,stagger=1.0,stance=.90,
        preferred={1,2,4,6,7},
        sequence={1,11,2,4,7,9,10,3,18,21,5,19,6,8}},
}
local identities={
    operativepropagator='survivor',operativeinvestigator='military',operativeasset='asset',
    combat_motion_propagator='survivor',combat_motion_investigator='military',combat_motion_asset='asset',
}
function M.forName(name)return identities[name]end
local choices={}
for key,profile in pairs(M.profiles)do
    choices[key]={}
    for previous=0,8 do
        local candidates={}
        for style=1,8 do if style~=previous then candidates[#candidates+1]=style end end
        for _,style in ipairs(profile.preferred)do
            if style~=previous then candidates[#candidates+1]=style;candidates[#candidates+1]=style end
        end
        choices[key][previous]=candidates
    end
end
function M.choose(key,previous,random)
    local candidates=choices[key] and choices[key][previous or 0]
    if not candidates then return end
    return candidates[random(1,#candidates)]
end
local counterFamilies={
    [1]='straight',[2]='straight',[24]='straight',[3]='hook',[18]='hook',[25]='hook',
    [4]='elbow',[11]='elbow',[5]='shove',[26]='shove',[6]='body',[7]='grapple',[9]='grapple',
}
local preferredCounters={hook={[11]=true,[4]=true,[6]=true,[5]=true,[21]=true,[26]=true},
    straight={[3]=true,[18]=true,[25]=true,[11]=true},
    elbow={[5]=true,[6]=true,[26]=true},grapple={[10]=true,[21]=true}}
function M.previewSequence(sequence)
    local count=#sequence
    if count==0 then return {} end
    -- Permute the second actor's complete repertoire instead of deleting its
    -- duplicate demonstrations. Prefer contrasting counters on both sides of
    -- each handoff, including the boundary into the next first-actor strike.
    local bestShift,bestScore=0,-math.huge
    for shift=0,count-1 do
        local score=0
        for i,style in ipairs(sequence) do
            local counter=sequence[(i+shift-1)%count+1]
            local family=counterFamilies[style] or style
            local otherFamily=counterFamilies[counter] or counter
            if family==otherFamily then score=score-1000 end
            local nextStyle=sequence[i+1]
            if nextStyle and (counterFamilies[nextStyle] or nextStyle)==otherFamily then score=score-1000 end
            if preferredCounters[family] and preferredCounters[family][counter] then score=score+1 end
        end
        if score>bestScore then bestShift,bestScore=shift,score end
    end
    local result={}
    for i,style in ipairs(sequence) do
        result[#result+1]={style=style,attacker=1}
        result[#result+1]={style=sequence[(i+bestShift-1)%count+1],attacker=2}
    end
    return result
end
function M.retarget(retarget,key)
    local style=M.profiles[key]
    if not style then return retarget end
    return function(arm,upper,lower)
        -- Modify semantic directions before solving the actual model's bind.
        -- The free hand stays high even for the precise, compact asset.
        local u={upper[1]*style.guardSpread,upper[2],upper[3]}
        local l={lower[1]*style.guardSpread,lower[2],lower[3]+style.guardLift}
        return retarget(arm,u,l)
    end
end
function M.apply(bank,key,axes)
    local style=M.profiles[key]
    if not style then return end
    for name,clip in pairs(bank)do
        if name:sub(1,6)=='MELEE_' then
            local defending=name:find('_DEFEND',1,true)
            for _,frame in ipairs(clip)do for _,command in ipairs(frame.commands)do
                if command.c=='turn' then
                    local factor,offset=1,0
                    if command.p=='Torso' then
                        if command.a==axes[1] then
                            offset=math.rad(style.lean)
                            if defending then factor=style.stagger end
                        elseif command.a==axes[3] then factor=style.twist end
                    elseif command.p=='Head' and command.a==axes[1] then
                        offset=math.rad(style.lean*.6)
                    elseif (command.p=='UpLeg1' or command.p=='UpLeg2') and command.a==axes[3] then
                        factor=style.stance
                    end
                    command.t=command.t*factor+offset
                    command.s=command.s*math.abs(factor)
                end
            end end
        end
    end
end
return M
