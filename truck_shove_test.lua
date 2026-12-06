local function loadIn(path, env)
    setmetatable(env, {__index = _G})
    local fn = setfenv and setfenv(assert(loadfile(path)),env) or assert(loadfile(path,'t',env))
    return fn()
end
local function near(a,b) assert(math.abs(a-b)<1e-8, tostring(a)..' ~= '..tostring(b)) end
local function harness()
    local h = {frame=0, x=0, z=0, vx=0, vy=0, vz=1, team=1, mass=1800,
        topSpeed=126, targets={}, hits={}, impulses={}, slows={}, tasks={}, scans=0,
        firestate=1, mounted=true, hidden={}, sleeps={}, moveReads=0, massReads=0, profileReads=0}
    local settings = dofile('luarules/configs/truck_shove.lua')
    h.settings = settings
    local definitions = {
        [1]={mass=1800,speed=126,modelname='objects3d/truck_arab0.dae'},
        [2]={mass=100,customParams={baseclass='Civilian'}},
        [3]={mass=5000,isImmobile=true}, [4]={mass=100,canFly=true},
    }
    local function resume(task)
        local ok, ms = coroutine.resume(task.co)
        assert(ok, ms)
        if coroutine.status(task.co)=='dead' then task.done=true
        else task.wake=h.frame+math.ceil(ms*30/1000) end
    end
    local function start(fn,...)
        local args={...}
        local task={co=coroutine.create(function() fn((unpack or table.unpack)(args)) end)}
        h.tasks[#h.tasks+1]=task;resume(task)
    end
    local spring = {
        GetUnitPieceMap=function() return h.mounted and {[h.mountName or 'closeDefense']=8} or {} end,
        GetUnitPieceInfo=function()return {children={}}end,
        GetUnitHeight=function(id)return h.targets[id].height or 40 end,
        ValidUnitID=function(id) return id==1 and not h.dead or h.targets[id]~=nil end,
        GetUnitIsDead=function(id) return id==1 and h.dead or h.targets[id] and h.targets[id].dead end,
        GetGaiaTeamID=function() return 0 end,
        GetUnitTeam=function(id) return id==1 and h.team or h.targets[id].team end,
        AreTeamsAllied=function(a,b) return a==b or (a==1 and b==3) end,
        GetUnitDefID=function(id) return id==1 and 1 or h.targets[id].def end,
        GetUnitNeutral=function(id) return h.targets[id].neutral end,
        -- Match the deployed engine: GetUnitIsBeingBuilt is deliberately absent.
        GetUnitHealth=function(id)
            if h.targets[id].noHealth then return nil end
            return 100,100,0,0,h.targets[id].built and .5 or 1
        end,
        GetUnitTransporter=function(id) return id==1 and h.transported or h.targets[id] and h.targets[id].transported end,
        GetUnitIsStunned=function() return h.stunned end,
        GetUnitStates=function() return {firestate=h.firestate} end,
        GetUnitPosition=function(id)
            if id==1 then return h.x,0,h.z end
            local t=h.targets[id];return h.x+t.x,t.y,h.z+t.z
        end,
        GetUnitDirection=function() return 0,0,1 end,
        GetUnitVelocity=function() return h.vx,h.vy,h.vz end,
        GetUnitPiecePosDir=function(id,piece) assert(id==1 and piece==8);return h.x,8,h.z+30 end,
        GetGameFrame=function() return h.frame end,
        GetUnitMoveTypeData=function() h.moveReads=h.moveReads+1;return {maxSpeed=h.topSpeed} end,
        GetUnitRulesParam=function(id,key) assert(key=='vehicle_total_mass');h.profileReads=h.profileReads+1;return h.profileMass end,
        GetUnitMass=function(id) if id==1 then h.massReads=h.massReads+1;return h.mass end;return h.targets[id].mass end,
        GetUnitsInCylinder=function(x,z,radius)
            near(x,h.x);near(z,h.z+30);assert(radius==25)
            h.scans=h.scans+1
            local ids={}
            for id,t in pairs(h.targets) do
                if t.x^2+(h.z+t.z-z)^2<=radius^2 then ids[#ids+1]=id end
            end
            return ids
        end,
        AddUnitImpulse=function(id,x,y,z) h.impulses[#h.impulses+1]={id=id,x=x,y=y,z=z,frame=h.frame} end,
        AddUnitDamage=function(id,damage,paralyze,attacker,weapon)
            assert(damage==2 and paralyze==0 and attacker==1 and weapon==-1)
            h.hits[#h.hits+1]={id=id,frame=h.frame}
        end,
        SetUnitVelocity=function(id,x,y,z)
            assert(id==1);near(x,h.vx*.9);near(y,h.vy);near(z,h.vz*.9)
            h.slows[#h.slows+1]=h.frame;h.vx,h.vy,h.vz=x,y,z
        end,
    }
    local env={Hide=function(id)h.hidden[id]=true end,Spring=spring,UnitDefs=definitions,Game={gameSpeed=30},StartThread=start,
        Sleep=function(ms) h.sleeps[#h.sleeps+1]=ms;return coroutine.yield(ms) end,
        VFS={Include=function(path)
            if path=='scripts/lib_truck_close_defense.lua' then return dofile(path) end
            assert(path=='luarules/configs/truck_shove.lua');return settings
        end}}
    h.new=loadIn('scripts/lib_truck_shove.lua',env)
    h.controller=h.new(1,1)
    h.env=env
    function h.add(id, values)
        local t={team=2,def=2,mass=100,x=0,y=8,z=45}
        for k,v in pairs(values or {}) do t[k]=v end
        h.targets[id]=t
    end
    function h.step(frames)
        for i=1,frames do
            h.frame=h.frame+1;h.x=h.x+h.vx;h.z=h.z+h.vz
            local count=#h.tasks
            for index=1,count do
                local task=h.tasks[index]
                if not task.done and task.wake<=h.frame then resume(task) end
            end
        end
    end
    return h
end

-- No activation before a StartMoving event, then an asynchronous Sleep timer.
local h=harness();h.add(2);h.step(60);assert(#h.hits==0 and #h.tasks==0)
h.controller.Start();h.controller.Start();assert(#h.tasks==1)
h.step(32);assert(#h.hits==0)
h.step(4);assert(#h.hits==1 and #h.slows==1)
local sawTimer=false;for _,ms in ipairs(h.sleeps) do if ms==1000 then sawTimer=true end end
assert(sawTimer,'Warm-up must use Sleep(timer) in a separate thread')
assert(h.impulses[1].z>0 and h.impulses[1].y<=.25)
near(h.impulses[1].z,1.8)

-- New victims can be hit after 200 ms; the same victim waits at least 800 ms.
h.add(3,{x=8});local first=h.hits[1].frame
h.step(3);assert(#h.hits==1)
h.step(3);assert(#h.hits==2 and h.hits[2].id==3 and h.hits[2].frame-first==6)
h.step(18)
assert(h.hits[3].id==2 and h.hits[3].frame-first>=24)
for _,shot in ipairs(h.impulses) do assert(shot.x>=0 and shot.z>0) end

-- Stops cancel both the active loop and stale arming timers after a restart.
h=harness();h.add(2);h.controller.Start();h.step(15)
h.controller.Stop();h.step(9);h.controller.Start();h.step(20);assert(#h.hits==0)
h.step(16);assert(#h.hits==1)
h.controller.Stop();h.step(40);assert(#h.hits==1)
for _,task in ipairs(h.tasks) do assert(task.done) end

-- Velocity alone cannot arm a blocked truck. Stalls, reverse, stun, transport,
-- hold fire, and ownership changes all require a fresh sustained run.
for _,blocked in ipairs({'stalled','reverse','stunned','transported','holdfire','captured'}) do
    h=harness();h.add(2);h.controller.Start();h.step(15)
    if blocked=='stalled' then h.vz=0
    elseif blocked=='reverse' then h.vz=-1
    elseif blocked=='stunned' then h.stunned=true
    elseif blocked=='transported' then h.transported=99
    elseif blocked=='holdfire' then h.firestate=0
    else h.team=4 end
    h.step(18);assert(#h.hits==0,blocked..' kept old warm-up')
    h.vz=1;h.stunned=false;h.transported=nil;h.firestate=1
    h.step(blocked=='captured' and 12 or 30);assert(#h.hits==0,blocked)
    h.step(6);assert(#h.hits==1,blocked..' did not rearm')
end
h=harness();h.add(2);h.vz=.2;h.controller.Start();h.step(36);assert(#h.hits==0)
h.step(27);assert(#h.hits==1,'Minimum travel was never reached')

-- Enemy-only spherical coverage, friendly/transport/air/building exclusions.
h=harness();h.add(2)
h.add(3,{team=1});h.add(4,{team=3});h.add(5,{neutral=true,team=0})
h.add(6,{transported=10});h.add(7,{def=3});h.add(8,{def=4})
h.add(9,{y=40});h.add(10,{z=-5});h.add(11,{dead=true});h.add(12,{built=true})
h.add(13,{noHealth=true})
h.controller.Start();h.step(36);assert(#h.hits==1 and h.hits[1].id==2)
h=harness();h.settings.hitNeutralCivilians=true;h.add(2,{neutral=true,team=0})
h.controller.Start();h.step(36);assert(#h.hits==1)
h=harness();h.mounted=false;assert(h.new(1,1)==nil)

-- Actual pulses: source mass and top speed increase impulse, target mass
-- decreases it; the selected civilian body/cargo weight overrides collision mass.
local function strength(mass,speed,targetMass,profile)
    local sample=harness();sample.mass=mass;sample.topSpeed=speed;sample.profileMass=profile
    sample.add(2,{mass=targetMass});sample.controller.Start();sample.step(36)
    return sample.impulses[1].z
end
assert(strength(3600,126,100)>strength(1800,126,100))
assert(strength(1800,150,100)>strength(1800,75,100))
assert(strength(1800,126,100)>strength(1800,126,1000))
near(strength(90000,126,100,1800),strength(1800,126,100))
assert(strength(90000,126,100)<=4)

-- Uncontested driving and allied bystanders do not read source physics data.
h=harness();h.controller.Start();h.step(60)
assert(h.scans>0 and h.moveReads==0 and h.massReads==0 and h.profileReads==0)
h.add(2,{team=1});h.step(9)
assert(h.moveReads==0 and h.massReads==0 and h.profileReads==0)
-- Multiple victims use one live source read per pulse, in stable ID order.
h.add(5);h.add(3);h.profileMass=3600;h.topSpeed=150;h.step(3)
assert(#h.hits==2 and h.hits[1].id==3 and h.hits[2].id==5)
assert(h.moveReads==1 and h.profileReads==1 and h.massReads==0)
near(h.impulses[1].z,h.settings.ImpulseSpeed(3600,150,100))
h.targets[3]=nil;h.targets[5]=nil;h.step(6)
assert(h.moveReads==1,'empty pulse read source physics')
h.add(7);h.profileMass=900;h.topSpeed=75;h.step(3)
near(h.impulses[3].z,h.settings.ImpulseSpeed(900,75,100))
assert(h.moveReads==2 and h.profileReads==2,'source physics was cached across pulses')
for _,field in ipairs({'mass','topSpeed'}) do
    h=harness();h[field]=0;h.add(2);h.controller.Start();h.step(36)
    assert(#h.hits==0 and #h.slows==0,'invalid source physics caused an impact')
end

-- Both real script callbacks start/stop the controller and retain wheel hooks.
for _,path in ipairs({'scripts/Truckscript.lua','scripts/LongTruckscript.lua','scripts/Policetruckscript.lua'}) do
    h=harness();h.add(2)
    local f=assert(io.open(path));local source=f:read('*a');f:close()
    local env=h.env
    env.truckShove=h.controller;env.script={};env.TablesOfPiecesGroups={}
    env.Signal=function() end;env.spinT=function() end;env.stopSpinT=function() end
    env.holdTrailerYaw=function() end;env.honkIfHorny=function() end
    for _,name in ipairs({'StartMoving','StopMoving'}) do
        local code=assert(source:match('(function script%.'..name..'%([^\n]*\n.-\nend)'))
        if setfenv then setfenv(assert(loadstring(code)),env)()
        else assert(load(code,'callback','t',env))() end
    end
    env.script.StartMoving();h.step(36);assert(#h.hits==1,path)
    env.script.StopMoving();h.step(36);assert(#h.hits==1,path)
end
print('truck shove: async arming, cancellation, reloads, targeting, weight, speed loss and both scripts passed')

-- Body contact below a tall unit's midpoint must still fire. The old 3D sphere
-- query excluded this enemy even though its legs are directly at the bumper.
h=harness();h.add(2,{y=0,height=100});h.controller.Start();h.step(36)
assert(#h.hits==1 and h.hidden[8])
-- A collision can stop movement before the next 100ms sample / StopMoving.
for _,stopCallback in ipairs({false,true}) do
 h=harness();h.controller.Start();h.step(36);assert(#h.hits==0)
 h.add(2,{y=0,height=100});h.vz=0
 if stopCallback then h.controller.Stop() end
 h.step(3);assert(#h.hits==1,'armed contact was lost when movement stopped')
 h.step(60);assert(#h.hits==1,'stationary truck kept dealing damage')
end
-- Neither an unarmed start nor prohibited firing can produce the final hit.
for _,reason in ipairs({'unarmed','holdfire','stunned','transported','restricted','reverse','captured'}) do
 h=harness();h.controller.Start();h.step(reason=='unarmed' and 12 or 36)
 h.add(2);h.vz=0
 if reason=='holdfire' then h.firestate=0
 elseif reason=='stunned' then h.stunned=true
 elseif reason=='transported' then h.transported=99
 elseif reason=='restricted' then h.env.GG={EyeForAnEye={IsRestricted=function()return true end}}
 elseif reason=='reverse' then h.vz=-1
 elseif reason=='captured' then h.team=4 end
 h.controller.Stop();h.step(6);assert(#h.hits==0,reason..' allowed a stop pulse')
end
h=harness();h.mountName='CloseDefense';assert(h.new(1,1))
print('truck shove: body-height contact, final collision hit, stationary safety and police callbacks passed')
