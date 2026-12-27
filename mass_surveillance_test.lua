-- Real synced gadget and courtyard validator, small headless Spring fixture.
gadgetHandler={IsSyncedCode=function()return true end}
VFS={Include=function(p) if p:match('^scripts/lib_') then return end;return dofile(p) end}
UnitDefs,UnitDefNames={},{}
for i,name in ipairs({'masssurveillance','antagonsafehouse','protagonassembly','warheadfactory',
    'operativeinvestigator','operativepropagator','civilian','house_asian1','armsdealersmuggleroutpost',
    'propagandaserver','operativeasset','launcher'}) do
    local d={id=i,name=name,xsize=2};UnitDefs[i]=d;UnitDefNames[name]=d
end
Game={mapSizeX=2048,mapSizeZ=2048,squareSize=8}
function getGameConfig() return {game={culture='asian'},police={checkpoints={propagandaCostMoney=75}},
    espionage={safehouses={buildRange=80}}} end
function getAllSafeHouseUpgradeTypeTable() return {[3]=true,[4]=true,[10]=true,[12]=true} end
function getSafeHouseTypeTable() return {[2]=true} end
function getCultureUnitModelTypes() return {[7]=true} end
function getCultureUnitModelNames_Dict_DefIDName() return {[8]='house_asian1'} end
local units,credits,scans={},0,0
local function unit(id,def,team,x)
    units[id]={def=def,team=team,x=x,z=400,sensors={},rules={}}
    return units[id]
