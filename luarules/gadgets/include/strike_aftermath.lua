-- Only lethal strikes leave fires. A physics payload queues its kills until
-- the next ten-frame spawn tick. A godrod deals ordinary Recoil damage.
return function(S,GG,objectives,houses,occupants)
    local frame,position,ground=S.GetGameFrame,S.GetUnitPosition,S.GetGroundHeight
    local health,definition=S.GetUnitHealth,S.GetUnitDefID
    local pending,nuclear={},{}
    local api={}

    local function building(defID)
        return houses[defID] or occupants[defID] or objectives[defID]
    end
    function api.Mark(id,defID,delay)
        defID=defID or definition(id)
        if not building(defID) then return end
        pending[id]=frame()+(delay or 0)
    end
    function api.Hit(id,defID)
        -- ApplyDamage precedes UnitDamaged. Never attribute a subsequent kill
        -- to a nonlethal hit, even one in the same frame.
        if building(defID) and (health(id) or 1)<=0 then pending[id]=frame() end
    end
    function api.Destroyed(id)
        local deadline=pending[id]
        if not deadline then return end
        pending[id]=nil
        if deadline<frame() or not GG.CloudVolume then return end
        local x,_,z=position(id)
        if not x then return end
        local y=ground(x,z)
        if y<0 then
            if objectives[definition(id)]~='water' then return end
            y=0
        end
        GG.CloudVolume.Burst('ruinFire',x,y,z,.88+(id%13)*.02)
    end
    -- A destroyed loaded launcher uses a one-tick godrod for its damage.
    -- Distinguish it by projectile, never by proximity to another strike.
    function api.LoadedLauncher(projectile)
        nuclear[projectile]=frame()+3
    end
    function api.Impact(projectile,x,y,z)
        local expiry=nuclear[projectile]
        if projectile then nuclear[projectile]=nil end
        if GG.CloudVolume then
            GG.CloudVolume.Burst(expiry and expiry>=frame() and 'nuclear' or 'impact',x,y,z)
        end
    end
    function api.RemoveProjectile(id) nuclear[id]=nil end
    return api
end
