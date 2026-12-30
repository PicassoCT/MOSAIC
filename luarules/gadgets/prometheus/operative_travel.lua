-- Only Prometheus-owned units use this controller. A jump is an ordinary
-- build followed by steering the passenger, never a teleport or a free unit.
return function(coast,team,issue)
    local height,canMove=Spring.GetGroundHeight,Spring.TestMoveOrder
    local buildPos,testBuild=Spring.Pos2BuildPos,Spring.TestBuildOrder
    local carrier,unitDef,owner=Spring.GetUnitTransporter,Spring.GetUnitDefID,Spring.GetUnitTeam
    local health,cloaked=Spring.GetUnitHealth,Spring.GetUnitIsCloaked
    local gameRule,unitRule=Spring.GetGameRulesParam,Spring.GetUnitRulesParam
    local abs,max,ceil=math.abs,math.max,math.ceil
    local water=VFS.Include("luarules/configs/operative_water.lua")
    local chute=UnitDefNames.air_parachut
    local fps=Game.gameSpeed
    local travel,escape={},{}
    local crisis={launchleak=true,anarchy=true,postlaunch=true,pacification=true}
    local offsets={{32,0},{-32,0},{0,32},{0,-32},{32,32},{-32,-32},{-32,32},{32,-32}}
    local M={active=travel}
    local function squared(p,x,z) return (p.x-x)^2+(p.z-z)^2 end
    local function wounded(id)
        local hp,full=health(id)
        return not hp or hp<full*.4
    end
    function M.Forget(id)
        travel[id],escape[id]=nil,nil
        coast.Forget(id)
    end
    function M.Exposed(id,def,p,x,z)
        return def.canCloak and squared(p,x,z)>600^2
            and (M.escalated or (gameRule and crisis[gameRule("GlobalGameState:")])) and not cloaked(id)
    end
    function M.CloakBlocked(id,frame)
        return unitRule(id,"betrayal_defector")==1 or (unitRule(id,"swim_cloak_until") or 0)>frame
    end
    -- Project each known observer onto the proposed segment. Walking away
    -- from existing exposure is safer than entering or lingering in it.
    -- Only a checkpoint can positively identify a disguised operative.
    function M.Discovery(p,goal,observers)
        local dx,dz=goal.x-p.x,goal.z-p.z
        local length2=dx*dx+dz*dz
        if length2<1 then return false,false,false end
        local watched,arrival=false,false
        for _,eye in ipairs(observers) do
            local x,z=eye.pos.x-p.x,eye.pos.z-p.z
            local t=math.min(1,(x*dx+z*dz)/length2)
            local ending=(x-dx)^2+(z-dz)^2
            if t>0 or ending<=eye.range2 then
                local nearest=t>0 and ((x-t*dx)^2+(z-t*dz)^2) or ending
                if eye.check and nearest<=eye.check then return true,true,true end
                if nearest<=eye.range2 then watched=true end
                if ending<=eye.range2 then arrival=true end
            end
        end
        return false,watched,arrival
    end
    function M.Fit(id)
        return not wounded(id) and unitRule(id,"betrayal_pending")~=1 and unitRule(id,"swim_cloak_pending")~=1
    end
    -- The canopy steers each axis separately. Check that actual L-shaped
    -- approach, including the dry ground where altitude is consumed.
    local function canGlide(def,p,goal)
        local dx,dz=goal[1]-p.x,goal[3]-p.z
        local span=max(abs(dx),abs(dz))
        if span<1 or span>1800 then return false end
        local steps=ceil(span/16)
        local altitude=height(p.x,p.z)+150-3*fps*water.dropStep
        local function axis(delta,t)
            return delta<0 and max(-t,delta) or math.min(t,delta)
        end
        local crossed=false
        for i=1,steps do
            local t=span*i/steps
            local y=height(p.x+axis(dx,t),p.z+axis(dz,t))
            if y<0 then crossed=true
            else
                if crossed then break end
                altitude=altitude-span/steps*water.dropStep/water.glideStep
                if altitude<=y+20 then return false end
            end
        end
        return crossed and (not canMove or canMove(def.id,goal[1],goal[2],goal[3]))
    end
    local function placement(p)
        for _,d in ipairs(offsets) do
            local x,z=p.x+d[1],p.z+d[2]
            if x>=16 and z>=16 and x<Game.mapSizeX-16 and z<Game.mapSizeZ-16 then
                local bx,by,bz=buildPos(chute.id,x,height(x,z),z,0)
                if bx and height(bx,bz)>=0 and testBuild(chute.id,bx,by,bz,0)==2 then
                    return {bx,by,bz,0}
                end
            end
        end
    end
    local function launch(id,def,p,trip,frame,pay)
        if not canGlide(def,p,trip.landing) then return false end
        local site=placement(p)
        if not site or not pay(id,chute,trip.cmd,true) then return false end
        if not issue(id,-chute.id,site) then return false end
        trip.phase,trip.expires="deploy",frame+15*fps
        return true
    end
    -- Return true when the mission is being staged, false when it would be
    -- unsafe, nil for a survivable swim if flight is unavailable.
    function M.Begin(id,def,p,cmd,params,job,crossing,frame,pay)
        if crossing.launch and chute and buildPos and testBuild and pay(id,chute,cmd,false) then
            local trip={cmd=cmd,params=params,job=job,landing=crossing.landing,
                launch=crossing.launch,phase="approach",expires=frame+120*fps}
            local q=trip.launch
            local started
            if squared(p,q.x,q.z)>60^2 then
                started=issue(id,CMD.MOVE,{q.x,height(q.x,q.z),q.z})
            else
                started=launch(id,def,p,trip,frame,pay)
            end
            if not started then return false end
            travel[id]=trip
            return true
        end
        local hp,full=health(id)
        if not hp or hp-crossing.damage<full*.4 then return false end
    end
    -- Return the original mission only after verified touchdown. A failed
    -- build must never release a queued MOVE which would swim the channel.
    function M.Advance(id,def,p,frame,pay)
        local trip=travel[id]
        local ride=carrier(id)
        if ride then
            if not chute or unitDef(ride)~=chute.id or owner(ride)~=team then return false end
            -- A passenger may lose its MOVE while the canopy still floats
            -- over water. Retry only after six seconds without progress.
            local remaining=squared(p,trip.landing[1],trip.landing[3])
            if trip.phase~="glide" or (frame>=trip.check and remaining>32^2 and
                remaining>=trip.remaining and height(p.x,p.z)<0) then
                if not issue(id,CMD.MOVE,trip.landing) then return false end
                trip.phase="glide"
            end
            if not trip.check or frame>=trip.check then
                trip.check,trip.remaining=frame+6*fps,remaining
            end
            return true
        end
        if trip.phase=="glide" then
            if height(p.x,p.z)<0 or squared(p,trip.landing[1],trip.landing[3])>128^2 then return false end
            travel[id]=nil
            return trip
        end
        if frame>=trip.expires or (trip.cmd<0 and wounded(id)) then return false end
        if trip.phase=="approach" then
            if height(p.x,p.z)<-water.swimDepth or M.Exposed(id,def,p,trip.params[1],trip.params[3]) then
                return false
            end
            if squared(p,trip.launch.x,trip.launch.z)<=60^2 then
                return launch(id,def,p,trip,frame,pay)
            end
        end
        return true
    end
    function M.Rescue(id,def,p,frame,dest)
        if p.y>2 or height(p.x,p.z)>=-water.wadeDepth then escape[id]=nil;return end
        if escape[id] and frame<escape[id] then return true end
        local hp,full=health(id)
        -- Without a safe destination, waiting for a disguise in the river
        -- is lethal. Leave before the ordinary cloak veto can issue STOP.
        if hp and hp-water.damage>=full*.4 and dest and not M.Exposed(id,def,p,dest.x,dest.z) then return end
        local bank=coast.Bank(def,p)
        if bank then issue(id,CMD.MOVE,bank) end
        escape[id]=frame+6*fps
        return true
    end
    return M
end
