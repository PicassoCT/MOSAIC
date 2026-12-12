function widget:GetInfo()
    return {name="Hologram Sandstorm Weather", desc="Share active map sandstorms with hologram rendering",
        author="MOSAIC contributors", license="GPL3", layer=0, enabled=true}
end
local function strength()
    local weather=WG.DhubaiWeather
    if not weather or not weather.GetState then return 0 end
    local mode,amount=weather.GetState()
    if mode~="sandstorm" then return 0 end
    return math.max(0,math.min(1,tonumber(amount) or 0))
end
function widget:Initialize()
    if not VFS.FileExists("LuaUI/Widgets_Map/Include/dhubai_weather.lua",VFS.MAP) then
        widgetHandler:RemoveWidget(self);return
    end
    widgetHandler:RegisterGlobal("GetHologramSandstormStrength",strength)
end
function widget:Shutdown()
    widgetHandler:DeregisterGlobal("GetHologramSandstormStrength")
end
