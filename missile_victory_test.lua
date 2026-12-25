-- ./run.sh -- lua tests/missile_victory_test.lua
-- Load the production state machine; keep team and ally-team IDs deliberately different.
local source = (arg and arg[1]) or 'luarules/gadgets/game_globalStateMachine.lua'
local function noop() end
local function world()
    local w={teams={
        [0]={ally=2}, [3]={ally=0}, [7]={ally=1}, [9]={ally=0}, [15]={ally=3},
    },missiles={},wins={},queries=0,frame=0,removed=false}
    local function teamList(ally)
        local result={}
        for id,t in pairs(w.teams) do if ally==nil or t.ally==ally then result[#result+1]=id end end
        table.sort(result);return result
    end
    local config={military={launcher={readySteps=2,preLaunchLeakSteps=1}},game={
        states={normal='normal',launchLeak='launchleak',anarchy='anarchy',postLaunch='postlaunch',
            gameOver='gameover',pacification='pacification'},
        phaseTimers={interceptionFrames=30,panicSpreadFrames=30,pacificationFrames=30},
    }}
    local e={gadget={},GG={},UnitDefs={},UnitDefNames={launchedicbm={id=4},icon_honeypot={id=99}},VFS={Include=noop},
        getGameConfig=function() return config end,
        getScrapheapTypeTable=function() return {} end,
        getVictoryStillPossibleTypeSets=function() return {{[1]=true}} end,
        doesUnitExistAlive=function(id) return w.missiles[id] and w.missiles[id].alive or false end,
        echo=noop,
        gadgetHandler={IsSyncedCode=function() return true end,RemoveGadget=function() w.removed=true end},
        Spring={GetModOptions=function() return {teamdeathmode='allyzerounits'} end,
            GetGaiaTeamID=function() return 15 end,GetGameFrame=function() return w.frame end,
            GetAllyTeamList=function() return {0,1,2,3} end,GetTeamList=teamList,
            GetTeamInfo=function(id)
                w.queries=w.queries+1
                local t=w.teams[id]
                if t then return id,1,t.dead or false,false,'antagon',t.ally end
            end,
            GameOver=function(winners)
                assert(#winners==1,'missile victory must name exactly one alliance')
                local copy={};for i,id in ipairs(winners) do copy[i]=id end
                w.wins[#w.wins+1]=copy
            end,
            SetGameRulesParam=function(key,value) w.published=value end,
            GetTeamUnitsSorted=function() return {[1]={100}} end,
            KillTeam=function() error('unexpected elimination during missile test') end,
            GetUnitDefID=function(id) return id==200 and 2 or 1 end,
            GetUnitIsStunned=function(id) return w.stunned and w.stunned[id] or false end,
            DestroyUnit=function(id)
                if id==200 then assert(not w.env.GG.Launchers[3][100], 'host death saw armed payload') end
                w.missiles[id]=nil
            end,
            Echo=noop,PlaySoundFile=noop,
        },
    }
    e.GetInfo=function() return e.gadget:GetInfo() end
    setmetatable(e,{__index=_G});e._G=e
    if setfenv then setfenv(assert(loadfile(source)),e)()
    else assert(loadfile(source,'t',e))() end
    e.gadget:Initialize()
    for _,team in ipairs(teamList()) do e.gadget:UnitCreated(100+team,1,team) end
    w.env=e;w.g=e.gadget;w.queries=0
    function w:launch(team,id,frame)
        self.missiles[id]={alive=true,team=team}
        self.env.LaunchedRockets[team]=self.env.LaunchedRockets[team] or {}
        self.env.LaunchedRockets[team][id]=frame or 0
    end
    function w:step(frame) return self.env.GG.GameStateMachine.postlaunch(frame) end
    return w
end
local count=0
local function test(name,fn) fn();count=count+1;print('PASS '..name) end

test('nonmatching team/alliance IDs, including zero, award the launching alliance',function()
    for team,ally in pairs({[0]=2,[3]=0,[7]=1,[9]=0}) do
        local w=world();w:launch(team,42)
        assert(w:step(31)=='gameover')
        assert(#w.wins==1 and w.wins[1][1]==ally,'team ID was used as winner for team '..team)
        assert(w.queries==1,'winner mapping must use one team lookup')
        assert(w.env.winners==nil,'winner temporary leaked into gadget globals')
    end
end)
test('teammates sharing an alliance produce the same alliance winner',function()
    for _,team in ipairs({3,9}) do
        local w=world();w:launch(team,42);w:step(31)
        assert(w.wins[1][1]==0)
    end
end)
test('matching IDs retain their existing result',function()
    local w=world();w.teams[7].ally=7;w:launch(7,42);w:step(31)
    assert(w.wins[1][1]==7)
end)
test('interception deadline remains strictly elapsed; destroyed missiles cannot win',function()
    local w=world();w:launch(3,42,100)
    assert(w:step(129)=='postlaunch' and w:step(130)=='postlaunch')
    assert(#w.wins==0 and w.queries==0,'early missile caused winner lookup or victory')
    assert(w:step(131)=='gameover' and w.wins[1][1]==0)
    w=world();w:launch(3,42);w.missiles[42].alive=false
    assert(w:step(1000)=='pacification' and #w.wins==0 and w.queries==0)
    assert(w.env.GG.GameStateMachine.pacification(1031)=='normal')
    assert(not w.env.LaunchedRockets[3][42])
end)
test('only the final interception ends the alert, and only without a ready launcher',function()
    local w=world();w:launch(3,42);w:launch(7,43)
    w.g:UnitDestroyed(42,4,3)
    assert(w:step(10)=='postlaunch' and not w.env.LaunchedRockets[3][42])
    w.missiles[43].alive=false
    w.env.GG.Launchers={[3]={[42]={steps=1}}}
    assert(w:step(32)=='anarchy' and #w.wins==0,'recycled missile ID cannot win')
    w.env.GG.Launchers[3][42]=nil
    assert(w.env.GG.GameStateMachine.anarchy(48)=='pacification')
end)
test('absent team metadata does not produce an invalid winner or stop other missiles',function()
    local w=world();w:launch(99,42)
    assert(w:step(31)=='postlaunch' and #w.wins==0)
    w:launch(7,43);assert(w:step(32)=='gameover' and w.wins[1][1]==1)
end)
test('victory still belongs to the recorded launcher, even if the rocket changes owner',function()
    local w=world();w:launch(3,42);w.missiles[42].team=7
    w:step(31);assert(w.wins[1][1]==0)
end)
test('dead launch-team metadata retains existing surviving-missile victory semantics',function()
    local w=world();w:launch(3,42);w.teams[3].dead=true
    w:step(31);assert(w.wins[1][1]==0)
end)
test('normal GameFrame publishes gameover with the correct alliance only once',function()
    local w=world();w:launch(7,42)
    w.env.GG.GlobalGameState='postlaunch';w.env.oldState='postlaunch'
    w.frame=32;w.g:GameFrame(32)
    assert(#w.wins==1 and w.wins[1][1]==1 and w.published=='gameover')
    w.frame=48;w.g:GameFrame(48);assert(#w.wins==1)
end)
print('PASS '..count..' missile-victory scenarios')

test('launcher result is decided on time while retaliation defers only engine GameOver',function()
    local w=world();w:launch(3,42)
    local held
    w.env.GG.LaunchRetaliation={HoldGameOver=function(winners) held=winners;return true end}
    assert(w:step(31)=='gameover');assert(held[1]==0 and #w.wins==0)
end)
test('successful ignition registers reply before removing launcher; blast excludes its own missile',function()
    local w=world();local e=w.env
    w.missiles[100]={alive=true};w.missiles[200]={alive=true}
    e.GG.Launchers={[3]={[100]={steps=2,payload=1}}}
    e.createUnitAtUnit=function(team,name,launcher)
        assert(team==3 and name=='launchedicbm' and launcher==100)
        w.missiles[300]={alive=true};return 300
    end
    e.getAllNearUnit=function(id,radius) assert(id==100 and radius==200);return {100,200,300} end
    e.foreach=function(list,fn) for _,v in ipairs(list) do fn(v) end end
    local calls=0
    e.GG.LaunchRetaliation={Register=function(launcher,rocket,frame)
        assert(launcher==100 and rocket==300 and frame==32 and w.missiles[launcher].alive);calls=calls+1
    end}
    w.stunned={[100]=true}
    e.constantCheck(16)
    assert(calls==0 and e.GG.Launchers[3][100] and not w.missiles[300],'stunned armed launcher must wait')
    w.stunned[100]=false
    e.constantCheck(32)
    assert(calls==1 and w.missiles[300].alive and not w.missiles[100] and not w.missiles[200])
    assert(e.LaunchedRockets[3][300]==32 and e.GG.GlobalGameState=='postlaunch')
    e.constantCheck(48);assert(calls==1)
end)
test('failed unit creation retains launcher and does not create launch records or retaliation',function()
    local w=world();local e=w.env;w.missiles[100]={alive=true}
    e.GG.Launchers={[3]={[100]={steps=2,payload=1}}}
    e.createUnitAtUnit=function() return nil end
    e.GG.LaunchRetaliation={Register=function() error('reply on failed launch') end}
    e.constantCheck(32)
    assert(e.GG.Launchers[3][100] and w.missiles[100].alive and not e.LaunchedRockets[3])
end)

test('interception returns to normal via pacification through the live frame handler',function()
    local w=world();w:launch(3,42)
    w.env.GG.GlobalGameState='postlaunch';w.env.oldState='postlaunch'
    w.frame=16;w.g:GameFrame(16);assert(w.env.GG.GlobalGameState=='postlaunch')
    w.g:UnitDestroyed(42,4,3)
    w.frame=32;w.g:GameFrame(32);assert(w.published=='pacification')
    w.frame=64;w.g:GameFrame(64);assert(w.published=='normal' and #w.wins==0)
end)
