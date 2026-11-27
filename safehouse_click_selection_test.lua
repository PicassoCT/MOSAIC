-- run.sh -- lua tests/safehouse_click_selection_test.lua
local create = dofile('luaui/widgets_mosaic/include/house_click_selection.lua')
local function fixture()
    local f = {x=100,y=100,left=true,team=1,player=7,command=0,hit=90,
        units={10,11,12},teams={[10]=1,[11]=1,[12]=1,[20]=2},
        hosts={[10]=90,[11]=91,[20]=90},dead={},noSelect={},selected={12},calls=0}
    local spring = {
        GetActiveCommand=function() return f.command end,
        GetSpectatingState=function() return f.spectator end,
        IsGUIHidden=function() return f.hidden end,
        IsAboveMiniMap=function() return f.minimap end,
        GetModKeyState=function() return f.alt,f.ctrl,f.meta,f.shift end,
        TraceScreenRay=function() return f.hit and 'unit' or 'ground',f.hit end,
        GetMyTeamID=function() return f.team end,
        GetMyPlayerID=function() return f.player end,
        GetTeamUnits=function(team) assert(team==f.team);return f.units end,
        GetPlayerRulesParam=function(player,key)
            assert(player==f.player)
            return f.hosts[tonumber(key:match('house_icon_host_(%d+)'))]
        end,
        ValidUnitID=function(id) return id and not f.dead[id] end,
        GetUnitIsDead=function(id) return f.dead[id] end,
        GetUnitNoSelect=function(id) return f.noSelect[id] end,
        GetUnitTeam=function(id) return f.teams[id] end,
        GetSelectedUnits=function() return f.selected end,
        GetConfigInt=function(key,default) assert(key=='MouseDragSelectionThreshold');return default end,
        GetMouseState=function() return f.x,f.y,f.left,f.middle,f.right end,
        SelectUnitArray=function(ids) f.calls=f.calls+1;f.selected=ids end,
    }
    f.spring=spring
    f.controller=create(spring)
    function f:press() assert(not self.controller:MousePress(self.x,self.y,1)) end
    function f:release() self.left=false;self.controller:Update() end
    return f
end
local function selection(f,...)
    local expected={...};assert(#f.selected==#expected)
    for i,id in ipairs(expected) do assert(f.selected[i]==id) end
end
-- The neutral host wins the ray trace, but the owned attached unit wins the click.
-- No model-name assumptions: this works for Asian standalone variants as well.
local f=fixture();f:press();f.controller:Update();assert(f.calls==0)
f.selected={} -- engine clears selection on release before the next Update
f:release();assert(f.calls==1);selection(f,10)
f.controller:Update();assert(f.calls==1,'Repeated selection after the click')
-- Shift-click uses the pre-press selection; it both adds and toggles off.
f=fixture();f.shift=true;f:press();f.selected={};f:release();selection(f,12,10)
f=fixture();f.shift=true;f.selected={12,10};f:press();f.selected={};f:release();selection(f,12)
-- Never infer the occupant from proximity: a neighbouring installation is not it.
f=fixture();f.hosts[10]=nil;f:press();f:release();assert(f.calls==0)
f=fixture();f.teams[10]=2;f:press();f:release();assert(f.calls==0)
f=fixture();f.noSelect[10]=true;f:press();f:release();assert(f.calls==0)
-- Dragging remains entirely with the engine/SmartSelect, even when returning.
f=fixture();f:press();f.x=110;f.controller:Update();f.x=100;f:release();assert(f.calls==0)
f=fixture();f:press();f.x=110;f:release();assert(f.calls==0)
-- Ordinary screen jitter is still a click.
f=fixture();f:press();f.x=102;f.y=101;f:release();selection(f,10)
-- Input intended for commands, camera/UI or other modifier modes is untouched.
for _,key in ipairs({'spectator','hidden','minimap','alt','ctrl','meta'}) do
    f=fixture();f[key]=true;f:press();f:release();assert(f.calls==0,key)
end
f=fixture();f.command=-3;f:press();f.command=0;f:release();assert(f.calls==0)
f=fixture();f:press();f.right=true;f:release();assert(f.calls==0)
-- Ownership/replacement/death changes while held cannot select a stale unit.
for _,change in ipairs({
    function(s) s.dead[10]=true end,
    function(s) s.dead[90]=true end,
    function(s) s.teams[10]=2 end,
    function(s) s.hosts[10]=91 end,
    function(s) s.team=2 end,
    function(s) s.player=8 end,
    function(s) s.hit=91 end,
    function(s) s.command=5 end,
}) do
    f=fixture();f:press();change(f);f:release();assert(f.calls==0)
end
print('PASS hosted safehouse clicks, post-release selection, exact private links, Shift toggle, drag/command preservation and ownership changes')

-- Run the real UI widget too: world presses must reach the controller without
-- claiming the mouse, while selection-panel buttons keep their existing owner.
f=fixture()
f.spring.GetConfigString=function(_,default) return default end
f.spring.GetConfigFloat=function(_,default) return default end
f.spring.GetViewGeometry=function() return 1920,1080 end
f.spring.GetSelectedUnitsCount=function() return #f.selected end
f.spring.GetSelectedUnitsCounts=function() return {} end
local env=setmetatable({Spring=f.spring,widget={},UnitDefs={},WG={},GL={},
    gl=setmetatable({},{__index=function() return function() end end}),
    VFS={Include=dofile,FileExists=function() return false end},
    LUAUI_DIRNAME='luaui/',widgetHandler={GetViewSizes=function() return 1920,1080 end}}, {__index=_G})
local path='luaui/widgets_mosaic/gui_selected_units_buttons.lua'
local chunk
if setfenv then chunk=assert(loadfile(path));setfenv(chunk,env)
else chunk=assert(loadfile(path,'t',env)) end
chunk()
assert(env.widget:MousePress(100,100,1)==false)
env.widget:Update(.01);assert(f.calls==0)
f.left=false;f.selected={};env.widget:Update(.01);selection(f,10)
f.left=true;env.MouseOverIcon=function() return 0 end
assert(env.widget:MousePress(100,100,1)==true)
f.left=false;env.widget:Update(.01);assert(f.calls==1,'Panel click forwarded to world')
print('PASS Selected Units Buttons integration and panel/world mouse ownership')
