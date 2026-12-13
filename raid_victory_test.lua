-- Exercise the impact gadget's real include list, reveal helper, dialogue and
-- scheduler through successful world-state application and cleanup.
local function read(path)
    local f=assert(io.open(path));local s=f:read('*a'):gsub('\r\n','\n');f:close();return s
end
local impacts=read('luarules/gadgets/game_ProjectileImpacts.lua')
local first=assert(impacts:find('   raidEventStreamFunction = function(',1,true))
local last=assert(impacts:find('    function postInterrogationCleanUp(',first,true))
local source=dofile('tests/fixtures/gadget_api_caches.lua')(impacts,impacts:sub(first,last-1))
local includes=assert(impacts:match('if %(gadgetHandler:IsSyncedCode%(%)%) then(.-)    local raidExposure'))
local mosaic=read('scripts/lib_mosaic.lua')
local reveal=assert(mosaic:match('(    function GetUnitDefRealRadius%(udid%).-)    function giveParachutToUnit'))
local noop=function()end
local function scenario(kind)
    local frame,nextID=0,5000
    local units={[1001]={def=7,team=1},[11]={def=5,team=0},[20]={def=6,team=2},
        [2020]={def=8,team=1},[3003]={def=9,team=1}}
    local money,visible,restored,logs,messages={}, {},0,{},{}
    local shared={InterrogationTable={},HouseRaidIconMap={},raidStatus={},myParent={},DisguiseCivilianFor={},
        houseHasSafeHouseTable={[11]=1001},GameConfig={game={culture='western'},
            espionage={raids={range=250,revealedGraphLifetimeFrames=900},interrogation={propagandaPriceMoney=100}}}}
    shared.Bank={TransferToTeam=function(_,amount,team,id)money[#money+1]={amount,team,id}end}
    local S={GetGameFrame=function()return frame end,GetUnitTeam=function(id)return units[id] and units[id].team end,
        GetUnitDefID=function(id)return units[id] and units[id].def end,
        GetUnitPosition=function()return 100,20,300 end,GetUnitBasePosition=function()return 100,20,300 end,
        GetUnitDefDimensions=function(def)assert(def==7);return {radius=40}end,
        GetTeamList=function()return {0,1,2}end,GetTeamInfo=function()return 1,nil,false,false,'antagon'end,
        GetGaiaTeamID=function()return 0 end,SetUnitHealth=noop,SetUnitNoSelect=noop,GiveOrderToUnit=noop,
        SetUnitAlwaysVisible=function(id,value)visible[id]=value end,
        SetUnitRulesParam=function(id,key,value)assert(key=='raid_house_id' and value==11);units[id].host=value end,
        DestroyUnit=function(id)units[id]=nil;shared.EventStream:UnitDestroyed(id) end,Echo=function(message)logs[#logs+1]=message end}
    local exposed=false
    local e=setmetatable({gadget={},GG=shared,Spring=S,Game={},CMD={CLOAK=95},GameConfig=shared.GameConfig,
        UnitDefs={[7]={humanName='Assembly',hitSphereScale=2},[8]={humanName='Parent'},[9]={humanName='Child'}},
        raidStates={Aborted=0,OnGoing=1,WaitingForUplink=2,VictoryStateSet=4},
        raidResultStates={HouseEmpty=13,DefenderWins=11,AggressorWins=12},
        gadgetHandler={IsSyncedCode=function()return true end},
        raidExposure={Begin=function()exposed=true end,End=function()exposed=false end},
        doesUnitExistAlive=function(id)return units[id]~=nil end,distanceUnitToUnit=function()return 10 end,
        isEngagedInAnotherRaidAlready=function()return false end,conditionalEcho=noop,echo=noop,Command=noop,
        makeHouseVisible=function(id)assert(id==11);restored=restored+1 end,
        getChildrenOfUnit=function()return {[3003]=true}end,getParentOfUnit=function()return 2020 end,
        getCivilianSex=function()return 'male'end,getDetermenisticMapHash=function()return 1 end,
        count=function(t)local n=0 for _ in pairs(t)do n=n+1 end return n end,
        createUnitAtUnit=function(team)nextID=nextID+1;units[nextID]={team=team,def=10};return nextID end,
        SendToUnsynced=function(action,a,b,text)
            assert(action=='CivilianConversation' and units[a] and units[b] and #text>0)
            messages[#messages+1]={a,b,text}
        end,
    },{__index=_G})
    local function run(code,name)return assert(load(code,name,'t',e))()end
    e.VFS={Include=function(path)
        if path=='scripts/lib_OS.lua' or path=='scripts/lib_UnitScript.lua' then return end
        return run(path=='scripts/lib_mosaic.lua' and reveal or read(path),path)
    end}
    run(includes,'impact includes')
    assert(type(e.startRevealedUnitsChatEventStream)=='function','impact gadget did not load its reveal dependency')
    run(read('luarules/gadgets/game_eventstream.lua'),'events')
    local scheduler=e.gadget
    run(source,'raid')
    e.raidEventStreamFunction(1001,7,1,0,false,1,20,6,2,'icon_raid',11)
    frame=1;scheduler:GameFrame(frame)
    local icon=assert(shared.HouseRaidIconMap[11]);assert(units[icon].host==11)
    shared.raidStatus[icon]={state=4,result=kind=='defender' and 11 or 12,boolAnimationComplete=true}
    if kind=='failure' then e.registerRevealedUnitLocation=function()error('expected reveal failure')end end
    if kind=='capture' then units[1001].team=2 end
    if kind=='recycled' then
        S.DestroyUnit(icon)
        assert(not exposed and not shared.HouseRaidIconMap[11] and not shared.InterrogationTable[1001])
        units[icon]={team=1,def=10}
        frame=32;scheduler:GameFrame(frame)
        assert(units[icon] and restored==1 and #money==0 and not next(shared.myParent))
        return
    end
    frame=32;scheduler:GameFrame(frame)
    assert(not exposed and restored==1 and not units[icon],'raid did not restore host/exposure or delete icon')
    assert(not shared.HouseRaidIconMap[11] and not shared.InterrogationTable[1001]
        and not shared.raidStatus[icon] and not next(shared.myParent),'cleanup retained raid ownership records')
    if kind=='success' then
        assert(not units[1001] and units[11],'victory must remove occupant, not host: '..table.concat(logs,'\n'))
        assert(#money==1 and money[1][1]==100 and money[1][2]==2,'victory reward missing or repeated')
        assert(visible[2020] and visible[3003] and shared.OperativesDiscovered[2020] and shared.OperativesDiscovered[3003])
        local location=assert(shared.RevealedLocations[1]);assert(location.radius==20,'reveal radius used unit ID as definition ID')
        assert(location.revealedUnits[2020].boolIsParent and not location.revealedUnits[3003].boolIsParent)
        frame=33;scheduler:GameFrame(frame)
        assert(#messages==2,'destroyed raid origin cancelled intercepted conversations')
        for i=34,70 do frame=i;scheduler:GameFrame(frame)end
        assert(#money==1 and restored==1,'completed raid applied twice')
    else
        assert(units[1001] and #money==0,'failed/defended/captured raid applied victory effects')
        if kind=='failure' then assert(logs[#logs]:find('reason=script_error',1,true)) end
        if kind=='capture' then assert(logs[#logs]:find('reason=target_owner_changed',1,true)) end
    end
end
for _,kind in ipairs({'success','failure','defender','capture','recycled'})do scenario(kind)end
print('PASS: real reveal/dialogue imports, exact reward, network exposure, radius, retained intercepts, target destruction, defended/captured/error cleanup')
