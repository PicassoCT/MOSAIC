# MOSAIC rendering on BAR Recoil

LuaUI reuses framebuffer objects (FBOs) while preserving the original draw order. The largest savings come from removing repeated lighting calculations and extra full-screen transfers in the GUI. Location grading and classic sepia share the same screen pass.

## Switch and measure

**Options → Graphics → MOSAIC FBO pipeline** defaults to on. Change it and use `/luaui reload` or start another game. The switch is local to the client (`MosaicFBO`). The off setting uses separate SSAO passes and a third AO texture, the two original lighting resolves, texture-backed rain rendering and separate GUI copy and presentation draws. Both modes retain the resource cleanup, rain depth binding and GUI mask fixes.

**Options → Graphics → Colour grading on this map** applies immediately in both modes. Use **Classic sepia** to switch back to the original filter. Its tooltip names the automatic location grade. **Grading strength at noon** defaults to 0.75. The daylight curve reaches zero at 06:00 and 18:00 and stays off overnight. A zero peak skips the pass all day. Switching the effect off preserves the peak. The client remembers all three settings by full map name, including the version. Last Day of Dubai and Tabula default to off. Other maps default to automatic grading.

To compare on a gaming GPU, use the same replay, time, camera, resolution, graphics preset, driver and VSync setting. Keep the grading settings identical across runs. Enable `/luaui enablewidget Frame Grapher`. After each reload, reapply any local weather override and allow the 512-frame history to fill before recording mean and p95 frame time. Check the same three cases in both modes.

1. Zoom out over a dense city with SSAO enabled. Test each preset. The release target of 25 FPS corresponds to a 40 ms frame.
2. Zoom down to an illuminated street, use `/Weatherman on`, then `/Weatherman off`. Verify neon, vehicle lights, roofs, reflections and residual runoff through the transition.
3. Open and close a translucent panel, switch to a full-screen menu, resize and repeat. Check sharp areas outside the mask, viewport edges and the return to gameplay.

Record a GPU capture if a draw count improves but the frame time does not. This change cannot address simulation time or the cost of drawing individual buildings.

## Location grading

The [widget](../luaui/widgets_mosaic/gfx_mapSpecificSepiaShader.lua) calls the same `getCityGeography(Game)` resolver as the city title. A map can specify an exact point in its own `mosaic/location.lua` archive entry.

```lua
return {country = "Turkey", latitude = 39, longitude = 35}
```

Coordinates are signed degrees north and east. Either field can be a number or a numeric string. Valid ranges are −90 to 90 and −180 to 180, including zero. Missing or invalid coordinates fall back independently to the named city or the selected country's approximate centre. The resolver uses the [existing deterministic map selection](city-war-ruins.md#city-location-and-metadata) when the archive omits the country. Longitude has no effect on city generation.

On a region-only map, the grade uses a representative point for that region instead of relying on an unrelated procedural country. A custom location with no known coordinates or geographic region gets soft Daylight. A custom location with only a latitude and no longitude fallback blends Sunlit and Steel with Daylight according to distance from the equator. The gameplay placeholder latitude for fictional places is ignored.

The [palette](../luaui/widgets_mosaic/include/location_grading.lua) defines artistic reference points. Mexico samples Ochre, Saudi Arabia samples Amber, Ukraine samples Steel, Thailand samples Jade and the United States samples Sunlit. All points contribute with weights proportional to the inverse fourth power of the straight-line distance between points on the unit sphere. An exact match uses that point's profile. This keeps transitions continuous across the date line. Turkey's example above blends mainly Steel and Amber.

Lua blends shadow tint, highlight tint, contrast and saturation once on widget load. The shader receives those settings at compilation. The location filter softens its effect near black and white and protects strongly saturated colours such as neon. Classic sepia retains its original RGB matrix. Both preserve alpha. They use the existing viewport copy and draw, with no additional framebuffer or pass.

## Frame ownership

