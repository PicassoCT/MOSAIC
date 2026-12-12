-- Load native icon definitions, the post-loader and the scale gadget together.
local function exists(path)
    local f=io.open(path,"rb")
    if not f then return false end
    f:close()
    return true
end
VFS={FileExists=exists,DirList=function(dir)
    if dir=="icons" then return {"icons/truck_mg.png","icons/ground_turret_mg.png"} end
    return {}
end,Include=function(path)
    if path=="gamedata/sidedata.lua" then return {} end
    if path:find("icons.lua",1,true) or path:find("unit_icon_variants",1,true)
        or path=="gamedata/IconTypes.lua" then return dofile(path) end
end}
local profiles=dofile("gamedata/IconTypes.lua")
local roles=dofile("gamedata/minimap_icons.lua")
local count,objectives=0,{}
UnitDefs={house_arab0={icontype="residential_house"},civilian_western0={icontype="civilian"},
    civilian_arab0={icontype="civilian"},ground_truck_mg={icontype="truck_mg"}}
for name,role in pairs(roles.byUnit) do
    UnitDefs[name]={icontype="house"}
    if name:match("^objective_") then
        local file=profiles[role].bitmap
        assert(not objectives[file],name)
        objectives[file]=name;count=count+1
    end
end
assert(count==27)
local files={}
for key,profile in pairs(profiles) do
    local path=profile.bitmap
    if path then
        assert(exists(path),path)
        if path:match("^icons/minimap/") then
            local f=assert(io.open(path,"rb"))
            local bytes=f:read("*a");f:close()
            assert(not files[bytes],key)
            files[bytes]=key
            assert(bytes:sub(1,8)=="\137PNG\13\10\26\10" and bytes:byte(26)==6,path)
        end
    end
end
local frame,scale,phase,pos,los,rotation=1,1.05,-1,50,true,0
local bound,added,global,draws={},{},{},{}
Spring={GetModOptions=function() return {startmetal=1} end,
    GetConfigFloat=function(key,default) return key=="UnitIconScale" and scale or default end,
    SetConfigFloat=function(_,v) scale=v end,
    GetMyPlayerID=function() return 7 end,
    AddUnitIcon=function(name,file,size)
        assert(exists(file));added[name]={size=size,file=file}
        for id,value in pairs(bound) do if value==name then bound[id]="default" end end
        return true
    end,
    SetUnitDefIcon=function(id,icon) assert(added[icon]);bound[id]=icon end,
    GetGaiaTeamID=function() return 0 end,
    GetGameFrame=function() return frame end,
    GetTeamUnitsByDefs=function(team,def)
        assert(team==0 and def==UnitDefNames.objective_printerdock.id);return {123}
    end,
    GetUnitRulesParam=function(id,key) assert(id==123 and key=="dock_boat_piece");return phase end,
    GetUnitPosition=function() return 50,0,500 end,
    GetUnitPiecePosDir=function(id,piece) assert(id==123 and piece==12);return pos,0,500 end,
    GetSpectatingState=function() return false,false end,
    GetMyAllyTeamID=function() return 1 end,
    IsPosInLos=function() return los end,
    GetMiniMapRotation=function() return rotation end,
    GetTeamColor=function() return 1,1,1,1 end}
Game={mapSizeX=1000,mapSizeZ=1000}
gl={Color=function() end,Texture=function(path) assert(not path or exists(path)) end,
    TexRect=function(a,b,c,d) draws[#draws+1]={(a+c)/2,(b+d)/2} end}
dofile("gamedata/unitdefs_post.lua")
-- The map's Building subclass initially inherits the house rectangle.
assert(UnitDefs.decoboat.icontype=="decoboat")
assert(profiles.decoboat.bitmap=="icons/minimap/boat.png" and not profiles.decoboat.radiusadjust)
UnitDefNames={}
local id=0
for name,def in pairs(UnitDefs) do
    id=id+1
    UnitDefNames[name]={id=id,iconType=def.icontype}
    bound[id]=def.icontype
end
gadget={}
gadgetHandler={IsSyncedCode=function() return false end,RegisterGlobal=function(_,name,fn) global[name]=fn end}
dofile("luarules/gadgets/unit_customicons.lua")
gadget:Initialize()
local function check()
    local types=global.GetIconTypes()
    for name,def in pairs(UnitDefNames) do
        local icon=bound[def.id]
        assert(icon==def.iconType,name)
        if name=="house_arab0" then
            assert(icon=="residential_house" and not added[icon] and profiles[icon].bitmap=="icons/house.png")
        else
            assert(icon~="default" and types[icon]==profiles[icon].bitmap,name)
            assert(added[icon].size==profiles[icon].size*scale,name)
        end
    end
end
check()
gadget:GotChatMsg("uniticonscale 1.8",42)
gadget:GotChatMsg("unrelated",7)
assert(scale==1.05)
gadget:GotChatMsg("uniticonscale 1.8",7)
assert(scale==1.8);check()
gadget:DrawInMiniMap(200,200)
phase=12;gadget:DrawInMiniMap(200,200)
pos=250;los=false;gadget:DrawInMiniMap(200,200)
assert(#draws==0)
los=true;gadget:DrawInMiniMap(200,200)
rotation=math.pi;gadget:DrawInMiniMap(200,200)
pos=1200;gadget:DrawInMiniMap(200,200)
phase=-1;pos=250;gadget:DrawInMiniMap(200,200)
assert(#draws==2 and draws[1][1]==50 and draws[2][1]==150)
print("PASS: native minimap roles, distinct objectives, intact homes, scale reload and visible sailing boats")

-- Drive the actual dock release code with model names from the exported DAE.
local model=assert(io.open("objects3d/objective_PrinterDock.dae","rb"))
local pieces={}
for name in model:read("*a"):gmatch('<node name="([^"]+)"') do pieces[name]=name end
model:close()
local terrain, turns = 2,0
local function checkPiece(p) assert(p and pieces[p],tostring(p)) end
local function noop() end
local env=setmetatable({script={},unitID=123,include=noop,piece=function(name) return pieces[name] end,
    Spring={SetUnitRulesParam=function(id,key,value,access)
        assert(id==123 and key=="dock_boat_piece" and access.inlos);phase=value
    end},
    Move=checkPiece,WMove=checkPiece,Turn=checkPiece,Hide=checkPiece,reset=checkPiece,
    WaitForTurns=noop,resetT=noop,x_axis=1,y_axis=2,z_axis=3,
    WTurn=function(p) checkPiece(p);if p=="SensorRotator" then turns=turns+1 end end,
    isPieceAboveGround=function(unit,p) assert(unit==123);checkPiece(p);return true,10,10,100,terrain end},
    {__index=_G})
setfenv(assert(loadfile("scripts/objective_PrinterDockScript.lua")),env)()
env.TablesOfPiecesGroups={DockDoor={"DockDoor1","DockDoor2"},DeptSensor={"DeptSensor01","DeptSensor02"}}
env.LeaveAnimation()
assert(phase=="Boat")
env.boatTakingToSea()
assert(phase==-1 and turns==36)
terrain=-10;turns=0
env.LeaveAnimation()
env.boatTakingToSea()
assert(phase==-1 and turns==1)
print("PASS: departure, open sea and blocked departure clear the boat marker")
