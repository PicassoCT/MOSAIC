-- ./run.sh --game /path/to/MOSAIC -- lua tests/vtol_hijack_test.lua
-- Real gadgets, mocked ownership/visibility/commands, deterministic 30 Hz flight.
local cfg = dofile("luarules/configs/electronic_warfare.lua")
Game={gameSpeed=30,mapName="test",mapSizeX=8192,mapSizeZ=8192}
GG={InstanceCulture="international"}
CMD={STOP=0,INSERT=1,MOVE=10,ATTACK=20,FIRE_STATE=45,MOVE_STATE=50,SELFD=65,LOAD_UNITS=75,UNLOAD_UNITS=80}
CMD.MANUALFIRE=105
CMD.DGUN=CMD.MANUALFIRE
CMD.REMOVE=2
CMDTYPE={ICON_UNIT_OR_MAP=13,ICON_UNIT=12,ICON_MAP=10,ICON=0}
CMD.REPEAT=115
local onSync
SendToUnsynced=function(...) if onSync then onSync(...) end end
UnitDefs,UnitDefNames={},{}
for i,name in ipairs({"icon_emc","house_vtol","air_copter_mg","air_copter_antiarmor",
        "air_copter_blackhawk","house_arab0","operativeinvestigator","air_plane_artillery",
        "icon_honeypot","house_asian0","house_western0","truck_mg","spycam","protagonsafehouse","antagonsafehouse","nimrod"}) do
    local def={id=i,name=name,buildOptions={},canFly=i>=2 and i<=5 or i==8,modCategories={abstract=i==1 or i==9}}
    UnitDefs[i],UnitDefNames[name]=def,def
