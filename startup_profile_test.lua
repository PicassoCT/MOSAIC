-- Profile defaults must leave explicit engine settings intact, even on a
-- first launch with an old Options snapshot from another config.
local function noop() end
local function geometry() return 1920, 1031, 0, 0 end
local function run(profile)
    local cfg = {
        MosaicStartupDefaults=profile, Shadows=0, ShadowMapSize=2048,
        MaxParticles=7000, MaxNanoParticles=3500, VSync=1,
        InputTextGeo="0.30 0.75 0.02 0.03", FontSize=17, snd_volmusic=67,
    }
    local function get(k, default)
        if cfg[k] == nil then return default end
        return cfg[k]
    end
    local function set(k, value)
        assert(not profile, "startup overwrote " .. k)
        cfg[k] = value
    end
    local spring = {
        GetConfigInt=get, GetConfigFloat=get, GetConfigString=get,
        SetConfigInt=set, SetConfigFloat=set, SetConfigString=set,
        GetViewGeometry=geometry, GetWindowGeometry=geometry, GetScreenGeometry=geometry,
        GetTeamList=function() return {} end, GetSpectatingState=noop,
        GetMyTeamID=noop, GetTeamRulesParam=noop, GetGameFrame=function() return 0 end,
        SetAtmosphere=noop, Echo=noop, SendCommands=function(cmd)
            if profile and type(cmd)=="string" then
                assert(cmd:match("^minimap unitsize"), "unexpected command " .. cmd)
            end
        end,
    }
    for _, name in ipairs({"gfx_firstlaunchsetup","game_settings_overide","gui_options"}) do
        local env=setmetatable({
            widget={}, GL={}, Spring=spring, widgetHandler={RemoveWidget=noop}, WG={},
            gl={LoadFont=noop, GetSun=noop, CreateList=noop}, Game={mapName="test"},
            VFS={LoadFile=function() return "" end}, LUAUI_DIRNAME="LuaUI/",
        }, {__index=_G})
        env.VFS.Include=function(path) return setfenv(assert(loadfile(path)),env)() end
        setfenv(assert(loadfile("luaui/widgets_mosaic/"..name..".lua")),env)()
        if name=="gui_options" then
            env.widget:SetConfigData({savedConfig={particles={"MaxParticles",16000}}})
        end
        env.widget:Initialize()
        if name=="gui_options" then assert(env.WG.options.toggle) end
    end
    return cfg
end
run(1)
local legacy=run(nil)
assert(legacy.ShadowMapSize==4096 and legacy.MaxParticles==16000 and legacy.snd_volmusic==50)
print("PASS: profiled client honors engine settings, legacy client keeps its setup and UI restore")
