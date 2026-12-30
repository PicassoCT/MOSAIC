-- Shared water eligibility; the unit's existing cloak loop owns animation updates.
local spGetUnitPosition = Spring.GetUnitPosition
local spGetGroundHeight = Spring.GetGroundHeight
local spGetUnitTransporter = Spring.GetUnitTransporter
local spGetGameFrame = Spring.GetGameFrame
local spSetUnitCloak = Spring.SetUnitCloak
local spGetUnitVelocity = Spring.GetUnitVelocity
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spSetUnitRulesParam = Spring.SetUnitRulesParam
local spGetUnitTeam, spGetTeamInfo = Spring.GetUnitTeam, Spring.GetTeamInfo
local spGetUnitStates, spGetUnitCurrentCommand = Spring.GetUnitStates, Spring.GetUnitCurrentCommand
local mathSin, mathRad, abs, min, floor = math.sin, math.rad, math.abs, math.min, math.floor
local M = {names = {civilianagent=true, operativeasset=true, operativepropagator=true, operativeinvestigator=true}}
local water = VFS.Include("luarules/configs/operative_water.lua")
local fps = (Game and Game.gameSpeed) or 30
local cloakCooldownFrames = water.cloakCooldownSeconds * fps
local damageInterval = water.intervalSeconds * fps
local spAddUnitDamage = Spring.AddUnitDamage
local spGetUnitIsDead = Spring.GetUnitIsDead
local allied = {allied=true}

local function waterDepth(id)
    if spGetUnitTransporter(id) then return 0 end
    local x,y,z = spGetUnitPosition(id)
    if not x or y > 2 then return 0 end
    return -spGetGroundHeight(x,z)
end

function M.InWater(id, depth)
    return waterDepth(id) > (depth or water.wadeDepth)
end

-- Share wet/drying state with the engine cloak gate. Write only on transitions.
local function cloakBlocked(id, depth)
    local wet = spGetUnitRulesParam(id, 'swim_cloak_pending') == 1
    if depth > water.wadeDepth then
        if not wet and depth > water.swimDepth then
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

function M.CloakBlocked(id)
    return cloakBlocked(id, waterDepth(id))
end

-- Militia use the civilian rig. Exposure belongs to the actual unit, independent
-- of its animation, or whether the civilian disguise can follow it into water.
function M.NewExposure(id)
    local nextDamageFrame, reported
    return function(suspended)
        local depth = waterDepth(id)
        local blocked = cloakBlocked(id, depth)
        if blocked then spSetUnitCloak(id, false) end
        if depth <= water.wadeDepth then reported = false end
        if depth <= water.swimDepth then
            nextDamageFrame = nil
            return
        end
        local frame = spGetGameFrame()
        if not nextDamageFrame then
            nextDamageFrame = frame + damageInterval
        elseif frame >= nextDamageFrame then
            local ticks = 1 + floor((frame - nextDamageFrame) / damageInterval)
            nextDamageFrame = nextDamageFrame + ticks * damageInterval
            spAddUnitDamage(id, water.damage * ticks)
            if spGetUnitIsDead(id) then return end
        end
        if not suspended and not reported and GG and GG.ReportSwimming then
            reported = GG.ReportSwimming(id) == true
        end
        return frame
    end
end

