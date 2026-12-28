-- Standalone Lua 5.1+: actual gadgets with a deterministic, resource-aware Spring mock.
local unpack = table.unpack or unpack
local D = {operative=1, civilian=2, house=3, policetruck=4, riotpolice=5,
    ground_tank_night=6, house_spinner=7, icon_cybercrime=8, icon_bribe=9,
    protagonsafehouse=10, propagandaserver=11, antagonsafehouse=12, protagonassembly=13,
    antagonassembly=14, warheadfactory=15, ground_turret_mg=16, ground_truck_assembly=17,
    ground_walker_drone=18, civilian_suicidebomber=19, smuggleroutpost=20,launcher=21,operativepropagator=22,operativeinvestigator=23,payload=24}
local function world()
    local w = {frame=0, units={}, rules={}, teamRules={}, orders={}, nextID=1000,
        money={[0]=0,[1]=2000,[2]=2000,[3]=2000}, energy={[0]=0,[1]=2000,[2]=2000,[3]=2000},
        created={}, debits={}, payments={}}
    GG={InstanceCulture='arabic', BuildingTable={}, houseHasSafeHouseTable={}}
    Game={mapSizeX=10000,mapSizeZ=10000}
    UnitDefs,UnitDefNames={},{}
    for name,id in pairs(D) do
        UnitDefNames[name]={id=id};UnitDefs[id]={id=id,name=name,metalCost=0,energyCost=0}
    end
    w.watched={}
    Script={SetWatchAllowTarget=function(id,enabled) w.watched[id]=enabled end}
    for _,def in ipairs({D.policetruck,D.riotpolice,D.house_spinner,D.ground_tank_night,D.operative}) do
        UnitDefs[def].weapons={{weaponDef=def+100}}
    end
    UnitDefs[D.policetruck].weapons[2]={weaponDef=200}
    UnitDefs[D.propagandaserver].metalCost=1000
    UnitDefs[D.propagandaserver].energyCost=1000
    CMD={STOP=0,MOVE=10,ATTACK=20,GUARD=25,FIRE_STATE=45,MOVE_STATE=50}
    WeaponDefNames={closecombat={id=5}}
    gadgetHandler={IsSyncedCode=function() return true end}
    VFS={Include=function(path)
        if path=="scripts/lib_city_calendar.lua" then return dofile(path) end
        if path:match('^luarules/gadgets/include/police_') then return dofile(path) end
    end}
    function w:position(id,x,z) self.units[id].x=x;self.units[id].z=z end
    function w:finish(id)
        local u=self.units[id];u.progress=1
        self.police:UnitFinished(id,u.def,u.team)
        self.cyber:UnitFinished(id,u.def,u.team)
    end
    function w:add(id,def,team,x,z,finished,builder)
        self.units[id]={def=def,team=team,x=x,z=z,progress=finished==false and 0.5 or 1,cloak=false}
        if def==D.house then GG.BuildingTable[id]={x=x,z=z} end
        self.police:UnitCreated(id,def,team,builder)
        self.cyber:UnitCreated(id,def,team,builder)
        if finished~=false then self:finish(id) end
        return id
    end
    function w:tick(frame)
        self.frame=frame
        self.cyber:GameFrame(frame)
        self.police:GameFrame(frame)
    end
    function w:damage(victim,attacker,weapon)
        local v,a=self.units[victim],self.units[attacker]
        self.police:UnitDamaged(victim,v.def,v.team,20,false,weapon or 6,nil,attacker,a.def,a.team)
    end
    Spring={
        GetGameRulesParam=function(key) return w.radio and w.radio[key] end,
        SetGameRulesParam=function(key,value,visibility) assert(visibility.public);w.radio=w.radio or {};w.radio[key]=value end,
        GetGaiaTeamID=function() return 0 end,GetTeamAllyTeamID=function(t) return t end,
        GetTeamInfo=function(t) return t,nil,false,false,t==2 and "Antagon" or "Protagon" end,
        GetUnitIsBuilding=function(id) return w.units[id].building end,
        GetGameFrame=function() return w.frame end,
        ValidUnitID=function(id) return w.units[id]~=nil end,
        GetUnitIsDead=function(id) return not w.units[id] or w.units[id].dead end,
        GetUnitDefID=function(id) return w.units[id] and w.units[id].def end,
        GetUnitTeam=function(id) return w.units[id] and w.units[id].team end,
        GetUnitPosition=function(id)
            local u=w.units[id];if u and not u.dead then return u.x,0,u.z end
        end,
        GetUnitHealth=function(id) if w.units[id] then return 100,100,0,0,w.units[id].progress end end,
        GetUnitIsCloaked=function(id) return w.units[id] and w.units[id].cloak end,
        GetUnitStates=function(id) return {cloak=w.units[id].cloak} end,
        SetUnitCloak=function(id,v) w.units[id].cloak=v end,
        GetUnitLosState=function(id) return {los=not w.units[id].hidden} end,
        AreTeamsAllied=function(a,b) return a==b or (a==1 and b==3) or (a==3 and b==1) end,
        GetGroundHeight=function() return 0 end,GetUnitRadius=function() return 100 end,
        TestMoveOrder=function(def,x,y,z) return not w.wall or x<w.wall end,SetUnitNeutral=function() end,
        GetAllUnits=function()
            local ids={};for id,u in pairs(w.units) do if not u.dead then ids[#ids+1]=id end end
            table.sort(ids);return ids
        end,
        GetUnitsInCylinder=function(x,z,r)
            local ids={};for id,u in pairs(w.units) do
                if not u.dead and (x-u.x)^2+(z-u.z)^2<=r*r then ids[#ids+1]=id end
            end;table.sort(ids);return ids
        end,
        GetTeamUnitsByDefs=function(team,def)
            local ids={};for id,u in pairs(w.units) do
                if not u.dead and u.team==team and u.def==def then ids[#ids+1]=id end
            end;return ids
        end,
        GetTeamResources=function(team,kind) return (kind=='metal' and w.money or w.energy)[team] end,
        AddTeamResource=function(team,kind,amount)
            local t=kind=='metal' and w.money or w.energy;t[team]=(t[team] or 0)+amount
        end,
        UseTeamResource=function(team,kind,amount)
            local t=kind=='metal' and w.money or w.energy
            assert(amount>=0 and t[team]>=amount,'debit exceeds available resources')
            t[team]=t[team]-amount;w.debits[#w.debits+1]={team,amount};return true
        end,
        GetUnitRulesParam=function(id,key) return w.rules[id] and w.rules[id][key] end,
        SetUnitRulesParam=function(id,key,value,visibility)
            assert(visibility.private and not visibility.public,'operation details must stay private')
            w.rules[id]=w.rules[id] or {};w.rules[id][key]=value
        end,
        GetTeamRulesParam=function(team,key) return w.teamRules[team] and w.teamRules[team][key] end,
        SetTeamRulesParam=function(team,key,value,visibility)
            assert(visibility.private);w.teamRules[team]=w.teamRules[team] or {};w.teamRules[team][key]=value
        end,
        GiveOrderToUnit=function(id,cmd,p) w.orders[id]={cmd=cmd,p=p} end,
        MoveCtrl={SetPosition=function(id,x,y,z) w:position(id,x,z) end},
        CreateUnit=function(name,x,y,z,heading,team)
            w.nextID=w.nextID+1;w.created[#w.created+1]=w.nextID
            return w:add(w.nextID,D[name],team,x,z)
        end,
        DestroyUnit=function(id)
            local u=w.units[id];assert(u and not u.dead,'double destruction')
            u.dead=true
            -- Police runs first to exercise cleanup independently of gadget ordering.
            w.police:UnitDestroyed(id,u.def);w.cyber:UnitDestroyed(id,u.def)
            GG.BuildingTable[id]=nil
        end,
    }
    local file=assert(io.open('scripts/lib_mosaic.lua','r'))
    local source=file:read('*a');file:close()
    -- Load the actual config without unrelated top-level faction/build-menu setup.
    assert((loadstring or load)(source:sub(1,assert(source:find('   function getAllCultures',1,true))-1)))()
    local config=getGameConfig();getGameConfig=function() return config end;w.config=config
    getPoliceTypes=function() return {[D.policetruck]=true,[D.ground_tank_night]=true,[D.house_spinner]=true} end
    getSafeHouseTypeTable=function() return {[D.protagonsafehouse]=true} end
    getOperativeTypeTable=function() return {[D.operative]=true} end
    getMobileCivilianDefIDTypeTable=function() return {[D.civilian]=true} end
    getCultureUnitModelTypes=function(_,kind) return kind=='civilian' and {[D.civilian]=true} or
        kind=='house' and {[D.house]=true} or {} end
    getScrapheapTypeTable=function() return {} end
    isOffenceIcon=function(_,def) return def==D.icon_cybercrime end
    registerEmergency=function() end
    GG.Bank={TransferToTeam=function(_,amount,team,id)
        assert(amount>0,'enemy debit must not create a location popup')
        w.money[team]=w.money[team]+amount;w.payments[#w.payments+1]={team,amount,id}
    end}
    gadget={};dofile('luarules/gadgets/game_cybercrime.lua');w.cyber=gadget;w.cyber:Initialize()
    gadget={};dofile('luarules/gadgets/game_police.lua');w.police=gadget;w.police:Initialize()
    w:add(1,D.operative,1,1000,1000)
    w:add(2,D.civilian,0,1050,1000)
    w:add(10,D.house,0,1000,1000)
    w:add(11,D.house,0,4000,4000)
    return w
end
local function node(w,id,house,builder,complete)
    local h=w.units[house or 10];return w:add(id,D.icon_cybercrime,1,h.x,h.z,complete,builder or 1)
end
local function officer(w,id,def) return w:add(id,def or D.policetruck,0,1100,1000) end
local function bribe(w,id,builder,complete)
    return w:add(id,D.icon_bribe,1,1000,1000,complete,builder)
end

-- Construction is the investment: no extraction, reports or recovery before completion.
do
    local w=world();w.money[1]=0;w.energy[1]=0;node(w,20,10,1,false)
    w:tick(1800);assert(w.money[1]==0 and #w.created==0 and not w.teamRules[1])
    w:finish(20);w:tick(2070);assert(w.money[1]==0)
    w:tick(2100);assert(w.money[1]==1025 and w.energy[1]==1000,'recovery funds one server from zero')
    assert(w.teamRules[1].cybercrime_comeback_used==1)
    w.money[1]=0;w.energy[1]=0;w:tick(2400)
    assert(w.money[1]==25 and w.energy[1]==0,'recovery cannot be farmed')
end
-- Completed servers disqualify recovery; a stranded unfinished server does not.
do
    local w=world();w.money[1]=0;w.energy[1]=0
    w:add(30,D.propagandaserver,1,1300,1000);node(w,20);w:tick(300)
    assert(w.money[1]==25 and not w.teamRules[1])
    Spring.DestroyUnit(30);w:add(31,D.propagandaserver,1,1300,1000,false)
    w:tick(600);assert(w.money[1]==1050 and w.energy[1]==1000)
end
-- Simultaneous recovery requests share one persistent team token.
do
    local w=world();w.money[1]=0;w.energy[1]=0;node(w,20);node(w,21,11);w:tick(300)
    assert(w.money[1]==1050 and w.energy[1]==1000)
    assert(w.rules[20].cybercrime_comeback==1000 and not w.rules[21].cybercrime_comeback)
    w.cyber:Shutdown();gadget={};dofile('luarules/gadgets/game_cybercrime.lua');w.cyber=gadget;w.cyber:Initialize()
    w.money[1]=0;w.energy[1]=0;w:tick(600)
    assert(w.money[1]==50 and w.energy[1]==0,'reload cannot renew recovery')
end
-- Ordinary extraction and safehouse support.
do
    local w=world();node(w,20);w:tick(300)
    assert(w.money[1]==2025 and w.money[2]==2000 and w.energy[1]==2000)
    w:add(30,D.protagonsafehouse,1,1200,1000);w:tick(600);assert(w.money[1]==2075)
    w.units[30].team=3;w:tick(900);assert(w.money[1]==2100,'only own safehouses improve the payout')
end
-- Hidden occupation overrides nearby support, drains 2x base, and never publishes the victim.
do
    local w=world();w:add(30,D.protagonsafehouse,2,1000,1000)
    GG.houseHasSafeHouseTable[10]=30;w:add(31,D.protagonsafehouse,1,1200,1000)
    node(w,20);w:tick(300)
    assert(w.money[1]==2025 and w.money[2]==1950 and w.rules[20].cybercrime_paid==25)
    for key in pairs(w.rules[20]) do assert(not key:find('enemy') and not key:find('victim')) end
    w.money[2]=10;w:tick(600);assert(w.money[1]==2050 and w.money[2]==0)
    w:tick(900);assert(w.money[1]==2075 and w.money[2]==0,'empty enemy account does not change your payout')
    w.units[30].team=3;w:tick(1200);assert(w.money[3]==2000,'allies cannot be siphoned')
end
-- Recovery aid is city-funded, never multiplied into the enemy debit.
do
    local w=world();w.money[1]=0;w.energy[1]=0;w:add(30,D.protagonsafehouse,2,1000,1000)
    GG.houseHasSafeHouseTable[10]=30;node(w,20);w:tick(300)
    assert(w.money[1]==1025 and w.money[2]==1950)
end
-- One stream per building, finite reserves, slow recovery, and bounded simultaneous debits.
do
    local w=world();node(w,20);node(w,21);assert(w.units[21].dead)
    w:tick(300);assert(w.money[1]==2025)
    local v=world();v.config.espionage.cybercrime.buildingCapacityMoney=50
    node(v,20);v:tick(300);v:tick(600);assert(v.units[20].dead)
    node(v,21);assert(v.units[21].dead,'spamming nodes does not replenish the building')
    v:tick(1350);node(v,22);assert(not v.units[22].dead)
    v:tick(1650);assert(v.money[1]==2075 and v.units[22].dead)
    local x=world();x:add(30,D.protagonsafehouse,2,1000,1000);x:add(31,D.protagonsafehouse,2,4000,4000)
    GG.houseHasSafeHouseTable[10]=30;GG.houseHasSafeHouseTable[11]=31;x.money[2]=60
    node(x,20);node(x,21,11);x:tick(300);assert(x.money[1]==2050 and x.money[2]==0)
end
-- Police wait, spawn remotely, investigate the building and terminate extraction on arrival.
do
    local w=world();node(w,20);w:tick(1785);assert(#w.created==0)
    assert(not w.radio, 'cybercrime stays off the public scanner until reporting delay')
    w:tick(1800);assert(#w.created==1)
    assert(w.radio.police_scanner_kind=='cybercrime' and w.radio.police_scanner_x==1000,
        'delayed cybercrime report identifies the building')
    local cop=w.created[1];assert(w.units[cop].x>3000 and w.orders[cop].p[1]==1000)
    w:position(cop,1100,1000);w:tick(1815)
    assert(w.units[20].dead and not GG.PoliceInPursuit[cop])
    local paid=w.money[1];w:tick(2100);assert(w.money[1]==paid)
end
-- Destruction/capture cleanup must not leave an officer permanently assigned.
do
    local w=world();node(w,20);w:tick(1800);local cop=w.created[1]
    Spring.DestroyUnit(20);assert(not GG.PoliceInPursuit[cop])
    node(w,21);w.cyber:UnitTaken(21,D.icon_cybercrime);assert(w.units[21].dead)
    node(w,22);Spring.DestroyUnit(10);assert(w.units[22].dead)
end
-- Police-only whitelist and capped, private feedback. The builder is protected by default.
do
    local w=world();for id=40,43 do officer(w,id) end;officer(w,44,D.riotpolice)
    officer(w,45,D.ground_tank_night);officer(w,46,D.house_spinner)
    bribe(w,50,1,false);w:tick(15);assert(not next(GG.PoliceBribes),'unfinished bribe has no effect')
    w:finish(50);w:tick(30)
    assert(w.rules[50].bribe_count==3 and w.rules[50].bribe_target==1)
    assert(not GG.PoliceBribes[45] and not GG.PoliceBribes[46],'military helpers cannot be bribed')
    assert(not w.police:AllowWeaponTarget(40,1) and w.police:AllowWeaponTarget(45,1))
    local allowed,priority=w.police:AllowWeaponTarget(45,1,1,1,73)
    assert(allowed and priority==73,'military target priority must remain unchanged')
    assert(w.orders[40].cmd==CMD.MOVE and w.orders[40].p[1]>1500,'protection steers officers away')
    w.police:AllowCommand(50,D.icon_bribe,1,CMD.MOVE,{2000,0,1000});w:tick(45)
    assert(w.units[50].x<1100,'the icon must travel, not teleport')
    assert(w.orders[40].p[1]==2000 and w.rules[50].bribe_target==-1)
    w:tick(1815);assert(w.units[50].dead and not next(GG.PoliceBribes))
    assert(#w.created==0,'bribery must not generate a police incident')
end
-- Bribes cover routine cybercrime by the guarded operative and block shutdown.
do
    local w=world();node(w,20);w:tick(1800);local cop=w.created[1]
    w:position(cop,1300,1000);bribe(w,50,1);w:tick(1815)
    assert(GG.PoliceBribes[cop]==50)
    w:position(cop,1050,1000);w:tick(1830);assert(not w.units[20].dead)
    Spring.DestroyUnit(50);w:tick(1845);assert(w.units[20].dead,'police resume after bribe destruction')
end
-- Witnessed violence overrides a bribe immediately; silence and active combat remain distinct.
do
    local w=world();officer(w,40);bribe(w,50,1);w:tick(15);assert(GG.PoliceBribes[40])
    w:damage(2,1,5);assert(GG.PoliceBribes[40],'silent stabbing does not create a gunfire report')
    w:damage(2,1,6);assert(not GG.PoliceBribes[40] and w.police:AllowWeaponTarget(40,1))
    w:tick(30);assert(not GG.PoliceBribes[40],'combat grace prevents immediate rebribing')
    w:tick(180);assert(not GG.PoliceBribes[40],'a witnessed shooter still in sight cannot buy off the witness')
end
-- Officers in direct pursuit refuse diversion, but searching after losing sight can be misled.
do
    local w=world();w:damage(2,1);w:tick(240);local cop=w.created[1]
    w:position(cop,1100,1000);w:tick(330);assert(w.orders[cop].cmd==CMD.ATTACK)
    bribe(w,50);w:tick(345);assert(not GG.PoliceBribes[cop])
    w:position(1,8000,8000);w:tick(480);assert(GG.PoliceBribes[cop]==50)
end
-- A nearby police shootout reveals safehouses temporarily; ordinary reports do not.
do
    local w=world();w:add(30,D.protagonsafehouse,1,1200,1000);w.units[30].cloak=true
    w:add(31,D.protagonsafehouse,1,2000,1000);w.units[31].cloak=true
    officer(w,40);w:damage(2,1);assert(w.units[30].cloak)
    w:damage(40,1);assert(not w.units[30].cloak and w.units[31].cloak)
    assert(not w.police:AllowUnitCloak(30));w:tick(900)
    assert(w.units[30].cloak and w.police:AllowUnitCloak(30))
    -- Verify real handler registration/forwarding, not only direct gadget calls.
    local f=assert(io.open('luarules/gadgets.lua','r'));local source=f:read('*a');f:close()
    local lists=assert(source:match('local callInLists = (%b{})'))
    assert(lists:find('"AllowUnitCloak"',1,true),'engine handler must register the cloak veto')
    gadgetHandler.AllowUnitCloakList={w.police}
    assert((loadstring or load)(assert(source:match('function gadgetHandler:AllowUnitCloak.-\nend'))))()
    w:damage(40,1);assert(not gadgetHandler:AllowUnitCloak(30))
    gadgetHandler.AllowWeaponTargetList={w.police}
    assert((loadstring or load)(assert(source:match('function gadgetHandler:AllowWeaponTarget%([^\n]*.-\nend'))))()
    local allowed,priority=gadgetHandler:AllowWeaponTarget(99,1,1,1,73)
    assert(allowed and priority==73,'handler preserves priorities for unaffected units')
end
-- Two parallel roads from the western edge. Drive the actual dispatch gadget
-- one issued move at a time, without giving it any omniscient route shortcuts.
local function emergencyWorld()
    local w=world()
    GG.CityRoadNetwork={roads={{points={{40,3800},{3900,3800}}},{points={{40,4200},{3900,4200}}}}}
    w:add(30,D.warheadfactory,2,4050,4000)
    w:add(31,D.payload,2,4000,4000,false)
    w:add(32,D.launcher,2,4000,4000)
    w.units[30].building=31
    return w
end
local function drive(w,id)
    for i=1,70 do
        local order=assert(w.orders[id])
        if order.cmd==CMD.FIRE_STATE and order.p[1]==2 then return w.units[id] end
        assert(order.cmd==CMD.MOVE and (not w.wall or order.p[1]<w.wall),'crossed wall')
        w:position(id,order.p[1],order.p[3])
        w:tick(w.frame+15)
    end
    error('no post reached')
end
do
    local w=emergencyWorld()
    w:add(40,D.policetruck,0,2920,3800)
    w:tick(300)
    assert(not w.radio and not next(GG.PoliceInPursuit),'private scouting leaked')
    GG.PoliceEmergency.Payload(31)
    assert(w.radio.police_scanner_kind=='warhead_sighting' and w.radio.police_scanner_x==4000)
    w:position(31,9500,9500)
    GG.PoliceEmergency.Site(30)
    assert(w.radio.police_scanner_serial==1,'one report per site')
    w:tick(525)
    assert(not GG.PoliceEmergency.IsAssigned(40))
    w:tick(540)
    assert(GG.PoliceEmergency.IsAssigned(40) and #w.created==0,'reuse an idle police car first')
    w:add(50,D.ground_turret_mg,2,3500,3800)
    assert(GG.BlockPoliceShot(40,50),'weapons held on approach')
    local car=drive(w,40)
    assert(car.x>3400 and car.x<3700,'must hold near original fix')
    assert(w.police:AllowWeaponTarget(40,50) and not GG.BlockPoliceShot(40,50))
    w.units[50].hidden=true
    assert(GG.BlockPoliceShot(40,50),'no fire through fog')
    w.units[50].hidden=false
    w.units[50].cloak=true
    assert(not w.police:AllowWeaponTarget(40,50),'no fire on a disguised unit')
    w:position(1,car.x,car.z)
    w:add(51,D.operative,2,car.x,car.z)
    assert(w.police:AllowWeaponTarget(40,51))
    for _,id in ipairs({1,2,30,31,32}) do
        assert(not w.police:AllowCommand(40,D.policetruck,0,CMD.ATTACK,{id}))
        assert(GG.BlockPoliceShot(40,id) and not w.police:AllowWeaponTarget(40,id))
    end
    if w.frame<630 then w:tick(630) end
    assert(#w.created==1)
    local second=w.created[1]
    assert(w.units[second].x<=192 and w.units[second].z==4200)
    Spring.DestroyUnit(second)
    w:add(60,D.icon_bribe,2,car.x,car.z)
    w:tick(w.frame+15)
    assert(GG.PoliceBribes[40] and GG.BlockPoliceShot(40,51))
    Spring.DestroyUnit(60)
    w:tick(w.frame+15)
    assert(not GG.PoliceEmergency.IsAssigned(40) and not GG.PoliceInPursuit[40])
    GG.PoliceEmergency.Site(30)
    w:tick(1200)
    assert(#w.created==1 and not next(GG.PoliceInPursuit),'no free replacements')
end
do
    local w=emergencyWorld()
    w.wall=3300
    GG.RevealedLocations={{endFrame=300,revealedUnits={[32]={defID=D.launcher}}}}
    w:tick(30)
    assert(w.radio.police_scanner_kind=='launcher_alert')
    w:tick(270)
    assert(#w.created==1)
    local car=drive(w,w.created[1])
    assert(car.x<3300 and car.x>3100,'hold outside the roadblock')
    assert(#w.created==2)
    Spring.DestroyUnit(32)
    w:tick(w.frame+15)
    assert(not next(GG.PoliceInPursuit),'site destroyed')
end
do
    local w=emergencyWorld()
    w:add(41,D.ground_turret_mg,2,100,4000)
    GG.PoliceEmergency.Site(32)
    w:tick(240)
    assert(#w.created==0,'both edge entries inside a fortress')
    GG.CityRoadNetwork=nil
    GG.PoliceEmergency.Site(30)
    w:tick(480)
    assert(#w.created==0,'no street, no reinforcement')
end
do
    local w=emergencyWorld()
    w.config.police.population.maxOfficers=1
    GG.PoliceEmergency.Site(32)
    w:tick(240);w:tick(330)
    assert(#w.created==1,'emergency ignored population limit')
    w:tick(5640)
    assert(not next(GG.PoliceInPursuit),'expired response')
    w.police:Shutdown()
    assert(not GG.PoliceEmergency)
end
do
    local w=emergencyWorld()
    w.config.police.population.maxOfficers=1
    GG.PoliceEmergency.Site(32)
    w:tick(240)
    local car=w.created[1]
    assert(GG.PoliceEmergency.IsAssigned(car))
    w:tick(330);w:tick(540)
    assert(not GG.PoliceEmergency.IsAssigned(car),'no special post at a distant traffic jam')
end
do
    local w=emergencyWorld()
    GG.PoliceEmergency.Site(32)
    w.police:UnitTaken(32,D.launcher)
    w:tick(240)
    assert(#w.created==0,'capture cancels pending dispatch')
    w.units[32].team=1
    GG.PoliceEmergency.Site(32)
    w:tick(480)
    assert(#w.created==0,'cannot dispatch against a Protagon site')
end
print('PASS: public cordon, approach, target rules, bribery, roadblocks, capacity, stand-down')

-- Uncloaking or reporting a building never makes it a police weapon target.
do
    local w=world()
    local officers={D.policetruck,D.riotpolice,D.house_spinner,D.ground_tank_night}
    for i,def in ipairs(officers) do
        assert(w.watched[def+100], 'police weapon left unwatched')
        officer(w,40+i,def)
    end
    assert(w.watched[200] and not w.watched[101], 'watch only police loadouts, including secondary weapons')
    for _,def in ipairs({D.house,D.protagonsafehouse,D.antagonsafehouse,D.propagandaserver,
            D.protagonassembly,D.antagonassembly,D.warheadfactory,D.ground_truck_assembly,D.smuggleroutpost}) do
        local target=100+def
        w:add(target,def,1,1100,1000)
        for i,officerDef in ipairs(officers) do
            local ok,priority=w.police:AllowWeaponTarget(40+i,target,1,100+officerDef,73)
            assert(not ok and priority==73)
            assert(not w.police:AllowCommand(40+i,officerDef,0,CMD.ATTACK,{target}))
            assert(GG.BlockPoliceShot(40+i,target))
        end
        assert(w.police:AllowWeaponTarget(1,target) and not GG.BlockPoliceShot(1,target))
    end
    for _,def in ipairs({D.ground_turret_mg,D.ground_walker_drone,D.civilian_suicidebomber}) do
        w:add(200+def,def,1,1150,1000)
        assert(w.police:AllowWeaponTarget(43,200+def) and not GG.BlockPoliceShot(43,200+def))
    end
    assert(not w.police:AllowWeaponTarget(43,2),'ordinary pedestrian was targetable')
    w:damage(2,100+D.protagonsafehouse)
    w:tick(240);w:tick(330)
    assert(GG.PoliceInPursuit[41]==100+D.protagonsafehouse,'incident was silently lost')
    assert(w.orders[41].cmd~=CMD.ATTACK and GG.BlockPoliceShot(41,100+D.protagonsafehouse))
    w:tick(1590)
    assert(not GG.PoliceInPursuit[41], 'seeing a building renewed the incident indefinitely')
    w.police:UnitTaken(44,D.ground_tank_night)
    assert(not GG.BlockPoliceShot(44,100+D.protagonsafehouse),'captured tank retained police policy')
    w.police:Shutdown();assert(not GG.BlockPoliceShot)
end
print('PASS: police target watches, civilian and production protection, pursuit, queued shots and tank transfer')
-- Unit definitions enforce the time-versus-money split and expose both operative commands.
do
    local function normalize(t)
        if type(t)~='table' then return t end
        local out={};for k,v in pairs(t) do out[type(k)=='string' and k:lower() or k]=normalize(v) end
        return out
    end
    function lowerkeys(t) return normalize(t) end
    local base={New=function(_,t) return setmetatable(t or {},{__index=base}) end}
    -- New() must preserve the fields of the prototype used for the final :New call.
    function base:New(t)
        local result={};for k,v in pairs(self) do result[k]=v end
        for k,v in pairs(t or {}) do result[k]=v end
        return result
    end
    Abstract,Human=base,base
    local defs=dofile('units/shared/abstracts/Icons.lua')
    assert(defs.icon_cybercrime.buildcostmetal==0 and defs.icon_cybercrime.buildcostenergy==0)
    assert(defs.icon_cybercrime.buildtime==30 and defs.icon_bribe.buildtime==1)
    assert(defs.icon_bribe.buildcostmetal==150 and defs.icon_bribe.canguard)
    local function contains(t,v) for _,x in ipairs(t) do if x==v then return true end end end
    assert(contains(dofile('units/antagon/OperativePropagator.lua').operativepropagator.buildoptions,'icon_bribe'))
    assert(contains(dofile('units/protagon/operativeInvestigator.lua').operativeinvestigator.buildoptions,'icon_bribe'))
end
print('PASS: construction gate, recovery, secrecy, siphoning, reserves, police interruption, cleanup, bribery, military exclusion, violence, search, exposure, definitions')