end
function isCityBuildingHabitable(id) return not units[id].building end
local function side(t) return ({'protagon','antagon','protagon','antagon'})[t] end
GG={DisguiseCivilianFor={},MaterialEconomy={Side=side},Bank={TransferToTeam=function(_,amount,team,pos)
    assert(team==2 and pos==nil);credits=credits+amount
end}}
Spring={
    GetAllUnits=function() local list={};for id in pairs(units) do list[#list+1]=id end;return list end,
    GetUnitDefID=function(id)return units[id].def end,GetUnitTeam=function(id)return units[id].team end,
    GetGaiaTeamID=function()return 0 end,GetTeamList=function()return {0,1,2,3,4} end,
    GetTeamInfo=function(t) return t,nil,t==4,false,side(t) end,
    AreTeamsAllied=function(a,b)return a==b or (a==3 and b==1) or (a==1 and b==3) end,
    GetUnitPosition=function(id)return units[id].x,0,units[id].z end,
    GetUnitIsStunned=function(id)local u=units[id];return u.stun or u.building,u.stun,u.building end,
    GetUnitIsCloaked=function(id)return units[id].cloaked end,
    GetUnitTransporter=function(id)return units[id].carrier end,
    SetUnitSensorRadius=function(id,key,value)units[id].sensors[key]=value end,
    SetUnitRulesParam=function(id,key,value,access)
        assert(access.allied and not access.public and not access.inlos)
        units[id].rules[key]=value
    end,
    GetUnitsInCylinder=function(x,z,r,team)
        scans=scans+1
        local list={}
        for i,u in pairs(units) do
            if (not team or team==u.team) and (u.x-x)^2+(u.z-z)^2<=r*r then list[#list+1]=i end
        end
        return list
    end,
}
unit(10,5,1,500);unit(11,6,2,500);unit(12,5,2,500)
unit(20,2,2,500).cloaked=true
unit(21,3,3,500);unit(22,4,2,660);unit(23,4,2,661)
unit(24,8,0,500);unit(25,3,1,500)
gadget={};dofile('luarules/gadgets/game_buildingPlacementLimitor.lua')
assert(gadget:AllowUnitCreation(1,10,1,500,0,400),'occupied courtyard rejected')
assert(not gadget:AllowUnitCreation(1,11,2,500,0,400))
assert(not gadget:AllowUnitCreation(1,12,2,500,0,400),'captured investigator bypassed faction gate')
assert(not gadget:AllowUnitCreation(1,10,1,581,0,400))
units[24].building=true;assert(not gadget:AllowUnitCreation(1,10,1,500,0,400))
units[24].building=false
gadget={};dofile('luarules/gadgets/game_mass_surveillance.lua');gadget:Initialize()
scans=0;gadget:GameFrame(6);assert(scans==0)
local paused=GG.SurveillancePaused
unit(30,1,1,500).building=true;gadget:UnitCreated(30,1,1)
assert(not paused[20] and units[30].sensors.los==0)
units[30].building=false;gadget:UnitFinished(30,1,1)
assert(units[30].sensors.los==360 and units[30].sensors.airLos<=384)
assert(paused[20] and paused[22] and not paused[23] and not paused[21] and not paused[25])
assert(not paused[11] and units[20].cloaked and next(units[30].rules)==nil)
local allow,drop=gadget:AllowUnitCreation(5,20)
assert(allow==false and drop==false,'order must be held')
assert(not gadget:AllowUnitBuildStep(20,2,100,6,.1))
assert(gadget:AllowUnitBuildStep(20,2,100,6,-.1))
assert(gadget:AllowUnitBuildStep(11,2,100,2,.1))
unit(26,2,2,501);gadget:UnitCreated(26,2,2);assert(paused[26])
unit(31,1,1,600);gadget:UnitFinished(31,1,1)
unit(32,7,0,500);gadget:GameFrame(12);assert(credits==0,'activation farmed a crowd')
-- Six overlapping cameras, one crossing.
for id=40,43 do unit(id,1,1,500);gadget:UnitFinished(id,1,1) end
unit(33,7,0,600);unit(34,7,0,500).carrier=100;unit(35,7,0,500);GG.DisguiseCivilianFor[35]=11
unit(36,7,0,500).cloaked=true
local sweeps,parked=0,{}
Spring.UnitScript={
    GetScriptEnv=function(id)
        return {surveillanceSweep=function(frame,list,n)
            if not frame then parked[id]=true end
            if frame~=18 then return end
            local seen={}
            for i=1,n do seen[list[i]]=true end
            assert(n==3 and seen[32] and seen[33] and seen[35],'track visible civilians and the disguise only')
            sweeps=sweeps+1
        end}
    end,
    CallAsUnit=function(id,fn,...) return fn(...) end,
}
local scansBefore=scans
gadget:GameFrame(18);assert(credits==37.5,'duplicate or fake civilian')
assert(sweeps==6 and scans-scansBefore==6,'one shared sample per tower')
units[33].x=950;gadget:GameFrame(24);assert(credits==37.5,'moving between overlapping views')
units[33].x=1000;gadget:GameFrame(30);units[33].x=501;gadget:GameFrame(36);assert(credits==75)
for id=40,43 do gadget:UnitDestroyed(id);units[id]=nil end
units[30].stun=true;gadget:UnitStunned(30,1,1,true)
assert(paused[20] and units[30].sensors.los==0 and parked[30])
gadget:UnitDestroyed(31);units[31]=nil
assert(not paused[20] and gadget:AllowUnitBuildStep(20,2,100,6,.1))
units[30].stun=false;gadget:UnitStunned(30,1,1,false);assert(paused[20])
units[20].team=1;gadget:UnitGiven(20,2,1);assert(not paused[20])
parked[30]=nil
units[30].team=2;gadget:UnitGiven(30,1,2);assert(not paused[26] and units[30].sensors.los==0 and parked[30])
gadget:UnitDestroyed(30);units[30]=nil
gadget:GameFrame(42);scans=0;gadget:GameFrame(48);assert(scans==0)
local zap=VFS.Include('luarules/configs/operative_zapper.lua')
assert(zap.machines[1] and not zap.machines[2] and zap.stunSeconds==3 and zap.reloadSeconds==60)
print('PASS mass surveillance: courtyard, hostile production, privacy, queued work, entry awards, overlap, EMP and capture')
