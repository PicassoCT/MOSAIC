-- Real orbital plotter with a recording GL backend. No live match needed.
widget,Game,VFS={}, {mapSizeX=6000,mapSizeZ=6000}, {Include=dofile}
UnitDefNames={satellitescan={id=1},satelliteanti={id=2},satellitegodrod={id=3},satelliteshrapnell={id=4}}
local team,blue,visible,cam=1,0.8,true,10000
local state={1,2,1,1,0,1}
Spring={
    GetAllUnits=function() return {1,2,3,4,5,6} end,
    GetUnitDefID=function(id) return id<=4 and id or 1 end,
    GetUnitTeam=function() return team end,
    GetTeamColor=function() return .1,.3,blue end,
    GetUnitPosition=function() return 800,1500,800 end,
    GetUnitRulesParam=function(id,key) if key=="orbital_state" then return state[id] end end,
    GetGroundHeight=function() return 0 end,
    GetMyTeamID=function() return -1 end,
    GetCameraPosition=function() return 800,cam,800 end,
    GetCameraDirection=function() return 0,-1,0 end,
    GetCameraFOV=function() return 45,60 end,
    IsSphereInView=function() return visible end,
    GetGameSeconds=function() return 0 end,
    GetGameFrame=function() return 1 end,
}
local function noop() end
local built,drawn,deleted,vertices,stack=0,0,0,0,0
local scales,live={},{}
GL={TRIANGLES=4,SRC_ALPHA=770,ONE=1,ONE_MINUS_SRC_ALPHA=771}
gl={GetViewSizes=function() return 1920,1080 end,LineWidth=noop,Blending=noop,
    Color=noop,DepthTest=noop,Translate=noop,Billboard=noop,Rotate=noop,
    PushMatrix=function() stack=stack+1 end,PopMatrix=function() stack=stack-1 end,
    Scale=function(x,y,z) assert(x==y and y==z);scales[#scales+1]=x end,
    BeginEnd=function(_,fn,...) fn(...) end,
    Vertex=function(x,y,z) assert(x==x and y==y and z==z);vertices=vertices+1 end,
    CreateList=function(fn,...)
        local before=vertices
        fn(...)
        local n=vertices-before
        assert(n>0 and n%3==0 and n<900)
        built=built+1;live[built]=true;return built
    end,
    CallList=function(id) assert(live[id] and stack==1);drawn=drawn+1 end,
    DeleteList=function(id) assert(live[id]);live[id]=nil;deleted=deleted+1 end,
}
dofile("luaui/widgets_mosaic/gfx_orbital_bands.lua")
widget:Initialize()
local function render()
    local before = drawn
    widget:DrawWorldPreUnit()
    assert(drawn==before, "roofs would cover the contacts")
    widget:DrawWorld()
end
render()
assert(built==3 and drawn==4 and stack==0,'waiting and debris excluded, shared scanner list')
local function pixels(n)
    return scales[n]*96*1080/(2*(cam-8)*math.tan(math.rad(45)*.5))
end
assert(math.abs(pixels(1)-36)<.001)
cam=500
render()
assert(built==3 and drawn==8 and math.abs(pixels(5)-64)<.001)
visible=false
render()
assert(drawn==8)
visible=true;blue=.95
render()
assert(built==6 and deleted==3)
team=2
render()
assert(built==9)
widget:UnitDestroyed(3)
render()
assert(drawn==19)
cam=-100
render()
assert(drawn==19,"contacts behind camera")
widget:Shutdown()
assert(deleted==built and not next(live) and stack==0)
print("PASS: three reliefs, shared lists, culling, zoom, transfers, recolouring and cleanup")
