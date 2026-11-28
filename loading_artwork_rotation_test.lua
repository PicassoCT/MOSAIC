-- Exercise LuaIntro and the receiving LuaUI widget against one real handoff.
local noop=function()end
local function scene(screens)
    local time,frame,hidden=0,0,false
    local settings,deleted,samples={},{},{}
    local bound,drawn,shaders
    shaders=0
    Game={mapName='loading-slideshow-test'}
    SG,WG,addon,widget={},{},{},{}
    GL={LINEAR=1,CLAMP_TO_EDGE=2,LINES=3}
    Spring={
        GetTimer=function()return time end,DiffTimers=function(a,b)return a-b end,
        GetGameFrame=function()return frame end,
        GetConfigString=function(k,d)return settings[k] or d end,
        SetConfigString=function(k,v,temporary)assert(temporary);settings[k]=v end,
        GetConfigInt=function(_,d)return d end,SetConfigInt=noop,
        GetViewGeometry=function()return 1280,720,0,0 end,
        IsGUIHidden=function()return hidden end,
        SendCommands=function(c)assert(c=='hideinterface');hidden=not hidden end,Echo=noop,
    }
    gl={GetViewSizes=function()return 1280,720 end,
        PushMatrix=noop,PopMatrix=noop,Scale=noop,Color=noop,Rect=noop,
        Texture=function(t)bound=t end,TexRect=function()drawn=bound end,
        DeleteTexture=function(t)deleted[t]=(deleted[t] or 0)+1 end,
        CreateTexture=function()return 123 end,CopyToTexture=noop,
        CreateShader=function()error('loading compiled a shader')end,
        BeginEnd=function(_,fn)fn()end,Vertex=noop,LineWidth=noop,Text=noop,
    }
    local arrival=dofile('luaui/widgets_mosaic/include/orbital_arrival.lua')
    arrival.newRenderer=function()
        shaders=shaders+1
        return {draw=function(_,_,_,texture,age,fade)
            samples[#samples+1]={texture=texture,age=age,fade=fade};return true
        end,destroy=noop}
    end
    VFS={DirList=function()return screens end,
        Include=function(path)
            assert(path=='luaui/widgets_mosaic/include/orbital_arrival.lua');return arrival
        end}
    widgetHandler={RemoveWidget=function(_,w)w:Shutdown()end}
    dofile('luaintro/Addons/bg_texture.lua')
    local intro=addon
    dofile('luaui/widgets_mosaic/gfx_orbital_arrival.lua');widget:Initialize()
    return {arrival=arrival,intro=intro,widget=widget,deleted=deleted,samples=samples,
        clock=function(t)time=t end,start=function()frame=1 end,
        draw=function(t)time=t;intro.DrawLoadScreen();return drawn end,
        shown=function()return drawn end,shaders=function()return shaders end}
end

local s=scene({'first.png','second.png','third.png'})
-- Initialization can happen long before the first visible loading frame.
local first=s.draw(100)
s.widget:DrawScreenEffects();assert(s.shown()==first)
assert(s.draw(129.999)==first,'slide changed before 30 displayed seconds')
local second=s.draw(130);assert(second~=first,'slide immediately repeated')
assert(s.arrival.readHandoff()==second and s.deleted[first]==1)
s.widget:DrawScreenEffects();assert(s.shown()==second,'LuaUI cached an early slide')
assert(s.draw(159.999)==second)
local third=s.draw(160);assert(third~=second)
local afterStall=s.draw(300);assert(afterStall~=third)
assert(s.draw(300)==afterStall and s.draw(329.999)==afterStall,
    'stall caused catch-up changes instead of a full display interval')
assert(s.shaders()==0 and not SG.IsOrbitalArrivalActive(),
    'slideshow started the zoom or suppressed loading progress')
local retired=s.deleted[afterStall] or 0
s.intro.Shutdown()
assert(s.draw(400)==afterStall,'shutdown did not freeze the final slide')
s.widget:DrawScreenPost();assert(s.shown()==afterStall)
s.start();s.widget:DrawScreenEffects()
assert(s.shaders()==1 and s.samples[1].texture==afterStall and s.samples[1].fade==0,
    'cinematic did not start from the exact final image')
-- A late writer cannot replace the image once its flicker-out has started.
s.arrival.writeHandoff('late.png',0,0,0)
s.clock(401);s.widget:DrawScreenEffects();s.widget:DrawScreenPost()
for _,sample in ipairs(s.samples)do assert(sample.texture==afterStall)end
assert((s.deleted[afterStall] or 0)==retired,'final shared texture was deleted')
s.widget:Shutdown()

local single=scene({'only.png'})
assert(single.draw(0)=='only.png' and single.draw(90)=='only.png')
assert(not next(single.deleted),'single-image loading deleted its only texture')
single.intro.Shutdown();single.widget:Shutdown()
local empty=scene({})
empty.draw(0);empty.draw(90)
assert(empty.arrival.readHandoff()=='' and not next(empty.deleted))
empty.intro.Shutdown();empty.widget:Shutdown()
print('PASS: 30-second wall-time slides, no immediate repeat, stalled loading, final-image handoff, cinematic freeze, and empty/single-image fallbacks')
