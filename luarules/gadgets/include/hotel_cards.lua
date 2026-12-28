-- Only the projector chooses a recipient. Clients animate the cards locally.
-- Never attach cargo to a victim or change its orders, speed or blocking.
return function(S,G,shared,gaia,walkers,cars)
    local getCarrier,getPosition=S.GetUnitTransporter,S.GetUnitPosition
    local getTeam,getNearby=S.GetUnitTeam,S.GetUnitsInCylinder
    local preferCar,previous=false,nil
    local api={}
    local function react(id,swat)
        -- The unit-script gadget installs these functions after gadget loading.
        local env=S.UnitScript.GetScriptEnv(id)
        return env and env.hotelCardReaction and S.UnitScript.CallAsUnit(id,env.hotelCardReaction,swat)
    end
    local function choose(source,carrier,x,z,frame)
        local best,score,vehicle
        for _,id in ipairs(getNearby(x,z,132,gaia)) do
            local record=G.CivilianTable[id]
            local isCar=record and cars[record.defID] and true or false
            if record and id~=carrier and (isCar or walkers[record.defID])
                and not (G.DisguiseCivilianFor and G.DisguiseCivilianFor[id])
                and not getCarrier(id) then
                local tx,_,tz=getPosition(id)
                if tx then
                    -- Alternate kerb and cab when both are available. Rotate
                    -- within each crowd instead of fixating on one pedestrian.
                    local cost=(tx-x)^2+(tz-z)^2+(isCar==preferCar and 0 or 18000)
                        +(id==previous and 36000 or 0)
                    if (not best or cost<score or (cost==score and id<best))
                        and (isCar or react(id,false)) then
                        best,score,vehicle=id,cost,isCar
                    end
                end
            end
        end
        if best then
            previous,preferCar=best,not vehicle
            return {source=source,carrier=carrier,target=best,vehicle=vehicle,start=frame}
        end
        return {source=source,carrier=carrier}
    end
    function api.Update(frame)
        local state=G.CivilianServicePayloadVariants
        local source=state and state.projector
        local carrier=source and getCarrier(source)
        if not carrier or getTeam(carrier)~=gaia then shared.HotelCardFlight=nil;return end
        local x,_,z=getPosition(source)
        if not x then shared.HotelCardFlight=nil;return end
        local flight=shared.HotelCardFlight
        local id=flight and flight.target
        if id and source==flight.source and carrier==flight.carrier and G.CivilianTable[id]
            and getTeam(id)==gaia and not getCarrier(id) and frame-flight.start<96 then
            local tx,_,tz=getPosition(id)
            if tx and (tx-x)^2+(tz-z)^2<212^2 then
                if not flight.vehicle and frame-flight.start==24 and react(id,true) then
                    flight.swat=frame
                end
                return
            end
        end
        shared.HotelCardFlight=choose(source,carrier,x,z,frame)
    end
    function api.Remove(id)
        local state=G.CivilianServicePayloadVariants
        if state and state.projector==id then state.projector=nil end
        local f=shared.HotelCardFlight
        if f and (f.source==id or f.carrier==id or f.target==id) then shared.HotelCardFlight=nil end
        if id==previous then previous=nil end
    end
    return api
end
