-- Simulate immediate reuse, including synchronous UnitDestroyed during dispatch.
local function read(path)
    local f=assert(io.open(path)); local src=f:read('*a'); f:close(); return src
end
local frame,alive,damage,ended,messages,errors=0,{},{},{},{},{}
local function noop() end
local function live(id) return alive[id]==true end
local fire,spawn,cleanup,stream,delayed
local function destroy(id)
    assert(live(id),'double removal of '..tostring(id))
    alive[id]=nil
    fire:UnitDestroyed(id)
    spawn:UnitDestroyed(id)
    cleanup:UnitDestroyed(id)
end
local function replace(id) destroy(id); alive[id]=true end
local G={}
local S={GetGameFrame=function()return frame end,GetUnitIsDead=function(id)return not live(id)end,
    GetUnitDefID=function()return 2 end,GetUnitTeam=function()return 1 end,GetGaiaTeamID=function()return 0 end,
    DestroyUnit=destroy,GetUnitPosition=function()return 1,2,3 end,GetGroundNormal=function()return 0,1,0 end,
    SpawnCEG=noop,SetUnitMoveGoal=noop,SetUnitNoSelect=noop,SetUnitTooltip=noop,
    Echo=function(msg)errors[#errors+1]=msg end}
local env=setmetatable({Spring=S,GG=G,gadgetHandler={IsSyncedCode=function()return true end},VFS={Include=noop},
    getGameConfig=function()return {military={fire={damagePerFrame=5}},game={culture='arab'}} end,
    getCultureUnitModelTypes=function()return {[2]=true} end,
    setCivilianUnitInternalStateMode=function(id)ended[id]=true end,
    getTeamNameIsAntagon=function()return 'a' end,generate_conversation=function()return {'x','y'} end,
    SendToUnsynced=function(_,a,b)messages[#messages+1]={a,b} end,
    syncDecoyToAgent=function(_,f,p)return f+5,p end,doesUnitExistAlive=live,
    createUnitAtUnit=function()assert(not live(72)); alive[72]=true;return 72 end,
    unpack=unpack or table.unpack},{__index=_G})
local function run(src)
    if setfenv then return setfenv(assert(loadstring(src)),env)() end
    return assert(load(src,'unit lifetime','t',env))()
end
local function gadget(name)
    env.gadget={}
    run(read('luarules/gadgets/'..name..'.lua'))
    return env.gadget
end
local function section(src,first,last)
    local a=assert(src:find(first,1,true),first)
    run(src:sub(a,assert(src:find(last,a+1,true),last)-1))
end
local mosaic=read('scripts/lib_mosaic.lua')
section(mosaic,'        local spGetUnitIsDead = Spring.GetUnitIsDead\n        local mathCeil','        function getObjectiveAboveGroundOffset')
section(mosaic,'            function ownsCivilianDisguise','            local function changeDisguisePace')
section(mosaic,'    function registerParachutePassenger','    function getSpawnedMilitaryUnitTypeTable')
section(mosaic,'            function createStreamEvent','            -- Compatibility entry point')
section(read('scripts/lib_staticstring.lua'),'function startRevealedUnitsChatEventStream','local civilianDialogue =')
S.AddUnitDamage=function(id,d)
    assert(d==5 and live(id))
    damage[id]=(damage[id] or 0)+1
    if id==11 then replace(11);replace(12);env.setUnitOnFire(12,8) end
end
stream=gadget('game_eventstream')
spawn=gadget('game_unitspawn')
fire=gadget('game_fire')
cleanup=gadget('unit_lifetime_cleanup')
delayed=gadget('game_delayedCodeExecution')
local function advance(to)
    for i=frame+1,to do
        frame=i; stream:GameFrame(i); delayed:GameFrame(i); spawn:GameFrame(i); fire:GameFrame(i)
    end
end
for id=1,71 do alive[id]=true end
env.setUnitOnFire(10,4);env.setUnitOnFire(10,8)
env.setUnitOnFire(10,2)
assert(G.OnFire[10].expires==8 and #G.BurningOrder==1)
replace(10);assert(not G.OnFire[10] and not G.BurningOrder[1].id)
env.setUnitOnFire(11,100);env.setUnitOnFire(12,100);env.setUnitOnFire(13,8)
advance(7)
assert(not damage[10] and damage[11]==1 and not damage[12] and damage[13]==1)
advance(21)
assert(damage[12]==1 and ended[12] and ended[13] and not ended[1] and not next(G.OnFire) and #G.BurningOrder==0)
local es=G.EventStream
local calls,lost=0,0
local function called()calls=calls+1 end
local function loss(p,id)assert(id==22 and p.subject==21);lost=lost+1 end
local event=es:CreateEvent(called,{subject=21},25,{21,22,22},loss)
es:CreateEvent(called,{projectileID=22},25)
replace(22);replace(21);assert(lost==1 and not es[event])
es:CreateEvent(function()replace(25)end,{},25)
es:CreateEvent(called,{},25,25)
env.createStreamEvent(23,function(p)
    assert(es:BindUnit(p.eventID,24));replace(24);return false,p
end,2,{},nil,function(_,id)assert(id==24);lost=lost+1 end)
destroy(27)
assert(not es:CreateEvent(called,{},26,{26,27}))
alive[27]=true
local cancelled=es:CreateEvent(called,{},26,26,called)
es:DeactivateEvent(cancelled);replace(26)
advance(26);assert(calls==1 and lost==2)
G.UnitsToKill:PushKillUnit(31,true,false);replace(31)
G.UnitsToKill:PushKillUnit(32);replace(32);G.UnitsToKill:PushKillUnit(32)
G.ExecuteDelayed:PushCode(called,{},33);replace(33)
G.ExecuteDelayed:PushCode(called,{})
advance(30);assert(live(31) and not live(32) and calls==2)
env.startRevealedUnitsChatEventStream(40,41);replace(40)
assert(not G.DiscoveredUnitConversationPartners[40] and not G.ConversationOrigins[41])
env.startRevealedUnitsChatEventStream(42,43,true);replace(42)
env.startRevealedUnitsChatEventStream(42,44);replace(44)
assert(not G.DiscoveredUnitConversationPartners[42] and not G.ConversationOrigins[44])
advance(31);assert(#messages==1 and messages[1][1]==43 and messages[1][2]==43)
replace(43)
env.startDisguiseSync(50,51);G.DiedPeacefully[51]=true;replace(51)
assert(live(50) and not env.ownsCivilianDisguise(50,51) and not G.DiedPeacefully[51])
env.startDisguiseSync(52,53);replace(53);assert(not live(52))
env.startDisguiseSync(54,55);replace(54);assert(not live(55) and not G.DisguiseCivilianFor[55])
env.giveParachutToUnit(60,0,20,0,true);replace(60);advance(32);assert(not live(72))
env.giveParachutToUnit(60,0,20,0,true);advance(33);assert(G.ParachuteForPassenger[60]==72)
replace(60);assert(not live(72) and not G.ParachutPassengers[72] and not G.ParachuteForPassenger[60])
env.registerParachutePassenger(61,62,0,20,0);replace(61)
assert(live(62) and not G.ParachuteForPassenger[62] and not G.ParachutPassengers[61])
G.TravelFunctionRegistry={[65]=true};G.OperativesDiscovered={[65]=true};G.teamRecords={[65]=true}
replace(65);assert(not G.TravelFunctionRegistry[65] and not G.OperativesDiscovered[65] and G.teamRecords[65])
-- Exercise the real interrogation callback with all three possible losses.
local impacts=read('luarules/gadgets/game_ProjectileImpacts.lua')
section(impacts,'    function isEngagedInAnotherRaidAlready','    function isInterrogatingAttacker')
section(impacts,'    function postInterrogationCleanUp','    UnitDamageFuncT[stunpistoldWeaponDefID]')
local restored={}
env.GameConfig={espionage={interrogation={range=100,durationFrames=300}}}
env.spGetGameFrame=S.GetGameFrame
env.humanShieldProtects=function()return false end
env.distanceUnitToUnit=function()return 1 end
env.setSpeedEnv=function(id,speed)assert(live(id) and speed==1);restored[id]=true end
env.spGetUnitTeam=S.GetUnitTeam
env.spSetUnitHealth=noop
env.updateInterrogatedStatus=noop
env.spDestroyUnit=destroy
env.RaidExternalAbort={}
G.raidStatus={}
G.InterrogationTable={}
for _,lostID in ipairs({68,69,72}) do
    restored={}
    env.interrogationEventStreamFunction(68,1,1,0,false,1,69,2,2,'icon')
    advance(frame+1)
    assert(G.raidStatus[72] and G.InterrogationTable[68][69])
    replace(lostID)
    assert(not G.raidStatus[72] and not G.InterrogationTable[68])
    assert(restored[68]==(lostID~=68 or nil) and restored[69]==(lostID~=69 or nil))
    advance(frame+31)
    assert(live(68) and live(69) and live(72)==(lostID==72))
end
advance(300);assert(#messages==1 and calls==2 and #errors==0,table.concat(errors,'\n'))
for id in pairs(es) do assert(type(id)~='number','leaked event '..id) end
alive[500]=true
for i=1,50 do env.setUnitOnFire(500) end
local expires=G.OnFire[500].expires
assert(expires>=frame+225 and expires<=frame+300 and #G.BurningOrder==1,'burn duration stacked')
advance(frame+150)
env.setUnitOnFire(500)
expires=G.OnFire[500].expires
assert(expires>=frame+225 and expires<=frame+300,'re-exposure failed to refresh the burn')
advance(expires+7)
assert(ended[500] and not next(G.OnFire) and #G.BurningOrder==0)

print('PASS: ID reuse during burn damage, event dispatch, queued destruction, conversations, disguises and parachute drops')
