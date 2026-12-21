-- Shared water eligibility; the unit's existing cloak loop owns animation updates.
local spGetUnitPosition = Spring.GetUnitPosition
local spGetGroundHeight = Spring.GetGroundHeight
local spGetUnitTransporter = Spring.GetUnitTransporter
local spGetGameFrame = Spring.GetGameFrame
local spSetUnitCloak = Spring.SetUnitCloak
local spGetUnitVelocity = Spring.GetUnitVelocity
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local mathSin, mathRad = math.sin, math.rad
local M = {names = {operativeasset=true, operativepropagator=true, operativeinvestigator=true}}
local cloakCooldownFrames = 60 * ((Game and Game.gameSpeed) or 30)
local allied = {allied=true}

function M.InWater(id, depth)
    if spGetUnitTransporter(id) then return false end
    local x,y,z = spGetUnitPosition(id)
    return x ~= nil and y <= 2 and spGetGroundHeight(x,z) < -(depth or 1)
end

-- Unit rules share the wet/drying state between unit scripts and the engine's
-- cloak gate. Only water-entry/exit transitions write; no per-tick timer spam.
function M.CloakBlocked(id)
    local wet = spGetUnitRulesParam(id, 'swim_cloak_pending') == 1
    if M.InWater(id) then
        if not wet and M.InWater(id, 8) then
            spSetUnitRulesParam(id, 'swim_cloak_pending', 1, allied)
        end
        return true
    end
    local frame = spGetGameFrame()
    if wet then
        spSetUnitRulesParam(id, 'swim_cloak_pending', 0, allied)
        spSetUnitRulesParam(id, 'swim_cloak_until', frame + cloakCooldownFrames, allied)
        return true
    end
    return frame < (spGetUnitRulesParam(id, 'swim_cloak_until') or 0)
end

function M.New(id, turn, move, translationScale)
    local scale = translationScale or 1
    local pieces = Spring.GetUnitPieceMap(id)
    local active = false
    local reportedSwimming = false
    local bodyNames = {"center", "Torso", "Head", "UpArm1", "UpArm2", "LowArm1", "LowArm2",
        "UpLeg1", "UpLeg2", "LowLeg1", "LowLeg2"}
    local function rotate(name, axis, degrees)
        if pieces[name] then turn(pieces[name], axis, mathRad(degrees), 3) end
    end
    local function reset()
        for _, name in ipairs(bodyNames) do
            for axis=1,3 do rotate(name, axis, 0) end
        end
        if pieces.center then move(pieces.center, 2, 0, 8 * scale) end
    end
    return {
        InWater = function() return M.InWater(id) end,
        CloakBlocked = function() return M.CloakBlocked(id) end,
        Active = function() return active end,
        Update = function(suspended)
            local inWater = M.InWater(id)
            if M.CloakBlocked(id) then spSetUnitCloak(id, false) end
            if not inWater then reportedSwimming = false end
            if suspended then active=false; return end
            local swimming = M.InWater(id, 8)
            if not swimming then
                if active then reset() end
                active = false
                return
            end
            if not active then reset() end
            active = true
            -- One fixed-location radio report per swim, even if another body
            -- animation temporarily suspends the strokes or we reach shallows.
            if not reportedSwimming and GG and GG.ReportSwimming then
                reportedSwimming = GG.ReportSwimming(id) == true
            end
            -- Prone crawl with alternating arm pulls and flutter kicks. Idle
            -- swimmers paddle more gently; simulation frames keep it deterministic.
            local vx,_,vz = spGetUnitVelocity(id)
            local moving = vx and vx*vx+vz*vz > 0.01
            local stroke = mathSin(spGetGameFrame() * (moving and 0.12 or 0.065))
            -- Positive pitch tips the head toward the unit's forward axis.
            -- Counter-rotate the neck so the face stays above the surface.
            rotate("center", 1, moving and 70 or 35)
            rotate("Torso", 1, 0)
            rotate("Head", 1, -25)
            rotate("UpArm1", 1, -65 + stroke*65)
            rotate("UpArm2", 1, -65 - stroke*65)
            rotate("UpArm1", 3, -18)
            rotate("UpArm2", 3, 18)
            rotate("LowArm1", 1, -25 - stroke*20)
            rotate("LowArm2", 1, -25 + stroke*20)
            rotate("UpLeg1", 1, stroke*18)
            rotate("UpLeg2", 1, -stroke*18)
            rotate("LowLeg1", 1, 15 + stroke*12)
            rotate("LowLeg2", 1, 15 - stroke*12)
            if pieces.center then move(pieces.center, 2, -3 * scale, 5 * scale) end
        end,
    }
end
return M
