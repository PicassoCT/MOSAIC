-- Real strategy, authenticated order bridge, unit definitions and terrain probes.
local world,names=assert(loadfile("tests/prometheus_orders_test.lua"))("fixture")
local parachute=-names.air_parachut.id
local build=-names.antagonsafehouse.id
local function river()
    local w=world('antagon')
    w.height=function(x,z) return x>950 and x<1250 and -30 or 10 end
    w.add(10,'operativepropagator',1,500,500)
    w.units[10].hp,w.units[10].maxHP=750,750
    w.add(100,'house_asian1',0,1800,500)
    return w
end
-- The hidden cause of the long walk: a build order implicitly paths to a site.
do
    local w=river()
    w.tick(2)
    local approach=assert(w.has(10,10),'missing approach')
    assert(approach.params[1]<950 and not w.has(build,10),'direct build walked into channel')
    w.units[10].x=approach.params[1]
    w.orders={};w.tick(92)
    assert(w.has(parachute,10) and not w.has(10,10),'no MOVE across water before attachment')
    w.created(99,'air_parachut',10,w.units[10].x,500)
    w.orders={};w.tick(182)
    assert(not w.has(10,10) and not w.has(build,10),'attachment was only assumed')
    w.units[10].carrier=99;w.tick(272)
    local flight=assert(w.has(10,10),'passenger steering')
    assert(flight.params[1]>1250 and flight.params[1]<1450,'land beyond bank')
    w.orders={};w.tick(362)
    assert(not w.has(10,10),'do not spam steering')
    w.units[10].carrier=nil;w.units[10].x=flight.params[1]
    w.tick(452)
    assert(w.has(build,10),'did not resume construction after touchdown')
end
do
    local w=river()
    w.units[10].hp=88;w.tick(2)
    assert(not w.has(build,10),'critically wounded operative sent across town to build')
end
do
    local w=river()
    w.phase='anarchy'
    w.tick(2)
    assert(not w.has(build,10) and not w.has(10,10) and w.has(95,10),'wait for actual disguise')
    w.orders={};w.units[10].cloaked=false;w.tick(92)
    assert(not w.has(build,10) and not w.has(10,10),'cloak request did not take effect')
    w.units[10].cloaked=true;w.tick(182)
    assert(w.has(10,10),'disguised operative can approach')
end
do
    local w=river()
    w.units[10].x=1110;w.units[10].hp=80;w.tick(2)
    local escape=assert(w.has(10,10))
    assert(escape.params[1]>=1250 and not w.has(build,10),'swimmer must exit at the nearest bank')
end
print('PASS: covert construction, verified parachute handoff, touchdown and emergency bank')
for _,reason in ipairs({'rejected','wounded','exposed','blocked'}) do
    local w=river()
    w.tick(2)
    w.units[10].x=assert(w.has(10,10)).params[1]
    if reason=='wounded' then w.units[10].hp=80 end
    if reason=='exposed' then w.phase='anarchy';w.units[10].cloaked=false end
    if reason=='blocked' then w.buildable=false end
    w.orders={};w.tick(92)
    if reason=='rejected' then
        assert(w.has(parachute,10))
        w.orders={};w.tick(542) -- no carrier after 15 seconds
    end
    assert(not w.has(parachute,10) and not w.has(build,10) and not w.has(10,10),reason..' crossing sent another order')
end
do
    local w=river()
    w.tick(2)
    w.units[10].x=1100;w.orders={};w.tick(92)
    local exit=assert(w.has(10,10),'approach diverted into deep water')
    assert(exit.params[1]<=950 or exit.params[1]>=1250)
end
print('PASS: cancelled crossings stay safe and unexpected swimmers leave the water')
do
    local w=river()
    w.units[100].x=560
    w.units[10].hp=88;w.tick(2)
    assert(w.has(build,10),'the last wounded operative can still build within reach')
end
print('PASS: wounded builder can rebuild locally')
do
    local w=river()
    w.phase='anarchy';w.units[10].rules.swim_cloak_until=600
    w.tick(2)
    assert(not w.has(95,10) and not w.has(10,10) and not w.has(build,10),'still drying')
    w.tick(632)
    assert(w.has(95,10),'request a disguise after cooldown')
end
-- Cash-poor assets can swim only if the entire route leaves a reserve.
for _,hp in ipairs({310,750}) do
    local w=world('antagon')
    w.metal=0;w.energy=0
    w.height=function(x,z) return x>950 and x<1250 and -30 or 10 end
    w.add(30,'operativeasset',1,500,500);w.add(80,'operativeinvestigator',2,1700,500)
    w.units[30].hp,w.units[30].maxHP=hp,750
    w.tick(2)
    local move=w.has(10,30)
    assert(not w.has(parachute,30))
    assert((move and move.params[1]>1250 or false)==(hp==750),'swimming risk ignored at '..hp)
end
print('PASS: cooldown and crossing budget')
