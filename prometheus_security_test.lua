-- Real security manager, real wall/checkpoint dimensions, deterministic engine.
local function loadIn(path,e) return setfenv(assert(loadfile(path)),e)() end
local unitEnv=setmetatable({}, {__index=_G})
unitEnv.VFS={Include=function(path) return loadIn(path,unitEnv) end}
unitEnv.lowerkeys=function(t) local r={} for k,v in pairs(t) do r[k:lower()]=v end return r end
unitEnv.Building={}
function unitEnv.Building:New(t)
    t=t or {}
    for k,v in pairs(self) do if t[k]==nil then t[k]=v end end
    return t
end
local defs,names={},{}
local function def(name,source)
    local raw=source and loadIn(source,unitEnv)[name] or {}
    local d={id=#defs+1,name=name,xsize=(raw.footprintX or 1)*2,zsize=(raw.footprintZ or 1)*2,
        metalCost=raw.buildCostMetal or 0,energyCost=raw.buildCostEnergy or 0}
    defs[d.id],names[name]=d,d
end
def('brehmerwall','units/shared/Brehmerwall.lua')
def('checkpoint','units/shared/CheckPoint.lua')
for _,name in ipairs({'operativepropagator','warheadfactory','launcher','truck_western0',
    'ground_walker_mg','civilian_truck_mg','physicspayload'}) do def(name) end
