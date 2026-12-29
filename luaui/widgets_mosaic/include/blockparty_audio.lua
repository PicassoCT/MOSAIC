-- Local extension to MOSAIC's single music-stream owner, snd_music.lua.
-- No gameplay, synced RNG, environmental SFX or additional streams.
local BASE = 'luaui/widgets_mosaic/include/'
local Graph = VFS.Include(BASE .. 'blockparty_graph.lua', nil, VFS.RAW_FIRST)
local catalog = VFS.Include('scripts/lib_truck_service_payloads.lua', nil, VFS.RAW_FIRST)
local service = UnitDefNames[catalog.unitName]
local bandTooltip
for _, body in ipairs(catalog.variants) do
    if body.key == 'band' then bandTooltip = body.description end
end

local spGetCameraPosition = Spring.GetCameraPosition
local spGetGameRulesParam = Spring.GetGameRulesParam
local spGetGroundExtremes = Spring.GetGroundExtremes
local spGetMyAllyTeamID = Spring.GetMyAllyTeamID
local spGetSoundStreamTime = Spring.GetSoundStreamTime
local spGetSpectatingState = Spring.GetSpectatingState
local spGetUnitDefID = Spring.GetUnitDefID
local spGetUnitIsCloaked = Spring.GetUnitIsCloaked
local spGetUnitIsDead = Spring.GetUnitIsDead
local spGetUnitLosState = Spring.GetUnitLosState
local spGetUnitNoDraw = Spring.GetUnitNoDraw
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spGetUnitTooltip = Spring.GetUnitTooltip
local spGetUnitTransporter = Spring.GetUnitTransporter
local spGetUnitViewPosition = Spring.GetUnitViewPosition
local spGetUnitsInSphere = Spring.GetUnitsInSphere
local spIsUnitInView = Spring.IsUnitInView
local mathFloor = math.floor
local mathMax = math.max
local mathMin = math.min
local mathSqrt = math.sqrt

local FULL, ENTER, EXIT = 200, 650, 850    -- 3D world units, including camera height
local rulesKey = 'block_party_active'
local dir = 'sounds/blockparty/'
local function path(id) return dir .. id .. '.ogg' end

local function canHear(id, fullView, ally)
    if not id or spGetUnitIsDead(id) or spGetUnitNoDraw(id)
        or spGetUnitIsCloaked(id) or not spIsUnitInView(id) then return false end
    if fullView then return true end
    local los = spGetUnitLosState(id, ally)
    return los and los.los
end

-- truckServicePayloadScript.lua sets the selected body's exact catalog tooltip
-- on the payload. The payload is always visible, so independently check that
-- its actual carrier is in LOS. Detached scenery is never a sound source.
local function source(id, fullView, ally)
    if service and spGetUnitDefID(id) == service.id then
        if not bandTooltip or spGetUnitTooltip(id) ~= bandTooltip
            or not canHear(id, fullView, ally) then return end
        local parent = spGetUnitTransporter(id)
        if parent and spGetUnitRulesParam(parent, rulesKey) ~= 0 then return parent end
    elseif spGetUnitRulesParam(id, rulesKey) == 1 then
        return id
    end
end

local function proximity(active)
    -- The ambient playlist follows casualties, so it can still be quiet
    -- during anarchy. Gate the stage on the actual city state.
    if spGetGameRulesParam('GlobalGameState:') ~= 'normal' then return 0 end
    local cx, cy, cz = spGetCameraPosition()
    local radius = active and EXIT or ENTER
    if spGetGroundExtremes then
        local _, initialHigh, _, currentHigh = spGetGroundExtremes()
        local highest = currentHigh or initialHigh
        if highest and cy > highest + radius + 96 then return 0 end
    end
    local _, fullView = spGetSpectatingState()
    local ally = spGetMyAllyTeamID()
    local best = radius * radius
    for _, id in ipairs(spGetUnitsInSphere(cx, cy, cz, radius + 64) or {}) do
        local truck = source(id, fullView, ally)
        if truck and canHear(truck, fullView, ally) then
            local x, y, z = spGetUnitViewPosition(truck)
            if x then
                local dx, dy, dz = cx-x, cy-(y+24), cz-z
                best = mathMin(best, dx*dx + dy*dy + dz*dz)
                if best <= FULL*FULL then return 1 end
            end
        end
    end
    if best >= radius*radius then return 0 end
    local t = (mathSqrt(best) - FULL) / (EXIT - FULL)
    return 1 - t*t*(3 - 2*t)
end

local Player = {}
Player.__index = Player

function Player:reset()
    self.id, self.route, self.requested = nil, nil, nil
    self.poll, self.target, self.gain, self.elapsed = 0, 0, 0, 0
end

function Player:request(family)
    if not self.id or (family ~= 'hub' and not Graph.spokeFamilies[family]) then return false end
    self.requested = family
    return true
end

function Player:section()
    if not self.id then return end
    local s = Graph.sections[self.id]
    return self.id, s.title, s.family
end

function Player:lyrics()
    if not self.id then return end
    local lines = Graph.sections[self.id].lines
    local pair = mathFloor(mathMax(0, self.elapsed) / Graph.seconds * (#lines / 2))
    return lines[2 * pair + 1], lines[2 * pair + 2]
end

function Player:advance()
    self.id = self.route:next(self.requested)
    self.requested = nil
    return 'play', path(self.id)
end

function Player:update(dt, enabled, mode, paused)
    -- One VFS check per asset on initialization or settings changes.
    if mode ~= self.mode then
        self.mode, self.ready = mode, true
        for id in pairs(Graph.sections) do
            if not VFS.FileExists(path(id), mode) then
                self.ready = false
                Spring.Echo('[Block party] Missing music at ' .. path(id))
                break
            end
        end
    end
    if self.cooldown then
        self.cooldown = self.cooldown - dt
        if self.cooldown > 0 then return end
        self.cooldown = nil
    end
    self.poll = self.poll - dt
    local refresh = self.poll <= 0
    if not enabled or not self.ready then
        self.target = 0
    elseif refresh then
        self.target = proximity(self.id ~= nil)
        self.poll = self.id and 0.10 or 0.25
    end
    if not self.id then
        if self.target <= 0 or paused then return end
        self.route = Graph.new()
        self.gain, self.poll = mathMin(self.target, 0.02), 0.10
        return self:advance()
    end

    local before = self.gain
    -- A jump to the strategic view or loss of the truck fades within 350 ms.
    if self.target > before then
        self.gain = mathMin(self.target, before + dt/0.55)
    else
        self.gain = mathMax(self.target, before - dt/0.35)
    end
    if self.gain <= 0 then
        self:reset()
        return 'resume'
    end

    -- Real-time updates, never simulation frames. Estimate the closest render
    -- frame to the next barline and carry small frame errors into the next
    -- clip. Recoil cannot promise a sample-accurate or gapless file change.
    if not paused then
        self.elapsed = self.elapsed + dt
        if self.elapsed >= Graph.seconds - mathMin(0.020, dt * 0.5) then
            self.elapsed = mathMin(0.040, self.elapsed - Graph.seconds)
            return self:advance()
        end
        if refresh and self.elapsed > 0.50 and self.elapsed < Graph.seconds - 0.25 then
            local _, total = spGetSoundStreamTime()
            if total == 0 then
                self:reset()
                self.cooldown = 5 -- a missing decoder or lost stream should not spin
                return 'resume'
            end
        end
    end
    if before ~= self.gain or refresh then return 'level' end
end

return function()
    local p = setmetatable({}, Player)
    p:reset()
    return p
end
