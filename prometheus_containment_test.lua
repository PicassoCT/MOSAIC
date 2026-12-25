local function loadIn(path,env)
    setmetatable(env,{__index=_G})
    local f=setfenv and setfenv(assert(loadfile(path)),env) or assert(loadfile(path,'t',env))
    return f()
end
local function world(transpose,side)
    local w={orders={},moves={},reads=0,blocked=false,feature=nil,flat=false}
    local names={checkpoint={id=1,xsize=16,zsize=16,metalCost=100,energyCost=500},
        brehmerwall={id=2,xsize=4,zsize=8,metalCost=50,energyCost=100},
        house={id=3,xsize=16,zsize=16}}
    names.spycam={id=5,xsize=2,zsize=2,metalCost=50,energyCost=100}
    local defs={names.checkpoint,names.brehmerwall,names.house}
    names.ground_truck_mg={id=4};defs[4]=names.ground_truck_mg
    local function pos(x,z) return transpose and {x=z,z=x} or {x=x,z=z} end
    local function height(x,z)
        w.reads=w.reads+1
        if transpose then x,z=z,x end
        if not w.flat and x>=960 and x<1088 and not (z>=384 and z<768 or z>=1280 and z<1664) then return -20 end
        return 10
    end
    local spring={GetGameRulesParam=function(key)return w.roadData and w.roadData[key] end,
        GetGroundHeight=height,GetUnitDefID=function()return 3 end,
        GetUnitBlocking=function(id)return not w.noAnchors and id~=w.destroyedAnchor end,GetUnitBuildFacing=function(id)return id>=100 and transpose and 1 or 0 end,
        Pos2BuildPos=function(_,x,_,z)return math.floor(x/16+.5)*16,10,math.floor(z/16+.5)*16 end,
        TestBuildOrder=function(_,x,_,z)
            if w.blocked or height(x,z)<0 or (w.deck and (transpose and z or x)==1024) then return 0 end
            return 2,w.feature
        end,
        TestMoveOrder=function(_,x,y,z,dx,dy,dz,terrain,objects)
            assert(terrain==true and objects==false,'route checks must not inspect hidden units or transient traffic')
            return not w.impassable
        end}
    local env={Spring=spring,UnitDefs=defs,UnitDefNames=names,Game={mapSizeX=2048,mapSizeZ=2048},CMD={FIGHT=16}}
    env.VFS={Include=function(p)return loadIn(p,env)end}
    w.terrain={ready=true,crossings={},Connected=function()return not w.disconnected end}
    w.manager=loadIn('luarules/gadgets/prometheus/containment.lua',env)(side or 'protagon',w.terrain)
    local c={frame=6000,home=pos(256,512),houses={},targets={},servers=2,metal=10000,energy=10000,
        reserveMetal=2000,reserveEnergy=2000,builders={{id=10,pos=pos(512,512)}},guards={},structures={},pending={},
        risk=function()return w.danger or 0 end}
    for i,x in ipairs({256,512,768,896,1152,1280,1536,1792}) do
        c.houses[#c.houses+1]={id=i,pos=pos(x,128)}
    end
    c.build=function(id,name,site)
        w.orders[#w.orders+1]={id=id,name=name,site=site}
        if w.reject then return false end
        c.pending[site.containment]=true
        return true
    end
    c.move=function(id,p,job,cmd)w.moves[#w.moves+1]={id=id,pos=p,job=job,cmd=cmd}end
    w.context=c;w.pos=pos
    function w.tick()
        c.frame=c.frame+90;w.reads=0;w.manager.Update(c)
        assert(w.reads<1800,'survey work must be bounded per strategic tick')
    end
    function w.findPlan()
        for i=1,100 do w.tick();if w.manager.GetPlan()then return w.manager.GetPlan()end end
    end
    function w.finish(order)
        order=order or w.orders[#w.orders]
        c.pending[order.site.containment]=nil
        local u={id=100+#c.structures,name=order.name,pos=order.site.pos,ready=true}
        c.structures[#c.structures+1]=u;return u
    end
    return w
end

for _,transpose in ipairs({false,true}) do
    local w=world(transpose)
    local plan=assert(w.findPlan(),'two-bridge city must admit a complete boundary')
    assert(plan.axis==(transpose and 2 or 1) and plan.cut>=960 and plan.cut<1088)
    assert(#plan.gates==2 and #plan.walls>0)
    for _,gate in ipairs(plan.gates) do
        assert(gate.slot.facing==(transpose and 1 or 0),'gate lane must cross the partition')
    end
    assert(w.orders[1].site.facing==(transpose and 1 or 0),'builder lost the gate facing')
    assert(#w.orders==1 and w.orders[1].name=='checkpoint')
    for i=1,5 do w.tick()end
    assert(#w.orders==1,'pending checkpoint was submitted twice')
    local incomplete=w.finish();incomplete.ready=false;w.tick()
    assert(#w.orders==1,'wall or second checkpoint started before construction completed')
    incomplete.ready=true;w.tick();assert(w.orders[2].name=='checkpoint')
    w.finish();w.tick();assert(w.orders[3].name=='brehmerwall')
    for _,segment in ipairs(plan.walls) do
        assert(segment.facing==(transpose and 1 or 0),'wall long side must span the crossing')
        for _,gate in ipairs(plan.gates) do
            local along=transpose and segment.pos.x or segment.pos.z
            assert(math.abs(along-gate.center)>=80+32,'wall intrudes into vehicle passage')
        end
    end
    while #w.context.structures<#plan.slots do w.finish();w.tick()end
    local before=#w.orders;w.tick();assert(#w.orders==before,'completed boundary rebuilt')
    w.context.guards={{id=21,pos=w.pos(300,600)},{id=22,pos=w.pos(400,700)},
        {id=23,pos=w.pos(300,1500)},{id=24,pos=w.pos(400,1600)}}
    w.tick();local reserved=0
    for _,u in ipairs(w.context.guards) do if w.manager.Reserved(u.id)then reserved=reserved+1 end end
    assert(reserved==2 and #w.moves==2,'one guard per crossing, no more than half the force')
    for _,move in ipairs(w.moves) do
        local along=transpose and move.pos.x or move.pos.z
        for _,gate in ipairs(plan.gates) do
            assert(math.abs(along-gate.center)>=64,'guard parked in vehicle lane')
        end
    end
    w.context.emergency=true;w.tick()
    for _,u in ipairs(w.context.guards) do assert(not w.manager.Reserved(u.id),'home defence must take priority')end
    -- Loss, transfer, or destruction removes a structure from the owned inventory.
    table.remove(w.context.structures);w.tick();assert(#w.orders==before,'destroyed wall rebuilt without cooldown')
    w.context.frame=w.context.frame+1800;w.tick();assert(#w.orders==before+1,'missing wall was never replaced')
end
local w=world(false,'antagon');for i=1,100 do w.tick()end
assert(not w.manager.GetPlan() and #w.orders==0 and w.reads==0,'Antagon must remain unchanged')
w=world();w.context.home=w.pos(256,1600);w.context.builders[1].pos=w.pos(512,1600)
assert(w.findPlan());assert(w.orders[1].site.pos.z>1000,'start at the reachable nearby crossing, not fixed north-to-south order')
w=world();w.flat=true;w.noAnchors=true;assert(not w.findPlan() and #w.orders==0,'do not build an unanchored wall across open fields')
assert(w.manager.status=='waiting: no affordable anchored dividing line','open fields must not masquerade as barriers')
w.context.targets={{kind='production',pos=w.pos(760,680)}}
w.context.emergency=true
for i=1,20 do w.tick()end
assert(#w.orders==0,'home under attack')
w.context.emergency=false
w.tick();assert(#w.orders==1 and w.orders[1].name=='checkpoint')
w.finish()
for i=1,20 do w.tick()end
assert(#w.orders==2 and w.orders[2].name=='spycam')
w.finish()
for i=1,20 do w.tick()end
assert(#w.orders==2,'do not carpet the same district')
for _,transpose in ipairs({false,true}) do
    local v=world(transpose)
    v.context.houses={}
    local crossing=v.pos(1024,576)
    crossing.width=160;crossing.facing=transpose and 1 or 0
    v.terrain.crossings={crossing}
    v.context.targets={{kind='production',pos=v.pos(320,400)}}
    v.deck=true
    v.tick()
    local o=assert(v.orders[1])
    local expected=v.pos(960,576)
    assert(o.site.facing==crossing.facing and o.site.pos.x==expected.x and o.site.pos.z==expected.z,
        'prefer the bridge approach over a generic district post')
    v.finish();v.context.targets={}
    for i=1,20 do v.tick() end
    assert(#v.orders==1,'one post per crossing')
    local w=world(transpose)
    w.context.houses={};w.flat=true
    for i,z in ipairs({464,688}) do
        w.context.structures[i]={id=100+i,name='brehmerwall',ready=true,pos=w.pos(1024,z)}
    end
    w.tick()
    local gate=assert(w.orders[1]).site
    assert(gate.facing==crossing.facing and gate.pos.x==crossing.x and gate.pos.z==crossing.z)
end
for _,reason in ipairs({'disconnected','impassable','blocked','danger'}) do
    local v=world()
    v.context.houses={};v.terrain.crossings={{x=1024,z=576,width=128,facing=0}}
    v[reason]=reason=='danger' and 3 or true
    v.tick();assert(#v.orders==0,reason)
end
-- Local checkpoints use the public road bearing, independent of which
-- side of the house it lies on. A perpendicular road would lead into a wall.
for _,case in ipairs({{'640,800;1280,800',0},{'960,544;960,1184',1},
        {'1280,800;640,800',0},{'960,1184;960,544',1}}) do
    local v=world()
    v.context.houses={}
    v.context.targets={{kind='production',pos={x=816,z=656}}}
    v.roadData={city_roads_revision=1,city_roads_chunks=1,
        city_roads_chunk_1='1|map\n61|62|32|'..case[1]}
    v.tick()
    local o=assert(v.orders[1],'no street checkpoint')
    assert(o.name=='checkpoint' and o.site.facing==case[2],'lane runs across the street')
    assert(case[2]==0 and o.site.pos.z==800 or case[2]==1 and o.site.pos.x==960,'missed road centre')
    local blocked=world()
    blocked.context.houses={}
    blocked.context.targets=v.context.targets
    blocked.roadData=v.roadData
    blocked.impassable=true
    blocked.tick()
    assert(#blocked.orders==0,'no checkpoint without a passable approach')
end
w=world();w.noAnchors=true
local rivers=assert(w.findPlan(),'passable buildings should still permit water-anchored crossings')
assert(#rivers.geometry.houses==0 and #rivers.gates==2 and w.orders[1].name=='checkpoint')
w=world();w.context.metal=2050;assert(w.findPlan());assert(#w.orders==0,'essential economic reserves were consumed')
w.context.metal=10000;w.tick();assert(#w.orders==1)
w=world();w.context.servers=1;for i=1,50 do w.tick()end
assert(#w.orders==0 and not w.manager.GetPlan(),'containment must wait for income')
w=world();w.feature=42;assert(not w.findPlan(),'cannot rely on reclaiming obstructing features')
w=world();w.impassable=true;assert(not w.findPlan(),'do not leave a vehicle passage over impassable terrain')
w=world();w.danger=3;assert(w.findPlan());assert(#w.orders==0,'do not send builders into known danger')
w=world();local anchored=assert(w.findPlan())
for _,b in ipairs(anchored.geometry.houses) do
    if math.abs(b.x-anchored.cut)<b.rx+16 then w.destroyedAnchor=b.id;w.manager.Invalidate(b.id);break end
end
assert(w.destroyedAnchor,'fixture requires an anchor adjoining the selected boundary')
w.tick();assert(not w.manager.GetPlan() and w.manager.status=='replanning: boundary anchor lost')
w=world();assert(w.findPlan());local slot=w.orders[1].site.containment
-- A stalled build leaves no unit. Retry finitely after the strategy clears it.
for attempt=1,3 do
    w.context.pending[slot]=nil;w.context.frame=w.context.frame+1900;w.tick()
end
assert(#w.orders==3 and w.manager.status=='replanning: site attempts exhausted')
print('PASS containment: two orientations, bounded survey, open passages, checkpoints first, guards, economy, fog-safe inputs and bounded retries')
