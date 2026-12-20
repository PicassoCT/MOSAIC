function widget:GetInfo()
    return {
        name = "Overrides settings for mosaic",
        desc = "Initialize MOSAIC defaults once and preserve subsequent user changes",
        author = "Pica",
        date = "April 2020",
        license = "GNU GPL, v2 or later",
        layer = 1,
        enabled = true,
        hidden = true,
    }
end

local spGetConfigInt = Spring.GetConfigInt
local spSetConfigInt = Spring.SetConfigInt
local spSendCommands = Spring.SendCommands
local defaultsMarker = "MosaicSettingsDefaultsVersion"
local defaultsVersion = 1
local shadowMapSize = 4096
local integerDefaults = {
    HangTimeout = 900,
    MaxTextureAtlasSizeX = 4096,
    MaxTextureAtlasSizeY = 2048,
    MaxTextureAtlasSizeZ = 4096,
    TextureMemPoolSize = 256,
}

function widget:Initialize()
    if spGetConfigInt("MosaicStartupDefaults", 0) >= 1 then return end
    if spGetConfigInt(defaultsMarker, 0) >= defaultsVersion then return end

    -- Preserve existing preferences; only seed missing non-shadow settings.
    for name, value in pairs(integerDefaults) do
        if spGetConfigInt(name) == nil then spSetConfigInt(name, value) end
    end

    -- One-time migration away from the previous unconditional 8192 override.
    -- Reload the already-created engine shadow target without changing its mode.
    local shadowMode = spGetConfigInt("Shadows", 1)
    spSetConfigInt("ShadowMapSize", shadowMapSize)
    if shadowMode >= 0 then
        spSendCommands("shadows " .. shadowMode .. " " .. shadowMapSize)
    end
    spSetConfigInt(defaultsMarker, defaultsVersion)
end

-- No shutdown restoration: changes made through options or chat remain the
-- user's settings, including across LuaUI reloads and later games.
