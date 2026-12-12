local cfg = VFS.Include('luarules/configs/launcher_decoy.lua')
local exhaust = piece('RearEmit1')
local spGetUnitHealth = Spring.GetUnitHealth
local spGetGameFrame = Spring.GetGameFrame
local spGetUnitPosition = Spring.GetUnitPosition
local spGetGroundHeight = Spring.GetGroundHeight
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local spSpawnCEG = Spring.SpawnCEG
local spSetPosition = Spring.MoveCtrl.SetPosition
local spSetRotation = Spring.MoveCtrl.SetRotation
local mathMin = math.min
local mathAtan2, mathSqrt = math.atan2, math.sqrt
local crash = VFS.Include('scripts/lib_launcher_decoy_crash.lua')(Spring, GG, Game, cfg)
local SIG_FLIGHT = 1
local launched, crashing = false, false
local routeFields = {'frame','x','y','z','tx','ty','tz','duration','arc'}

local function makeVisible()
    Spring.SetUnitNoDraw(unitID, false)
    Spring.SetUnitNoMinimap(unitID, false)
    Spring.SetUnitAlwaysVisible(unitID, true)
    for _, allyTeam in ipairs(Spring.GetAllyTeamList()) do
        Spring.SetUnitLosState(unitID, allyTeam, {los=true, prevLos=true, radar=true, contRadar=true})
    end
end

local function crashFlight(route)
    SetSignalMask(SIG_FLIGHT)
    Spring.MoveCtrl.Enable(unitID)
    makeVisible()
    local nextSmoke = spGetGameFrame()
    while true do
        local frame = spGetGameFrame()
        local x, y, z, t, dx, vertical, dz = crash.Sample(route, frame)
        local ground = spGetGroundHeight(x, z)
        if t >= 1 or (t > 0 and y <= ground) then
            spSetPosition(unitID, x, ground, z)
            spSpawnCEG(cfg.crashImpactEffect, x, ground, z, 0, 1, 0)
            Spring.PlaySoundFile('sounds/tank/impact.ogg', 0.65, x, ground, z)
            Spring.DestroyUnit(unitID, false, true)
            return
        end
        spSetPosition(unitID, x, y, z)
        -- The upright rocket loses its powered flight posture and rolls over
        -- toward its descent. No rocket exhaust continues after interception.
        spSetRotation(unitID, mathAtan2(mathSqrt(dx * dx + dz * dz), vertical),
            mathAtan2(dx, dz), t * math.pi * 3)
        if frame >= nextSmoke then
            spSpawnCEG(cfg.crashSmokeEffect, x, y, z, 0, 1, 0)
            nextSmoke = frame + 9
        end
        Sleep(33)
    end
end

function BeginDecoyCrash()
    if not launched or crashing then return false end
    crashing = true
    local x, y, z = spGetUnitPosition(unitID)
    local route = crash.Plan(unitID, spGetGameFrame(), x, y, z)
    for _, field in ipairs(routeFields) do
        spSetUnitRulesParam(unitID, 'decoy_crash_' .. field, route[field], {allied=true})
    end
    spSetUnitRulesParam(unitID, 'decoy_intercepted', 1, {public=true})
    Spring.SetUnitTooltip(unitID, 'Unarmed launcher decoy — intercepted, falling into the city')
    Signal(SIG_FLIGHT)
    StartThread(crashFlight, route)
    return true
end

local function launchWhenComplete()
    SetSignalMask(SIG_FLIGHT)
    while true do
        local _, _, _, _, progress = spGetUnitHealth(unitID)
        if progress and progress >= 1 then break end
        Sleep(100)
    end
    local x, y, z = spGetUnitPosition(unitID)
    Spring.MoveCtrl.Enable(unitID)
    launched = true
    if GG.LaunchRetaliation then GG.LaunchRetaliation.DecoyLaunched(unitID) end
    makeVisible()
    Spring.PlaySoundFile('sounds/launcher/start1.ogg', 0.6, x, y, z)
    local startFrame = spGetGameFrame()
    while spGetGameFrame() - startFrame < cfg.flightFrames do
        local elapsed = spGetGameFrame() - startFrame
        spSetPosition(unitID, x, y + 15 + cfg.climbHeight * mathMin(1, elapsed / cfg.flightFrames), z)
        EmitSfx(exhaust, 1024)
        Sleep(100)
    end
    -- No payload, victory registration, launch-stage progress or orbital reply.
    Spring.DestroyUnit(unitID, false, true)
end

function script.Create()
    Spring.SetUnitBlocking(unitID, false)
    Spring.SetUnitNoSelect(unitID, true)
    Spring.SetUnitNoDraw(unitID, true)
    Spring.SetUnitNoMinimap(unitID, true)
    if spGetUnitRulesParam(unitID, 'decoy_intercepted') == 1 then
        launched, crashing = true, true
        local route = {}
        for _, field in ipairs(routeFields) do route[field] = spGetUnitRulesParam(unitID, 'decoy_crash_' .. field) end
        StartThread(crashFlight, route)
    else
        StartThread(launchWhenComplete)
    end
end
function script.Killed() return 0 end
