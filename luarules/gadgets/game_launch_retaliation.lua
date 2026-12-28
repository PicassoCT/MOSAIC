function gadget:GetInfo()
    return {name = "Launch retaliation", desc = "Real-launch retaliation and permanent launcher exposure",
        author = "MOSAIC", license = "GPL3", layer = 10, enabled = true}
end
if not gadgetHandler:IsSyncedCode() then return end

local godrod = WeaponDefNames.godrod.id
local public = {public = true}
local spGetGameFrame = Spring.GetGameFrame
local spGetUnitPosition = Spring.GetUnitPosition
local spSetGameRulesParam = Spring.SetGameRulesParam
local spGetGroundHeight = Spring.GetGroundHeight
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitTeam = Spring.GetUnitTeam
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local spSetUnitCloak = Spring.SetUnitCloak
local spSetUnitTooltip = Spring.SetUnitTooltip
local launcherDefID = UnitDefNames.launcher.id
local decoyDefID = UnitDefNames.launcherdecoy.id
local exposedLaunchers, decoyLaunchers = {}, {}

local function revealLauncher(id)
    if not id or spGetUnitDefID(id) ~= launcherDefID then return false end
    exposedLaunchers[id] = true
    spSetUnitRulesParam(id, 'launcher_fired', 1, {public=true})
    if GG.MaterialEconomy then GG.MaterialEconomy.RevealUnit(launcherDefID,spGetUnitTeam(id)) end
    spSetUnitCloak(id, false)
    if GG.PoliceEmergency then GG.PoliceEmergency.Site(id) end
    spSetUnitTooltip(id, 'Launcher — permanently exposed after launch; cannot cloak again')
    return true
end

local function decoyLaunched(id)
    local launcher = decoyLaunchers[id]
    if not launcher then return false end
    decoyLaunchers[id] = nil
    spSetUnitRulesParam(id, 'decoy_launcher', -1, {allied=true})
    return revealLauncher(launcher)
end
GG.LaunchRetaliationState = GG.LaunchRetaliationState or {strikes = {}}
local state = GG.LaunchRetaliationState
local function pendingRetaliation()
    local doctrine = GG.EyeForAnEyeState
    return #state.strikes > 0 or (doctrine and #doctrine.strikes > 0)
end
local function publish()
    spSetGameRulesParam("launch_retaliation_count", #state.strikes, public)
    for index, strike in ipairs(state.strikes) do
        local prefix = "launch_retaliation_"..index.."_"
        spSetGameRulesParam(prefix.."x", strike.x, public)
        spSetGameRulesParam(prefix.."z", strike.z, public)
        spSetGameRulesParam(prefix.."frame", strike.deadline, public)
    end
end
local function register(launcher, missile, frame)
    if not missile then return false end
    local x,y,z = spGetUnitPosition(launcher)
    if not x then return false end
    for _, strike in ipairs(state.strikes) do
        if strike.missile == missile and strike.launchFrame == frame then return false end
    end
    revealLauncher(launcher)
    state.strikes[#state.strikes+1] = {x=x, y=y, z=z, launcher=launcher,
        missile=missile, launchFrame=frame, deadline=frame+20*30}
    publish()
    return true
end
local function holdGameOver(winners)
    if not pendingRetaliation() then return false end
    -- Preserve the authoritative result at its original interception deadline.
    -- Only defer the engine's simulation stop until the promised reply lands.
    if not state.winners then
        state.winners = {}; for i, winner in ipairs(winners) do state.winners[i] = winner end
    end
    return true
end
local function impact(strike)
    if strike.impacted then return end
    strike.impacted = true
    if strike.launcher and Spring.ValidUnitID(strike.launcher)
        and not Spring.GetUnitIsDead(strike.launcher) then
        if GG.SafehouseTrace then
            GG.SafehouseTrace.Removal(strike.launcher, "launch_retaliation",
                {missile = strike.missile, launch_frame = strike.launchFrame})
        end
        if GG.StrikeAftermath then GG.StrikeAftermath.Mark(strike.launcher) end
        Spring.DestroyUnit(strike.launcher, false, false)
    end
end
function gadget:Initialize()
    GG.LaunchRetaliation = {Register = register, HoldGameOver = holdGameOver,
        DecoyLaunched = decoyLaunched}
    for _, id in ipairs(Spring.GetAllUnits()) do
        local defID = spGetUnitDefID(id)
        if defID == launcherDefID and spGetUnitRulesParam(id, 'launcher_fired') == 1 then
            revealLauncher(id)
        elseif defID == decoyDefID then
            local source = spGetUnitRulesParam(id, 'decoy_launcher')
            if source and spGetUnitDefID(source) == launcherDefID then decoyLaunchers[id] = source end
        end
    end
    Script.SetWatchWeapon(godrod,true)
    publish()
end
function gadget:UnitCreated(id, defID, team, builder)
    if defID == decoyDefID and builder and spGetUnitDefID(builder) == launcherDefID then
        decoyLaunchers[id] = builder
        spSetUnitRulesParam(id, 'decoy_launcher', builder, {allied=true})
    end
end
function gadget:AllowUnitCloak(id) return not exposedLaunchers[id] end
function gadget:GameFrame(frame)
    for index = #state.strikes, 1, -1 do
        local strike = state.strikes[index]
        if not strike.launched and frame >= strike.deadline then
            strike.launched = true
            local ground = spGetGroundHeight(strike.x,strike.z)
            strike.projectile = Spring.SpawnProjectile(godrod, {
                pos={strike.x,ground+2000,strike.z}, ["end"]={strike.x,ground,strike.z},
                speed={0,-150,0}, team=Spring.GetGaiaTeamID(), owner=-1, ttl=120, gravity=0,
            })
        end
        if not strike.impacted and frame >= strike.deadline+120 then impact(strike) end
        if strike.impacted then table.remove(state.strikes,index); publish() end
    end
    if state.winners and not pendingRetaliation() then
        local winners = state.winners
        state.winners = nil
        Spring.GameOver(winners)
    end
end
function gadget:ProjectileDestroyed(projectile)
    for _, strike in ipairs(state.strikes) do
        if strike.projectile == projectile then impact(strike) end
    end
end
function gadget:UnitDestroyed(id)
    exposedLaunchers[id], decoyLaunchers[id] = nil, nil
    -- A surviving decoy must never expose an unrelated recycled launcher ID.
    for decoy, source in pairs(decoyLaunchers) do
        if source == id then
            decoyLaunchers[decoy] = nil
            spSetUnitRulesParam(decoy, 'decoy_launcher', -1, {allied=true})
        end
    end
    -- The launch script normally removes its launcher. Retain the immutable
    -- location; destruction of either launcher or missile never cancels reply.
    for _, strike in ipairs(state.strikes) do
        if strike.launcher == id then strike.launcher = nil end
    end
end
function gadget:Shutdown() GG.LaunchRetaliation = nil end
