-- Affordable growth is independent of losing engagements. Capacity persists
-- after investment, while normal purchase/debt/reserve checks still govern spending.
local stages={
    {tier=3,metal=10000,energy=8000},
    {tier=6,metal=20000,energy=16000},
}
local mathMax=math.max
return function()
    local self={tier=0,reason='baseline'}
    local since,target
    function self.Update(frame,c)
        local metal=mathMax(0,(c.metal or 0)-(c.reserveMetal or 0))
        local energy=mathMax(0,(c.energy or 0)-(c.reserveEnergy or 0))
        local stage
        if (c.debt or 0)<=0 and (c.servers or 0)>=2 and (c.assemblies or 0)>=1 then
            local affordability=c.strategicThreat and 0.75 or 1
            for _,candidate in ipairs(stages) do
                if candidate.tier>self.tier then
                    if metal>=candidate.metal*affordability and energy>=candidate.energy*affordability then stage=candidate end
                    break -- one investment stage at a time
                end
            end
        end
        if not stage then since,target=nil,nil;return end
        if target~=stage.tier or (since and frame<since) then since,target=frame,stage.tier end
        local pressure=c.busy or c.capped
        local delay=c.strategicThreat and 450 or (pressure and 900 or 1800)
        if frame-since<delay then return end
        self.tier=stage.tier
        self.reason=c.strategicThreat and 'funded strategic threat'
            or (pressure and 'funded production demand' or 'sustained surplus')
        since,target=nil,nil
    end
    return self
end
