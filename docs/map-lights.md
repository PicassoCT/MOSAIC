# Map lights for MOSAIC radiance cascades

Put `mosaic/lights.lua` at the root of the map archive. It returns an array
of light sources. No unit, feature or map widget is required. This example
puts a warm light on a pole and a steady blue light above the water.

```lua
return {
    {x=1024, z=760, height=18, radius=8, color={1,0.56,0.24}, strength=1.5},
    {x=1060, z=820, y=4, radius=6, color={0.1,0.42,1}, nightOnly=false},
}
```

Choose coordinates on your map. For a first check, place one lamp on open
ground near the starting camera and set `nightOnly=false`. Look at the light
on the ground. The source does not draw a visible bulb or model.

| Field | Meaning |
| --- | --- |
| `x`, `z` | Required world coordinates in elmos, within map bounds. |
| `color` | Required RGB array. Each component ranges from 0 to 1. |
| `height` | Elmos above terrain when registered. Defaults to 8. Range 0 to 2048. |
| `y` | Absolute world height instead of `height`. Water level is 0. Range −2048 to 8192. |
| `radius` | Half-width of the emitting square, 1 to 128 elmos. Defaults to 8. The cascade solver determines how far the light spreads. |
| `strength` | RGB multiplier from 0 to 16. Defaults to 1. |
| `nightOnly` | Defaults to true for the city neon fade at dusk and dawn. Set false for constant emission. |

The widget reads only the map archive through `VFS.MAP`. Return plain data.
A missing file is harmless. A malformed file logs a diagnostic and leaves
ordinary lighting active. Reload LuaUI after editing a loose development map.
If you redistribute a modified map, all players need the same map archive.

## Switch a group from a map widget

Use the optional unsynced LuaUI function when the cascade widget is ready.
Submit a whole group on changes. Use a distinct group name per controller.
The file above owns the group named `"map"`.

```lua
local runway = {
    {x=1200, z=800, height=2, color={1,0.2,0.1}, nightOnly=false},
    {x=1240, z=800, height=2, color={1,0.2,0.1}, nightOnly=false},
}

local function setRunway(powered)
    local set = WG.SetMosaicMapLights
    if not set then return false end
    local ok, reason = set("airfield.runway", powered and runway or nil)
    if not ok then Spring.Echo(reason) end
    return ok
end
```

Call `setRunway(true)` when power returns and `setRunway(false)` on a blackout
or when your widget shuts down. If the function is unavailable at startup,
retry once it appears. Reapply your current group if the provider reloads.
Passing nil or an empty array removes the named group. Registration copies
the values. Invalid input returns `false, reason` and preserves the previous
group. The combined limit is 4096 sources.

Both global and close-up captures use the same geometry and the existing
0.2-second refresh. A change rebuilds the two batches for steady and
night-only lights on the next refresh. Do not resubmit them every frame.
Terrain-relative positions are sampled on registration. Resubmit a group
if the terrain underneath its lights changes. These lights affect rendering
only, with no simulation, sight, detection or police-scanner effects.
