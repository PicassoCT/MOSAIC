local reads,draws,vertices=0,0,{}
local t=0
local identity={1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1}
local moved={1,0,0,0,0,1,0,0,0,0,1,0,100,0,100,1}
local spring={GetCameraPosition=function()reads=reads+1;return 0,0,0 end,
 GetCameraVectors=function()return {right={1,0,0},up={0,1,0}}end,
 GetWind=function()return 10,0,0 end,GetGameSeconds=function()return t end,
 GetUnitPosition=function()return 100,0,100 end,IsUnitInView=function()return true end,
 GetUnitDefID=function()return 1 end,GetUnitTransformMatrix=function()return unpack(moved)end,
 GetUnitPieceMatrix=function()return unpack(identity)end,
 GetUnitPieceInfo=function()reads=reads+1;return {min={-10,0,-10},max={10,40,10}}end}
local function noop()end
local gl={BeginEnd=function(_,fn)draws=draws+1;fn()end,
 Vertex=function(x,y,z)vertices[#vertices+1]={x,y,z}end,TexCoord=noop,Color=noop,
 Texture=noop,Blending=noop,DepthTest=noop,DepthMask=noop}
local env={Spring=spring,gl=gl,GL={SRC_ALPHA=1,ONE=2,ONE_MINUS_SRC_ALPHA=3,QUADS=4}}
setmetatable(env,{__index=_G})
local sand=setfenv(assert(loadfile('luarules/gadgets/include/hologram_sand.lua')),env)()
local units={[1]={1,2}}
assert(sand.Draw(0,units,function()return true end)==0 and reads==0 and draws==0)
assert(sand.Draw(1,{},function()return true end)==0 and reads==0 and draws==0)
assert(sand.Draw(1,units,function()return false end)==0 and draws==0)
local n=sand.Draw(1,units,function()return true end);assert(n==32 and #vertices==128 and draws==1)
local initial=vertices[1];t=0.1;vertices={};sand.Draw(1,units,function()return true end)
assert(vertices[1][1]>initial[1],'grains must drift in world wind direction')
for _,v in ipairs(vertices)do assert(v[3]>80 and v[3]<120,'piece must be transformed into world space')end
local many={};for id=1,100 do many[id]={1,2,3,4,5,6}end
assert(sand.Draw(1,many,function()return true end)==768,'strict particle budget')
local provider,removed
local e={WG={},VFS={MAP=1,FileExists=function()return true end},widget={},
 widgetHandler={RegisterGlobal=function(_,_,fn)provider=fn end,DeregisterGlobal=noop,RemoveWidget=function()removed=true end}}
setmetatable(e,{__index=_G});setfenv(assert(loadfile('luaui/widgets_mosaic/gfx_hologram_sand_weather.lua')),e)()
e.widget:Initialize();assert(provider()==0)
e.WG.DhubaiWeather={GetState=function()return 'rain',1 end};assert(provider()==0)
e.WG.DhubaiWeather.GetState=function()return 'sandstorm',0.7 end;assert(provider()==0.7)
e.WG.DhubaiWeather.GetState=function()return 'clear',0 end;assert(provider()==0)
e.VFS.FileExists=function()return false end;e.widget:Initialize();assert(removed)
print('PASS: active map weather gate, zero-work clear weather, visible pieces, world-space wind, particle budget and no fullscreen capture')
