-- Lua 5.1. Use real city clock and production chase settings with controlled rolls.
local calendar = dofile('scripts/lib_city_calendar.lua')
local f = assert(io.open('scripts/lib_mosaic.lua'))
local settings = assert(f:read('*a'):match('carChase%s*=%s*(%b{})'))
f:close()
local cfg = assert(loadstring('return '..settings))()
assert(cfg.intervalDays==12 and cfg.chancePercent==50)
local length=28800
local function at(day,hour) return calendar.AtHour(day,hour or 0,length) end
local function harness()
    local h={rules={},rolls=0,spawns=0,orders={},officers={},speeds={},lookups=0,roll=50}
    local pos={[1]={x=1000,z=500},[2]={x=1100,z=500}}
    local player={}
    local gg={GlobalGameState='normal',PoliceBribes={},PoliceInPursuit={},
        CivilianTable={[1]={defID=1},[2]={defID=2}},DisguiseCivilianFor={}}
    gg.CivilianVehicles={
        HasPoliceSpeed=function() return h.controlled end,
        SetPoliceSpeed=function(id,record,factor)
            if factor then h.owner=record;h.speeds[id]=factor
            elseif record==h.owner then h.speeds[id]=h.base or 1 end
            return true
        end,
    }
    local rng=setmetatable({random=function(a,b)
        if a==100 then h.rolls=h.rolls+1;return h.roll end
        if b then assert(a==1 and b==22);return 9 end
        return 1
    end},{__index=math})
    local s={
        GetGaiaTeamID=function() return 0 end,
        GetUnitTeam=function(id) h.lookups=h.lookups+1;return player[id] or 0 end,
        GetUnitVelocity=function() return h.stopped and 0 or 3,0,0 end,
        GetUnitIsTransporting=function() if h.loaded then return {77} end end,
        GetUnitTransporter=function() return h.transporter end,
        GetGroundHeight=function() return h.water and -1 or 12 end,
        TestMoveOrder=function() return not h.blocked end,
        GetUnitsInCylinder=function() return h.busy and {5} or {} end,
        GetUnitRulesParam=function(id,key)
            if key=='vehicle_speed_factor' then return h.speeds[id] end
            if key=='traffic_activity' then return h.activity end
        end,
        SetGameRulesParam=function(key,value,access) assert(access.private);h.rules[key]=value end,
        GetGameRulesParam=function(key) return h.rules[key] end,
        MoveCtrl={SetGroundMoveTypeData=function(id,data) h.speeds[id]=data.maxSpeed end},
        CreateUnit=function(name,x,y,z,facing,team)
            assert(name=='policetruck' and gg.PoliceChaseSpawn and team==0 and facing==1)
            assert(x==pos[1].x-cfg.leadDistance and y==12 and z==500)
            h.spawns=h.spawns+1
            if h.fail then return end
            pos[99]={x=x,z=z}
            h.officers[99]={}
            return 99
        end,
        GiveOrderToUnit=function(id,cmd,params)
            assert(id==99 and cmd~=20,'Only non-combat police orders are allowed')
            h.orders[cmd]=params[1] or true
        end,
    }
    local env=setmetatable({Spring=s,GG=gg,Game={mapSizeX=5000,mapSizeZ=5000},
        math=rng,VFS={Include=dofile},CMD={STOP=0,FIRE_STATE=45,MOVE_STATE=50},
        UnitDefNames={truck_arab0={id=1},truck_arab7={id=2},policetruck={id=5,speed=126}}},{__index=_G})
    local module=setfenv(assert(loadfile('luarules/gadgets/include/police_car_chase.lua')),env)()
    local config={police={carChase=cfg,population={maxOfficers=1}},game={states={normal='normal'},dayLengthFrames=length}}
    function h.reload()
        h.api=module.New(config,h.officers,function(id) return pos[id] end,
            function(id,p) assert(id==99);h.moves=(h.moves or 0)+1;h.goal=p end)
    end
    h.gg,h.pos,h.player=gg,pos,player
    h.reload()
    function h.tick(frame) h.api.Update(frame) end
    function h.start() h.tick(at(12));h.tick(at(12,9)) end
    return h
end

