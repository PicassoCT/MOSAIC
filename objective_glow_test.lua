-- Real attachment and bloom pass with a mock GL sink. No Recoil process required.
local noop = function() end
local frame, copies, icon, los, distance = 6, 0, false, true, 250
local active, slots, effects, drawn, positions = {}, {}, {}, {}, {}
local models = {
    airport={SwitchLight089=65537,SignalLightOff1=3,SignalLightOn002=4},
    geoengineering={BlinkyLight01=1,BlinkyLight002=2,Blimp=3},
    refugeecamp={SigLightOn008=1,SigLightOff008=2},
    pumpstation={FlameB003=1,Smoke1=2,LightOn=3,nightlight=4,Explosion2=5,Igniter=6},
    industrialcomplex={Lava=1,ArcWeld02=2,Lavastream1=3,Lavastream2=4,IndustrialComplex=5},
    printerdock={Arm1Drop001=1,Slice1Sub2=2,Ship1=3,Cool1=4,WeldSpot5=5},
    spaceport={LaunchCone=1,Rocket=2,GroundGases=3,turbineHot=4},
    artificialglacier={Logo=1,ArtificialGlacier=2},
}
UnitDefNames={advert_billboard={id=11},advert_signpost={id=12},innercitydeco_inter1={id=13},innercitydeco_inter5={id=14}}
UnitDefNames.armybase={id=21}
UnitDefNames.helion={id=22}
local hidden={}
local buildings={"protagonassembly","antagonassembly","protagonsafehouse","antagonsafehouse",
    "propagandaserver","hivemind","launcher","aicore","warheadfactory","blacksite","nimrod"}
for i,name in ipairs(buildings) do UnitDefNames[name]={id=30+i} end
UnitDefNames.house_asian1={id=51}
UnitDefNames.house_asian3={id=52}
local allied,full,cloaked,team=true,false,true,1
local ids,maps={},{}
for name,map in pairs(models) do
    local id=#maps+1
    UnitDefNames["objective_"..name]={id=id}
    ids[name],maps[id],active[id],slots[id]=id,map,{},{}