end
local world,frame,hit,transfers,fail,flight,traps
local function unit(id) return assert(world[id],"missing unit "..tostring(id)) end
local function position(id) local u=unit(id);return u.x,u.y,u.z end
local function setPosition(id,x,y,z) local u=unit(id);u.x,u.y,u.z=x,y,z end
local function can(id,cmd,p) local u=unit(id);return flight:AllowCommand(id,u.def,u.team,cmd,p or {}) end
local function teamsByDefs(team,defs)
    local result={}
    if type(defs)=="number" then defs={defs} end
    for id,u in pairs(world) do
        for _,def in ipairs(defs) do
            if u.def==def and u.team==team then result[#result+1]=id end
        end
    end
    return result
end
local function destroy(id)
    local u=unit(id)
    world[id]=nil
    traps:UnitDestroyed(id,u.def,u.team)
    flight:UnitDestroyed(id,u.def,u.team)
end
local function command(id,cmd,p)
    if can(id,cmd,p) then
        local u=unit(id)
        if cmd==CMD.FIRE_STATE then u.fire=p[1]
        elseif cmd==CMD.REPEAT then u.repeating=p[1]==1
        elseif cmd==CMD.MOVE_STATE then u.stance=p[1]
        else
            u.order,u.params,u.cmdTag=cmd,p or {},(u.cmdTag or 0)+1
        end
        return true
    end
end
Spring={
    GetTeamList=function() return {0,1,2,3} end,GetTeamUnitsByDefs=teamsByDefs,
    GetGameFrame=function() return frame end,GetGaiaTeamID=function() return 0 end,
    ValidUnitID=function(id) return world[id]~=nil end,GetUnitIsDead=function(id) return not world[id] end,
    GetUnitDefID=function(id) return unit(id).def end,GetUnitTeam=function(id) return unit(id).team end,
    GetUnitAllyTeam=function(id) return unit(id).team end,
    AreTeamsAllied=function(a,b) return a==b or (a==1 and b==3) or (a==3 and b==1) end,
    GetUnitLosState=function(id) return {los=not unit(id).hidden} end,
    GetUnitIsStunned=function(id) return unit(id).stun or unit(id).building or false end,
    GetUnitIsBeingBuilt=function(id) return unit(id).building or false end,
    GetUnitIsTransporting=function(id) return unit(id).cargo end,
    GetUnitTransporter=function(id) return unit(id).truck end,
    GetUnitNeutral=function(id) return unit(id).neutral end,
    GetUnitRotation=function() return 0,0,0 end,
    GetUnitCommands=function(id)
        local e=unit(id)
        return {{id=e.order,params=e.params,tag=e.cmdTag}}
    end,
    GetUnitCurrentCommand=function(id)
        local u=unit(id)
        if u.order then return u.order,0,u.cmdTag,unpack(u.params) end
    end,
    GetUnitWeaponTarget=function(id,slot)
        assert(slot==2)
        local t=unit(id).target
        if not t then return 0 end
        if #t.params==1 then return 1,t.user,t.params[1] end
        return 2,t.user,t.params
    end,
    SetUnitWeaponState=function(id,slot,state)
        assert(slot==2 and type(state.reloadState)=='number')
        unit(id).reload=state.reloadState
        return true
    end,
    GetUnitSelfDTime=function(id) return unit(id).selfD end,
    GetUnitPosition=position,GetGroundHeight=function() return 0 end,
    GetUnitRulesParam=function(id,k) return unit(id).rules[k] end,
    SetUnitRulesParam=function(id,k,v) unit(id).rules[k]=v end,
    InsertUnitCmdDesc=function(id,d) local list=unit(id).buttons;assert(not list[d.id]);list[d.id]=d end,
    RemoveUnitCmdDesc=function(id,index) unit(id).buttons[index]=nil end,
    FindUnitCmdDesc=function(id,c) if unit(id).buttons[c] then return c end end,
    EditUnitCmdDesc=function(id,c,t)
        local button=assert(unit(id).buttons[c])
        for k,v in pairs(t) do button[k]=v end
        button.edited=true
    end,
    SetUnitNeutral=function(id,b) unit(id).neutral=b end,
    SetUnitNoSelect=function(id,b) unit(id).noSelect=b end,
    SetUnitAlwaysVisible=function(id,b) unit(id).visible=b end,
    SpawnCEG=function() end,DestroyUnit=destroy,GiveOrderToUnit=command,
    GetUnitsInCylinder=function(x,z,r)
        local found={}
        for id,u in pairs(world) do if (x-u.x)^2+(z-u.z)^2<=r*r then found[#found+1]=id end end
        return found
    end,
    TransferUnit=function(id,team,capture)
        local u=unit(id)
        if fail or (flight.AllowUnitTransfer and not flight:AllowUnitTransfer(id,u.def,u.team,team,capture)) then return end
        local old=u.team
        u.team=team
        u.neutral=false;u.fire=2;u.stance=1;u.repeating=false
        command(id,CMD.STOP)
        transfers=transfers+1
        if flight.UnitTaken then flight:UnitTaken(id,u.def,old,team) end
        if flight.UnitGiven then flight:UnitGiven(id,u.def,team,old) end
    end,
    AddUnitDamage=function(id,d,p,attacker)
        local u=unit(id);u.hp=u.hp-d
        hit={victim=id,damage=d,attacker=attacker,frame=frame}
    end,
    MoveCtrl={
        Enable=function(id) unit(id).tag=0 end,Disable=function(id) unit(id).tag=nil end,
        GetTag=function(id) return unit(id).tag end,SetTag=function(id,t) unit(id).tag=t end,
        SetVelocity=function() end,SetPosition=setPosition,SetRotation=function() end,
    },
}
gadgetHandler={IsSyncedCode=function() return true end,RegisterCMDID=function() end}
VFS={Include=function(f) return dofile(f) end}
-- Each ECM has a separate unit-script environment. Mock unrelated animation
-- and proximity dependencies, but run the production numbered callbacks.
local function ecmScript(id)
    local function empty() return {} end
    local env=setmetatable({script={},unitID=id,unitDefID=1,
        include=function() end,piece=function(name) return name end,Sleep=coroutine.yield,
        getECMIconTypes=empty,getECMSpecialSFXIconTypes=empty,getStunnedInBlackOutUnitTypes=empty,
    },{__index=_G})
    setfenv(assert(loadfile('scripts/ecmscript.lua')),env)()
    return env.script,env.hoverAboveGrounds
end
local function add(id,def,team,x,y,z)
    local u={def=def,team=team,x=x or 0,y=y or 0,z=z or 0,fire=1,stance=0,hp=3500,
        neutral=team==0,noSelect=team==0,rules={},buttons={}}
    world[id]=u
    if def==1 then
        u.buttons[CMD.MANUALFIRE]={id=CMD.MANUALFIRE,type=CMDTYPE.ICON_MAP,
            action='manualfire',name='ManualFire'}
        u.script,u.hover=ecmScript(id)
    end
    traps:UnitFinished(id,def)
    flight:UnitCreated(id,def,team)
    return u
end
local function tick(n)
    for i=1,n or 1 do frame=frame+1;traps:GameFrame(frame);flight:GameFrame(frame) end
end
local function reset(def,x)
    world,frame,hit,transfers,fail={},0,nil,0,false
    gadget={};dofile("luarules/gadgets/game_honeypot.lua");traps=gadget;traps:Initialize()
    gadget={};dofile("luarules/gadgets/game_vtol_hijack.lua");flight=gadget;flight:Initialize()
    local e=add(10,1,1)
    local button=assert(e.buttons[CMD.MANUALFIRE])
    assert(button.edited and button.action=="manualfire" and button.type==CMDTYPE.ICON_UNIT_OR_MAP,
        'ECM must adapt the native ground-only button to accept both unit and ground targets')
    return add(20,def,def==2 and 0 or 2,x or 100,def==2 and 542 or 90)
end
local function fire(id,p)
    local e=unit(id)
    if not command(id,CMD.MANUALFIRE,p) then return false end
    e.target={user=true,params=p}
    assert(e.script.AimWeapon2(0,0),'manual aim refused')
    local blocked=e.script.BlockShot2(#p==1 and p[1] or nil,true)
    if not blocked then e.script.FireWeapon2() end
    e.order,e.target=nil,nil
    return not blocked
end
local function lock()
    assert(fire(10,{20}),'valid manual-fire order did not reach FireWeapon2')
    tick(29);assert(transfers==0 and world[10]);tick()
    local taxi=unit(20)
    assert(transfers==1 and taxi.team==1 and not world[10],'successful lock must consume one ECM immediately')
    assert(taxi.rules.vtol_hijacked==1 and not taxi.neutral and not taxi.noSelect and taxi.buttons[CMD_VTOL_IMPACT])
end
do
    local plane=reset(2)
    local e=unit(10)
    local ready=e.buttons[CMD.MANUALFIRE].name
    add(30,3,1)
    assert(can(30,CMD.MANUALFIRE,{20}),'non-ECM Manual Fire intercepted')
    assert(e.script.AimFromWeapon2()=='center' and e.script.QueryWeapon2()=='center')
    assert(command(10,CMD.ATTACK,{20}))
    assert(not e.script.AimWeapon2(0,0),'ordinary attack triggered manual aim')
    e.target={user=true,params={20}}
    assert(e.script.BlockShot2(20,true),'ordinary attack triggered a hijack')
    tick(31)
    assert(command(10,CMD.MANUALFIRE,{20}))
    e.target.user=false
    assert(e.script.BlockShot2(20,false),'automatic target triggered a hijack')
    tick(31)
    assert(transfers==0 and plane.team==0 and e.buttons[CMD.MANUALFIRE].name==ready,
        'accepted order began a lock before the weapon fired')
    e.target.user=true
    assert(not e.script.BlockShot2(20,true))
    tick(31)
    assert(transfers==0 and world[10] and plane.team==0,'BlockShot2 alone began a lock')
    assert(not e.script.BlockShot2(20,true))
    e.script.FireWeapon2()
    e.order,e.target=nil,nil
    tick(29);assert(transfers==0)
    tick();assert(plane.team==1 and transfers==1 and not world[10],'lock did not start at the actual shot')
end
-- A queued shot holds the ECM still. Losing its target removes only the
-- active command by tag and cannot transfer a different taxi at fire time.
do
    local taxi=reset(2)
    local e=unit(10)
    add(21,2,0,101,542)
    assert(not can(10,CMD.INSERT,{0,CMD.MANUALFIRE,0,20}))
    assert(command(10,CMD.MANUALFIRE,{20}))
    local tag=e.cmdTag
    e.target={user=true,params={21}}
    assert(e.script.BlockShot2(21,true))
    e.script.FireWeapon2()
    local co=coroutine.create(e.hover)
    assert(coroutine.resume(co,50))
    assert(e.x==0 and e.z==0 and e.order==CMD.MANUALFIRE)
    taxi.x=cfg.hijackRadius+1
    assert(coroutine.resume(co))
    assert(e.order==CMD.REMOVE and e.params[1]==tag and e.x==0 and e.z==0)
    tick(31)
    assert(transfers==0 and world[10] and not e.reload)
end
do
    reset(2)
    assert(fire(10,{20}))
    tick(5)
    assert(command(10,CMD.STOP))
    assert((unit(10).reload or 0)<=frame,'interrupted lock left a cooldown')
    assert(fire(10,{20}))
    tick(30)
    assert(transfers==1 and unit(20).team==1 and not world[10])
end
-- Both target paths must reject combat craft regardless of ownership, and
-- reject a civilian model unless it is still neutral and owned by Gaia.
local function noLock(def,team,neutral)
    local u=reset(def)
    u.team,u.neutral=team,neutral
    local button=unit(10).buttons[CMD.MANUALFIRE]
    local ready=button.name
    for _,p in ipairs({{20},{100,0,0}}) do
        assert(not fire(10,p))
        assert(button.name==ready,'ineligible target entered lock: '..UnitDefs[def].name..' team '..team)
        tick(31)
        assert(transfers==0 and u.team==team and u.neutral==neutral and not u.buttons[CMD_VTOL_IMPACT])
        assert(world[10] and not u.rules.vtol_hijacked)
    end
end
for _,def in ipairs({3,4,5,8}) do
    for _,team in ipairs({2,3,1,0}) do noLock(def,team,team==0) end
end
for _,team in ipairs({1,2,3}) do
    noLock(2,team,true)
    noLock(2,team,false)
end
noLock(2,0,false)
do
    local combat=reset(3)
    local taxi=add(21,2,0,140,542)
    assert(not fire(10,{20}))
    tick(30);assert(transfers==0,'explicit click on a combat aircraft substituted a taxi')
    assert(fire(10,{100,0,0}));tick(30)
    assert(transfers==1 and not world[10] and combat.team==2 and taxi.team==1,'ground fallback did not skip the closer combat craft')
end
do
    local plane=reset(2)
    lock();assert(plane.team==1 and not flight:AllowUnitTransfer(20,2,1,3,true))
    assert(not flight:AllowUnitBuildStep(40,1,20,2,-0.5))
    assert(not can(20,CMD.SELFD) and not can(20,CMD.INSERT,{0,CMD.SELFD,0}))
    assert(not can(20,CMD.LOAD_UNITS) and not can(20,CMD.UNLOAD_UNITS))
    assert(not can(20,CMD.REPEAT,{1}) and not can(20,CMD.FIRE_STATE,{1}))
    assert(command(20,CMD.MOVE,{500,0,500}))
    assert(command(20,CMD.STOP,{}))
    add(11,1,2,220)
    assert(not fire(11,{20}) and not fire(11,{100,0,0}),'player aircraft was stolen back')
    tick(121*Game.gameSpeed)
    assert(plane.team==1 and not plane.neutral and transfers==1 and world[11])
    -- Reusing the spent ECM ID must not reconnect it to the old aircraft.
    add(10,1,1)
    add(21,2,0,150,542)
    assert(fire(10,{21}));tick(30)
    assert(not world[10] and unit(21).team==1 and plane.team==1 and transfers==2)
    local ordinary=add(22,2,1,200,542)
    -- InsertUnitCmdDesc rejects duplicates. Reload twice, then use the restored action.
    for i=1,2 do
        flight:Shutdown()
        assert(plane.team==1 and plane.rules.vtol_hijacked==1 and not plane.neutral)
        gadget={};dofile('luarules/gadgets/game_vtol_hijack.lua');flight=gadget;flight:Initialize()
        assert(plane.buttons[CMD_VTOL_IMPACT] and unit(21).buttons[CMD_VTOL_IMPACT])
        assert(not ordinary.buttons[CMD_VTOL_IMPACT] and transfers==2)
    end
    add(31,6,0,400)
    can(20,CMD_VTOL_IMPACT,{31});tick(220)
    assert(hit and hit.victim==31 and not world[20] and unit(21).team==1)
end
for _,case in ipairs({"hidden","out","cargo","moveCtrl","stunned","building","selfD","crash","transport","blocked","outsideAfter","destroyed","stop","team","owner","neutral","lostSight","ecmKilled"}) do
    local u=reset(2)
    if case=="hidden" then u.hidden=true
    elseif case=="out" then u.x=181 elseif case=="cargo" then u.cargo={30}
    elseif case=="moveCtrl" then u.tag=0 elseif case=="stunned" then u.stun=true
    elseif case=="building" then u.building=true elseif case=="selfD" then u.selfD=20
    elseif case=="crash" then u.rules.aircraft_crash_deadline=85 elseif case=="transport" then u.truck=31
    elseif case=="blocked" then fail=true end
    local fired=fire(10,{20})
    tick(12)
    if case=="outsideAfter" then u.x=181 elseif case=="destroyed" then destroy(20)
    elseif case=="stop" then command(10,CMD.STOP) elseif case=="team" then unit(10).team=2
    elseif case=="owner" then u.team=2 elseif case=="neutral" then u.neutral=false
    elseif case=="lostSight" then u.hidden=true elseif case=="ecmKilled" then destroy(10) end
    tick(50)
    assert(transfers==0 and not u.rules.vtol_hijacked,case)
    assert((world[10]~=nil)==(case~='ecmKilled'),'failed hack consumed ECM: '..case)
    if case=='blocked' then
        assert(fired and unit(10).team==1 and unit(20)==u and u.team==0 and u.neutral)
        assert(not u.buttons[CMD_VTOL_IMPACT] and (unit(10).reload or 0)<=frame)
        fail=false
        lock()
    end
end
for _,def in ipairs({1,6,7,9}) do
    reset(def,170) -- In hijack range but beyond a hostile Honeypot's contact radius.
    assert(not fire(10,{20}))
    tick(30)
    assert(transfers==0 and world[10])
end
for _,order in ipairs({{10,11},{11,10}}) do
    local u=reset(2);add(11,1,2,220)
    local available=unit(11).buttons[CMD.MANUALFIRE].name
    for _,id in ipairs(order) do assert(fire(id,{20})) end
    tick(30)
    assert(transfers==1 and u.team==1 and not world[10] and world[11])
    assert(unit(11).buttons[CMD.MANUALFIRE].name==available and (unit(11).reload or 0)<=frame)
    destroy(20)
    add(20,2,0,100,542)
    assert(not unit(20).buttons[CMD_VTOL_IMPACT] and not unit(20).rules.vtol_hijacked)
    assert(fire(11,{20}));tick(30)
    assert(unit(20).team==2 and not world[11] and transfers==2,'destroyed taxi ID retained a stale capture')
end
-- A Honeypot blocks a lock even on its completion frame. Later arrival has
-- no effect because the source has already been consumed.
for _,before in ipairs({true,false}) do
    local u=reset(2)
    assert(fire(10,{100,0,10}));tick(before and 29 or 30)
    add(40,9,2,100)
    tick()
    assert(not world[10] and world[40])
    if before then
        assert(transfers==0 and u.team==0 and u.neutral and not u.buttons[CMD_VTOL_IMPACT])
    else
        assert(transfers==1 and u.team==1 and not u.neutral and not u.noSelect and u.buttons[CMD_VTOL_IMPACT])
    end
end
do
    reset(2);assert(fire(10,{20}));tick(12)
    destroy(20);add(20,2,0,100,542);tick(30)
    assert(unit(20).team==0 and world[10] and transfers==0,'lock followed recycled taxi ID')
end
do
    local u=reset(2);lock()
    add(50,6,0,500)
    can(20,CMD_VTOL_IMPACT,{50});tick(5);assert(u.tag)
    assert(command(20,CMD.MOVE,{150,0,10}));tick();assert(not u.tag)
    can(20,CMD.ATTACK,{50});tick(5);unit(50).hidden=true;tick();assert(not u.tag)
    unit(50).hidden=false;can(20,CMD.ATTACK,{50});tick(2)
    destroy(50);add(50,6,0,110);tick(2);assert(not u.tag)
    can(20,CMD.ATTACK,{50});tick();assert(u.tag)
    assert(command(20,CMD.STOP,{}));tick(300)
    assert(not u.tag and u.team==1 and not hit and world[20])
end
for _,target in ipairs({{9,2},{7,3},{7,0},{8,2},{1,2}}) do
    local u=reset(2);lock()
    add(31,target[1],target[2],200)
    can(20,CMD_VTOL_IMPACT,{31});tick(450)
    assert(not hit and u.team==1 and not u.tag)
end
local function impact(def,team,range,delay,speed)
    reset(2);lock()
    local target=add(31,def,team,100+range)
    tick(delay)
    can(20,CMD_VTOL_IMPACT,{31})
    for i=1,90*Game.gameSpeed do
        target.x=target.x+speed/30
        tick()
        if hit then
            assert(hit.attacker==20 and hit.victim==31 and hit.damage==cfg.impactDamage)
            assert(not world[20] and not world[10] and transfers==1 and target.hp==3500-cfg.impactDamage)
            return (hit.frame-30)/30
        end
    end
    error('taxi failed to reach target in 90s: range '..range..', speed '..speed..', delay '..delay)
end
for _,def in ipairs({6,10,11,7,12}) do assert(impact(def,def==7 and 2 or def==12 and 2 or 0,600,0,0)) end
for _,delay in ipairs({0,60}) do
    for _,range in ipairs({300,600,900,1200,1500}) do
        local row={}
        for _,speed in ipairs({0,30,60}) do
            local t=impact(12,2,range,delay,speed)
            row[#row+1]=string.format("%.2fs",t)
        end
        print(string.format("delay=%ds initial XZ=%d, target receding at 0/30/60: %s",delay/30,range,table.concat(row,", ")))
    end
end
print("PASS: manual fire, neutral civilian taxis only, cancellation, contested locks, single ECM consumed, permanent control, reload, crash guards, interrupted dives and 30 timing scenarios")

-- Two stored aircraft can be spent together. Each requires its own ECM.
do
    reset(2)
    add(11,1,1)
    add(21,2,0,100,542)
    assert(fire(10,{20}) and fire(11,{21}))
    tick(30)
    assert(transfers==2 and not world[10] and not world[11])
    tick(180*Game.gameSpeed)
    local building=add(31,14,2,700)
    for _,id in ipairs({20,21}) do
        assert(unit(id).team==1 and unit(id).buttons[CMD_VTOL_IMPACT])
        can(id,CMD_VTOL_IMPACT,{31})
    end
    tick(300)
    assert(not world[20] and not world[21] and building.hp==3500-2*cfg.impactDamage)
end
-- Crash control takes precedence before or during a dive. Ownership never changes back.
for _,delay in ipairs({0,3}) do
    local u=reset(2)
    lock();add(31,6,0,500)
    can(20,CMD_VTOL_IMPACT,{31});tick(delay)
    if delay>0 then assert(u.tag) end
    u.rules.aircraft_crash_deadline=200;u.noSelect=true;u.neutral=true;u.tag=nil
    assert(not can(20,CMD.MOVE,{200,0,500}))
    tick(100)
    assert(u.team==1 and transfers==1 and u.neutral and u.noSelect and not u.tag and not hit)
    destroy(20);tick()
end
print("PASS: two ECMs spent for two stored taxis, simultaneous impacts after 180s, crash before and during guidance")
do
    local selected,team,spec,callback,action={10},1,false
    reset(2)
    Spring.GetSelectedUnits=function() return selected end
    Spring.GetMyTeamID=function() return team end
    Spring.SelectUnitArray=function(ids) selected=ids end
    Spring.GetSpectatingState=function() return spec,false end
    gadgetHandler={IsSyncedCode=function() return false end,AddSyncAction=function(self,key,fn) callback,action=fn,key end,
        RemoveSyncAction=function() callback=nil end}
    gadget={};dofile("luarules/gadgets/game_vtol_hijack.lua");gadget:Initialize()
    onSync=function(key,source,plane,owner)
        assert(key==action and source==10 and plane==20 and owner==1)
        assert(world[10] and unit(20).team==owner,'selection must follow transfer but precede ECM deletion')
        callback(key,source,plane,owner)
    end
    lock();assert(selected[1]==20)
    onSync=nil;selected={10}
    spec=true;callback(nil,10,20,1);assert(selected[1]==10)
    spec=false;team=2;callback(nil,10,20,1);assert(selected[1]==10)
    team=1;selected={10,11};callback(nil,10,20,1);assert(selected[1]==10)
    selected={10};callback(nil,10,20,1);assert(selected[1]==20)
    gadget:Shutdown();assert(not callback)
end

-- Drive the actual route coroutine. Its old aircraft leaves traffic for good,
-- freeing one of six neutral slots without overriding the player's orders.
do
    gadgetHandler={IsSyncedCode=function() return true end,RegisterCMDID=function() end}
    reset(2);destroy(20)
    dofile("scripts/lib_OS.lua")
    GG.VTOLFlightPads={{unitID=41,plane=2}}
    GG.GlobalGameState=getGameConfig().game.states.normal
    local orders,spawned=0,0
    add(40,6,0);add(41,6,0,1800)
    Spring.GetUnitPiecePosDir=function(id) return unit(id).x,35,0 end
    Spring.CreateUnit=function(name,x,y,z,facing,team)
        spawned=spawned+1
        local id=19+spawned
        assert(not world[id])
        add(id,2,team,x,y,z)
        return id
    end
    maRa=function() return false end
    randSign=function() return 1 end
    randDict=function() return 2 end
    Hide=function() end;_G.reset=function() end;Turn=function() end
    Command=function(id,kind) assert(unit(id).team==0 and kind=="go");orders=orders+1 end
    doesUnitExistAlive=function(id) return world[id]~=nil end
    Sleep=coroutine.yield
    local co=coroutine.create(function() vtolLoop(40,1,1,1) end)
    local function step()
        local ok,ms=coroutine.resume(co)
        assert(ok,ms)
        return ms
    end
    for i=1,4 do step() end
    assert(orders==1 and GG.VTOLCounter==1)
    assert(unit(20).neutral and not unit(20).noSelect, "Recoil would skip this taxi in cursor traces")
    lock()
    assert(unit(20).visible, "captured taxi should keep its citywide visibility")
    assert(command(20,CMD.MOVE,{300,0,100}))
    step()
    assert(orders==1 and GG.VTOLCounter==0 and unit(20).order==CMD.MOVE)
    for i=1,5 do add(50+i,2,0) end
    for i=1,3 do step() end
    assert(GG.VTOLCounter==6 and orders==2 and spawned==2 and unit(21).team==0)
    co=coroutine.create(function() vtolLoop(41,2,1,1) end)
    for i=1,4 do step() end
    assert(GG.VTOLCounter==6 and spawned==2 and orders==2,"city exceeded its neutral taxi cap")
    assert(unit(20).team==1 and unit(20).order==CMD.MOVE and not unit(20).tag)
end

-- Retirement is scheduled before capture. It must exit without descending
-- or killing the player's taxi. A different neutral taxi may still retire.
do
    local u=reset(2)
    script,unitID={},20
    local lifetime
    include=function() end
    getPieceTableByNameGroups=function() return {} end
    StartThread=function(fn,delay)
        lifetime=coroutine.create(function() fn(delay) end)
        assert(coroutine.resume(lifetime))
    end
    dofile("scripts/housevtolscript.lua")
    script.Create()
    lock();tick(121*Game.gameSpeed)
    assert(coroutine.resume(lifetime))
    assert(coroutine.status(lifetime)=="dead" and unit(20)==u and u.team==1 and not u.tag)
    unitID=61
    u=add(unitID,2,0,0,40)
    script.Create()
    assert(select(2,coroutine.resume(lifetime))==30)
    u.rules.aircraft_crash_deadline=1234;u.tag=nil
    assert(coroutine.resume(lifetime));assert(world[61] and coroutine.status(lifetime)=="dead")
end
print("PASS: crash ownership, selection before consumption, six neutral traffic slots and captured taxi retirement")
