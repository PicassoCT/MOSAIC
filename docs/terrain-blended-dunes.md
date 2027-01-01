# Terrain-coloured decorative dunes

This feature targets sand surfaces of `base`, `Foyer` and `Single` pieces selected
by Dubai's map-supplied `decobuilding` script. Several dunes are named `Foyer006`
through `Foyer010`; filtering only `base` misses them. An explicit UV rectangle
restricts the overlay to the sand patch in the authored texture atlas, preserving
masonry on mixed pieces. Towers retain their original materials.
The mask covers the full authored yellow patch (V .629–.714), including
Foyer012–014, base08 and Single1. Restricting it to the small base dunes' UV
range cuts these other sand surfaces into blended and unblended patches.
It does not replace the game ruin model, alter the map archive, change the
map's random choices, or alter terrain, collision, economy or combat.

The unit-script loader opts configured map units into visibility tracking before
their script header binds local `Show`/`Hide` functions. This observes the actual
map script and included chunks, preserving their calls and random choices. It
publishes eligible visible pieces only when selection changes. The renderer is
entirely unsynced and does not depend on `GetScriptEnv` being installed during
gadget loading. Renderer reloads retain the unit's published selection. A first
installation requires a new match to observe foyer selection. It draws only those
pieces, with visible-unit, LOS, cloak, noDraw, death and construction checks.
The original opaque meshes remain as the fallback when the map-colour API,
shader, height texture or framebuffer is unavailable.

`Spring.GetMapSquareTexture` supplies unlit SMF colour tiles at mip 3. Two
tiles per visible draw frame populate one shared atlas. Once complete there
are no more terrain copies. An 8192-by-8192 map uses a 1024-by-1024 RGBA8
atlas: 4 MiB. The temporary tile texture and framebuffer are then released.
The cache is limited to 4096 pixels per axis and needs no rebuilding when
the camera or viewport changes. ActiveFBO preserves the caller's scene target.

The shader samples colour at each fragment's world X/Z. Its overlay is fully
opaque at ground contact and fades out over roughly 12 world units above the
local heightmap, revealing the original rendered material, colour and detail
toward the dune top. The underlying dune stays opaque. It also blends the mesh
normal toward the terrain normal at contact. The transition has a small,
stationary spatial variation. The depth-tested overlay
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
approximately seven texture samples per shaded pixel, including shadows;
non-sand UVs and the upper dune skip these samples where possible.

External tests `terrain_blend_test.lua` and `terrain_blend_gpu.py` cover delayed
real script-header visibility observation, foyer selection, startup without
`GetScriptEnv`, shared state across includes, ordinary-unit exclusion,
duplicate/foreign-piece rejection, cache limits and reuse,
failure cleanup, visibility guards, draw-time rechecks and the on/off switch.
The real shipping GLSL also passes Mesa EGL checks for camera-independent
colour, terrain-relative height, contact normals, original crest material,
gradient compositing over an opaque dune, the sand UV mask,
shadow darkening and no light emission in darkness. These are offscreen and
simulated lifecycle checks, not an in-engine visual acceptance or FPS result.
