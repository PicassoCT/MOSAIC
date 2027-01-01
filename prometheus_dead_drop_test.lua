-- Real Prometheus strategy and authenticated order bridge, simulated world.
local world,names=assert(loadfile("tests/prometheus_orders_test.lua"))("fixture")
local function cache(w,id,x,expires)
    w.add(id,'deaddropicon',0,x,500)
    w.units[id].rules.betrayal_drop_expires=expires or 5400
end
local function game(side,unit)
    local w=world(side or 'antagon')
    w.metal=0;w.energy=0
    w.add(10,unit or 'operativeasset',1,500,500)
    cache(w,90,1200)
    return w
end
local function sent(w,id,x)
    for _,o in ipairs(w.orders) do
        if o.id==id and o.cmd==10 and o.params[1]==x and o.params[3]==500 then return true end
    end
end
for _,side in ipairs({'protagon','antagon'}) do
    local w=game(side)
    w.tick(2)
    assert(sent(w,10,1200),'no recovery '..side)
    w.orders={};w.tick(92);assert(not sent(w,10,1200),'duplicate')
    w.units[90]=nil;w.tick(182);assert(w.has(0,10),'lost cache order still active')
end
for _,case in ipairs({'late','hurt','water','ambush','raid','withdraw','inactive'}) do
    local w=game()
    if case=='late' then w.units[90].rules.betrayal_drop_expires=150 end
    if case=='hurt' then w.units[10].hp=50 end
    if case=='water' then w.height=function(x,z) return x>700 and x<970 and -25 or 10 end end
    if case=='ambush' then w.add(50,'ground_walker_mg',2,1300,500) end
    if case=='raid' then w.units[10].rules.raid_active=1 end
    if case=='withdraw' then w.units[10].rules.standoff_withdrawing=1 end
    if case=='inactive' then w.units[90].rules.betrayal_drop_expires=nil end
    w.tick(2);assert(not sent(w,10,1200),'unsafe recovery: '..case)
end
do
    local w=game()
    w.add(50,'ground_walker_mg',2,1300,500);w.units[50].los=false
    w.tick(2);assert(sent(w,10,1200),'consulted hidden danger')
end
do
    local w=game()
    w.add(20,'operativeinvestigator',2,650,500)
    w.tick(2);assert(w.has(20,10) and not sent(w,10,1200),'abandoned easy assassination')
end
do
    local w=game()
    w.add(20,'operativeinvestigator',2,3700,500)
    w.tick(2);assert(sent(w,10,1200),'distant target unconditionally beats nearby clue')
end
do
    local w=game('protagon','operativeinvestigator')
    w.add(70,'house_asian1',0,3000,500)
    w.add(71,'launcher',2,3000,500)
    w.tick(2)
    assert(sent(w,10,3000) and not sent(w,10,1200),'abandoned strategic raid')
end
do
    local w=game()
    w.add(11,'operativeasset',1,400,500)
    cache(w,80,2400)
    w.tick(2)
    assert(sent(w,10,1200) and not w.has(10,11),'choose best team bid, not first cache')
    w.server.gadget:UnitDestroyed(10,names.operativeasset.id,1)
    w.units[10]=nil;w.orders={};w.tick(92)
    assert(not sent(w,11,1200),'second operative sent to same ambush')
    assert(sent(w,11,2400),'did not consider independent clue')
end
print('PASS: recovery value, opportunity cost, LOS, timer, risk, dry travel, team limit and ambush')
do
    local w=game()
    w.phase='anarchy'
    w.units[10].rules.swim_cloak_until=600
    w.add(11,'operativeasset',1,400,500)
    w.units[11].cloaked=true
    w.tick(2)
    assert(sent(w,11,1200) and not sent(w,10,1200),'ready operative lost bid to one in cooldown')
end
do
    local w=game('antagon','operativepropagator')
    w.tick(2);assert(sent(w,10,1200))
    w.orders={};w.metal=30000;w.energy=30000
    w.add(100,'house_asian1',0,560,500)
    w.tick(92)
    assert(w.has(-names.antagonsafehouse.id,10),'first safehouse blocked by recovery job')
end
for _,case in ipairs({'checkpoint','hidden','off','allied','near miss','leaving'}) do
    local w=game()
    w.units[10].cloaked=true
    w.add(60,'checkpoint',case=='allied' and 1 or 2,case=='leaving' and 465 or 850,case=='near miss' and 660 or 500)
    w.units[60].active=case~='off'
    w.units[60].los=case~='hidden'
    w.tick(2)
    assert((not sent(w,10,1200))==(case=='checkpoint'),'discovery: '..case)
end
do
    local w=game()
    w.add(60,'spycam',2,850,500)
    w.tick(2)
    assert(w.has(95,10) and not sent(w,10,1200),'crossed observed street before disguise confirmed')
    w.units[10].cloaked=false;w.orders={};w.tick(92)
    assert(not sent(w,10,1200),'false cloak success')
    w.units[10].cloaked=true;w.tick(182)
    assert(sent(w,10,1200),'spycam incorrectly treated as checkpoint')
end
do
    local w=game()
    w.units[10].cloaked=true
    w.add(60,'masssurveillance',2,1200,500)
    w.tick(2)
    assert(sent(w,10,1200),'ordinary sight is not a hard detection')
    local v=game()
    v.units[10].cloaked=true
    v.add(60,'masssurveillance',2,1200,500)
    v.add(91,'deaddropicon',0,500,1400);v.units[91].rules.betrayal_drop_expires=5400
    v.tick(2)
    assert(v.has(10,10).params[3]==1400,'prefer unwatched cache over watched pickup')
end
do
    local w=game()
    w.tick(2);assert(sent(w,10,1200))
    w.add(60,'checkpoint',2,850,500)
    w.orders={};w.tick(92)
    assert(w.has(0,10) and not sent(w,10,1200),'abort approach after spotting a gate')
end
do
    local w=game()
    w.units[10].cloaked=true;w.units[90].rules.betrayal_drop_expires=900;w.tick(2)
    assert(not sent(w,10,1200),'cannot make deadline at disguised speed')
end
print('PASS: observed routes, cover, known active checkpoints and disguised ETA')
