VFS={Include=dofile}
CMD={MOVE=10,STOP=0}
local Calendar=dofile('scripts/lib_city_calendar.lua')
local Controller=dofile('luarules/gadgets/include/civilian_gatherings.lua')
local function check(name,fn) fn();print('PASS: '..name) end
local function count(t) local n=0;for _ in pairs(t) do n=n+1 end;return n end
local function fixture()
    local f={frame=0,units={},orders={},poses={},rules={},clear=true,weather=true,damage=false,throws=0}
    local C=dofile('luarules/configs/civilian_gatherings.lua')
    C.clearFrames=60;C.badWeatherFrames=60;C.recruitFrames=30;C.previewFrames=600
    C.cooldownFrames=90;C.releaseFrames=30;C.arrivalFrames=450
    local G={CivilianTable={},BuildingTable={[900]=true,[901]=true},GlobalGameState='peace',CivilianUnitInternalLogicActive={}}
    local defs={[1]={name='civilian',moveDef={id=1}},[2]={name='objective_presidentialpalace'},
        [3]={name='house'},[4]={name='truck_arab0',moveDef={id=2}}}
    local function add(id,def,x,z)
        f.units[id]={def=def,x=x,z=z,team=0};f.rules[id]={}
        if def==1 or def==4 then G.CivilianTable[id]={} end
    end
    add(900,2,500,500);add(901,3,3000,3000)
    for i=1,80 do add(i,1,i<=40 and 550+i*2 or 2700,i<=40 and 1000 or 2800) end
    for i=101,106 do add(i,4,400,700) end
    local script={}
    local S={GetGaiaTeamID=function() return 0 end,GetGameFrame=function() return f.frame end,
        GetGameRulesParam=function(key) return f[key] end,SetGameRulesParam=function(key,value) f[key]=value end,
        SetUnitRulesParam=function(id,key,value) f.rules[id][key]=value end,
        GetUnitRulesParam=function(id,key) return f.rules[id][key] end,
        ValidUnitID=function(id) return f.units[id]~=nil end,GetUnitIsDead=function(id) return f.units[id].dead end,
        GetUnitTeam=function(id) return f.units[id].team end,
        GetUnitDefID=function(id) return f.units[id] and f.units[id].def end,
        GetUnitPosition=function(id) local u=f.units[id];return u.x,0,u.z end,
        GetUnitTransporter=function(id) return f.units[id].transport end,
        GetUnitIsStunned=function(id) return f.units[id].stunned==true end,
        GetUnitIsTransporting=function() return {} end,
        GetUnitCollisionVolumeData=function() return 130,200,130 end,
        GetUnitDirection=function() return 0,0,1 end,SetUnitDirection=function() end,
        GetGroundHeight=function() return 0 end,
        TestMoveOrder=function() return not f.blocked end,
        GetAllUnits=function() local ids={};for id in pairs(f.units) do ids[#ids+1]=id end;table.sort(ids);return ids end,
        GiveOrderToUnit=function(id,cmd,params) f.orders[id]={cmd=cmd,params=params};f.orderCount=(f.orderCount or 0)+1 end,
        PlaySoundFile=function() f.horns=(f.horns or 0)+1 end,
        RequestPath=function(_,x,y,z,tx,ty,tz)
            if f.noPath then return end
            return {GetPathWayPoints=function()
                if f.pathPending then return nil end
                return {{tx+(f.incompletePath and 200 or 0),ty,tz}}
            end}
        end,
        UnitScript={GetScriptEnv=function() return script end,CallAsUnit=function(id,fn,...) return fn(id,...) end}}
    function script.startGathering(id,token,kind,role)
        if f.units[id].wounded then return false end
        local s={state=1,behaviour='gathering',token=token}
        G.CivilianUnitInternalLogicActive[id]=s;f.poses[id]=s;return role
    end
    function script.stopGathering(id,token)
        local s=f.poses[id]
        if s and (not token or token==s.token) then
            f.poses[id]=nil
            if G.CivilianUnitInternalLogicActive[id]==s then s.state=2;return true end
        end
        return false
    end
    function script.isGatheringActive(id,token)
        local s=f.poses[id];return s and s.token==token and G.CivilianUnitInternalLogicActive[id]==s
    end
    function script.arriveGathering(id,token) return script.isGatheringActive(id,token) end
    function script.throwGatheringStone(id,token,target) f.throwRequest={id=id,token=token,target=target};return true end
    local c={Spring=S,GG=G,Game={mapSizeX=6000,mapSizeZ=6000},UnitDefs=defs,config=C,
        gameConfig={game={dayLengthFrames=28800,states={normal='peace'}},civilians={activityStates={started=1}}},
        walkers={[1]=true},cars={[4]=true},objectives=function() return {[900]=true} end,
        weather=function() return f.weather end,
        stones={Throw=function() f.throws=f.throws+1;return true end},
        clearance={Refresh=function() end,SegmentClear=function() return f.clear end},
        routes={Begin=function() return {status='pending',points={{x=400,y=0,z=700},{x=2000,y=0,z=700},{x=2000,y=0,z=2000}}} end,
            Poll=function(_,r) r.status=f.routeInvalid and 'invalid' or 'ready';return r.status end}}
    G.CityAreaState={IsDangerous=function() return f.damage end}
    f.api=Controller.New(c);f.G=G;f.S=S;f.C=C
    function f:tick(frame) self.frame=frame;self.api:Frame(frame) end
    function f:arrive()
        for id,p in pairs(self.api.people) do self.units[id].x=p.dest.x;self.units[id].z=p.dest.z end
    end
    function f:start(kind) local ok,token=self.api:Start(kind or 'protest',true);assert(ok,token);return token end
    return f
end
check('shared calendar retains noon origin, Sunday and midnight boundaries',function()
    assert(Calendar.Clock(0,28800)==1)
    local day,hour=Calendar.Clock(14400,28800);assert(day==2 and hour==0)
    assert(Calendar.Weekday(7)==7 and Calendar.Weekday(8)==1)
    assert(Calendar.AtHour(7,9,28800)==169200)
end)
check('peacetime gates starts, previews, recruitment and projectile release',function()
    local f=fixture();f.G.GlobalGameState='war';assert(not f.api:Start('protest',true))
    f.G.GlobalGameState='peace';local token=f:start();f:tick(30);assert(count(f.api.people)>0)
    f.G.GlobalGameState='war';f:tick(60);assert(not f.api:HasEvents() and count(f.api.people)==0)
    assert(not f.api:Escalate() and not f.api:ReleaseStone(1,token,900,1))
end)
check('gradual recruitment uses external anchors and refuses blocked venues',function()
    local f=fixture();f.blocked=true;assert(not f.api:Start('protest',true));f.blocked=false
    local token=f:start();assert(f.api.events[token].center.z>700)
    f:tick(30);assert(count(f.api.people)==2)
    f:tick(60);assert(count(f.api.people)<=4)
    for _,p in pairs(f.api.people) do assert(p.dest.z>565) end
    f.api:Stop('test');f.clear=false;assert(not f.api:Start('protest',true))
end)
check('asynchronous paths, incomplete routes and participant timeout',function()
    local f=fixture();f.pathPending=true;f:start();f:tick(30)
    local id=next(f.api.people);assert(not f.orders[id])
    f.pathPending=false;f.incompletePath=true;f:tick(60);assert(not f.api.people[id])
    f=fixture();f.pathPending=true;f:start();f:tick(30);id=next(f.api.people)
    f:tick(510);assert(not f.api.people[id])
end)
check('newer panic state and movement survive cancellation; transporter releases reservation',function()
    local f=fixture();f:start();f:tick(30)
    local id=next(f.api.people);local newer={state=1,behaviour='fleeing'}
    f.G.CivilianUnitInternalLogicActive[id]=newer;f.orders[id]={cmd=999}
    f.api:Stop('interrupted');assert(f.G.CivilianUnitInternalLogicActive[id]==newer and f.orders[id].cmd==999)
    f=fixture();f:start();f:tick(30);id=next(f.api.people);f.units[id].transport=100
    f:tick(60);assert(not f.api.people[id])
end)
check('weather hysteresis stops recruitment then disperses; daylight rejection',function()
    local f=fixture();f:start();f:tick(30);local before=count(f.api.people)
    f.weather=false;f:tick(60);assert(count(f.api.people)==before)
    f:tick(90);assert(not f.api.events[1].dispersing)
    f:tick(120);assert(f.api.events[1].dispersing==120)
    local sheltered=0
    f.G.CivilianLife={SeekShelter=function(_,id) assert(not f.api:OwnsUnit(id));sheltered=sheltered+1;return true end}
    f:tick(240);assert(count(f.api.people)==0 and sheltered==before)
    f.api:Stop('test');assert(not f.api:Start('wedding',true))
end)
check('objective loss, injury, war and parade immediately release reservations',function()
    for _,interrupt in ipairs({'objective','injury','parade'}) do
        local f=fixture();f:start();f:tick(30)
        if interrupt=='objective' then f.units[900].dead=true;f.api:UnitDestroyed(900)
        elseif interrupt=='injury' then f.api:UnitDamaged(next(f.api.people),1)
        else f.G.CityParade={GetStatus=function() return 'assembling' end};f:tick(60) end
        assert(not f.api:HasEvents() and count(f.api.people)==0)
    end
end)
check('protest escalation requires an arrived minority and a pending release token',function()
    local f=fixture();local token=f:start();f:tick(30);assert(not f.api.events[token].escalated)
    assert(f.api:Escalate());f.api.events[token].nextThrow=60;f:tick(60)
    assert(not f.throwRequest,"a small assembling group cannot supply a throwing minority")
    for frame=90,300,30 do f:arrive();f:tick(frame) end
    f.api.events[token].nextThrow=330;f:tick(330)
    local r=assert(f.throwRequest);assert(f.api.people[r.id].role=='chanter')
    assert(not f.api:ReleaseStone(r.id,token+1,r.target,1))
    assert(f.api:ReleaseStone(r.id,token,r.target,1));assert(not f.api:ReleaseStone(r.id,token,r.target,1))
    assert(f.throws==1)
end)
check('wedding couple, yoga instructor and two-event population reservation',function()
    local f=fixture();f:start('wedding');f:tick(30)
    for _,p in pairs(f.api.people) do assert(p.role=='couple') end
    local ok=f.api:Start('yoga',true);assert(ok);f:tick(60)
    local instructors=0;for _,p in pairs(f.api.people) do if p.role=='instructor' then instructors=instructors+1 end end
    assert(instructors==1 and count(f.api.events)==2);assert(not f.api:Start('protest',true))
end)
check('ordinary-car convoy validates roads and spaces departures; invalid routes release safely',function()
    local f=fixture();f:start('convoy');assert(count(f.api.cars)==0);f:tick(30)
    assert(count(f.api.cars)==6);assert(f.orders[102].cmd==CMD.STOP)
    f.api:UnitDamaged(101,1);assert(count(f.api.cars)==0)
    f=fixture();f.routeInvalid=true;f:start('convoy');f:tick(30);assert(not f.api:HasEvents())
end)
check('reload clears tagged poses and retains newer owners and the consumed calendar day',function()
    local f=fixture();f:start();f:tick(30);local id=next(f.api.people)
    f.G.CivilianUnitInternalLogicActive[id]={state=1,behaviour='phone'};f.orders[id]={cmd=999}
    f.api:Recover();assert(f.rules[id].civilian_gathering==0 and f.orders[id].cmd==999)
end)
check('automatic Sunday schedule waits for clear weather and cannot replay a consumed day',function()
    local f=fixture();local start=Calendar.AtHour(7,9,28800)
    f:tick(start);assert(not f.api:HasEvents())
    f:tick(start+60);assert(f.api:HasEvents() and f.civilian_gathering_day==7)
    f.api:Stop('test');f:tick(start+120);assert(not f.api:HasEvents())
end)
check('full reload re-registers surviving tagged pedestrians with ordinary traffic',function()
    local f=fixture();f:start();f:tick(30);local id=next(f.api.people)
    f.G.CivilianTable[id]=nil;f.G.CivilianUnitInternalLogicActive[id]=nil
    local resumed
    f.G.CivilianTraffic={GetRoutes=function() return {[900]={901},[901]={900}} end,
        BeginTravel=function(unit) resumed=unit;return true end}
    f.api:Recover();assert(resumed==id and f.G.CivilianTable[id].startID)
end)

check('detention, close combat and stun block recruitment and release existing participants',function()
    for _,kind in ipairs({'interrogation','combat','stun'}) do
        local f=fixture();f:start();f:tick(30);local id=next(f.api.people)
        if kind=='interrogation' then f.G.InterrogationTable={[id]={[100]=true}}
        elseif kind=='combat' then f.G.CloseCombatInvolved={[id]=200}
        else f.units[id].stunned=true end
        f.orders[id]={cmd=999};f:tick(60)
        assert(not f.api.people[id] and f.orders[id].cmd==999,kind..' retains its orders')
        f:tick(180);assert(not f.api.people[id],kind..' cannot be recruited again')
    end
end)
check('live social-engineering claims prevent ambient re-recruitment, expired claims do not',function()
    local f=fixture();f.G.SocialEngineers={[900]=true};f.G.SocialEngineeredPeople={[1]=900,[2]=123456}
    f:start();f:tick(30);assert(not f.api.people[1] and f.api.people[2])
end)