end
Game={gameSpeed=30}
VFS={Include=dofile}
local texture, color
gl=setmetatable({
    CreateTexture=function()return 1 end,CreateShader=function()return 1 end,
    Texture=function(unit,tex)if unit==1 and tex~=nil then texture=tex end end,
    Color=function(...)color={...}end,
    CopyToTexture=function()copies=copies+1 end,
    RenderToTexture=function(_,fn,...)fn(...)end,
    UnitPiece=function(id,p)
        assert(not drawn[id][p])
        drawn[id][p]={texture=texture, color=color}
    end,
},{__index=function()return noop end})
GL={}
Spring={
    GetUnitAllyTeam=function()return allied and 1 or 2 end,
    GetMyAllyTeamID=function()return 1 end,
    GetSpectatingState=function()return full,full end,
    GetUnitIsCloaked=function(id)return slots[id].building and cloaked end,
    IsUnitInView=function()return true end,
    GetUnitTeam=function()return team end,
    GetTeamColor=function(t)if t==1 then return .1,.32,1 else return 1,.3,.2 end end,
    GetGameFrame=function()return frame end,GetCameraFOV=function()return 45 end,
    GetCameraPosition=function()return 0,0,0 end,GetCameraDirection=function()return 0,0,1 end,
    GetUnitPiecePosDir=function(id,p)positions[id][p]=true;return 0,0,distance end,
    GetUnitPieceInfo=function()return {min={-1,-1,-1},max={1,1,1}}end,
    GetUnitPieceMatrix=function()return 1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1 end,
    IsUnitIcon=function()return icon end, IsSphereInView=function()return true end,
    WorldToScreenCoords=function()return 400,400 end,
    GetUnitNoDraw=function(id)return hidden[id]end,
    GetUnitPieceMap=function(id)return maps[id]end,
    GetUnitRulesParam=function(id,key)return slots[id][key]end,
    GetTeamList=function()return {}end,ValidUnitID=function(id)return maps[id]~=nil end,
}
function GetUnitLosState()return los end
vsx,vsy,vpx,vpy=1024,768,0,0
dofile('lups/headers/general.lua')
local light=dofile('lups/ParticleClasses/UnitPieceLight.lua')
local n=0
GG={GetObjectiveRadiancePieces=function(id)return active[id]end,Lups={
    HasParticleClass=function(cls)return cls=='UnitPieceLight'end,
    AddParticles=function(_,opts)n=n+1;effects[n]=assert(light.Create(opts));return n end,
    RemoveParticles=function(h)effects[h]:Destroy();effects[h]=nil end,
}}
gadgetHandler={IsSyncedCode=function()return false end}
gadget={}
dofile('luarules/gadgets/lups_advertising.lua')
for id=1,#maps do gadget:UnitCreated(id,id) end
gadget:Update()
assert(n==#maps+5,'expected one effect per objective and five independent glow slots')
local function batch()
    for i=1,#maps do drawn[i]={};positions[i]={} end
    light.BeginDraw()
    for _,fx in pairs(effects)do if fx:Visible()then fx:Draw()end end
    light.EndDraw()
end
local lit,fire,burst={mode='diffuse'},{mode='cloud',preset='flameTongue',born=0},{mode='cloud',preset='gasExplosion',born=0}
local a,p,i=ids.airport,ids.pumpstation,ids.industrialcomplex
local g,r,d,s,l=ids.geoengineering,ids.refugeecamp,ids.printerdock,ids.spaceport,ids.artificialglacier
active[a]={[65537]=lit,[3]=lit};slots[a].airport_navigation=4
active[p]={fire,fire,[5]=burst,[6]={mode='cloud',preset='fire',born=0}}
slots[p]={pump_signal=3,pump_night=4}
active[i]={lit,lit,[5]=lit};slots[i]={lava_stream_a=3,lava_stream_b=4}
active[g]={[2]=lit,[3]=lit};active[r]={lit,lit}
active[d]={lit,lit,lit,lit,lit};active[s]={fire,lit,burst,lit};active[l]={lit,lit}
batch()
assert(copies==1 and drawn[a][65537] and drawn[a][4] and not positions[a][3])
assert(drawn[g][2] and not drawn[g][1] and not drawn[g][3])
assert(drawn[r][1] and not positions[r][2] and drawn[l][1] and not drawn[l][2])
assert(drawn[p][1] and not drawn[p][1].texture and drawn[p][1].color[2]==.58)
assert(drawn[p][3].texture and drawn[p][4].texture and drawn[p][5] and drawn[p][6] and not positions[p][2])
assert(drawn[i][1] and drawn[i][2] and drawn[i][3] and drawn[i][4] and not positions[i][5])
assert(drawn[d][1] and drawn[d][2] and drawn[d][5] and not positions[d][3] and not positions[d][4])
assert(drawn[s][1] and not drawn[s][2] and not drawn[s][3] and drawn[s][4])
frame=100;active[g]={lit};active[r]=nil;active[p][1]=nil;slots[a].airport_navigation=-1;slots[p].pump_signal=-1
batch()
assert(copies==2 and drawn[g][1] and not drawn[g][2] and not next(drawn[r]))
assert(not positions[p][1] and not positions[p][3] and drawn[p][4] and not positions[p][5])
assert(not drawn[a][4] and drawn[a][65537])
icon=true;batch();icon=false;los=false;batch();los=true;distance=8000;batch()
assert(copies==2)
for id=1,#maps do gadget:UnitDestroyed(id) end
assert(not next(effects))
print("PASS: eight objectives, live blink phases, heat curves, texture changes, zoom, LOS and shared depth copy")

-- Drive the actual animation workers through their transitions as coroutines.
local function worker(id)
    local shown={}
    local env=setmetatable({unitID=id,Spring={},GG={},script={},shown=shown,
        Sleep=coroutine.yield,Show=function(p)shown[p]=true end,Hide=function(p)shown[p]=nil end,
        hideT=function(t)for _,p in pairs(t) do shown[p]=nil end end,
        waitTillNight=noop,waitTillDay=coroutine.yield,isNight=function()return true end}, {__index=_G})
    env.Spring.SetUnitRulesParam=function(unit,key,v,access)
        assert(unit==id and access.inlos and (v==-1 or shown[v]))
        slots[id][key]=v
    end
    local function loadWorker(path,first,last)
        local file=assert(io.open("scripts/"..path))
        local text=file:read('*a');file:close()
        if first then
            local from=assert(text:find(first,1,true))
            text=text:sub(from,assert(text:find(last,from,true))-1)
        end
        local fn=assert(loadstring(text,path));setfenv(fn,env);fn()
    end
    loadWorker("lib_radiance_emitters.lua")
    return env,loadWorker
end
local airport,loadAir=worker(a)
loadAir("objectiveAirportscript.lua","function PlaneLights()","function departure()")
airport.TablesOfPiecesGroups={SignalLightOn={6,4},SignalLightOff={3,5}}
airport.boolCircling=true
local cycle=coroutine.wrap(airport.PlaneLights)
assert(cycle()==1000 and slots[a].airport_navigation==6)
assert(cycle()==1000 and slots[a].airport_navigation==4 and not airport.shown[6])
airport.boolCircling=false;cycle()
assert(slots[a].airport_navigation==-1 and not airport.shown[4])
local pump,loadPump=worker(p)
loadPump("lib_mosaic.lua","function nightLightsLoop(","function getPrayDurationInFrames(")
loadPump("objective_pumpstationscript.lua","function nightLight()","function script.Create()")
pump.piece=function(name)assert(name=="nightlight");return 4 end
cycle=coroutine.wrap(pump.nightLight)
cycle();assert(slots[p].pump_night==4)
cycle();assert(slots[p].pump_night==-1 and not pump.shown[4])
cycle=coroutine.wrap(pump.nightLightsLoop)
assert(cycle(3,9,3000,function(lit)pump.SetObjectiveGlowSlot("pump_signal",lit)end)==3000)
assert(slots[p].pump_signal==3 and pump.shown[3] and not pump.shown[9])
assert(cycle()==3000 and slots[p].pump_signal==-1 and not pump.shown[3] and pump.shown[9])
print("PASS: plane navigation change and stop, pump daybreak and blinking beacon")

-- Read the actual mixed padded/unpadded piece names, including the crane lights.
local function modelMap(path)
    local f=assert(io.open("objects3d/"..path))
    local xml=f:read("*a");f:close()
    local map,index={},65535
    for node in xml:gmatch("<node%s+([^>]+)>") do
        index=index+1
        map[assert(node:match('name="([^"]+)"'))]=index
    end
    return map
end
distance=250
local base,lens=#maps+1,#maps+2
local lamps,optics=modelMap("armybase.DAE"),modelMap("helion.dae")
maps[base],maps[lens],slots[base],slots[lens]=lamps,optics,{},{}
local groups,shown,moved={LightOn={},LightOff={}},{},{}
for name,piece in pairs(lamps) do
    local family,index=name:match("^(Light%a+)(%d+)$")
    if family then groups[family][tonumber(index)]=piece end
    shown[piece]=true
end
assert(#groups.LightOn==7 and #groups.LightOff==7)
local army,loadArmy=worker(base)
army.include,army.Signal,army.SetSignalMask=noop,noop,noop
army.Spring.SetUnitNanoPieces=noop
army.Spring.SetUnitRulesParam=function(unit,key,v,access)
    assert(unit==base and key=='armybase_signal_mask' and access.inlos)
    slots[unit][key]=v
end
army.piece=function(name)return assert(lamps[name])end
army.getPieceTableByNameGroups=function()return groups end
army.StartThread=noop
army.Show=function(p)shown[p]=true end
army.Hide=function(p)shown[p]=false end
army.showT=function(t,a,b)for j=a,b do army.Show(t[j]) end end
army.hideT=function(t,a,b)for j=a,b do army.Hide(t[j]) end end
army.Move=function(p,axis,x)moved[p]=x end
loadArmy("armybasescript.lua")
army.script.Create()
local stance
army.COB={INBUILDSTANCE=1}
army.SetUnitValue=function(key,v)assert(key==army.COB.INBUILDSTANCE);stance=v end
army.script.Activate()
assert(stance==1,'Recoil waits for build stance before calling StartBuilding')
army.script.StartBuilding()
army.script.StopBuilding()
assert(stance==1,'keep the open factory ready between queued builds')
army.script.Deactivate()
assert(stance==0)
local chase=coroutine.wrap(army.blinkLights)
local before=n
gadget:UnitCreated(base,21);gadget:UnitCreated(lens,22);gadget:Update()
assert(n==before+2,'expected one effect per building')
batch();assert(not next(drawn[base]) and not next(drawn[lens]))
for tick=1,16 do
    assert(chase()==600)
    slots[lens].helion_lens_lit=tick%2
    batch()
    for j,on in ipairs(groups.LightOn) do
        local off=groups.LightOff[j]
        assert(shown[on]~=shown[off] and (drawn[base][on]~=nil)==shown[on])
        assert(not positions[base][off] and not drawn[base][off])
        if shown[on] then assert(drawn[base][on].color[1]==1) end
    end
    for _,runner in ipairs({lamps.Race1,lamps.Race002}) do
        assert(moved[runner]==tick%13*275 and drawn[base][runner])
    end
    assert(not positions[base][lamps.Base] and not positions[base][lamps.Crane])
    assert(not positions[lens][optics.Emitor] and not positions[lens][optics.HelionLaser])
    local glow=drawn[lens][optics.Lens]
    assert((glow~=nil)==(tick%2==1))
    if glow then assert(glow.color[3]==1 and glow.color[2]==.8) end
end
slots[lens].helion_lens_lit=1
hidden[base],hidden[lens]=true,true
batch();assert(not next(drawn[base]) and not next(drawn[lens]))
hidden[base],hidden[lens]=false,false
gadget:UnitDestroyed(base);batch()
assert(not next(drawn[base]) and drawn[lens][optics.Lens])
gadget:UnitDestroyed(lens);assert(not next(effects))
-- Verify the shared blur pass, without drawing entire buildings or leaking enemy cloaks.
local firstHouse=#maps+1
for i,name in ipairs(buildings) do
    local id=firstHouse+i-1
    maps[id]=name=='nimrod' and {Icon1=65536,Icon2=65537} or {Icon=65536,Body=1,IconScull=2}
    slots[id]={building=true}
    gadget:UnitCreated(id,UnitDefNames[name].id)
end
gadget:Update()
local beforeCopies=copies
batch()
assert(copies==beforeCopies+1,'icons must share a single depth copy')
for id=firstHouse,#maps do
    local c=assert(drawn[id][65536]).color
    assert(c[3]==1 and c[1]==.1 and c[4]>0 and c[4]<.3)
    assert(not drawn[id][1] and not drawn[id][2])
end
assert(drawn[#maps][65537]);slots[#maps].nimrod_fired=1
team=2;batch();assert(drawn[firstHouse][65536].color[1]==1 and not next(drawn[#maps]))
allied=false;batch();assert(not next(drawn[firstHouse]),'enemy cloak leaked')
full=true;batch();assert(drawn[firstHouse][65536])
slots[firstHouse].raid_interior_hidden=1;batch();assert(not next(drawn[firstHouse]))
slots[firstHouse].raid_interior_hidden=0;cloaked=false;batch();assert(not next(drawn[firstHouse]))
cloaked=true;distance=8000;beforeCopies=copies;batch();assert(copies==beforeCopies)
distance=250
for id=firstHouse,#maps do gadget:UnitDestroyed(id) end
assert(not next(effects))
local tower=#maps+1
maps[tower]={};slots[tower]={roof_beacon_count=2}
gadget:UnitCreated(tower,51);gadget:Update()
local f=assert(io.open('scripts/house_asian_standalone_script.lua'))
local script=f:read('*a');f:close()
local jobs,shown={},{}
local env=setmetatable({unitID=tower,boolDoneShowing=true,ToShowTable={},
    pieceNr_pieceName={[1]='Project5',[2]='Arcology4'},
    TablesOfPieceGroups={Project5Light={11,12},Arcology4Light={13,14}},
    StartThread=function(fn,light,time)
        local co=coroutine.create(fn);jobs[#jobs+1]=co;assert(coroutine.resume(co,light,time))
    end,Sleep=coroutine.yield,Show=function(id)shown[id]=true end,Hide=function(id)shown[id]=false end,
    SetObjectiveGlowSlot=function(key,id)slots[tower][key]=id or -1 end,
    showT=noop,hideT=noop,updateWindowGeometryRevision=noop,SetRadiancePlaceables=noop,setArcologyLighting=noop,
},{__index=_G})
local src=assert(script:match('(local roofLights, registeredLights.-)function buildBuilding'))..
    assert(script:match('(function showHouse%(%).-)%s*function buildAnimation'))
setfenv(assert(loadstring(src)),env)()
env.pieceToShowLightBlink(1);env.pieceToShowLightBlink(2);env.pieceToShowLightBlink(1)
assert(#jobs==2)
env.showHouse();batch()
assert(drawn[tower][13] and shown[13] and shown[11] and not drawn[tower][11])
assert(coroutine.resume(jobs[1]));batch();assert(drawn[tower][12] and drawn[tower][13])
env.hideHouse();assert(coroutine.resume(jobs[2]));batch()
assert(not next(drawn[tower]) and not shown[12] and not shown[13] and not shown[14])
env.showHouse();batch();assert(drawn[tower][12] and shown[14] and not drawn[tower][14])
gadget:UnitDestroyed(tower)
print('PASS: eleven building profiles, team changes, hidden enemies, one depth copy, far cutoff and paired roof lights')
light.Finalize()
print("PASS: base chase, seven lamp groups, two runners, Helion lens, hidden units and morph cleanup")