| Stage | Recoil and BAR | MOSAIC |
| --- | --- | --- |
| World geometry | Recoil owns terrain and model G-buffers. Deferred depth, normals, diffuse and material data occupy distinct attachments. | LuaRules handles geometry-specific effects such as building silhouettes, holograms, smoke and clouds. LuaUI reads the engine textures when available. They are never owned or deleted by the new helper. |
| DrawWorldPreUnit | The engine has drawn the terrain. Model rendering follows this call-in. | The neon widget refreshes the 16 occupancy bands when dirty. It captures emission, solves four cascades and resolves a 512 × 512 field at a nominal 5 Hz. The camera-local solver also carries source positions in a second attachment. |
| DrawWorld | BAR's SSAO consumes engine textures and binds successive targets before restoring the scene. | The LuaUI handler iterates in reverse layer order. Among these effects, radiance (−9) precedes SSAO (−11), then rain (−13). Rain takes a world color and depth snapshot here and renders to an RGBA16F overlay. |
| DrawScreenEffects | World drawing is complete. Earlier screen effects can change the pixels seen by later ones. | Heat haze, slow motion, orbital arrival, grading and other effects keep their original positions. Rain composites its stored overlay here. The GUI world mask is applied late. |
| DrawScreen and DrawScreenPost | UI drawing can change the scene again. | UI blur takes its own current snapshot. Rain screenshots remain at the end of the frame. |

BAR's screen-copy manager can share a snapshot until a writer invalidates it. A cache keyed only by draw frame would give some MOSAIC effects stale input. The deferred map and model depths also differ from the depth of the final rendered scene. The Windows build pins Recoil `058c8ea`. Newer engine revisions expose optional HDR scene textures, but their availability and active attachment depend on the display boundary. Neither version requires sampling the current draw attachment for this pipeline.

Hologram sand grains remain in the LuaRules world-geometry stage, alongside the
existing holograms. They use the map's active weather API, visible hologram pieces
and world wind. Clear weather returns before geometry queries or GL submission;
active storms use one additive batch capped at 768 nearby grains. This effect
allocates no framebuffer, copies no scene texture and adds no fullscreen pass.
It leaves the optimized lighting, SSAO, rain, GUI and sepia schedules intact.

## Changes and measured work

| Effect | Previous | Optimized |
| --- | --- | --- |
| SSAO | Full-size RGBA8 material copy and three AO-sized RGBA8 targets. Each pass binds and restores independently. | R8 retains the only sampled channel, including material 129. Vertical blur overwrites the initial AO texture after horizontal blur. Six, eight and ten off-screen passes take 7, 9 and 11 framebuffer binds respectively, down from 12, 16 and 20. |
| Neon | Two identical world resolves at intensity 1. Four cascades and two resolves take 12 binds. | Preview and scene borrow the same result at unit intensity. Four cascades plus one resolve take 6 binds. A non-unit intensity still produces a separate scaled result. A different scene height band keeps its own output. |
| Rain | Two initial allocations of five textures and unused normal targets that survived resize. Scene copies overwrote the model depth binding. | No full-screen targets while dry. Only color, combined depth and the half-float canvas while wet. Copy before binding the separate model and map inputs. |
| GUI blur | One identity draw, four filter draws and one presentation draw at the default strength. | Capture directly into the first blur texture, alternate two targets and write the final filter to the caller. Four draws and 4 binds instead of six draws and 10 binds, excluding mask regeneration. Keep the correct mask bound through both pairs. |
| Sepia | The texture had no FBO, so Recoil skipped the render callback. The widget never copied the scene. The vertex shader treated pixel coordinates as clip coordinates and the widget still submitted the quad at zero strength. | When active, copy the current viewport once and draw one full-screen quad using the screen projection. When disabled or at zero influence, release the snapshot and skip all copies, shader binds and draws. The corrected active effect adds a real scene copy compared with the broken path. |

At 1920 × 1080 the SSAO texture formats and reuse remove about 6.8 MiB on low and 13.8 MiB on high. A default neon resolve saves 2 MiB of RGBA16F storage and 262,144 fragment invocations per refresh. GUI blur saves a 7.9 MiB RGBA8 texture when active. These are nominal texture payloads. Allocator padding, driver compression and actual VRAM consumption vary.

[The helper](../luaui/widgets_mosaic/include/fbo_pipeline.lua) validates attachments at allocation. Each effect owns its own targets. Within a sequence one outer `gl.ActiveFBO` saves the incoming framebuffer, viewport and matrices. `gl.RawBindFBO` switches intermediate targets and the viewport changes only with target size. A missing raw bind uses scoped draws. An incomplete single-color target falls back to `gl.RenderToTexture` outside the sequence. A rejected SSAO R8 attachment retries RGBA8. SSAO itself still requires a working multi-attachment FBO. Shaders, texture units and blend state remain under the control of the drawing widget.

## Validation

