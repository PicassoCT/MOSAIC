-- Real model piece names, registration, projection and shared LUPS mask.
local models = {
    deaddropicon="DeadDrop.dae", destroyedobjectiveicon="destroyedObjectiveIcon.dae",
    interrogationicon="InterrogationIcon.dae", icon_investigation="InterrogationIcon.dae",
    recruitcivilian="RecruitIcon.DAE", stealvehicleicon="stealVehicleIcon.dae",
    icon_bribe="bribeIcon.dae", icon_socialengineering="socialEngineeringIcon.dae",
    icon_blackout="BlackOutIcon.dae", icon_cybercrime="cybercrimeicon.dae",
    icon_hijacksatellite="HiJackSatteliteIcon.DAE", icon_emc="ecm.DAE",
    icon_cameradeception="ecm.DAE", icon_honeypot="honeypot.dae",
}
local maps, names, live, seen = {}, {}, {}, {}
UnitDefNames={}
local function define(name)
    local id = #names + 1
    names[id],UnitDefNames[name] = name,{id=id}
    return id
end
for name,model in pairs(models) do
    local id=define(name)
    local file=assert(io.open("objects3d/"..model))
    local src=file:read("*a")
    file:close()
    local map,idx={},65535
    for node in src:gmatch('<node%s+([^>]+)>') do
        idx=idx+1
        map[node:match('name="([^"]+)"') or node:match('id="([^"]+)"')]=idx
    end
    maps[id]=map
end
local allowed=#names
for _,name in ipairs({"icon_raid","raidiconbaseplate","snipeicon","objectiveicon","doubleagent",
    "revealdoubleagent","launcherstep","vehiclecorpse"}) do define(name) end
local total=#names
for _,name in ipairs({"advert_billboard","advert_signpost","innercitydeco_inter1","innercitydeco_inter5"}) do define(name) end
local noop=function() end
local cloak,raid,inView,strategic,los,dist=false,false,true,false,true,400
local copies,art,shade,mode,heading,translated=0
local emc=UnitDefNames.icon_emc.id
local drop=UnitDefNames.deaddropicon.id
local blk=UnitDefNames.icon_blackout.id
Engine={version="105.1.1"}
Spring={
    GetGameFrame=function()return 30 end, GetTeamList=function()return {}end,
    GetUnitPieceMap=function(id)return assert(maps[id], names[id])end,
    ValidUnitID=function(id)return names[id]~=nil end,
    IsUnitInView=function()return inView end, GetUnitIsCloaked=function()return cloak end,
    GetUnitRulesParam=function(id,key)assert(key=="raid_interior_hidden");return raid and 1 or 0 end,
    GetUnitTeam=function()return 2 end, GetTeamColor=function(t)assert(t==2);return .1,.5,.9 end,
    GetCameraPosition=function()return 0,0,0 end, GetCameraDirection=function()return 0,0,1 end,
    GetCameraFOV=function()return 45 end, IsUnitIcon=function()return strategic end,
    GetUnitDrawPosition=function()return 12,15,dist end,
    GetUnitPieceInfo=function()return {min={-1,0,1},max={1,2,3}}end,
    GetUnitPieceMatrix=function()return 0,0,1,0,0,1,0,0,-1,0,0,0,5,8,7,1 end,
    GetUnitPiecePosDir=function(id)assert(id==emc);return 1,2,dist end,
    IsSphereInView=function(x,y,z)
        assert(x==1 or (x==15 and y==24 and z==dist+7),"wrong centre for translated icon")
        return true
    end,
    WorldToScreenCoords=function()return 400,400 end,
}
function GetUnitLosState()return los end
gl=setmetatable({
    CreateShader=function()return 1 end,CreateTexture=function()return 1 end,
    RenderToTexture=function(_,fn,...)fn(...)end,
    CopyToTexture=function()copies=copies+1 end,
    UniformInt=function(_,m)mode=m end,
    Texture=function(i,t)if t~=nil then if i==1 then art=t elseif i==2 then shade=t end end end,
    Color=function(r,g,b,a)if a~=1 then assert(r==.1 and g==.5 and b==.9 and a>0 and a<=.35)end end,
    Translate=function(x,y,z)assert(x==12 and y==15 and z==dist);translated=true end,
    UnitMultMatrix=function(id)assert(id==emc);heading=true end,
    UnitPiece=function(id,p)
        assert((id==emc and heading and not translated) or (id~=emc and translated and not heading))
        heading,translated=nil,nil
        assert(mode==2 and art=="%"..id..":0" and shade=="%"..id..":1")
        seen[id]=seen[id] or {}
        seen[id][p]=true
    end,
},{__index=function()return noop end})
GL={};vsx,vsy,vpx,vpy=1280,960,0,0
dofile("lups/headers/general.lua")
local light=dofile("lups/ParticleClasses/UnitPieceLight.lua")
GG={Lups={
    HasParticleClass=function(c)return c=="UnitPieceLight"end,
    AddParticles=function(c,o)
        assert(c=="UnitPieceLight" and not live[o.unit] and o.unit<=allowed)
        live[o.unit]=assert(light.Create(o))
        return o.unit
    end,
    RemoveParticles=function(id)live[id]:Destroy();live[id]=nil end,
}}
gadget={};gadgetHandler={IsSyncedCode=function()return false end}
dofile("luarules/gadgets/lups_advertising.lua")
for i=1,total do gadget:UnitCreated(i,i)end
gadget:Update()
local function batch()
    seen={}
    light.BeginDraw()
    for _,fx in pairs(live)do if fx:Visible()then fx:Draw()end end
    light.EndDraw()
end
batch()
for i=1,allowed do assert(seen[i],names[i]) end
assert(copies==1 and not art and not shade and mode==0)
assert(seen[drop][maps[drop].Rotor2] and not seen[drop][maps[drop].center])
assert(seen[blk][maps[blk].Spinner] and not seen[blk][maps[blk].Base])
for _,state in ipairs({"hidden","cloaked","offscreen","strategic","lost","distant"}) do
    raid,cloak,inView=state=="hidden",state=="cloaked",state~="offscreen"
    strategic,los,dist=state=="strategic",state~="lost",state=="distant" and 5000 or 400
    batch()
    assert(not next(seen) and copies==1,state)
end
gadget:UnitLeftLos(drop);assert(not live[drop])
gadget:UnitEnteredLos(drop,1,1,drop);gadget:Update();assert(live[drop])
gadget:UnitDestroyed(drop);assert(not live[drop])
gadget:Shutdown();assert(not next(live))
light.Finalize()
print("PASS: standalone model icons, transforms, team masks, visibility, cleanup and board exclusions")