-- One cycle in equal time steps. Shoulder sweep (forward positive), lift,
-- elbow bend and forearm lift, in degrees. Mirror these about the spine.
local crawl = {
    {86,-14,  3, -6}, {80,-22, 12,-20}, {56,-32, 34,-34},
    {19,-50, 42,-28}, {-28,-44,32,-20}, {-63,-22,11,-12},
    {-68,  6, 12,-10}, {-45,32,49,-41}, {  0,48,70,-58},
    { 45, 28, 38,-40}, {74,  6,13,-21}, { 85,-9, 3, -6},
}
local breaststroke = {
    {86,-16, 3, -4}, {85,-17, 4, -5}, { 80,-18, 8,-10},
    {58,-18,12,-20}, {24,-19,23,-34}, { -6,-22,38,-42},
    {-24,-28,61,-35},{-18,-39,84,-20},{ 12,-48,86, -6},
    {54,-37,46,  5}, {78,-23,14,  0}, { 86,-16, 3, -4},
}
-- Butterfly drives past the hips before both arms sweep wide, almost
-- straight, over the surface. The two kicks land at entry and push-off.
local butterfly = {
    { 83,-15, 4,-6}, { 74,-24,13,-21}, { 47,-37,32,-32},
    {  6,-52,45,-28},{-39,-47,32,-15}, {-69,-24, 9, -6},
    {-77,  3, 5,-3}, {-54, 25, 4, -7}, {-17, 33, 6,-10},
    { 24, 28, 8,-9}, { 63, 12, 6, -8}, { 81, -6, 4, -5},
}
local styles = {
    protagon = {cycle=crawl, offset=.5, seconds=2.05, surge=.77},
    antagon = {cycle=breaststroke, offset=0, seconds=2.35, surge=.86},
    operativeasset = {cycle=butterfly, offset=0, seconds=2.15, surge=.80},
}
local fireEffort = {[0]=0, [1]=.55, [2]=1}
local assault = {}
if CMD then
    if CMD.ATTACK then assault[CMD.ATTACK]=true end
    if CMD.FIGHT then assault[CMD.FIGHT]=true end
end
local tau = 2*math.pi

