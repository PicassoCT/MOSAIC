local source = 'luaui/widgets_mosaic/game_settings_overide.lua'
local function loadWidget(config, commands, writes)
    local env = setmetatable({widget={}}, {__index=_G})
    env.Spring = {
        GetConfigInt=function(name, default)
            if config[name] ~= nil then return config[name] end
            return default
        end,
        SetConfigInt=function(name, value)
            config[name]=value
            writes[#writes+1]=name
        end,
        SendCommands=function(command) commands[#commands+1]=command end,
    }
    local chunk=assert(loadfile(source))
    setfenv(chunk,env)()
    env.widget:Initialize()
    return env.widget
end

for _,mode in ipairs({-1,0,1,2}) do
    local config={ShadowMapSize=8192,Shadows=mode,HangTimeout=240,TextureMemPoolSize=512}
    local commands,writes={},{}
    local widget=loadWidget(config,commands,writes)
    assert(config.ShadowMapSize==4096 and config.Shadows==mode)
    assert(config.HangTimeout==240 and config.TextureMemPoolSize==512,
        'existing non-shadow preferences must survive migration')
    assert(config.MaxTextureAtlasSizeX==4096 and config.MaxTextureAtlasSizeY==2048
        and config.MaxTextureAtlasSizeZ==4096)
    assert(config.MosaicSettingsDefaultsVersion==1)
    if mode>=0 then assert(#commands==1 and commands[1]=='shadows '..mode..' 4096')
    else assert(#commands==0, 'force-disabled shadows must not be re-enabled') end

    -- Simulate options/chat edits, shutdown, then loading a new widget instance.
    config.ShadowMapSize=2048
    config.HangTimeout=120
    config.MaxTextureAtlasSizeX=1024
    config.TextureMemPoolSize=768
    if widget.Shutdown then widget:Shutdown() end
    local writeCount,commandCount=#writes,#commands
    local reloaded=loadWidget(config,commands,writes)
    assert(config.ShadowMapSize==2048 and config.HangTimeout==120
        and config.MaxTextureAtlasSizeX==1024 and config.TextureMemPoolSize==768)
    assert(#writes==writeCount and #commands==commandCount,
        'reload/next game must not override preferences or rebuild shadow maps')
    if reloaded.Shutdown then reloaded:Shutdown() end
    assert(#writes==writeCount)
end
local config={MosaicSettingsDefaultsVersion=2,ShadowMapSize=3072}
local commands,writes={},{}
loadWidget(config,commands,writes)
assert(config.ShadowMapSize==3072 and #writes==0 and #commands==0,
    'older code must respect a newer migration marker')
print('PASS: 4096 migration, preserved shadow modes, existing preferences, missing defaults, shutdown, reload, next game and newer profile versions')
