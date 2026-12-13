local M={}
function M.New(S,G,Game,names,weaponNames,cfg,fireEffect)
    local api,posts,batches,finished,rockets,projectiles={},{},{},{},{},{}
    local postDef,productDef=names[cfg.name].id,names[cfg.product].id
    local unitTargets,projectileTargets,decoyTargets,decoyUnits={},{},{},{}
    for name in pairs(cfg.unitTargets) do if names[name] then unitTargets[names[name].id]=true end end
    for name in pairs(cfg.decoyUnitTargets) do if names[name] then decoyTargets[names[name].id]=true end end
    for name in pairs(cfg.projectileTargets) do if weaponNames[name] then projectileTargets[weaponNames[name].id]=true end end
    api.projectileTargets=projectileTargets
    local access={inlos=true}
    local function keys(t) local r={};for id in pairs(t) do r[#r+1]=id end;table.sort(r);return r end
    local function alive(id) return S.ValidUnitID(id) and not S.GetUnitIsDead(id) end
    local function protagon(team) return G.MaterialEconomy and G.MaterialEconomy.Side(team)=='protagon' end
    local function ready(id)
        if not alive(id) or not protagon(S.GetUnitTeam(id)) or not S.GetUnitIsActive(id) then return false end
        local hp,_,stun,_,built=S.GetUnitHealth(id)
        return hp and hp>0 and (built or 0)>=1 and (stun or 0)<hp
    end
    local function publish(id)
        local p=posts[id]
        S.SetUnitRulesParam(id,'helion_intercepts',p.charges,access)
        S.SetUnitRulesParam(id,'helion_next_shot',p.nextShot,access)
        S.SetUnitTooltip(id,'Helion Laser Airspace Blockade — '..p.charges..'/'..cfg.capacity..
            ' intercepts | ICBMs and cruise missiles | Manufacture intercepts in the build menu')
    end
    function api.CanCreate(def,builder,team)
        if def==postDef then return protagon(team) end
        if def==productDef then
            return posts[builder]~=nil and ready(builder) and S.GetUnitTeam(builder)==team
                and posts[builder].charges<cfg.capacity
        end
        return true
    end
    function api.Track(id,def,team,builder)
        if def==postDef then
            posts[id]={charges=math.max(0,math.min(cfg.capacity,math.floor(S.GetUnitRulesParam(id,'helion_intercepts') or 0))),
                nextShot=S.GetUnitRulesParam(id,'helion_next_shot') or 0}
            S.SetUnitCloak(id,false);publish(id)
        elseif def==productDef then
            local _,_,_,_,built=S.GetUnitHealth(id)
            if builder and posts[builder] and (built or 0)<1 and S.GetUnitTeam(builder)==team then
                batches[id]={post=builder,team=team};finished[id]=nil
            else finished[id]=true end
        elseif unitTargets[def] then
            decoyUnits[id]=decoyTargets[def]
            if not decoyUnits[id] or S.GetUnitRulesParam(id,'decoy_intercepted')~=1 then
                rockets[id]=S.GetGameFrame()+cfg.acquisitionFrames
            end
        end
    end
    function api.BuildStep(builder,team,id,def,part)
        if def~=productDef then return true end
        local batch=batches[id]
        return part>0 and batch and batch.post==builder and batch.team==team and api.CanCreate(def,builder,team) or false
    end
    function api.Finish(id,def,team)
        if def~=productDef then return end
        local batch=batches[id];batches[id]=nil
        if batch and not finished[id] and batch.team==team and api.CanCreate(def,batch.post,team) then
            posts[batch.post].charges=posts[batch.post].charges+1;publish(batch.post)
        end
        finished[id]=true
    end
    local function cancelBatches(id)
        for product,batch in pairs(batches) do
            if batch.post==id or product==id then batches[product]=nil;finished[product]=true end
        end
    end
    function api.Remove(id)
        if posts[id] then cancelBatches(id) end
        posts[id],batches[id],finished[id],rockets[id],decoyUnits[id]=nil,nil,nil,nil,nil
    end
    function api.Capture(id,def,team)
        cancelBatches(id)
        if posts[id] then posts[id].charges=0;posts[id].nextShot=0;publish(id)
        elseif unitTargets[def] then
            decoyUnits[id]=decoyTargets[def]
            if not decoyUnits[id] or S.GetUnitRulesParam(id,'decoy_intercepted')~=1 then
                rockets[id]=S.GetGameFrame()+cfg.acquisitionFrames
            end
        end
    end
    function api.Cloak(id) return posts[id]==nil end
    function api.ProjectileCreated(id,owner,def)
        if projectileTargets[def] then projectiles[id]=S.GetGameFrame()+cfg.acquisitionFrames end
    end
    function api.ProjectileDestroyed(id) projectiles[id]=nil end
    local function inMap(x,z) return x and x>=0 and z>=0 and x<=Game.mapSizeX and z<=Game.mapSizeZ end
    local function intercept(id,frame,x,y,z,team,target,projectile)
        local p=posts[id]
        if not ready(id) or team==nil
            or S.AreTeamsAllied(S.GetUnitTeam(id),team) or not inMap(x,z) then return false end
        -- Track one target per battery/frame, including during cooldown or when
        -- empty. Do not swivel to every member of a salvo in the same frame.
        if p.aimFrame ~= frame then
            p.aimFrame, p.aimTarget, p.aimProjectile = frame, target, projectile
            local env = S.UnitScript.GetScriptEnv(id)
            p.aimReady = env and env.AimHelion and
                S.UnitScript.CallAsUnit(id, env.AimHelion, x, y, z) == true
        end
        if p.aimTarget ~= target or p.aimProjectile ~= projectile or not p.aimReady
            or p.charges == 0 or frame < p.nextShot then return false end
        local decoy = not projectile and decoyUnits[target]
        if decoy then
            local env = S.UnitScript.GetScriptEnv(target)
            if not env or not env.BeginDecoyCrash
                or S.UnitScript.CallAsUnit(target,env.BeginDecoyCrash)~=true then return false end
        end
        p.charges=p.charges-1;p.nextShot=frame+cfg.cooldownFrames;publish(id)
        local emitter=(S.GetUnitPieceMap(id) or {}).Emitor
        local sx,sy,sz
        if emitter then sx,sy,sz=S.GetUnitPiecePosDir(id,emitter) end
        if not sx then sx,sy,sz=S.GetUnitPosition(id);sy=sy+45 end
        if fireEffect then fireEffect(id,sx,sy,sz,x,y,z) end
        -- Show the missile breaking up without invoking its original payload.
        -- A decoy instead remains alive for its unpowered crash animation.
        if not decoy then S.SpawnCEG(cfg.interceptionEffect,x,y,z,0,1,0) end
        if projectile then projectiles[target]=nil;S.DeleteProjectile(target)
        else
            rockets[target]=nil
            if not decoy then S.DestroyUnit(target,false,true) end
        end
        return true
    end
    function api.Frame(frame)
        for _,id in ipairs(keys(finished)) do finished[id]=nil;if alive(id) then S.DestroyUnit(id,false,true) end end
        local defenses=keys(posts)
        -- Launched rockets (including decoys) have priority over cruise missiles.
        for _,id in ipairs(keys(rockets)) do
            if not alive(id) or (decoyUnits[id] and S.GetUnitRulesParam(id,'decoy_intercepted')==1) then rockets[id]=nil
            elseif frame>=rockets[id] then
                local _, _, _, _, built = S.GetUnitHealth(id)
                if (built or 0) >= 1 then
                    local x,y,z=S.GetUnitPosition(id)
                    for _,post in ipairs(defenses) do
                        if intercept(post,frame,x,y,z,S.GetUnitTeam(id),id,false) then break end
                    end
                end
            end
        end
        for _,id in ipairs(keys(projectiles)) do
            local x,y,z=S.GetProjectilePosition(id)
            if not x then projectiles[id]=nil
            elseif frame>=projectiles[id] then
                for _,post in ipairs(defenses) do
                    if intercept(post,frame,x,y,z,S.GetProjectileTeamID(id),id,true) then break end
                end
            end
        end
    end
    return api
end
return M
