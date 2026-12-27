-- Load the real menu and rain widget with an isolated user configuration.
local settings = {MosaicStartupDefaults=1}
local function config(key,default)
    if settings[key]~=nil then return settings[key] end
    return default or 0
end
local function noop() end
local function geometry() return 1920,1080,0,0 end
local function empty() return {} end
local shaders,deleted,reject={},{},nil
local directory='luaui/widgets_mosaic/'
widget,WG,GL,Platform={},{},{},{}
Game={gameVersion='1',gameName='MOSAIC',mapName='mosaic_lastdayofdubai_v3',mapSizeX=8192,mapSizeZ=8192}
LUAUI_DIRNAME='luaui/'
Engine={version='105.1.1'}
Spring=setmetatable({
    GetConfigInt=config,GetConfigFloat=config,GetConfigString=config,
    SetConfigInt=function(k,v) settings[k]=v end,
    GetScreenGeometry=geometry,GetViewGeometry=geometry,GetWindowGeometry=geometry,
    GetPlayerInfo=function() return 'tester' end,
    GetTeamList=empty,GetModOptions=empty,
    GetTimer=function() return 0 end,GetGameFrame=function() return 1 end,
    GetCameraPosition=function() return 0,100,0 end,
    GetCameraDirection=function() return 0,-1,0 end,
},{__index=function() return noop end})
gl=setmetatable({
    GetMapRendering=geometry,GetAtmosphere=geometry,
    GetSun=function() return .1,.2,.3 end,
    CreateShader=function(src)
        local level=tonumber(src.fragment:match('#define RAIN_QUALITY (%d)'))
        assert(level and not src.fragment:find('// RAIN_SPLASHBACK',1,true))
        assert((src.fragment:find('vec4 drawAirborneSpray',1,true)~=nil)==(level>=3))
        if level==reject then return nil end
        shaders[#shaders+1]=level
        return #shaders
    end,
    DeleteShader=function(id) assert(not deleted[id]); deleted[id]=true end,
    GetUniformLocation=function() return 1 end,
},{__index=function() return noop end})
VFS={Include=dofile,DirList=empty,FileExists=function() return false end,LoadFile=function(path)
    local f=io.open(path,'rb')
    if not f then return end
    local text=f:read('*a'); f:close();return text
end}
widgetHandler=setmetatable({orderList={},knownWidgets={},configData={},
    RemoveWidget=function() error('rain widget unexpectedly removed') end
},{__index=function() return noop end})
local quality=dofile(directory..'include/rain_quality.lua')
assert(quality.read()==2)
settings.MosaicRainQuality=99
assert(quality.read()==2)
settings.MosaicRainQuality=nil
local rain=widget
dofile(directory..'gfx_rain.lua')
rain:Initialize()
assert(shaders[1]==2 and #shaders==1)
local switch=WG.SetMosaicRainQuality
assert(switch(2)==2 and #shaders==1)
assert(switch(3)==3 and deleted[1] and config('MosaicRainQuality')==3)
reject=5
assert(switch(5)==3 and not deleted[2] and config('MosaicRainQuality')==3)
reject=nil
assert(switch(2)==2)
print('PASS: Low default, shader swap, failed compilation rollback and settings persistence')
for _,name in ipairs({'SSAO','GUI Shader','Light Effects'}) do
    widgetHandler.knownWidgets[name]={active=true}
    widgetHandler.orderList[name]=1
end
widget={}
local weatherLevel
WG.DhubaiWeather={SetQuality=function(level) weatherLevel=level end}
dofile(directory..'gui_options.lua')
init()
for level,name in ipairs({'lowest','low','medium','high','ultra'}) do
    loadPreset(name)
    assert(config('MosaicRainQuality')==level and shaders[#shaders]==level,name)
    assert(settings.MosaicRadianceQuality==level,name)
    assert(settings.MosaicWeatherQuality==level and weatherLevel==level,name)
end
-- Exercise a mixed custom selection and a rejected live lighting change.
WG.SetMosaicRadianceQuality=function(level)
    if level~=5 then settings.MosaicRadianceQuality=level end
    return settings.MosaicRadianceQuality
end
loadPreset('medium')
loadPreset('ultra')
assert(settings.MosaicRadianceQuality==3 and quality.read()==5)
savePreset('testRain')
loadPreset('low')
loadPreset('testRain')
assert(weatherLevel==5 and settings.MosaicWeatherQuality==5)
assert(quality.read()==5 and shaders[#shaders]==5 and settings.MosaicRadianceQuality==3)
loadPreset('low')
assert(quality.read()==2)
rain:Shutdown()
assert(not WG.SetMosaicRainQuality and deleted[#shaders])
-- A saved quality that cannot compile on a different GPU must fall back
-- without disabling the effect or repeatedly storing the invalid choice.
settings.MosaicRainQuality=5
reject=5
widget={}
dofile(directory..'gfx_rain.lua')
widget:Initialize()
assert(quality.read()==2 and shaders[#shaders]==2)
widget:Shutdown()
print('PASS: application of all five graphics presets, saved custom preset and cleanup')
