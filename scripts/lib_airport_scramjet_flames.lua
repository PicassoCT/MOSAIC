-- One independent flame per aircraft; replace at the VTOL transition.
-- Keep both vertical flight phases at the established liftoff size in world
-- units. Sizing landing from the small hull mesh made it about 40 times smaller.
local vtolFlame = {length=480, width=60}
return function(unitID)
    local active, dead = {}, false
    local self = {}
    function self.StartLanding(nr, nozzle, jet, pad, padScale)
        if dead or not GG.SmokeRibbon then return false end
        local slot = 'airport-scramjet-'..nr
        local ok,err = GG.SmokeRibbon.Set(unitID,slot,nozzle,{
            mode='landing', padPiece=pad,
            -- All ten parking pivots sit 260 authored units above the deck.
            -- Their tiny helper meshes do not describe the landing surface.
            padLocal={0,0,-260 * padScale,1100 * padScale},
            directionSpace='world', direction={0,-1,0},
            length=vtolFlame.length, width=vtolFlame.width,
            curl=0.65, speed=3, strands=4,
            colorStart={0.75,0.88,1,0.95}, colorEnd={0.36,0.2,1,0},
            emission={3.8,0.9}, windAffected=true, windInfluence=0.15, trailTime=0.5,
            motionAffected=false, distanceCulling=false, drawInIcon=true,
        })
        if ok then active[nr]=slot
        else Spring.Echo('Airport scramjet landing flame: '..tostring(err)) end
        return ok
    end
    function self.Start(nr, nozzle, jet, forward)
        if dead or not GG.SmokeRibbon then return false end
        local slot='airport-scramjet-'..nr
        local ok,err=GG.SmokeRibbon.Set(unitID,slot,nozzle,{
            directionSpace=forward and 'piece' or 'world', direction={0,-1,0},
            -- Follow the hull's heading, not the old spinning flame mesh.
            directionPiece=forward and jet or nil,
            length=forward and 900 or vtolFlame.length,
            width=forward and 54 or vtolFlame.width,
            curl=0.22, speed=3.2, strands=3,
            colorStart={0.75,0.88,1,0.95}, colorEnd={0.36,0.2,1,0},
            emission={3.8,0.9}, windAffected=true, windInfluence=0.12, trailTime=0.4,
            motionAffected=false, distanceCulling=false, drawInIcon=true,
        })
        if ok then active[nr]=slot
        else Spring.Echo('Airport scramjet flame: '..tostring(err)) end
        return ok
    end
    function self.Stop(nr)
        if active[nr] and GG.SmokeRibbon then GG.SmokeRibbon.Remove(unitID,active[nr]) end
        active[nr]=nil
    end
    function self.Shutdown()
        dead=true
        for nr in pairs(active) do self.Stop(nr) end
    end
    return self
end
