-- Exercise the shared helper using the paralysis rules from Recoil 058c8ea.
local function fixture(onMaxHealth, declineSeconds)
    local unit = {health=1000, maxHealth=1000, paralysis=0, writes=0}
    local env = setmetatable({
        Game={mapSizeX=1024, mapSizeZ=1024, paralyzeOnMaxHealth=onMaxHealth,
            paralyzeDeclineRate=declineSeconds},
        VFS={Include=function() end}, GG={},
        Spring={
            GetUnitHealth=function(id)
                if id == 1 then return unit.health, unit.maxHealth, unit.paralysis end
            end,
            SetUnitHealth=function(id, fields)
                assert(id == 1 and fields.health == nil)
                unit.writes = unit.writes + 1
                unit.paralysis = assert(fields.paralyze)
            end,
        },
    }, {__index=_G})
    env._G = env
    local path = 'scripts/lib_UnitScript.lua'
    if setfenv then setfenv(assert(loadfile(path)), env)()
    else assert(loadfile(path, 't', env))() end
    return unit, env.stunUnit
end

local unit, stun = fixture(true, 40)
for _, health in ipairs({1000, 660, 364, 1}) do
    unit.health = health
    for _, seconds in ipairs({0.5, 1, 2, 4, 10}) do
        unit.paralysis = 0
        stun(1, seconds)
        -- SlowUpdate removes 12.5 points per 15 frames at 1000 max HP.
        local elapsed = 0
        while unit.paralysis > 1000 and elapsed < 20 do
            unit.paralysis = unit.paralysis - 12.5
            elapsed = elapsed + 0.5
        end
        assert(elapsed == seconds, 'unexpected stun duration at health '..health)
    end
end

-- A raid applies a ten-second container stun and then a two-second hit.
stun(1, 10)
assert(unit.paralysis == 1250)
local writes = unit.writes
stun(1, 2)
stun(1, 10)
stun(1, 0)
stun(1, -1)
stun(99, 30)
unit.health = 0
stun(1, 30)
assert(unit.writes == writes and unit.paralysis == 1250)
unit.health, unit.paralysis = 500, 1012.5
stun(1, 2)
assert(unit.paralysis == 1050, 'refresh without stacking')

local alternate, apply = fixture(false, 20)
alternate.health = 400
apply(1, 2)
assert(math.abs(alternate.paralysis - 440) < 0.001)
print('PASS: stun durations, damaged units, overlap, refresh, invalid targets and alternate rules')
