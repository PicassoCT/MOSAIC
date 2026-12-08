-- Shared arrival safety: a city emergency closes civilian destinations, while
-- local weapon hits keep a particular terminal closed for thirty seconds.
return function(unitID)
    local normal = getGameConfig().game.states.normal
    local danger = GG.CivilianTransitDangerUntil or {}
    GG.CivilianTransitDangerUntil = danger
    local self = {}
    local dead = false
    function self.InCrisis() return GG.GlobalGameState ~= normal end
    function self.UnderFire(id)
        return Spring.GetGameFrame() < (danger[id or unitID] or -1)
    end
    function self.Safe(id) return not dead and not self.InCrisis() and not self.UnderFire(id) end
    function self.Hit(weaponDefID, damage)
        if weaponDefID and weaponDefID >= 0 and damage > 0 then
            danger[unitID] = Spring.GetGameFrame()+30*(Game.gameSpeed or 30)
        end
        return damage
    end
    function self.Delay(ms)
        while ms > 0 do
            if not self.Safe() then return false end
            local step = math.min(ms,250)
            Sleep(step)
            ms = ms-step
        end
        return self.Safe()
    end
    function self.MoveWhileSafe(p, axis, target, speed)
        if not self.Safe() then return false end
        Move(p,axis,target,speed)
        while Spring.UnitScript.IsInMove(p,axis) do
            if not self.Safe() then return false end
            Sleep(100)
        end
        return self.Safe()
    end
    function self.Exit(x,y,z)
        local inset = 32
        local distances = {x,Game.mapSizeX-x,z,Game.mapSizeZ-z}
        local side = 1
        for i=2,4 do if distances[i]<distances[side] then side=i end end
        if side==1 then x=inset elseif side==2 then x=Game.mapSizeX-inset
        elseif side==3 then z=inset else z=Game.mapSizeZ-inset end
        return x,math.max(y,Spring.GetGroundHeight(x,z)+150),z
    end
    function self.Shutdown() dead=true;danger[unitID]=nil end
    return self
end