The comparison baseline was MOSAIC [c41b240](https://github.com/PicassoCT/MOSAIC/commit/c41b24097c68b2c7e618056c0dbe59d4c480e68a). Tests used Lua and an emulation of the Recoil GL calls backed by Mesa llvmpipe 3.3 compatibility over EGL. No live match or hardware GPU timing was available.

- The production radiance shaders produced identical readbacks for all four cascade textures and their resolves with synthetic emission, a narrow occluder, gains of 1 and 0.375, and a separate scene solve. A 1024 × 1024 emission field and 512 × 512 occupancy field were used. Over 12 warmed, alternating trials per version, the median time for four cascades and the default resolve work, including a GPU completion wait, went from 84.2 ms to 64.7 ms on the software renderer. This measures a single atlas update. It cannot predict whole-game FPS.
- 102 SSAO frame comparisons matched the baseline byte for byte. They covered all presets, 1080p, odd dimensions, nonzero origins, both depth conventions, changed material masks, disabled chaining and rejected R8 targets.
- 24 GUI comparisons between the two corrected schedules matched at 1080p. Other tested viewports differed by at most one RGBA8 step. Both schedules correct the earlier stencil unbind, so the intended blur can be more visible than on master.
- In 52 sepia frame checks, 26 active frames each issued one copy and one draw. All 26 inactive frames skipped both and never bound the shader. Colors matched the original sepia formula within one RGBA8 step, alpha was exact and pixels outside offset viewports stayed unchanged. Checks included dawn, dusk, repeated draws of one simulation frame, resize, per-map overrides and zero strength.
- Location grading checks covered all 205 place names, 16,471 sampled coordinates, per-map settings and mode changes. Across 132 offscreen frames, all 99 active draws matched the reference formula within one RGBA8 step and all 33 zero-strength frames skipped rendering. The geography and city ruin regression suites passed.
- The rain lifecycle checks covered dry and wet startup, retained wetness, viewport changes, allocation failures and shutdown. Of 23 rain-related EGL scripts, 21 passed. Two also failed on the unchanged baseline. `rain_cliff_runoff_gpu.py` calls the missing `terrainCliffChart` function and `rain_network_gpu.py` reports relief on a flat film. Rain GLSL was unchanged.

## Sources inspected

- [Pinned Recoil framebuffer API](https://github.com/beyond-all-reason/RecoilEngine/blob/058c8eac9132df3efa338f238a67e79293ec5fb3/rts/Lua/LuaFBOs.cpp#L518-L653), [copy behavior](https://github.com/beyond-all-reason/RecoilEngine/blob/058c8eac9132df3efa338f238a67e79293ec5fb3/rts/Lua/LuaOpenGL.cpp#L3475-L3504), [world order](https://github.com/beyond-all-reason/RecoilEngine/blob/058c8eac9132df3efa338f238a67e79293ec5fb3/rts/Rendering/WorldDrawer.cpp#L316-L366) and [screen order](https://github.com/beyond-all-reason/RecoilEngine/blob/058c8eac9132df3efa338f238a67e79293ec5fb3/rts/Game/Game.cpp#L1480-L1499)
- [Recoil texture reference](https://recoilengine.org/articles/texture-reference-strings/) and [newer scene target behavior](https://github.com/beyond-all-reason/RecoilEngine/blob/c0406e7479274274e93872d798e12c84a6dc339c/doc/pr-changelogs/3764.md)
- [BAR screen copies](https://github.com/beyond-all-reason/Beyond-All-Reason/blob/be63c5d9cbc9ee9513f9b0d2c6622f5009b56af8/luaui/Widgets/api_screencopy_manager.lua), [SSAO](https://github.com/beyond-all-reason/Beyond-All-Reason/blob/be63c5d9cbc9ee9513f9b0d2c6622f5009b56af8/luaui/Widgets/gfx_ssao.lua#L960-L1049) and [GUI blur](https://github.com/beyond-all-reason/Beyond-All-Reason/blob/be63c5d9cbc9ee9513f9b0d2c6622f5009b56af8/luaui/Widgets/gfx_guishader.lua#L522-L566)
- [MOSAIC widget ordering](../luaui/mosaicwidgets.lua), [lighting](../luaui/widgets_mosaic/include/radiance_propagation.lua), [SSAO](../luaui/widgets_mosaic/gfx_ssao.lua), [weather](../luaui/widgets_mosaic/gfx_rain.lua) and [GUI](../luaui/widgets_mosaic/gfx_guishader.lua)
