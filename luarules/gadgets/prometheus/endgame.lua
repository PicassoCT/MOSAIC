-- Per-team state. Rebuilt on the strategic tick from eligible fighters and
-- current intelligence. No stored unit positions from the enemy roster.
local policy=VFS.Include("luarules/configs/prometheus/endgame.lua")
local close,survive=policy.close,policy.survive
local floor,sqrt=math.floor,math.sqrt
local function distance(a,b) return (a.x-b.x)^2+(a.z-b.z)^2 end
local function towards(a,b,step)
    local d=sqrt(distance(a,b))
    if d<=step then return b end
    return {x=a.x+(b.x-a.x)*step/d,z=a.z+(b.z-a.z)*step/d}
end

return function()
    local M={closing=false,surviving=false,status='normal',memory=policy.memory}
    local jobs,focus,stage,sweep={},nil,nil,nil
    local retry,holdUntil=0,0
    local searched={}
    function M.Survival(frame,balance,n)
        if not M.surviving and balance<=-survive.losses and n<=survive.enterForce then
            M.surviving=true
            holdUntil=frame+survive.minimumFrames
        elseif frame>=holdUntil and (balance>=0 or n>=survive.recoverForce) then
            M.surviving=false
        end
        M.status=M.surviving and 'survive and launch' or 'normal'
    end

    function M.Offensive(frame,balance,n,material,protected,emergency)
        if M.closing then
            if emergency or not protected or balance<0 or n<close.holdForce or material<close.holdMaterial then
                M.closing=false
                jobs,focus,stage,sweep={},nil,nil,nil
                retry=frame+close.retryFrames
            end
        elseif protected and not emergency and frame>=retry and balance>0
            and n>=close.enterForce and material>=close.enterMaterial then
            M.closing=true
        end
        M.status=M.closing and 'close the net' or 'normal'
    end

    function M.Priority(t)
        if t.restore then return 0 end
        return policy.priority[t.producerName or t.def.name] or (t.kind=='production' and 3 or 1)
    end

    -- Keep survivors in their jobs. Fill vacancies in sorted unit order.
    -- Ground-only missions must never be led by an anti-air truck.
    local function split(force)
        local assault,screen=floor(#force*close.assaultShare+.5),floor(#force*close.screenShare+.5)
        local limits={assault=assault,screen=screen,defence=#force-assault-screen}
        local groups={assault={},screen={},defence={}}
        local nextJobs={}
        local function assign(u,role)
            if role and #groups[role]<limits[role] and (role~='assault' or not policy.airOnly[u.def.name]) then
                local group=groups[role]
                group[#group+1]=u
                nextJobs[u.id]=role
                u.role,u.slot=role,#group
                return true
            end
        end
        for _,u in ipairs(force) do assign(u,jobs[u.id]) end
        for _,u in ipairs(force) do
            if not u.role and not assign(u,'assault') and not assign(u,'screen') and not assign(u,'defence') then
                -- A surplus of AA stays back.
                limits.defence=limits.defence+1
                assign(u,'defence')
            end
        end
        jobs=nextJobs
        return groups
    end

    -- Choose a real member at the centre of the largest local group. A
    -- straggler on the far side of the river cannot drag the rally into water.
    local function core(group)
        local best,near,total
        for _,u in ipairs(group) do
            local n,sum=0,0
            for _,other in ipairs(group) do
                local d=distance(u.pos,other.pos)
                if d<=close.regroupRadius^2 then n=n+1;sum=sum+d end
            end
            if not near or n>near or (n==near and sum<total) then best,near,total=u.pos,n,sum end
        end
        return best,near
    end

    local function choose(c,origin,n)
        local best,rank,score
        for _,t in ipairs(c.targets) do
            local r=M.Priority(t)
            if r>0 and (not rank or r>=rank) and not c.avoid(t.id,c.frame)
                and (t.kind~='objective' or c.debt<=0) then
                local danger=c.risk(t.pos,650)
                if danger<=2*n then
                    local s=t.value/(1+distance(origin,t.pos)/1000000+danger)
                    if focus==t.id then s=s*2 end
                    if not rank or r>rank or s>score then best,rank,score=t,r,s end
                end
            end
        end
        focus=best and best.id
        return best,rank
    end

    -- Sweep public city blocks between leads. Timeouts rotate inaccessible
    -- sectors too. Only the sector visit count survives a sweep.
    local function district(c,origin)
        if sweep and (distance(origin,sweep.pos)<400^2 or c.frame>=sweep.untilFrame) then
            searched[sweep.sector]=(searched[sweep.sector] or 0)+1
            sweep=nil
        end
        if not sweep then
            local best,score
            for _,h in ipairs(c.houses) do
                local key=c.sector(h.pos)
                local s=((searched[key] or 0)+(c.surveyed[key] or 0))*c.penalty+distance(c.start or origin,h.pos)
                if (not score or s<score) and c.risk(h.pos,650)<3 then
                    best,score=h,s
                end
            end
            if best then sweep={pos=best.pos,sector=c.sector(best.pos),untilFrame=c.frame+close.sweepFrames} end
        end
        return sweep and sweep.pos
    end

    function M.Plan(c,force)
        local groups=split(force)
        local attack=groups.assault
        if #attack==0 then M.status='close the net / no ground attackers';return end
        local origin,near=core(attack)
        local target,rank=choose(c,origin,#attack)
        local dest=target and target.pos
        if not rank or rank<=1 then
            -- Do not let a distant public objective monopolise every search.
            if not target or (target.kind=='objective' and floor(c.frame/close.sweepFrames)%2==0) then
                local block=district(c,origin)
                if block then dest,target=block,nil end
            end
        end
        if not dest then dest=c.home end
        if near*3>=#attack*2 then stage=nil
        elseif not stage or c.frame>=stage.untilFrame then
            stage={pos=origin,untilFrame=c.frame+600}
        end
        local outmatched=c.risk(origin,500)>math.max(3,near*2)
        local goal=outmatched and c.home or stage and stage.pos or towards(origin,dest,close.step)
        for _,u in ipairs(attack) do
            u.goal=goal
            -- If the short waypoint falls in a river, allow the engine to
            -- route to the far bank via a bridge instead of stalling here.
            if not stage and goal~=dest then u.fallback=dest end
            u.withdraw=outmatched
            if not stage and not outmatched and target and target.kind~='production' and target.kind~='network'
                and c.compatible(u.def,target.def) and distance(u.pos,dest)<=500^2 then u.target=target end
        end
        -- Screen both approaches while the separate checkpoint guards hold their posts.
        local length=math.max(1,sqrt(distance(origin,dest)))
        for _,u in ipairs(groups.screen) do
            local offset=(u.slot%2==0 and 1 or -1)*(300+100*floor((u.slot-1)/2))
            u.goal={x=goal.x+offset*(dest.z-origin.z)/length,z=goal.z-offset*(dest.x-origin.x)/length}
            u.withdraw=outmatched
            u.fallback=goal
        end
        for _,u in ipairs(groups.defence) do u.goal=c.home end
        local phase=outmatched and 'withdraw' or stage and 'assemble' or target and 'advance' or 'sweep'
        M.status=('close the net / %s assault=%d screen=%d defence=%d together=%d contact=%s'):format(
            phase,#attack,#groups.screen,#groups.defence,near,target and (target.kind..'/'..target.id) or 'none')
    end
    return M
end
