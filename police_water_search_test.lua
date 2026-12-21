local units,officers,orders,controlled={},{},{},{}
local created,nextID=0,100
GG={PoliceInPursuit={}}
CMD={MOVE=10,STOP=0,FIRE_STATE=45,MOVE_STATE=50}
UnitDefNames={house_spinner={id=7}}
local function position(id)return units[id] and units[id].pos end
Spring={
 GetGaiaTeamID=function()return 0 end,
 GetUnitDefID=function(id)return units[id] and units[id].def end,
 GetUnitTeam=function(id)return units[id] and units[id].team end,
 GetUnitStates=function()return {firestate=2}end,
 GetUnitRulesParam=function(id,key)return units[id].rules[key]end,
 SetUnitRulesParam=function(id,key,value)units[id].rules[key]=value end,
 GiveOrderToUnit=function(id,cmd,p)orders[id]={cmd=cmd,p=p}end,
 CreateUnit=function(name,x,y,z,_,team)
  assert(name=='house_spinner' and GG.PoliceWaterSearchSpawn)
  nextID=nextID+1;created=created+1
  units[nextID]={def=7,team=team,pos={x=x,y=y,z=z},rules={police_spinner_until=3600}}
  officers[nextID]={expires=math.huge};return nextID
 end,
 MoveCtrl={Enable=function(id)controlled[id]=true end,Disable=function(id)controlled[id]=nil end,
  SetVelocity=function()end,SetPosition=function(id,x,y,z)units[id].pos={x=x,y=y,z=z}end},
}
local cfg={unitName='house_spinner',maxSearches=2,hoverFrames=1800,approachFrames=2700,
 retryFrames=90,reportLifetimeFrames=1800,height=542,arrivalRadius=64,mergeRadius=240,
 interruptRadius=1200,interruptKinds={violence=true,bomber=true,hostage_death=true}}
local config={police={waterSearch=cfg,population={maxOfficers=8},dispatch={reportDelayFrames=240}}}
local api=dofile('luarules/gadgets/include/police_water_search.lua').New(config,officers,position,
 function()return 3000,0,3000 end)
local p={x=100,y=0,z=200}
assert(api.Report(p,0));p.x=9999
assert(not api.Report({x=100,y=0,z=200},1),'duplicate report spawned extra aircraft')
api.Update(239);assert(created==0)
api.Update(240);assert(created==1 and orders[101].p[1]==100,'report position not frozen')
units[101].pos={x=100,y=542,z=200};api.Update(255)
assert(controlled[101] and units[101].rules.police_water_searchlight==1)
assert(not api.ReleaseForIncident({x=5000,z=5000},'violence'),'distant incident stole search')
assert(not api.ReleaseForIncident({x=100,z=200},'cybercrime'),'nonviolent report stole search')
assert(api.ReleaseForIncident({x=120,z=210},'violence')==101)
assert(not controlled[101] and not officers[101].waterSearch and units[101].rules.police_water_searchlight==0)
assert(units[101].rules.police_spinner_until==3600,'interruption reset normal lifespan')
assert(api.Report({x=500,y=0,z=500},300));api.Update(540)
assert(created==1 and officers[101].waterSearch,'idle existing spinner was not reused')
units[101].pos={x=500,y=542,z=500};api.Update(555);api.Update(2355)
assert(not controlled[101] and not officers[101].waterSearch and units[101], 'search expiry destroyed/restrained spinner')
assert(api.Report({x=1000,y=0,z=500},2400));api.Update(2640)
units[101].pos={x=1000,y=542,z=500};api.Update(2655)
api.Retire(101)
assert(officers[101].returningToPad and not controlled[101] and not officers[101].waterSearch)
assert(api.Report({x=1800,y=0,z=500},2700));api.Update(2940)
assert(created==2,'retiring spinner was reused')
api.Landed(101);assert(not officers[101],'normal landing retained police casualty registration')
units[102].pos={x=1800,y=542,z=500};api.Update(2955)
units[102].team=1;api.Removed(102)
assert(not controlled[102] and units[102].rules.police_water_searchlight==0,'capture left a search lock')
api.Shutdown()
print('PASS: delayed spinner response, fixed location, hover, reuse, nearby violence priority, unchanged lifespan, retirement, capture and cleanup')
