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
    function M.Upgrade(count,frame,urgent)
        -- The safehouse can build the delivery truck. Under severe pressure
        -- the assembly is optional, the two-server supply floor still applies.
        if urgent and side=='antagon' and frame>=policy.establishFrames
            and count('propagandaserver')>=policy.minimumServers then committed=true end
        if side~='antagon' or not established(count,frame) then return end
        -- Rebuild income after losses, while Update keeps existing cargo and
        -- launchers working. Commitment must not prevent economic recovery.
        if count('propagandaserver')<policy.minimumServers then return end
        if count('warheadfactory')<1 then return 'warheadfactory' end
        if count('launcher')<1 then return 'launcher' end
    end
    -- Probe only when choosing a new approach. Leave enough room for the
    -- truck to stop short of the waypoint and still be within pickup range.
    local function approach(dest,def,attempt)
        for i=0,15 do
            local index=(attempt+i)%16
            local angle=index*math.pi/8
            local radius=index%2==0 and 64 or 80
            local x,z=dest.x+math.cos(angle)*radius,dest.z+math.sin(angle)*radius
            local y=Spring.GetGroundHeight(x,z)
            if Spring.TestMoveOrder(def,x,y,z) then return {x,y,z},index end
        end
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
        -- Don't reserve a truck ahead of a missing warhead or buy a second
        -- vehicle if this payload is already riding in another carrier.
        local carrier=payload and Spring.GetUnitTransporter(payload)
        if not loaded and not carrier and c.count(policy.transport)<1 and c.count(policy.payload)>0 then
            produce(policy.transport,c.owned)
        end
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
            if carrier then
                if Spring.GetUnitTeam(carrier)~=c.teamID or not c.available(carrier) then
                    delivery=nil
                    M.status='waiting: warhead carrier unavailable'
                    return reserveM,reserveE
                end
                truck=carrier
            end
            if truck then
                reserved[truck],reserved[payload]=true,true
                local p=c.position(truck)
                if not delivery or delivery.truck~=truck or delivery.payload~=payload or delivery.launcher~=launcher then
                    delivery={truck=truck,payload=payload,launcher=launcher,progress=c.frame,attempt=0}
                end
                local d=delivery
                local dest=c.position(carrier and launcher or payload)
                if not p or not dest then M.status='waiting: courier position';return reserveM,reserveE end
                local remaining=math.sqrt((p.x-dest.x)^2+(p.z-dest.z)^2)
                if d.carrier~=carrier then d.waypoint=nil end
                if d.carrier~=carrier or not d.best or remaining<d.best-32 then
                    d.progress,d.best,d.carrier=c.frame,remaining,carrier
                end
                local retry=c.frame-d.progress>900
                if retry then
                    d.attempt=d.attempt+1
                    d.progress,d.best,d.waypoint=c.frame,remaining,nil
                    c.send(truck,CMD.STOP,{},'launch delivery retry',true)
                end
                if carrier then
                    if not d.waypoint then
                        local waypoint,index=approach(dest,c.definition(truck).id,d.attempt)
                        if waypoint then d.waypoint,d.attempt=waypoint,index end
                    end
                    if d.waypoint and c.send(truck,CMD.MOVE,d.waypoint,'launch delivery',retry) then
                        M.status='delivering warhead to launcher'
                    else
                        M.status='waiting: launcher approach blocked'
                    end
                else
                    c.send(truck,CMD.LOAD_UNITS,{payload},'launch pickup',retry)
                    M.status='collecting warhead'
                end
            else
                delivery=nil
                M.status='waiting: free warhead transport'
            end
        else delivery=nil end
        return reserveM,reserveE
    end
    return M
end
