-- Real minigame, board placement and mouse handler; engine-only boundaries mocked.
local function read(path)
    local f=assert(io.open(path));local s=f:read('*a'):gsub('\r\n','\n');f:close();return s
end
local noop=function()end
local states={OnGoing=1,WaitingForUplink=2,VictoryStateSet=4,Aborted=0}
local results={Unknown=10,DefenderWins=11,AggressorWins=12,HouseEmpty=13}
local function game(points,defenderTeam,pending)
    local units={[1]={team=2,def=1},[10]={team=0,def=5},[11]={team=defenderTeam or 1,def=6}}
    local progress,queries,created=0,0,20
    local shared={HouseRaidIconMap=pending and {} or {[10]=1},houseHasSafeHouseTable={[10]=11}}
    local defs={icon_raid={id=1},snipeicon={id=2},objectiveicon={id=3}}
    local commands={}
    local icon={getRoundProgressBar=function()return progress end,setRoundProgressBar=function(v)progress=v end,
        updateShownPoints=noop,testTwoUnits=function()return true end}
    local S={GetGaiaTeamID=function()return 0 end,GetUnitTeam=function(id)return units[id] and units[id].team end,
        GetUnitDefID=function(id)return units[id] and units[id].def end,
        GetUnitPosition=function(id)local p=units[id] and units[id].pos or {0,0,0};return table.unpack(p)end,
        GetTeamInfo=function(id)return id,nil,false,false end,SetUnitAlwaysVisible=noop,SetUnitStealth=noop,
        SetUnitCloak=noop,GetPlayerInfo=function()return 'player',true,false,2 end,
        UnitScript={GetScriptEnv=function(id)
            if id==1 then return icon end
            return {getUnitsInTriangle=function()queries=queries+1;return units[id].targets or {}end}
        end,CallAsUnit=function(_,fn,...)return fn(...)end},
        MoveCtrl={Enable=noop,SetPosition=function(id,x,y,z)units[id].pos={x,y,z}end}}
    S.CreateUnit=function(name,x,y,z,_,team)
        created=created+1;units[created]={def=defs[name].id,team=team,pos={x,y,z},createdY=y};return created
    end
    S.DestroyUnit=function(id)units[id]=nil end
    local e=setmetatable({gadget={},GG=shared,Spring=S,UnitDefs={},UnitDefNames=defs,VFS={Include=noop},unitID=1,
        gadgetHandler={IsSyncedCode=function()return true end},getRaidStates=function()return states end,
        getRaidResultStates=function()return results end,
        getGameConfig=function()return {espionage={sniping={aggressorStartPoints=points,defenderStartPoints=3}}}end,
        foreach=function(t,fn)for _,v in pairs(t)do fn(v)end end,
        randSign=function()return 1 end,doesUnitExistAlive=function(id)return units[id]~=nil end,
        distanceUnitToUnit=function()return 20 end,spawnCegAtUnit=noop,
        getPlayingFieldMaxMinWorld=function()return 100,-100,100,-100,42 end,
        Command=function(id,command,params)commands[#commands+1]={id=id,command=command,params=params}end,
        split=function(s)local t={}for part in s:gmatch('[^|]+')do t[#t+1]=part end return t end,
    },{__index=_G})
    local placement=assert(read('scripts/raidiconscript.lua'):match('(function registerPlaceUnit%([^\n]*\n.-\nend)'))
    assert(load(placement,'board placement','t',e))();icon.registerPlaceUnit=e.registerPlaceUnit
    local source=read('luarules/gadgets/game_snipe_minigame.lua')
    source=source:gsub('\nend%s*$','\nTEST={rounds=allRunningRaidRounds}\nend')
    assert(load(source,'minigame','t',e))();e.gadget:Initialize();e.gadget:UnitCreated(1,1,2)
    return e,S,shared,function(p)progress=p end,function()return queries end,units,commands
end

local e,S,GG,progress,queries,units=game(1)
local a=S.CreateUnit('snipeicon',0,0,0,0,2)
local d=S.CreateUnit('snipeicon',0,0,0,0,1)
assert(GG.SniperIcon:Register(a,2,1) and GG.SniperIcon:Register(d,1,1))
assert(GG.SniperIcon:Register(a,2,1) and e.TEST.rounds[1].Aggressor.Points==0,'duplicate registration spent twice')
units[a].targets={d};units[d].targets={a}
progress(100);e.gadget:GameFrame(30)
assert(queries()==2 and GG.raidStatus[1].state==states.OnGoing,'last-point figures never fought')
assert(e.TEST.rounds[1].Aggressor.Points==1 and e.TEST.rounds[1].Defender.Points==3,'simultaneous volley did not replenish budgets')
assert(not units[a] and not units[d],'resolved figures survived cleanup')

e,S,GG,progress,queries,units=game(3,3,true)
assert(not e.TEST.rounds[1] and GG.raidStatus[1].state==states.OnGoing,'unlinked icon guessed a defender or left ongoing state')
GG.HouseRaidIconMap[10]=1;e.gadget:GameFrame(30)
assert(e.TEST.rounds[1].Defender.team==3,'upgraded target owner ignored')
d=S.CreateUnit('snipeicon',0,0,0,0,3)
assert(GG.SniperIcon:Register(d,3,1),'real defending team could not participate')
local commands
e,S,GG,progress,queries,units,commands=game(3)
e.gadget:RecvLuaMsg('SPWN|snipeicon|0|1000000000|0|10',8)
local placed=next(e.TEST.rounds[1].Aggressor.PlacedFigures)
assert(placed and units[placed].createdY==0 and units[placed].pos[2]==42,'client altitude escaped board plane')
e.gadget:RecvLuaMsg('ROTPOS|snipeicon|10|1000000000|10',8)
assert(#commands==1 and commands[1].params[2]==0,'client altitude escaped aim validation')
progress(85);e.gadget:RecvLuaMsg('ROTPOS|snipeicon|20|0|20',8)
assert(#commands==1,'aim changed after reveal deadline but before next GameFrame')

-- Non-placement still has finite cost and ties still favour defenders.
e,S,GG,progress=game(1)
progress(100);e.gadget:GameFrame(30)
assert(GG.raidStatus[1].result==results.DefenderWins,'passing no longer exhausts budget')

local picked,messages=1,{}
local ui=setmetatable({widget={},UnitDefs={[1]={name='icon_raid'},[2]={name='snipeicon'},
        [3]={name='house_asian0'},[4]={name='house_asian1'}},
    Spring={GetUnitDefID=function(id)return id end,GetSelectedUnits=function()return {}end,
        GetUnitRulesParam=function(id,key)assert(id==1 and key=='raid_house_id');return 10 end,
        IsAboveMiniMap=function()return false end,TraceScreenRay=function(_,_,ground)
            if ground then return 'ground',{0,0,0} end;return 'unit',picked
        end,SendLuaRulesMsg=function(m)messages[#messages+1]=m end}},{__index=_G})
assert(load(read('luaui/widgets_mosaic/cmd_snipeminigame.lua'),'widget','t',ui))();ui.widget:Initialize()
ui.widget:MousePress(0,0,1);assert(messages[1]=='SPWN|snipeicon|0|0|0|10','raid icon did not resolve its host')
ui.widget:MouseRelease(0,0,1);picked=4;ui.widget:MousePress(0,0,1)
assert(messages[#messages]=='SPWN|snipeicon|0|0|0|4','standalone host not clickable')
print('PASS: last-point simultaneous volley, pass exhaustion, duplicate registration, exact/deferred defender, board height, reveal aim lock, icon/standalone clicks')
