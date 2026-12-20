-- SSAO must stop before publishing controls or allocating render targets on
-- clients that do not produce the textures consumed by gbuffFuse.frag.glsl.
local function probe(deferred, advanced)
    local allocations, removed, messages = 0, 0, 0
    local shader = {
        isDeferredShadingEnabled = deferred,
        GetAdvShadingActive = function() return advanced end,
    }
    local env = setmetatable({
        WG = {}, GL = {}, widget = {}, widgetHandler = {},
        gl = {CreateTexture = function()
            allocations = allocations + 1
            return nil -- stop at the deliberate allocation failure on the supported path
        end},
        Spring = {
            Echo = function() messages = messages + 1 end,
            GetViewGeometry = function() return 1280,720,0,0 end,
        },
        VFS = {Include = function(file)
            if file:match("LuaShader.lua$") then return shader end
            assert(file:match("fbo_pipeline.lua$"))
            return {New = function() return {Delete = function() end} end}
        end},
    }, {__index = _G})
    function env.widgetHandler:RemoveWidget(w)
        assert(w == env.widget)
        if not (deferred and advanced) then assert(not env.WG.ssao) end
        removed = removed + 1
        w:Shutdown()
    end
    local file = "luaui/widgets_mosaic/gfx_ssao.lua"
    if setfenv then setfenv(assert(loadfile(file)),env)() else assert(loadfile(file,"t",env))() end
    env.widget:Initialize()
    assert(removed == 1 and not env.WG.ssao and messages == 1)
    if deferred and advanced then assert(allocations > 0) else assert(allocations == 0) end
end
probe(false,true)
probe(true,false)
probe(false,false)
probe(true,true)
print("PASS SSAO rejects unavailable deferred inputs before allocation and reaches allocation on supported clients")
