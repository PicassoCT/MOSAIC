-- Lua 5.1. Run the real save loop, top-bar layout and mouse handler.
local function noop() end
local function read(path)
    local f=assert(io.open(path))
    local text=f:read('*a')
    f:close()
    return text
end

local function checkOrder()
    local source=read('luaui/mosaicwidgets.lua')
    local start=assert(source:find('function widgetHandler:SaveConfigData()',1,true))
    local stop=assert(source:find('\nend',start,true))
    local handler={widgets={},orderList={Disabled=0},configData={},LoadConfigData=noop}
    for i,name in ipairs({'GUI Shader','Top Bar','Options'}) do
        handler.widgets[i]={whInfo={name=name}}
    end
    local saved
    local env=setmetatable({widgetHandler=handler,table={save=function(data) saved=data end}},{__index=_G})
    setfenv(assert(loadstring(source:sub(start,stop+3))),env)()
    handler:SaveConfigData()
    assert(saved.order.Disabled==0)
    for i,w in ipairs(handler.widgets) do
        assert(saved.order[w.whInfo.name]==i,'Saving configuration lost the order of '..w.whInfo.name)
    end
end

local function checkButtons(width,height,lobby)
    local line,prints,opened,lobbyShown=nil,0,false,false
    local font=setmetatable({
        GetTextWidth=function(_,text) return #text*.55 end,
        Print=function(_,text,x,y,size)
            if text:find('Quit',1,true) or text:find('Lobby',1,true) then
                line={text=text:gsub(string.char(255)..'...',''),x=x,y=y,size=size}
                prints=prints+1
            end
        end,
    },{__index=function() return noop end})
    local function view() return width,height end
    local function config(_,default) return default end
    local function teams() return {0,1,2} end
    local function zero() return 0 end
    local function off() return false end
    local gl=setmetatable({
        GetViewSizes=view,LoadFont=function() return font end,
        CreateList=function(fn) fn();return 1 end,
    },{__index=function() return noop end})
    local spring={
        GetWind=function() return 0,0,0,5 end,
        GetViewGeometry=view,GetConfigFloat=config,GetConfigString=config,
        GetTeamList=teams,GetAllyTeamList=teams,GetMyAllyTeamID=zero,GetMyPlayerID=zero,
        GetMyTeamID=zero,GetGameFrame=zero,IsReplay=off,GetSpectatingState=off,
        GetTeamResources=function() return 500,1000,0,10,5,.9,0,0 end,
        GetTeamRulesParam=noop,GetMouseState=function() return 0,0 end,
        GetMenuName=function() return lobby and 'Chobby' or '' end,
        SendLuaMenuMsg=function(msg) if msg=='showLobby' then lobbyShown=true end end,
        SendCommands=noop,PlaySoundFile=noop,
    }
    local widget,WG={},{}
    local env=setmetatable({widget=widget,WG=WG,widgetHandler={orderList={['GUI Shader']=0}},
        Spring=spring,gl=gl,GL={},LUAUI_DIRNAME='luaui/',VFS={},
        Game={gameSpeed=30,windMin=1,windMax=20}},{__index=_G})
    env.VFS.Include=function(path) return setfenv(assert(loadfile(path)),env)() end
    setfenv(assert(loadfile('luaui/widgets_mosaic/gui_top_bar.lua')),env)()
    widget:Initialize()
    local function click(label)
        local pos=assert(line.text:find(label,1,true),'Missing button '..label)
        local x=line.x+font:GetTextWidth(line.text:sub(1,pos-1)..label:sub(1,math.ceil(#label/2)))*line.size
        assert(widget:MousePress(x,line.y,1),'Click missed '..label)
    end
    assert(line and not line.text:find('Settings',1,true))
    local options={toggle=function(value)
        if value==nil then opened=not opened else opened=value end
    end,isvisible=function() return opened end}
    WG.options=options
    widget:Update(.51)
    click('Settings')
    assert(opened and not WG.topbar.showingQuit() and not lobbyShown)
    click('Settings')
    assert(not opened)
    local count=prints
    widget:Update(.51)
    assert(prints==count,'Rebuilt an unchanged button list')
    WG.options=nil
    widget:Update(.51)
    assert(not line.text:find('Settings',1,true))
    WG.keybinds={toggle=noop,isvisible=off}
    WG.teamstats={toggle=noop,isvisible=off}
    WG.options=options
    widget:Update(.51)
    click('Settings')
    assert(opened,'Settings click was displaced by adjacent buttons')
    click(lobby and 'Lobby' or 'Quit')
    assert(lobby and lobbyShown or not lobby and WG.topbar.showingQuit(),'Missing exit action')
end
checkOrder()
checkButtons(1920,1080,false)
checkButtons(1024,768,true)
print('PASS: saved active widget order, late Settings registration, cached labels, disable/re-enable, Settings and Quit/Lobby clicks')
