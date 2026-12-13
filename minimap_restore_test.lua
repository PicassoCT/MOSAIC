-- Exercise the widget with the native minimap geometry and command contract.
local viewWidth,viewHeight = 1920,1032
local x,y,width,height = 444,0,1032,1032
local minimized,maximized,hidden,options = false,false,false,false
local draws,commands = {},0
widget = {}
WG = {options={isvisible=function() return options end}}
Spring = {
    GetMiniMapGeometry=function() return x,y,width,height,minimized,maximized end,
    GetViewGeometry=function() return viewWidth,viewHeight end,
    GetMouseState=function() return 0,0 end,
    IsGUIHidden=function() return hidden end,
    SendCommands=function(command)
        assert(command=="minimap maximize 0" and maximized)
        commands=commands+1
        maximized=false
    end,
}
gl = {
    Color=function() end,
    Rect=function(l,b,r,t)
        assert(l>=0 and b>=0 and r<=viewWidth and t<=viewHeight)
        draws[#draws+1]={l,b,r,t}
    end,
}
dofile("luaui/widgets_mosaic/gui_minimap_restore.lua")
assert(widget:GetInfo().enabled)
local function invisible()
    draws={}
    widget:DrawScreen()
    assert(#draws==0 and not widget:IsAbove(1490,960))
end
local function button()
    draws={}
    widget:DrawScreen()
    local rect=assert(draws[1])
    local mx,my=math.floor((rect[1]+rect[3])/2),math.floor((rect[2]+rect[4])/2)
    assert(widget:IsAbove(mx,my) and not widget:IsAbove(rect[3],my))
    assert(not widget:MousePress(mx,my,3) and not widget:MousePress(mx-100,my,1))
    return mx,my
end
invisible()
maximized=true
local mx,my=button()
assert(mx>x+width,"prefer the gutter on a wide display")
assert(widget:MousePress(mx,my,1))
widget:MouseRelease(mx-100,my,1)
assert(commands==0,"dragging off cancels the click")
assert(widget:MousePress(mx,my,1))
maximized=false
widget:MouseRelease(mx,my,1)
assert(commands==0,"another restore during the click must not reopen the map")
maximized=true
minimized=true;invisible();minimized=false
hidden=true;invisible();hidden=false
options=true;invisible();options=false
for _,layout in ipairs({{1920,1032,444,0,1032,1032},{1280,720,0,0,1280,720},
    {1024,1024,0,0,1024,1024},{3840,2160,840,0,2160,2160}}) do
    viewWidth,viewHeight,x,y,width,height=(table.unpack or unpack)(layout)
    maximized=true
    mx,my=button()
    assert(widget:MousePress(mx,my,1))
    widget:MouseRelease(mx,my,1)
    invisible()
end
assert(commands==4)
print("PASS: maximized minimap restore, resized views, input isolation and click cancellation")