local function sample(cycle,phase)
    local t=phase*#cycle
    local i=floor(t)
    local a,b=cycle[i+1],cycle[(i+1)%#cycle+1]
    local f=t-i
    return a[1]+(b[1]-a[1])*f, a[2]+(b[2]-a[2])*f,
           a[3]+(b[3]-a[3])*f, a[4]+(b[4]-a[4])*f
end

function M.New(id, turn, move, translationScale)
    local scale = translationScale or 1
    local pieces = Spring.GetUnitPieceMap(id)
    local owner,style,lastFrame,phase,effort
    local surgeUntil = 0
    local active = false
    local updateExposure = M.NewExposure(id)
    local bodyNames = {"center", "Torso", "Head", "UpArm1", "UpArm2", "LowArm1", "LowArm2",
        "UpLeg1", "UpLeg2", "LowLeg1", "LowLeg2"}
    local function rotate(name, axis, degrees)
        if pieces[name] then turn(pieces[name], axis, mathRad(degrees), 3) end
    end
    -- The Propagator has a T-pose. The other meshes start with the upper
    -- arm angled 50 degrees down, so pure X rotations barely move one rig.
    local def = UnitDefs and UnitDefs[unitDefID]
    local horizontal = def and def.name=='operativepropagator'
    local signature = def and styles[def.name]
    local rest = horizontal and 0 or 50
    local liftX,liftZ = mathSin(mathRad(rest)),math.cos(mathRad(rest))
    local function refreshStyle()
        if signature then style=signature;return end
        local team = spGetUnitTeam and spGetUnitTeam(id)
        if style and team==owner then return end
        local side = team and GG and GG.MaterialEconomy and GG.MaterialEconomy.Side(team)
        if not side and team and spGetTeamInfo then
            local _,_,_,_,name=spGetTeamInfo(team,false)
            side=name and name:lower()
        end
        owner,style=team,styles[side] or (horizontal and styles.antagon or styles.protagon)
    end
    -- Interpolate to the next sample over the existing 100 ms script tick.
    -- A fixed 3 rad/s cap clipped the fast catch and recovery of each stroke.
    local previous={}
    local function armTurn(piece,axis,index,angle)
        if not piece then return end
        local old=previous[index]
        if old==angle then return end
        local speed=old and min(13,mathRad(abs(angle-old))*10) or 9
        turn(piece,axis,mathRad(angle),speed)
        previous[index]=angle
    end
    local function strokeArm(upper,lower,side,index,t,moving)
        local sweep,lift,bend,fore
        if moving then
            sweep,lift,bend,fore=sample(style.cycle,t)
            local reach=.82+.18*effort
            sweep=45+(sweep-45)*reach
            lift=lift*(.74+.36*effort)
            fore=fore*(.72+.38*effort)
        else
            local paddle=mathSin(t*tau)
            sweep,lift,bend,fore=24+16*paddle,-18,34,-24+9*paddle
        end
        armTurn(upper,1,index,lift*liftX)
        armTurn(upper,2,index+1,side*(rest+sweep))
        armTurn(upper,3,index+2,-side*lift*liftZ)
        armTurn(lower,1,index+3,fore*liftX)
        armTurn(lower,2,index+4,side*bend)
        armTurn(lower,3,index+5,-side*fore*liftZ)
    end
    local function reset()
        lastFrame=nil
        for i=1,12 do previous[i]=nil end
        for _, name in ipairs(bodyNames) do
            for axis=1,3 do rotate(name, axis, 0) end
        end
        if pieces.center then move(pieces.center, 2, 0, 8 * scale) end
    end
    return {
        InWater = function() return M.InWater(id) end,
        CloakBlocked = function() return M.CloakBlocked(id) end,
        Active = function() return active end,
        Hit = function() surgeUntil=spGetGameFrame()+4*fps end,
        Update = function(suspended)
            local frame = updateExposure(suspended)
            if suspended then active=false; return end
            if not frame then
                if active then reset() end
                active = false
                return
            end
            if not active then reset() end
            active = true
            refreshStyle()
            local dt=lastFrame and min((frame-lastFrame)/fps,.2) or 0
            lastFrame=frame
            local vx,_,vz=spGetUnitVelocity(id)
            local moving=vx and vx*vx+vz*vz>.01
            local target=0
            if moving then
                local fire=spGetUnitStates and spGetUnitStates(id,false)
                local command=spGetUnitCurrentCommand and spGetUnitCurrentCommand(id)
                target=(frame<surgeUntil or assault[command]) and 1 or fireEffort[fire] or .55
            end
            effort=effort or target
            effort=effort+(target-effort)*min(1,dt*4)
            local period=moving and (style.seconds-style.surge*effort) or 3.2
            phase=((phase or (id%17)/17)+dt/period)%1
            local angle=phase*tau
            local wave=mathSin(angle)
            local roll,pitch,kick,knee,spread=0,0,wave*6,12,0
            if moving then
                if style.cycle==crawl then
                    roll=wave*(9+8*effort)
                    kick=wave*18
                    knee=15+kick*.67
                elseif style.cycle==butterfly then
                    pitch=mathSin(angle+1.2)*(6+5*effort)
                    kick=mathSin(2*angle+.9)*(13+8*effort)
                    knee=18+16*mathSin(2*angle-.4)
                else
                    -- Draw both heels in, turn out and snap back to a glide.
                    local tuck=(1-mathSin(angle+1.2))*.5
                    pitch=-7*tuck
                    kick=-24*tuck
                    knee=6+53*tuck*tuck
                    spread=22*tuck
                end
            end
            -- Positive pitch stays head-first. Counter-roll to keep the face level.
            rotate("center",1,moving and 70 or 35)
            rotate("Torso",1,pitch)
            rotate("Torso",3,roll)
            rotate("Head",1,-25-pitch*.6)
            rotate("Head",3,-roll*.75)
            strokeArm(pieces.UpArm1,pieces.LowArm1,1,1,phase,moving)
            strokeArm(pieces.UpArm2,pieces.LowArm2,-1,7,(phase+style.offset)%1,moving)
            rotate("UpLeg1",1,kick)
            rotate("UpLeg2",1,style.offset~=0 and -kick or kick)
            rotate("UpLeg1",2,spread)
            rotate("UpLeg2",2,-spread)
            rotate("LowLeg1",1,knee)
            rotate("LowLeg2",1,style.offset~=0 and 30-knee or knee)
            if pieces.center then move(pieces.center, 2, -3 * scale, 5 * scale) end
        end,
    }
end
return M
