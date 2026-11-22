-- Run with ./run.sh -- lua tests/bomber_rework_test.lua; real gadgets, mocked engine.
local function world()
    local w = {units={}, frame=0, writes=0, scans=0, queries=0, deaths={}, reports={}, shouts=0, fleeing={}}
    GG = {unitFactor=1, InstanceCulture='arabic', DisguiseCivilianFor={}, DiedPeacefully={}}
    Game = {mapSizeX=10000,mapSizeZ=10000,mapName='test',gameSpeed=30}
    CMD = {STOP=0,MOVE=10,ATTACK=20,INSERT=1,CLOAK=37382,SELFD=65}
    CMDTYPE = {ICON_UNIT_OR_MAP=12}
    UnitDefs = {
        [1]={name='civilian_suicidebomber',speed=24.6,height=30},
        [2]={name='spycam',losRadius=100,height=30},
        [3]={name='satellitescan',losRadius=500,height=30},
        [4]={name='air_copter_scoutlett',losRadius=128,modCategories={surveilance=true},height=30},
        [5]={name='checkpoint',losRadius=300,onOffable=true,height=30},
        [6]={name='civilian_arab0',height=30},
        [7]={name='ground_turret_mg',losRadius=300,height=30},
        [8]={name='satelliteanti',losRadius=500,height=30},
    }
    UnitDefNames=setmetatable({}, {__index=function(t,key) local d={id=900+ #key,name=key};rawset(t,key,d);return d end})
    for id,d in pairs(UnitDefs) do d.id=id;UnitDefNames[d.name]=d end
    WeaponDefs={[1]={name='covermachinegun'},[2]={name='ssied'},[3]={name='sniperrifle'},[4]={name='closecombat'}}
    local function allies(team) return team==3 and 2 or team end
    local function unit(id) return assert(w.units[id], 'missing unit '..tostring(id)) end
    Spring = {
        Echo=function() end,
        GetGaiaTeamID=function() return 0 end,
        GetAllyTeamList=function() return {0,1,2,4} end,
        GetAllUnits=function() w.scans=w.scans+1;local t={};for id in pairs(w.units) do t[#t+1]=id end;table.sort(t);return t end,
        ValidUnitID=function(id) return w.units[id]~=nil end,
        GetUnitIsDead=function(id) return not w.units[id] end,
        GetUnitDefID=function(id) return w.units[id] and w.units[id].def end,
        GetUnitTeam=function(id) return unit(id).team end,
        GetUnitAllyTeam=function(id) return allies(unit(id).team) end,
        AreTeamsAllied=function(a,b) return allies(a)==allies(b) end,
        GetUnitPosition=function(id) local u=w.units[id];if u then return u.x,u.y,u.z end end,
        GetUnitIsCloaked=function(id) return unit(id).cloaked end,
        GetUnitIsStunned=function(id) local u=unit(id);return u.stunned,false,u.inBuild end,
        GetUnitIsActive=function(id) return unit(id).active~=false end,
        GetUnitSensorRadius=function(id) return unit(id).range or UnitDefs[unit(id).def].losRadius or 0 end,
        GetUnitPieceMap=function() return {} end,
        GetUnitHeading=function(id) return unit(id).heading or 0 end,
        GetUnitRadius=function(id) return unit(id).radius or 10 end,
        GetUnitTransporter=function(id) return unit(id).transporter end,
        GetUnitHealth=function(id) return unit(id).hp end,
        GetUnitLosState=function(id) return {los=not unit(id).hidden} end,
        IsPosInLos=function() return not w.blocked end,
        GetUnitsInCylinder=function(x,z,r,team)
            w.queries=w.queries+1;local t={}
            for id,u in pairs(w.units) do if (not team or team==u.team) and (u.x-x)^2+(u.z-z)^2<=r*r then t[#t+1]=id end end
            table.sort(t);return t
        end,
        GetUnitRulesParam=function(id,key) return unit(id).rules[key] end,
        SetUnitRulesParam=function(id,key,value,access)
            assert(not access.public, 'private detection/target made public')
            unit(id).rules[key]=value;w.writes=w.writes+1
        end,
        GetGameFrame=function() return w.frame end,
        GetGroundHeight=function() return 0 end,
        SetUnitNoSelect=function(id,value) unit(id).noSelect=value end,
        SetUnitCloak=function(id,value) unit(id).cloaked=value end,
        SetUnitNeutral=function(id,value) unit(id).neutral=value end,
        MoveCtrl={SetGroundMoveTypeData=function(id,data) unit(id).speed=data.maxSpeed end},
        FindUnitCmdDesc=function(id,cmd) return unit(id).descs[cmd] and cmd end,
        InsertUnitCmdDesc=function(id,desc) unit(id).descs[desc.id]=desc end,
        EditUnitCmdDesc=function(id,old,desc) unit(id).descs[old]=nil;unit(id).descs[desc.id]=desc end,
        SetUnitMoveGoal=function(id,x,y,z,r) unit(id).goal={x=x,y=y,z=z,radius=r} end,
        ClearUnitGoal=function(id) unit(id).goal=nil end,
    }
    Spring.UnitScript={GetScriptEnv=function(id) return unit(id).env end,
        CallAsUnit=function(id,fn,...) return fn(...) end}
    GG.ReportBomberCharge=function(id) w.reports[#w.reports+1]=id end
    GG.StartCivilianBehaviour=function(id,action,attacker)
        assert(action=='startFleeing');if unit(id).def~=6 then return false end
        w.fleeing[id]=attacker;return true
    end
    VFS={Include=dofile}
    gadgetHandler={IsSyncedCode=function() return true end,RegisterCMDID=function() end}
    function w:load()
        gadget={};dofile('luarules/gadgets/game_bomber_observation.lua');self.observation=gadget;gadget:Initialize()
        gadget={};dofile('luarules/gadgets/game_bomber_charge.lua');self.charge=gadget;gadget:Initialize()
    end
    function w:add(id,def,team,x,z)
        local u={def=def,team=team,x=x or 1000,y=0,z=z or 1000,hp=150,rules={},descs={[CMD.ATTACK]={}},env={}}
        u.env.beginBomberCharge=function(restoring) if not restoring then self.shouts=self.shouts+1 end end
        self.units[id]=u
        self.observation:UnitCreated(id,def);self.charge:UnitCreated(id,def)
        return u
    end
    function w:kill(id,selfd,reclaimed,attacker)
        if not self.units[id] then return end
        self.deaths[#self.deaths+1]={id=id,selfd=selfd,reclaimed=reclaimed,attacker=attacker}
        self.observation:UnitDestroyed(id);self.charge:UnitDestroyed(id);self.units[id]=nil
    end
    Spring.DestroyUnit=function(...) w:kill(...) end
    Spring.GiveOrderToUnit=function(id,cmd,p,options)
        assert(not w.inOrder,'recursive engine order')
        w.inOrder=true
        local u=unit(id)
        if w.charge:AllowCommand(id,u.def,u.team,cmd,p,{coded=options}) then
            u.command={cmd=cmd,p=p,options=options};if cmd==CMD.STOP then u.goal=nil end
        end
        w.inOrder=false
    end
    function w:tick(frame) self.frame=frame or self.frame+15;self.observation:GameFrame(self.frame);self.charge:GameFrame(self.frame) end
    function w:attack(id,target)
        Spring.GiveOrderToUnit(id,CMD.ATTACK,{target},0);self:tick(self.frame+1)
        assert(self.units[id].command.cmd==CMD_BOMBER_ATTACK)
        return self.charge:CommandFallback(id,1,self.units[id].team,CMD_BOMBER_ATTACK,{target})
    end
    function w:shot(id,weapon,damage,paralyzer)
        local u=unit(id);if not paralyzer then u.hp=u.hp-damage end
        self.charge:UnitDamaged(id,u.def,u.team,damage,paralyzer,weapon,nil,777)
        if self.units[id] and u.hp<=0 then self:kill(id,false,false,777) end
    end
    w:load();return w
end

-- Camera geometry, enemy ownership, cover identity, persistence, and no repeat writes.
local w=world();local camera=w:add(10,2,2);local bomber=w:add(20,1,1,900)
bomber.cloaked=true;local cover=w:add(21,6,0,900);GG.DisguiseCivilianFor[21]=20
w:tick();assert(not cover.rules.bomber_observed_2,'behind camera detected')
bomber.x,cover.x=1101,1101;w:tick();assert(not cover.rules.bomber_observed_2,'outside range detected')
bomber.x,cover.x=1090,1090;cover.z=1090;w:tick();assert(not cover.rules.bomber_observed_2,'outside cone detected')
cover.z=1000;w.blocked=true;w:tick();assert(not cover.rules.bomber_observed_2,'blocked sight detected')
w.blocked=false;camera.stunned=true;w:tick();assert(not cover.rules.bomber_observed_2)
camera.stunned=false;w:tick();assert(cover.rules.bomber_observed_2==1 and bomber.rules.bomber_observed_2==1)
assert(not cover.rules.bomber_observed_1 and not cover.rules.bomber_observed_4)
local writes,scans=w.writes,w.scans;w:tick();assert(w.writes==writes and w.scans==scans)
w:kill(21);GG.DisguiseCivilianFor[21]=nil;bomber.cloaked=false;bomber.x=5000;w:tick()
assert(bomber.rules.bomber_observed_2==1,'cover loss cleared flag')
w:load();w:tick();assert(bomber.rules.bomber_observed_2==1,'reload cleared flag')

for _,def in ipairs({2,3,4,5}) do
    w=world();local source=w:add(10,def,2);bomber=w:add(20,1,1,1050)
    if def==3 then
        source.y=1500;source.rules.orbital_state=2;w:tick();assert(not bomber.rules.bomber_observed_2)
        source.rules.orbital_state=1
    end
    source.inBuild=true;w:tick();assert(not bomber.rules.bomber_observed_2)
    source.inBuild=false
    if def==5 then source.active=false;w:tick();assert(not bomber.rules.bomber_observed_2);source.active=true end
    w:tick();assert(bomber.rules.bomber_observed_2==1,'surveillance source failed '..def)
end
w=world();w:add(10,2,3);bomber=w:add(20,1,2,1050);w:tick();assert(not bomber.rules.bomber_observed_2,'allied bomber flagged')
w=world();w:add(10,8,2);bomber=w:add(20,1,1,1050);w:tick();assert(not bomber.rules.bomber_observed_2,'non-surveillance satellite detected')

-- Explicit approach, instantaneous cover loss, control lock, moving target, native detonation.
w=world();bomber=w:add(20,1,1,1000);bomber.cloaked=true
local target=w:add(30,7,2,1400);cover=w:add(21,6,0,1000);GG.DisguiseCivilianFor[21]=20
w:add(40,6,0,1200);w:tick();assert(not bomber.noSelect,'idle bomber committed')
w:attack(20,30);assert(bomber.goal.x==1400 and not bomber.noSelect,'far approach committed')
assert(w.charge:AllowCommand(20,1,1,CMD.STOP,{},{}),'approach cannot be cancelled')
bomber.x=1210;w.charge:CommandFallback(20,1,1,CMD_BOMBER_ATTACK,{30})
assert(bomber.noSelect and not bomber.cloaked and not w.units[21] and GG.DiedPeacefully[21])
assert(bomber.speed==49.2 and w.shouts==1 and #w.reports==1)
for _,cmd in ipairs({CMD.STOP,CMD.MOVE,CMD.ATTACK,CMD.CLOAK,CMD.SELFD,CMD.INSERT}) do
    assert(not w.charge:AllowCommand(20,1,1,cmd,{},{}),'charge accepted command '..cmd)
end
assert(not w.charge:AllowUnitCloak(20) and not w.charge:AllowUnitTransfer(20))
assert(not w.charge:AllowUnitTransport(99,7,1,20))
w:tick(15);assert(w.fleeing[40]==20 and bomber.goal.x==1400)
target.x=1500;w:tick(18);assert(bomber.goal.x==1500,'did not chase moving target')
target.hidden=true;target.x=9000;w:tick(21);assert(bomber.goal.x==1500,'tracked target through fog')
w:kill(30);bomber.x=1478;w:tick(24);assert(w.units[20],'detonated before reaching last position')
bomber.x=1488;w:tick(25);assert(not w.units[20] and w.deaths[#w.deaths].selfd,'missing contact detonation')
assert(w.shouts==1 and #w.reports==1,'charge effects repeated')

-- A later STOP in the same frame cancels a routed attack; no recursive GiveOrder.
w=world();bomber=w:add(20,1,1);w:add(30,7,2,1300)
Spring.GiveOrderToUnit(20,CMD.ATTACK,{30},0);Spring.GiveOrderToUnit(20,CMD.STOP,{},0);w:tick(1)
assert(bomber.command.cmd==CMD.STOP and not bomber.noSelect)
local used,done=w.charge:CommandFallback(20,1,1,CMD_BOMBER_ATTACK,{999})
assert(used and done,'invalid target stuck in queue')

-- Fair per-team gunfire deaths: every pair is exactly one blast and one dud.
w=world();math.randomseed(731)
local outcomes={ [1]={},[2]={} }
for n=1,80 do
    local team=n%2+1;local id=100+n;w:add(id,1,team)
    w:shot(id,1,12,false);assert(w.units[id],'nonlethal shot killed bomber')
    w:shot(id,1,138,false)
    outcomes[team][#outcomes[team]+1]=w.deaths[#w.deaths].selfd
    assert(w.deaths[#w.deaths].attacker==777,'gunfire kill attribution lost')
    if n%7==0 then w:load() end
end
for team,draws in pairs(outcomes) do
    local total=0
    for n=1,#draws,2 do assert(draws[n]~=draws[n+1],'unbalanced pair');if draws[n] then total=total+1 end;if draws[n+1] then total=total+1 end end
    assert(total==#draws/2)
    for n=3,#draws do assert(not (draws[n]==draws[n-1] and draws[n]==draws[n-2]),'long streak') end
end
local pending=GG.BomberGunfireDraws[1]
w:add(300,1,1);w:shot(300,2,200,false);assert(not w.deaths[#w.deaths].selfd,'splash caused gunfire cookoff')
assert(GG.BomberGunfireDraws[1]==pending,'splash consumed fair draw')
w:add(301,1,1);w:shot(301,1,500,true);assert(w.units[301] and GG.BomberGunfireDraws[1]==pending)
-- Cover fatalities use the owner's pool and explode the actual bomber, not a civilian bomb.
w:add(400,1,1);cover=w:add(401,6,0);GG.DisguiseCivilianFor[401]=400
GG.BomberGunfireDraws[1]=true;w:shot(401,3,200,false)
local found=false;for _,d in ipairs(w.deaths) do if d.id==400 then found=d.selfd end end
assert(found and GG.DiedPeacefully[401] and GG.BomberGunfireDraws[1]==nil)

-- The actual O-marker widget consumes only the viewed alliance's visible flags.
w=world();bomber=w:add(20,1,1);cover=w:add(21,6,0);cover.rules.bomber_observed_2=1
local myAlly=2;local visible={21};local mouse=21;local messages={}
WG={};LUAUI_DIRNAME='luaui/';GL={SRC_ALPHA=1,ONE_MINUS_SRC_ALPHA=2}
gl=setmetatable({LoadFont=function() return {} end},{__index=function() return function() end end})
Spring.GetConfigString=function(_,fallback) return fallback end
Spring.GetViewGeometry=function() return 1920,1080 end
Spring.GetSelectedUnits=function() return {} end;Spring.GetSelectedUnitsCount=function() return 0 end
Spring.GetMyAllyTeamID=function() return myAlly end
Spring.GetVisibleUnits=function() return visible end
Spring.GetUnitTooltip=function() return 'Civilian <details>' end
Spring.SendLuaRulesMsg=function(msg) messages[#messages+1]=msg end
Spring.GetMouseState=function() return 0,0 end
Spring.TraceScreenRay=function() return 'unit',mouse end
widget={};dofile('luaui/widgets_mosaic/gui_unit_tracking.lua');widget:Initialize();widget:GameFrame(15)
assert(WG.ObservedCivilianUnits[21].marker=='SUSPECT 0' and not WG.ObservedCivilianUnits[20])
assert(WG.ObservedCivilianUnits[21].name=='Civilian ')
widget:GameFrame(30);assert(#messages==1,'automatic marker repeated messages')
widget:KeyRelease(111);widget:GameFrame(45);assert(not WG.ObservedCivilianUnits[21],'O dismissal immediately undone')
widget:KeyRelease(111);assert(WG.ObservedCivilianUnits[21],'manual tracking broken')
widget:KeyRelease(127);assert(next(WG.ObservedCivilianUnits)==nil,'Delete no longer clears')
cover.rules.bomber_observed_2=0;widget:GameFrame(60);cover.rules.bomber_observed_2=1;widget:GameFrame(75)
assert(WG.ObservedCivilianUnits[21]);myAlly=4;widget:GameFrame(90)
assert(not WG.ObservedCivilianUnits[21],'automatic detection leaked after team switch')
widget:Shutdown();assert(not WG.ObservedCivilianUnits)
print('PASS bomber surveillance, disguise, target commitment, control lock, panic, contact blast, balanced gunfire deaths, O markers')

-- Real unit and weapon definitions keep the intended interception window.
Human={New=function(self,t) t=t or self;t.New=self.New;return t end}
lowerkeys=function(t) return t end
local def=dofile('units/shared/human/Civilian_suicidebomber.lua').civilian_suicidebomber
assert(def.maxDamage==150 and def.kamikaze==false and def.selfDestructAs=='ssied' and def.explodeAs=='none')
local gun=dofile('weapons/military_support.lua').covermachinegun
assert(gun.damage.default==12 and gun.burst==15)
local hits=math.ceil(def.maxDamage/gun.damage.default)
local killTime=(hits-1)*gun.burstrate
local cfg=getGameConfig().military.suicideBomber
local sprintTime=(cfg.sprintRange-cfg.contactRange)/(def.MaxVelocity*30*cfg.sprintSpeedMultiplier)
assert(hits==13 and killTime<sprintTime)

-- Run the real unit-script charge entry point, including its no-yield boundary.
local file=assert(io.open('scripts/civilianagentscript.lua'));local source=file:read('*a');file:close()
local begin=assert(source:match('(function beginBomberCharge%(restoring%).-)\nfunction startCookingOff'))
local hit=assert(source:match('(function script.HitByWeapon%([^\n]+.-)\nfunction setCivilianUnitInternalStateMode'))
local sounds,requests=0,0
local context=setmetatable({
    unitID=20,boolIsBomberMan=true,SPRINT_SPEED=1,script={},
    COB={WANT_CLOAK=1,CLOAKED=2},SIG_INTERNAL=1,SIG_COVER_WALK=2,SIG_STOP=4,
    SetUnitValue=function() end,Signal=function() end,
    setSpeedEnv=function(_,speed) assert(speed==1) end,
    GetShoutByIdeology=function() return 'sounds/civilian/bomberman/bomberman1.ogg' end,
    queueEventThread=function(key,fn,delay) assert(key=='bomberCharge' and type(fn)=='function' and delay==1);requests=requests+1 end,
    Spring={GetUnitPosition=function() return 1,2,3 end,
        PlaySoundFile=function(path,volume,x,y,z) assert(path:match('bomberman1.ogg') and x==1 and y==2 and z==3);sounds=sounds+1 end},
    Sleep=function() error('gadget entry yielded outside a unit coroutine') end,
},{__index=_G})
local code='local boolDying=false;local boolBomberCharging=false\n'..begin..'\n'..hit..'\nreturn beginBomberCharge,script.HitByWeapon'
local chunk
if setfenv then chunk=assert(loadstring(code));setfenv(chunk,context)
else chunk=assert(load(code,'charge script','t',context)) end
local start,hitByWeapon=chunk()
start(false);start(false)
assert(sounds==1 and requests==1,'charge shout/animation not exactly once')
assert(hitByWeapon(0,0,1,12)==12,'charge hit handling suppressed damage or reset speed')
print('PASS real 150 HP definition, 13-hit interception window, charge shout once, unmodified incoming damage')
