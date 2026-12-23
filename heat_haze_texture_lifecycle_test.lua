local function world(options)
    options = options or {}
    local state = {width=1920,height=1080,live={},created=0,deleted=0,copies=0,shaders=0}
    local function noop() end
    local env = setmetatable({widget={},GL={LINEAR=1,CLAMP_TO_EDGE=2},
        Game={mapName=options.map or 'MOSAIC_LastDayOfDubai_V3'},
        VFS={LoadFile=function() return 'shader fixture' end}}, {__index=_G})
    env.Spring = {
        GetViewGeometry=function() return state.width,state.height,0,0 end,
        GetGameFrame=function() return 0 end,
        GetGameSeconds=function() return 0 end,
        GetGameSpeed=function() return 1,1,false end,
        Echo=noop,
    }
    env.gl = {
        CreateTexture=function(width,height)
            assert(width>0 and height>0, 'invalid texture size')
            assert(not next(state.live), 'replacement allocated before releasing old texture')
            if state.failTexture then return false end
            state.created=state.created+1
            local id='texture'..state.created
            state.live[id]=true
            return id
        end,
        DeleteTexture=function(id)
            assert(state.live[id], 'double deletion or borrowed texture deletion')
            state.live[id]=nil
            state.deleted=state.deleted+1
        end,
        CreateShader=function()
            if options.failShader then return nil end
            state.shaders=state.shaders+1
            return 'heatShader'
        end,
        DeleteShader=function(id)
            assert(id=='heatShader' and state.shaders==1)
            state.shaders=state.shaders-1
        end,
        GetShaderLog=function() return 'injected shader failure' end,
        GetUniformLocation=function(id) assert(id=='heatShader'); return 1 end,
        CopyToTexture=function(id)
            assert(state.live[id], 'copy into missing/deleted screen texture')
            state.copies=state.copies+1
        end,
        Texture=noop,Uniform=noop,UseShader=noop,TexRect=noop,
    }
    env.widgetHandler={RemoveWidget=function(_,widget) state.removed=true;widget:Shutdown() end}
    local chunk=assert(loadfile('luaui/widgets_mosaic/gfx_heathaze.lua'))
    setfenv(chunk,env)()
    state.widget=env.widget
    return state
end

local state=world()
local widget=state.widget
widget:Initialize()
widget:Update()
widget:DrawScreenEffects()
assert(state.created==1 and state.copies==1)
for i=1,200 do
    state.width=1920+i
    widget:ViewResize()
    widget:DrawScreenEffects()
    local created=state.created
    widget:ViewResize()
    assert(state.created==created, 'same-size notification allocated another texture')
    assert(state.created-state.deleted==1)
end
state.width=0
widget:ViewResize()
assert(not next(state.live))
local copies=state.copies
widget:DrawScreenEffects()
assert(state.copies==copies)
state.width=1280
state.failTexture=true
widget:ViewResize()
widget:DrawScreenEffects()
assert(not next(state.live) and state.copies==copies)
state.failTexture=false
widget:ViewResize()
widget:DrawScreenEffects()
assert(state.copies==copies+1)
widget:Shutdown()
widget:Shutdown()
assert(not next(state.live) and state.shaders==0 and state.created==state.deleted)
for _,options in ipairs({{map='Other map'},{failShader=true}}) do
    local rejected=world(options)
    rejected.widget:Initialize()
    assert(rejected.removed and rejected.created==0 and rejected.shaders==0)
    rejected.widget:Shutdown()
end
print('PASS: 200 resizes retain one texture; unchanged/zero-sized views, allocation recovery, startup failures and repeated shutdown leave no owned resources')
