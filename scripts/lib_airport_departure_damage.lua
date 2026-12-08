-- Airport scenery aircraft share the building's damage exposure, not its HP.
-- One roll per departure prevents rapid-fire weapons guaranteeing a crash.
return function(unitID)
    local exposureFrames = 15 * (Game.gameSpeed or 30)
    local airborneFrames = math.ceil(0.5 * (Game.gameSpeed or 30))
    local crashChance = 25
    local lastHit = -math.huge
    local active, dead = {}, false
    local self = {}

    function self.Hit(weaponDefID, damage)
        if not dead and weaponDefID and weaponDefID >= 0 and damage > 0 then
            lastHit = Spring.GetGameFrame()
        end
        return damage
    end

    function self.Begin(parts, cleanup)
        local flight = {crashed=dead}
        if dead then return flight end
        active[flight] = true
        local started = Spring.GetGameFrame()
        StartThread(function()
            while active[flight] and not dead do
                Sleep(200)
                if not active[flight] or dead then return end
                local now = Spring.GetGameFrame()
                if now-started >= airborneFrames and now-lastHit <= exposureFrames then
                    -- Decide once, even if further bullets strike this airport.
                    if math.random(1,100) <= crashChance then
                        flight.crashed = true
                        for _,part in ipairs(parts) do
                            -- Native debris owns the fall, spin, fire and smoke;
                            -- it survives the parent airport's animation/reset.
                            Explode(part, SFX.FALL + SFX.FIRE + SFX.SMOKE
                                + SFX.NO_HEATCLOUD + SFX.NO_CEG_TRAIL)
                        end
                        cleanup()
                    end
                    return
                end
            end
        end)
        return flight
    end

    function self.Lost(flight)
        return dead or flight.crashed or flight.finished
    end

    function self.Finish(flight)
        active[flight] = nil
        flight.finished = true
    end

    function self.Shutdown()
        dead = true
        active = {}
    end
    return self
end
