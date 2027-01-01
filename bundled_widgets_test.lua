-- Exercise MOSAIC's actual discovery, preference and reload paths in Lua 5.1.
local function read(path)
    local f=assert(io.open(path))
    local text=f:read('*a')
    f:close()
    return text
end
local s=read('luaui/mosaicwidgets.lua')
local function section(first,after)
    local a=assert(s:find(first,1,true))
    local b=assert(s:find(after,a+1,true))
    return s:sub(a,b-1)
end
local function noop() end
local handler={orderList={},configData={},knownWidgets={},knownCount=0,WG={},
    SaveOrderList=noop,SaveConfigData=noop,InsertWidget=noop,
    ValidateWidget=noop,FinalizeWidget=function(_,w,path,base)
        w.whInfo=w:GetInfo()
        w.whInfo.filename=path
        w.whInfo.basename=base
    end}
local policy='local vfsGame=VFS.GAME;local vfsInclude=VFS.Include;local WIDGET_DIRNAME="LuaUI/widgets_mosaic/"\n'..
    section('local ORDER_VERSION', 'local ORDER_FILENAME')..
    'local ORDER_FILENAME="saved_order.lua"\n'..
    section('function widgetHandler:LoadOrderList()', 'function widgetHandler:SaveOrderList()')..
    section('function widgetHandler:LoadConfigData()','function widgetHandler:SaveConfigData()')..
    section('local dubaiWidgets =','function widgetHandler:NewWidget()')..
    section('function widgetHandler:NewWidget()', '  widget.WG = self.WG')..
    'widget.widget=widget;return widget end\nreturn dubaiWidgets'
local included=0
local archive={['luaui/widgets_mosaic/test.lua']=[[
    VFS.Include("luaui/widgets_mosaic/include/probe.lua")
    function widget:GetInfo() return {name="Test",enabled=true} end
]]}
local env=setmetatable({
    widgetHandler=handler, System={}, Game={mapName='Other'},
    Basename=function(f) return f:match('[^/]+$') end,
    Spring={GetConfigInt=function(_,default) return default end,GetModOptions=function() return {allowuserwidgets='1'} end,
        GetPlayerInfo=noop,GetMyPlayerID=noop,CreateDir=noop,Echo=noop,Log=noop},
    LOG={},loadfile=function(path)
        if path=='saved_order.lua' then return assert(loadstring('return {Test=9}')) end
        return assert(loadstring([[return {allowUserWidgets=true,
          ["Local Widgets Config"]={localWidgets=true,localWidgetsFirst=true},
          order={Test=7},data={Test={opacity=.5}}}]])) end,
    VFS={GAME='game',MAP='map',RAW='raw',
        Include=function(path,scope,mode)
            assert(mode=='game' and scope.widget==scope)
            included=included+1
        end,
        DirList=function(path,glob,mode)
            assert(mode=='game' and path=='LuaUI/widgets_mosaic/')
            return {'LuaUI/widgets_mosaic/test.lua'}
        end,
        LoadFile=function(path,mode)
            if mode=='map' then return 'error("unexpected map widget executed")' end
            assert(mode=='game')
            return archive[path]
        end,
        FileExists=function(_,mode) assert(mode=='map');return true end,
        CalculateHash=function() return 'unrecognized' end}
},{__index=_G})
local pins=setfenv(assert(loadstring(policy)),env)()
handler:LoadOrderList()
assert(handler.orderList.Test==9, 'Unversioned widget settings must survive subsequent launches')
handler:Initialize()
assert(included==1 and handler.knownWidgets.Test.fromZip)
assert(handler.orderList.Test==7 and handler.configData.Test.opacity==.5)
assert(not handler.allowUserWidgets)
handler.knownWidgets.Test.active=false
assert(handler:LoadWidget('LuaUI/widgets_mosaic/test.lua',false))
assert(included==2)
assert(not handler:LoadWidget('LuaUI/widgets_mosaic/local.lua',true))
local count=0
for path,pin in pairs(pins) do
    assert(#pin==128 and path:match('^luaui/widgets_map/gfx_dhubai_'))
    assert(not handler:LoadWidget(path))
    count=count+1
end
assert(count==3)
assert(not read('ModOptions.lua'):lower():find('allowuserwidgets'))
assert(not read('luaui/widgets_mosaic/widget_selector.lua'):lower():find('allowuserwidgets'))
print('Bundled widget discovery, reload, helper imports and saved preferences passed')

-- Exercise the same widget and nested Include scope as the live scene pass.
-- A standalone shader test supplying Platform directly misses loader regressions.
for _,case in ipairs({{true,1},{false,0},{nil,0}}) do
    local clip
    env.Platform=case[1]~=nil and {glSupportClipSpaceControl=case[1]} or nil
    env.System=nil
    env.GL={}
    env.gl=setmetatable({
        UniformInt=function(k,v) if k=='clipZeroToOne' then clip=v end end,
        GetUniformLocation=function(_,name) return name end,
        TextureInfo=function() return {xsize=1024,ysize=768} end,
        CreateShader=function() return 1 end,
    },{__index=function() return noop end})
    env.Spring.GetViewGeometry=function() return 1024,768 end
    env.Spring.GetConfigInt=function() return 1 end
    env.Game.mapSizeX,env.Game.mapSizeZ=8192,8192
    env.VFS.LoadFile=read
    env.VFS.Include=function(path,scope,mode)
        assert(mode=='game' and scope.widget==scope)
        return setfenv(assert(loadfile(path)),scope)()
    end
    setfenv(assert(loadfile('luaui/system.lua')),env)()
    setfenv(assert(loadstring(policy)),env)()
    local w=handler:NewWidget()
    local scene=assert(w.VFS.Include('luaui/widgets_mosaic/include/radiance_scene.lua')())
    scene:Draw('light','occupancy',0,128,2,1)
    assert(clip==case[2], 'wrong shader depth convention for clip control '..tostring(case[1]))
end
print('PASS: widget loader passes engine clip control to included scene shaders')
