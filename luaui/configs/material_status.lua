local policy=VFS.Include('luarules/configs/material_economy.lua')
local descriptions={
    unrestricted={'SUPPLY NORMAL','Protagon material income is normal. Escalation or a standoff doubles ordinary material income and unlocks emergency exchange prices.',{.65,1,.7,1}},
    mobilization={'SUPPLY 200%: MOBILIZATION','Escalation has doubled Protagon ordinary material income. Money income is unchanged.',{.45,1,.85,1}},
    normal={'SUPPLY NORMAL','Antagon material income is normal. Crisis reduces ordinary income to 10%; border guards or a standoff stop it entirely.',{.65,1,.7,1}},
    crisis={'SUPPLY 10%: CRISIS','Crisis has reduced Antagon ordinary material income to 10%. Money income is unchanged.',{1,.75,.3,1}},
    blockade={'SUPPLY 0%: BORDER BLOCKADE','Military border guards have stopped Antagon ordinary material income. Money income is unchanged.',{1,.4,.3,1}},
    standoff={'SUPPLY 0%: STANDOFF','The active standoff has stopped Antagon ordinary material income, even if the city phase is otherwise normal. Money income is unchanged.',{1,.4,.3,1}},
}
return function(reason,multiplier)
    local entry=descriptions[reason]
    if not entry then return end -- no private state available for the viewed team
    local text=entry[2]
    if reason=='mobilization' or reason=='unrestricted' then
        if multiplier==1 then
            text=text..'\nEnemy warhead or launcher discovered. Military units now cost the base material price.'
        else
            text=text..'\nMilitary units cost '..policy.protagonMaterialMultiplier..'x base material until an enemy warhead or launcher is discovered.'
        end
        local t=policy.trade
        local receive=reason=='mobilization' and t.protagonEscalationReceive or t.receive
        text=text..'\n\nSafehouse: queue Buy material ('..t.spend..' money for '..receive..
            ' material; '..t.buildTime..' seconds). The rate at completion determines the payout. Uses the recruitment queue.'
    else
        local t,s=policy.trade,policy.smuggler
        text=text..'\n\nSupply options:\nSafehouse: queue Buy material ('..t.spend..' money for '..t.receive..
            ' material; '..t.buildTime..' seconds).\nPropagator: build an Arms Dealer / Smuggler Outpost within '..
            s.borderDistance..' of the map border. Queue batches of '..s.batchMoney..' money for '..s.batchMaterial..
            ' material; '..s.batchTime..' seconds.\nThese paid conversions still work during restrictions.'
        text=text..'\nAntagon checkpoints confiscate nearby Gaia civilian truck cargo during crises, blockades and standoffs: '..
            policy.checkpointConfiscation.materialPerPayload..' material per load. The cargo disappears; the truck survives.'
    end
    return entry[1],text,entry[3]
end
