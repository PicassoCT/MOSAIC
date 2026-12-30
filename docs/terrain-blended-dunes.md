# Terrain-coloured decorative dunes

This feature targets the `base` pieces selected by Dubai's map-supplied
`decobuilding` script. The towers and foyers retain their original materials.
It does not replace the game ruin model, alter the map archive, change the
map's random choices, or alter terrain, collision, economy or combat.

The synced half of `gfx_terrain_blend.lua` publishes the map script's actual
`dunes` selection after initialization. The unsynced half draws only those
pieces, with visible-unit, LOS, cloak, noDraw, death and construction checks.
The original opaque meshes remain as the fallback when the map-colour API,
shader, height texture or framebuffer is unavailable.

`Spring.GetMapSquareTexture` supplies unlit SMF colour tiles at mip 3. Two
tiles per visible draw frame populate one shared atlas. Once complete there
are no more terrain copies. An 8192-by-8192 map uses a 1024-by-1024 RGBA8
atlas: 4 MiB. The temporary tile texture and framebuffer are then released.
The cache is limited to 4096 pixels per axis and needs no rebuilding when
the camera or viewport changes. ActiveFBO preserves the caller's scene target.

The shader samples colour at each fragment's world X/Z, preserving the
original sand's UV-mapped luminance detail on higher surfaces. Within roughly
12 world units of the local heightmap surface, it fades this detail and blends
the mesh normal toward the terrain normal. The transition has a small,
stationary spatial variation. It retains opaque depth-tested surfaces and
uses the native sun, ground ambient/diffuse values, SMF intensity multiplier,
shadow map and fog. There is no camera-aligned camouflage or animated noise.

This is a low-resolution terrain-colour match, not a reconstruction of every
SMF material layer: map detail normals, specular layers and coloured shadow
transmission are not duplicated. Broad road/grass colours beneath a dune can
therefore influence it. Existing geometry is unchanged; colour blending
cannot conceal a physical gap if an authored model floats above the ground.

## Review

Start a new game with this branch. The currently running match retains its
already-loaded gadgets. The local setting defaults to on:

- `/luarules terrainblend off` restores the authored yellow dunes.
- `/luarules terrainblend on` enables the shared terrain-colour material.
- `/luarules terrainblend status` reports cache progress and dimensions.

Compare at the same camera, time and weather. Inspect close-up contact edges,
rotated dune variants, tile boundaries, noon/night and building shadows.
Use `/perflog on` for matched on/off frame-rate samples; whole-game performance
has not yet been measured. Each visible selected dune adds one mesh draw and
approximately eight texture samples per shaded pixel, including shadows.

External tests `terrain_blend_test.lua` and `terrain_blend_gpu.py` cover delayed
piece selection, duplicate/foreign-piece rejection, cache limits and reuse,
failure cleanup, visibility guards, draw-time rechecks and the on/off switch.
The real shipping GLSL also passes Mesa EGL checks for camera-independent
colour, terrain-relative height, contact normals, retained grain, opacity,
shadow darkening and no light emission in darkness. These are offscreen and
simulated lifecycle checks, not an in-engine visual acceptance or FPS result.
