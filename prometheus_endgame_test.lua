-- Use the same real definitions, order codec and synced/unsynced gadget
-- fixture as the Prometheus order tests without running their scenarios.
local file=assert(io.open('tests/prometheus_orders_test.lua'))
local src=file:read('*a');file:close()
local prefix=src:sub(1,assert(src:find("\nfor _,side in ipairs({'antagon','protagon'}) do",1,true))-1)
local world,names=assert(loadstring(prefix..'\nreturn world,names'))()
local function report(w,expected)
    local result
    for _,line in ipairs(w.logs) do if line:find('tactics=',1,true) then result=line end end
    assert(result and result:find(expected,1,true),result or 'no report')
    return result
end
local function loss(w,id)
    local def=w.units[id].def
    w.server.gadget:UnitDamaged(id,def,1,100,false,1,1,80,w.units[80].def,2)
    w.server.gadget:UnitDestroyed(id,def,1,80,w.units[80].def,2)
    w.units[id]=nil
end

-- A win, an armed Helion, two nearby guards and 18 free combatants.
local w=world('protagon')
w.metal,w.energy=23467,22590
w.add(10,'helion',1,500,500)
w.units[10].rules.helion_intercepts=3
for i=11,12 do w.add(i,'ground_truck_mg',1,600,600) end
for i=13,18 do w.add(i,'propagandaserver',1,700,600) end
for i=20,37 do w.add(i,'ground_truck_mg',1,3000,3000) end
w.add(80,'ground_walker_mg',2,3400,3000)
w.add(81,'launcher',2,3450,3000)
w.add(82,'antagonsafehouse',2,3200,3000)
w.tick(50222)
report(w,'tactics=normal')
w.server.gadget:UnitDestroyed(80,w.units[80].def,2,20,w.units[20].def,1)
w.units[80]=nil
w.orders={}
w.tick(51122)
report(w,'close the net / advance assault=10 screen=5 defence=3')
local n=0
for id=20,37 do
    local order=w.units[id].queue[1]
    if order and order.id==20 then assert(order.params[1]==81);n=n+1 end
end
assert(n==10,'concentrated attack '..n)
w.units[20].hp=30
w.tick(52022)
report(w,'withdrawing=1')
assert(w.units[20].queue[1].id==10 and w.units[21].queue[1].params[1]==81)
w.units[81].los=false
w.tick(52922)
report(w,'contact=enemy/82')
for id=20,37 do
    local q=w.units[id].queue[1]
    assert(not q or q.id~=20 or q.params[1]~=81,'kept attacking through fog')
end
-- A water strip blocks the short formation waypoint, not the destination.
w.units[82].x=5400
w.client.Spring.TestMoveOrder=function(_,x) return x<3300 or x>4200 end
w.tick(53012)
local route=w.units[21].queue[1]
assert(route.id==10 and route.params[1]==5400,'blocked waypoint left stale attack')
w.units[10].rules.helion_intercepts=0
w.tick(53822)
report(w,'tactics=normal')
w.units[10].rules.helion_intercepts=3
w.units[11].x=2400
w.tick(54722)
report(w,'tactics=normal')
w.units[11].x=600
w.tick(55622)
report(w,'close the net')
w.add(85,'ground_walker_mg',2,585,500)
w.tick(56522)
report(w,'tactics=normal')

-- Observed losses. No assembly and no builders. Replacement first.
w=world('antagon')
w.add(10,'antagonsafehouse',1,500,500)
w.add(11,'propagandaserver',1,700,600)
w.add(12,'propagandaserver',1,800,600)
for i=20,24 do w.add(i,'ground_walker_mg',1,1400,1300) end
w.add(80,'ground_walker_mg',2,3700,3200)
w.tick(50012)
loss(w,20)
w.tick(50912)
loss(w,21)
w.units[10].queue={}
w.created(30,'operativepropagator',10)
w.orders={}
w.tick(51812)
report(w,'survive and launch')
assert(w.has(-names.operativepropagator.id,10),'missing replacement')
for id=22,24 do
    local q=w.units[id].queue[1]
    assert(q and q.id==10 and q.params[1]<1500,'conventional sortie during survival')
end
w.created(31,'operativepropagator',10)
w.add(13,'antagonsafehouse',1,1000,1000)
w.add(101,'house_asian1',0,6500,6500)
w.orders={}
w.tick(52712)
assert(w.has(1000+names.warheadfactory.id),'did not skip optional assembly for launch')

VFS={Include=dofile}
local new=dofile('luarules/gadgets/prometheus/endgame.lua')
local d=new()
d.Offensive(61202,1,11,22000,true,false);assert(not d.closing)
d.Offensive(61202,1,12,7999,true,false);assert(not d.closing)
d.Offensive(61202,1,12,8000,true,false);assert(d.closing)
d.Offensive(61292,0,9,5000,true,false);assert(d.closing)
d.Offensive(61382,0,7,5000,true,false);assert(not d.closing)
d.Survival(61202,-3,3);assert(d.surviving)
d.Survival(61382,0,10);assert(d.surviving)
d.Survival(63182,0,10);assert(not d.surviving)

local ctx={targets={},houses={},home={x=500,z=500},frame=61202,debt=0,
    avoid=function() end,risk=function() return 0 end,compatible=function() return true end}
local function plan(split)
    local f={}
    for i=1,20 do
        f[i]={id=i,pos={x=split and i*1000 or 1000,z=1000},def={name='ground_truck_mg'}}
    end
    d.Plan(ctx,f)
    return f
end
ctx.targets={{id=77,kind='network',def={name='warheadfactory'},value=30,pos={x=1100,z=1000}}}
plan(true);assert(d.status:find('assemble'))
local group=plan(false)
assert(not group[1].target and group[1].goal.x==1100)
ctx.targets[1]={id=50,kind='production',def={name='house_asian1'},value=10,pos={x=1200,z=1000}}
group=plan(false)
assert(not group[1].target and group[1].goal.x==1200)
ctx.risk=function(_,r) return r==500 and 50 or 0 end
group=plan(false)
assert(group[1].withdraw and group[12].withdraw and not group[20].withdraw)
ctx.risk=function() return 0 end
ctx.targets={}
group=plan(false)
assert(group[1].goal.x<1000 and d.status:find('contact=none'))
print('PASS Prometheus endgame: real orders, security, local strength, intel expiry, replacements and launch priority')
