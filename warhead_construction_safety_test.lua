-- Load the real payload script and exercise its weapon-hit callback.
local function emptySet() return {} end
local hp, maxHP, progress = 100, 5000, 0.02
local explosions, attackerQueries = 0, 0
local e = setmetatable({
    script = {}, unitID = 10, unitDefID = 1,
    include = function() end, piece = function() return 1 end,
    UnitDefs = {}, UnitDefNames = {launcher = {id = 2}},
    getDefusalCapableTypeTable = emptySet,
    getGameConfig = function() return {game = {culture = 'international'}} end,
    getCultureUnitModelTypes = emptySet, getLoadAbleTruckTypes = emptySet,
    getChemTrailInfluencedTypes = emptySet,
    getAutomationPayloadDisabledType = emptySet,
    getAutomationPayloadDestroyedType = emptySet,
    isTeamAITeam = function() return false end,
    Spring = {
        GetUnitTeam = function() return 1 end,
        GetGaiaTeamID = function() return 0 end,
        GetGameFrame = function() return 0 end,
        GetUnitHealth = function(id)
            assert(id == 10)
            return hp, maxHP, 0, 0, progress
        end,
        GetUnitLastAttacker = function()
            attackerQueries = attackerQueries + 1
            return 20
        end,
    },
}, {__index = _G})
setfenv(assert(loadfile('scripts/warheadpayloadscript.lua')), e)()
e.mightyBadaBoom = function(team)
    assert(team == 1)
    explosions = explosions + 1
end
local function hit(damage, expected)
    local before = explosions
    assert(e.script.HitByWeapon(0, 0, 13, damage) == damage,
        'construction safety must not grant damage immunity')
    assert(explosions == before + expected, 'unexpected detonation')
end

hit(1, 0) -- Small hit against low construction health.
hit(6000, 0) -- Lethal damage must not detonate an unfinished payload either.
hp, progress = 100, 0.99999
hit(10, 0)
progress = nil
hit(10, 0) -- Unknown construction state must not arm a warhead.
hp, progress = nil, 1
hit(10, 0)
assert(attackerQueries == 0)

hp, progress = 5000, 1
hit(10, 0)
hit(2500, 0) -- Preserve the strict below-half threshold.
hit(2501, 1)
hp = 2400
hit(1, 1) -- Fully built, already damaged payload remains dangerous.
hit(6000, 1)
assert(attackerQueries == 3)
print('PASS: unfinished warheads take damage without detonation; completed warheads retain their damage trigger')

-- Run the real public reveal thread through the final-fifth boundary.
local reveal,visible,alerts=nil,false,0
e.GG={PoliceEmergency={Payload=function(id)
    assert(id==10 and visible,'dispatch must follow public visibility')
    alerts=alerts+1
end}}
e.Spring.SetUnitAlwaysVisible=function(id,value) assert(id==10);visible=value end
e.getPieceTableByNameGroups=emptySet
e.hideT,e.showTypeDependantWarhead=function() end,function() end
e.StartThread=function(fn) if not reveal then reveal=coroutine.create(fn) end end
e.Sleep=coroutine.yield
progress=0.799
e.script.Create()
assert(coroutine.resume(reveal))
assert(not visible and alerts==0)
progress=0.8
assert(coroutine.resume(reveal))
assert(visible and alerts==1 and coroutine.status(reveal)=='dead')
print('PASS: public payload alert waits until 80% production')
