-- Share the complete Prometheus client, serializer and server order harness.
local f=assert(io.open("tests/prometheus_orders_test.lua"))
local fixture=assert(f:read('*a'):match('^(.-\n    return w\nend\n)'));f:close()
local world,names=assert(loadstring(fixture..'return world,names'))()
local air='air_copter_antiarmor'
local function crisis()
    local w=world('antagon')
    local include=w.client.VFS.Include
    -- Reproduce the observed loss balance. Keep real survival, training,
    -- target selection, LOS filtering and the authenticated order bridge.
    w.client.VFS.Include=function(path,...)
        local m=include(path,...)
        if path:find('/adaptation.lua',1,true) then
            return function(...)
                local a=m(...)
                a.RecentBalance=function()return -4 end
                return a
            end
        end
        return m
    end
    w.client.Spring.IsPosInLos=function(x,y,z,ally)
        assert(ally==1)
        return w.visible or (x==1000 and w.sawMissile) or false
    end
    w.add(10,'operativepropagator',1)
    w.add(11,'operativepropagator',1)
    w.add(12,'antagonassembly',1)
    w.add(13,'propagandaserver',1)
    w.add(50,'helion',2,3800,900)
    w.units[50].los=false
    local get=w.client.Spring.GetUnitPosition
    w.client.Spring.GetUnitPosition=function(id)
        assert(id~=50 or w.units[50].los,'read a hidden battery')
        return get(id)
    end
    return w
end
local w=crisis()
w.add(30,air,1)
w.add(31,air,1)
w.tick(2)
assert(table.concat(w.logs):find('survive and launch'))
local function beam(owner)
    w.helion_beam('helion_beam',50,3800,70,900,1000,100,800,owner)
end
w.orders={}
beam(2);w.tick(92)
assert(not w.has(20,30) and not w.has(10,30),'unseen beam diverted aircraft')
w.sawMissile=true;beam(1);w.tick(182)
assert(not w.has(20,30) and not w.has(10,30),'followed friendly trail')
beam(2);w.tick(272)
for id=30,31 do
    assert(not w.has(20,id),'attack by ID without sight')
    local p=assert(w.has(10,id),'visible trail should cue reconnaissance').params
    assert(p[1]>3200 and p[1]<3800)
end
w.orders={};w.units[50].los=true;w.tick(362)
for id=30,31 do assert(assert(w.has(20,id)).params[1]==50,'did not engage battery') end
w.orders={};w.tick(452);assert(not w.has(20,30),'duplicate order')
w.units[50].los=false;w.tick(542)
assert(w.has(10,30) and not w.has(20,30),'resume search after sight lost')
w.orders={};w.visible=true;w.tick(632)
assert(assert(w.has(10,30)).params[1]<1000,'did not release on empty site')
w=crisis();w.units[50].los=true;w.tick(2)
assert(w.has(-names[air].id,12),'survival suppressed counter production')
w=crisis();w.units[50].los=true;w.energy=0;w.tick(2)
assert(not w.has(-names[air].id,12),'unfunded counter')
w=crisis();w.add(30,air,1);w.units[30].hp=25;w.units[50].los=true;w.tick(2)
assert(not w.has(20,30),'wounded unit diverted')
print('PASS Antagon Helion response through client and server, survival, beam visibility, search, attack, stale site and funding')
w=crisis();w.add(30,air,1);w.tick(2)
w.sawMissile=true;beam(2);w.orders={};w.tick(92)
assert(w.has(10,30));w.orders={};w.tick(2+4*60*30)
assert(assert(w.has(10,30)).params[1]<1000,'forgotten site still diverts aircraft')
w=crisis();w.units[50].los=true
for id=30,32 do w.add(id,air,1) end
w.tick(2)
assert(w.has(20,30) and w.has(20,31) and not w.has(20,32),'survival sortie cap')
assert(not w.has(-names[air].id,12),'existing aircraft ignored')
print('PASS counter mission expiry and two-aircraft survival cap')