local h=harness()
for frame=0,at(12)-15,15 do h.tick(frame) end
assert(h.lookups==0 and h.rolls==0 and h.spawns==0)
h.roll=51
h.tick(at(12));h.reload()
for frame=at(12),at(24)-15,15 do h.tick(frame) end
assert(h.rolls==1 and h.lookups==0 and h.spawns==0,'No retries on a lost roll')
h.roll=50;h.tick(at(24));h.reload();h.tick(at(24,8))
assert(h.rolls==2 and h.spawns==0)
local start=at(24,9)
h.tick(start)
assert(h.officers[99].chase and h.gg.PoliceChaseCar==99 and h.gg.PoliceInPursuit[99]==1)
assert(h.orders[45]==0 and h.orders[50]==0 and h.moves==1)
assert(h.speeds[1]>1 and h.speeds[99]>126 and not h.gg.PoliceChaseSpawn)
h.pos[1]={x=1100,z=500}
h.tick(start+15);assert(h.moves==1)
h.tick(start+30);assert(h.moves==2 and h.goal.x==1100)
h.pos[99]={x=990,z=500}
h.tick(start+60);assert(h.speeds[99]<126 and h.gg.PoliceChaseCar==99)
h.pos[1]={x=1350,z=500}
h.tick(start+90);assert(h.speeds[99]>126)
h.tick(start+cfg.durationFrames)
assert(not h.gg.PoliceChaseCar and not h.gg.PoliceInPursuit[99] and not h.officers[99].chase)
assert(h.speeds[1]==1 and h.speeds[99]==126 and h.orders[45]==2 and h.orders[50]==2)
h.reload();h.tick(at(24,21));assert(h.spawns==1 and h.rolls==2)

for _,reason in ipairs({'water','blocked','busy','loaded','stopped','transporter','activity','disguise','team','crisis','limit','parade','speed','controlled'}) do
    h=harness()
    if reason=='disguise' then h.gg.DisguiseCivilianFor[1]=7
    elseif reason=='team' then h.player[1]=1
    elseif reason=='crisis' then h.gg.GlobalGameState='anarchy'
    elseif reason=='limit' then h.officers[77]={incident={}}
    elseif reason=='parade' then h.gg.CityParade={OwnsUnit=function()return true end}
    elseif reason=='speed' then h.speeds[1]=0.5
    else h[reason]=true end
    h.start()
    assert(h.spawns==0,reason)
    h.tick(at(13));assert(h.spawns==0 and h.rolls==1)
end
h=harness();h.fail=true;h.start()
assert(not h.gg.PoliceChaseSpawn and not h.speeds[1])
h.fail=false;h.tick(at(12,9)+cfg.retryFrames)
assert(h.rolls==1 and h.spawns==2 and h.gg.PoliceChaseCar==99)
h.base=.4;h.gg.PoliceBribes[99]=3
h.tick(at(12,9)+cfg.retryFrames+30)
assert(not h.gg.PoliceChaseCar and h.speeds[1]==.4 and h.orders[0]==nil)
for _,reason in ipairs({'carLost','targetLost','reusedID','shutdown','stopped','escaped','caught','stolen','transferred'}) do
    h=harness();h.start()
    if reason=='carLost' then h.api.Removed(99,true)
    elseif reason=='targetLost' then h.api.Removed(1,true)
    elseif reason=='reusedID' then h.gg.CivilianTable[1]={defID=1}
    elseif reason=='shutdown' then h.api.Shutdown()
    elseif reason=='stolen' then h.api.Removed(1);assert(h.speeds[1]==1)
    elseif reason=='transferred' then h.api.Removed(99);assert(h.speeds[99]==126)
    elseif reason=='caught' then h.pos[99]={x=920,z=500}
    elseif reason=='escaped' then h.pos[1]={x=3000,z=500} end
    h.tick(at(12,9)+30)
    if reason=='stopped' then assert(h.gg.PoliceChaseCar==99) end
    h.tick(at(12,9)+150)
    assert(not h.gg.PoliceChaseCar and not h.gg.PoliceInPursuit[99],reason)
end
print('PASS: calendar odds, reload, traffic eligibility, pursuit, release and interruption')