local function world(side)
    local w={units={},orders={},built={},money=10000,energy=10000,frame=6000,blocked=false,threats={}}
    local e=setmetatable({UnitDefs=defs,UnitDefNames=names,Game={mapSizeX=8192,mapSizeZ=8192},
        CMD={STOP=0,MOVE=10,ATTACK=20,FIRE_STATE=45,MOVE_STATE=50},Spring={}}, {__index=_G})
    e.VFS={Include=function(p) return loadIn(p,e) end}
    e.Spring.GetGroundHeight=function() return 0 end
    e.Spring.Pos2BuildPos=function(_,x,_,z) return math.floor(x/16+.5)*16,0,math.floor(z/16+.5)*16 end
    e.Spring.TestBuildOrder=function() return w.blocked and 0 or 2 end
    e.Spring.TestMoveOrder=function() return not w.laneBlocked end
    e.Spring.GetUnitHealth=function(id) local u=w.units[id];return u.hp,100 end
    e.Spring.GetUnitTransporter=function(id) return w.units[id].carrier end
    w.manager=loadIn('luarules/gadgets/prometheus/security.lua',e)(side or 'antagon')
    function w.add(id,name,x,z)
        w.units[id]={name=name,pos={x=x or 2048,z=z or 2048},hp=100,ready=true}
    end
    function w.context()
        local c={frame=w.frame,owned={},ready={},pending={},threats=w.threats}
        for id,u in pairs(w.units) do
            c.owned[#c.owned+1]=id;c.ready[id]=u.ready;c.pending[id]=u.pending
        end
        table.sort(c.owned)
        c.definition=function(id) return names[w.units[id].name] end
        c.position=function(id) return w.units[id] and w.units[id].pos end
        c.available=function(id) return w.units[id] and w.units[id].ready and not w.units[id].transported end
        c.count=function(name)
            local n=0
            for _,u in pairs(w.units) do
                if u.name==name then n=n+1 end
                if u.pending and u.pending.target==name then n=n+1 end
            end
            return n
        end
        c.busy=function(id) return w.units[id].busy end
        c.job=function(id) return w.units[id].job end
        c.productionBusy=function(id) return w.units[id].busy or w.units[id].pending~=nil end
        c.funded=function(m,en) return w.money>=m and w.energy>=en end
        c.risk=function() return w.risk or 0 end
        c.build=function(id,name,slot)
            assert(c.available(id) and not c.productionBusy(id))
            assert(name=='brehmerwall' or name=='checkpoint')
            assert(c.funded(names[name].metalCost,names[name].energyCost))
            w.money=w.money-names[name].metalCost;w.energy=w.energy-names[name].energyCost
            w.built[#w.built+1]={id=id,name=name,slot=slot}
            w.units[id].pending={target=name,security=slot.security}
            w.units[id].busy=true;w.units[id].job='produce '..name
            return true
        end
        c.send=function(id,cmd,p,job)
            assert(cmd~=nil)
            w.orders[#w.orders+1]={id=id,cmd=cmd,p=p,job=job};return true
        end
        c.move=function(id,p,job) return c.send(id,10,{p.x,0,p.z},job) end
        return c
    end
    function w.tick(reserveM,reserveE,courier)
        local c=w.context();w.manager.Prepare(c);w.manager.Update(c,reserveM or 0,reserveE or 0,courier)
        w.frame=w.frame+90
        return c
    end
    w.add(10,'operativepropagator');w.add(11,'operativepropagator',2200,2048)
    w.add(20,'warheadfactory')
    return w
end
local function box(slot)
    local d=names[slot.name];local rx,rz=d.xsize*4,d.zsize*4
    if slot.facing%2==1 then rx,rz=rz,rx end
    return rx,rz
end
local function covered(plan,x,z)
    for _,slot in ipairs(plan.slots) do
        if slot.name=='brehmerwall' then
            local rx,rz=box(slot)
            if math.abs(x-slot.pos.x)<=rx and math.abs(z-slot.pos.z)<=rz then return true end
        end
    end
    return false
end
-- All four orientations: the ring has exactly one 192-unit opening, and no
-- corner/grid-snapping cracks. A center-to-outside truck corridor stays clear.
for _,offset in ipairs({{0,1800},{1800,0},{0,-1400},{-1400,0}}) do
    local w=world();w.add(21,'launcher',2048+offset[1],2048+offset[2])
    w.tick()
    local plan=assert(w.manager.GetPlans()[20],'factory perimeter planned')
    assert(plan.dir.x==offset[1]/math.max(math.abs(offset[1]),math.abs(offset[2])))
    assert(plan.dir.z==offset[2]/math.max(math.abs(offset[1]),math.abs(offset[2])))
    assert(#plan.slots==23,'factory gets 23 wall sections, without a checkpoint')
    for _,slot in ipairs(plan.slots) do assert(slot.name=='brehmerwall','no factory checkpoint') end
    local launcher=assert(w.manager.GetPlans()[21],'launcher perimeter planned')
    assert(launcher.slots[1].name=='checkpoint','launcher retains its checkpoint policy')
    assert(launcher.slots[1].facing==(launcher.dir.x~=0 and 0 or 1),
        'checkpoint lane must run from launcher to the perimeter exit')
    for across=-plan.radius,plan.radius,4 do
        for _,forward in ipairs({-plan.radius,plan.radius}) do
            local x=plan.pos.x+plan.dir.z*across+plan.dir.x*forward
            local z=plan.pos.z-plan.dir.x*across+plan.dir.z*forward
            assert(covered(plan,x,z)==(forward<0 or math.abs(across)>=96),'front/back wall continuity')
        end
    end
    for forward=-plan.radius,plan.radius,4 do
        for _,across in ipairs({-plan.radius,plan.radius}) do
            assert(covered(plan,plan.pos.x+plan.dir.z*across+plan.dir.x*forward,
                plan.pos.z-plan.dir.x*across+plan.dir.z*forward),'side/corner wall continuity')
        end
    end
    for forward=0,plan.radius+160,16 do
        for across=-64,64,16 do
            assert(not covered(plan,plan.pos.x+plan.dir.z*across+plan.dir.x*forward,
                plan.pos.z-plan.dir.x*across+plan.dir.z*forward),'truck corridor must remain open')
        end
    end
end
-- Complete a perimeter through real build decisions, with one active builder;
-- then breach it and verify replacement rather than a second wall ring.
do
    local w=world()
    for i=1,23 do
        w.tick()
        local b=assert(w.built[i],'missing construction '..i)
        assert(#w.built==i,'one order per update')
        local before=#w.built;w.tick();assert(#w.built==before,'one active fortification builder')
        w.add(100+i,b.name,b.slot.pos.x,b.slot.pos.z)
        w.units[b.id].pending=nil;w.units[b.id].busy=false
    end
    w.tick();assert(#w.built==23 and w.manager.status:find('holding perimeter'))
    w.units[110]=nil;w.frame=w.frame+1000;w.tick()
    assert(#w.built==24 and w.built[24].slot.security==w.built[10].slot.security,'replace breached wall')
end
-- A compound gate must have real walls, including the final segment.
do
    local w=world();w.units[20].name='launcher'
    for i=1,23 do
        w.tick()
        local b=assert(w.built[i])
        assert(b.name=='brehmerwall','premature gate')
        w.add(100+i,b.name,b.slot.pos.x,b.slot.pos.z)
        w.units[b.id].pending=nil;w.units[b.id].busy=false
    end
    w.units[123].ready=false;w.tick();assert(#w.built==23,'unfinished wall')
    w.units[123].ready=true;w.tick();assert(w.built[24].name=='checkpoint')
end
-- No credit, no blocked construction, no sealing an obstructed vehicle exit.
for _,mode in ipairs({'money','reserve','blocked','lane','risk','one_builder'}) do
    local w=world()
    if mode=='money' then w.money=0
    elseif mode=='blocked' then w.blocked=true
    elseif mode=='lane' then w.laneBlocked=true
    elseif mode=='risk' then w.risk=3
    elseif mode=='one_builder' then w.units[11]=nil end
    w.tick(mode=='reserve' and 10000 or 0,0)
    assert(#w.built==0,'unsafe/unfunded construction: '..mode)
end
-- Persistent posts and two convoy escorts; no flying/hidden enemy targeting.
do
    local w=world();w.add(21,'launcher',4096,2048);w.add(30,'truck_western0',3000,2048)
    for id=40,45 do w.add(id,'ground_walker_mg',2048,2048) end
    w.tick(0,0,30)
    local guards=0
    for id=40,45 do if w.manager.Reserved(id) then guards=guards+1 end end
    assert(guards==6,'two per site plus two escorts')
    local first={}
    for _,o in ipairs(w.orders) do if o.cmd==10 then first[o.id]=o.p end end
    w.orders={};w.units[30].pos.x=3300;w.tick(0,0,30)
    local following=0
    for _,o in ipairs(w.orders) do
        if o.cmd==10 and first[o.id] and o.p[1]~=first[o.id][1] then following=following+1 end
    end
    assert(following==2,'exactly the convoy escorts follow the truck')
    w.units[20]=nil;w.units[21]=nil;w.units[30]=nil;w.orders={};w.tick()
    for id=40,45 do assert(not w.manager.Reserved(id),'guard must release on loss') end
    local stops=0
    for _,o in ipairs(w.orders) do if o.cmd==0 and o.id>=40 then stops=stops+1 end end
    assert(stops==6,'released guards must cancel stale orders')
end
do
    local w=world();w.add(40,'ground_walker_mg',2048,2048)
    w.threats={{id=90,pos={x=2200,z=2048},def={canFly=false}}}
    w.tick()
    local attack
    for _,o in ipairs(w.orders) do if o.cmd==20 and o.p[1]==90 then attack=true end end
    assert(attack,'sentry must engage a visible intruder')
    w.orders={};w.units[40].hp=20;w.tick()
    assert(not w.manager.Reserved(40),'wounded guard returns to retreat manager')
end
do
    local w=world('protagon');w.tick();assert(#w.built==0,'Protagon keeps its existing containment doctrine')
end
-- A loaded courier keeps escorts even while its launcher is gone. Safe
-- regrouping is bounded and never holds cargo under a visible threat.
do
    local w=world();w.units[20]=nil
    w.add(30,'truck_western0',3000,2048);w.add(31,'physicspayload',3000,2048);w.units[31].carrier=30
    w.add(40,'ground_walker_mg',2048,2048);w.add(41,'ground_walker_mg',2048,2048)
    w.tick()
    assert(w.manager.Reserved(40) and w.manager.Reserved(41))
    assert(w.manager.status:find('protecting stranded cargo') and w.manager.status:find('regrouping'))
    local function held()
        for _,o in ipairs(w.orders) do if o.id==30 and o.cmd==0 then return true end end
        return false
    end
    assert(held(),'fast truck waits for distant escorts')
    w.orders={};w.frame=6700;w.tick();assert(not held(),'stuck escorts cannot hold delivery indefinitely')
    w.orders={};w.frame=7100;w.risk=1;w.tick();assert(not held(),'never wait under threat')
    w.risk=0;w.units[40].pos.x=2900;w.units[41].pos.x=3100;w.orders={};w.tick()
    assert(not held(),'nearby escorts permit delivery')
end
print('PASS launch security: closed single-gate perimeters, clear vehicle lane, bounded funded construction, breach replacement, sentries, convoy escorts and loss recovery')
