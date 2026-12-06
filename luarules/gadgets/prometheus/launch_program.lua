-- Own-team launcher logistics. All construction, transport and movement use
-- normal commands; launcher scripts remain authoritative for launch readiness.
return function(side,policy)
    local M={status=side=='antagon' and 'establishing economy' or 'counter enemy production'}
    local reserved,delivery={},nil
    local committed=false
    local function established(count,frame)
        committed=committed or count('warheadfactory')>0 or count('launcher')>0
            or (frame>=policy.establishFrames and count('propagandaserver')>=policy.minimumServers and count('antagonassembly')>=1)
        return committed
    end
    function M.Reserved(id) return reserved[id] end
    function M.Courier() return delivery and reserved[delivery.truck] and delivery.truck end
    function M.Upgrade(count,frame)
        if side~='antagon' or not established(count,frame) then return end
        -- Rebuild income after losses, while Update keeps existing cargo and
        -- launchers working. Commitment must not prevent economic recovery.
        if count('propagandaserver')<policy.minimumServers then return end
        if count('warheadfactory')<1 then return 'warheadfactory' end
        if count('launcher')<1 then return 'launcher' end
    end
    function M.Update(c)
        reserved={}
        if side~='antagon' then return 0,0 end
        if not established(c.count,c.frame) then M.status='establishing economy';return 0,0 end
        local launcher,payload,truck
        local factories={}
        for _,id in ipairs(c.owned) do
            local name=c.definition(id).name
            if c.ready[id] then
                if name=='launcher' and not launcher then launcher=id end
                if name==policy.payload and Spring.GetUnitRulesParam(id,'standoff_mounted')~=1 and not payload then payload=id end
                if name=='warheadfactory' then factories[#factories+1]=id end
                if name==policy.transport and not truck and c.available(id)
                    and #(Spring.GetUnitIsTransporting(id) or {})==0 then truck=id end
            end
        end
        local loaded=launcher and Spring.GetUnitRulesParam(launcher,'launcher_payload_loaded')==1
        local missing=M.Upgrade(c.count,c.frame)
        M.status=missing and ('establishing '..missing) or 'waiting: strategic construction'
        local reserveM,reserveE=0,0
        local function produce(name,producers)
            local def=UnitDefNames[name]
            if not def then return end
            local ordered=false
            for _,id in ipairs(producers) do
                if c.available(id) and c.canBuild(id,def.id) then
                    if c.funded((def.metalCost or 0)+reserveM,(def.energyCost or 0)+reserveE) and c.build(id,name) then ordered=true;break end
                end
            end
            if not ordered then
                reserveM=math.max(reserveM,def.metalCost or 0)
                reserveE=math.max(reserveE,def.energyCost or 0)
                M.status='waiting: '..name..' producer / resources'
            else M.status='building '..name end
        end
        if not loaded and c.count(policy.payload)<1 and #factories>0 then produce(policy.payload,factories) end
        if not loaded and c.count(policy.transport)<1 and (payload or #factories>0) then produce(policy.transport,c.owned) end
        if launcher then
            local steps=Spring.GetUnitRulesParam(launcher,'launcher_steps') or 0
            local required=Spring.GetUnitRulesParam(launcher,'launcher_steps_required')
            if required and steps<required then produce('launcherstep',{launcher}) end
            if loaded then
                M.status='launcher armed; stages '..steps..'/'..tostring(required or '?')
                delivery=nil
                return reserveM,reserveE
            end
        end
        if payload and launcher then
            local carrier=Spring.GetUnitTransporter(payload)
            if carrier and Spring.GetUnitTeam(carrier)==c.teamID and c.available(carrier) then truck=carrier end
            if truck then
                reserved[truck],reserved[payload]=true,true
                local p=c.position(truck)
                if not delivery or delivery.truck~=truck or delivery.payload~=payload or delivery.launcher~=launcher then
                    delivery={truck=truck,payload=payload,launcher=launcher,pos=p,progress=c.frame,attempt=0}
                end
                local d=delivery
                if p and d.pos and (p.x-d.pos.x)^2+(p.z-d.pos.z)^2>64^2 then d.pos=p;d.progress=c.frame end
                local retry=c.frame-d.progress>2700
                if retry then
                    d.attempt=d.attempt+1;d.progress=c.frame
                    c.send(truck,CMD.STOP,{},'launch delivery retry',true)
                end
                if carrier==truck then
                    local dest=c.position(launcher)
                    -- Stay inside the launcher's 100-unit delivery radius,
                    -- outside its center. Try other approaches after a stall.
                    if dest then
                        for i=0,7 do
                            local angle=(d.attempt+i)*math.pi/4
                            local x,z=dest.x+math.cos(angle)*72,dest.z+math.sin(angle)*72
                            local y=Spring.GetGroundHeight(x,z)
                            if Spring.TestMoveOrder(c.definition(truck).id,x,y,z) then
                                c.send(truck,CMD.MOVE,{x,y,z},'launch delivery',retry);break
                            end
                        end
                    end
                    M.status='delivering warhead to launcher'
                elseif not carrier then
                    c.send(truck,CMD.LOAD_UNITS,{payload},'launch pickup',retry)
                    M.status='collecting warhead'
                else M.status='waiting: warhead carrier unavailable' end
            else M.status='waiting: free warhead transport' end
        elseif not payload then delivery=nil end
        return reserveM,reserveE
    end
    return M
end
