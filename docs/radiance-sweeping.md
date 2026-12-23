# Experimental city-wide Radiance Sweeping

MOSAIC starts with radiance cascades. The switch affects the global light
field and its preview for the current widget session. Reloading LuaUI restores
cascades. No synced game state or map data changes.

| In-game command | Effect |
| --- | --- |
| `/radiancelight sweep` | Print the active global solver, OpenGL version and three LuaUI bindings. |
| `/radiancelight sweep on` | Compile and run the sweep on the next atlas refresh. Look for the activation message. |
| `/radiancelight sweep off` | Restore global cascades and release sweep resources at the next refresh. |

The widget forces a refresh when switching. A missing API, shader compilation
error, allocation failure or Lua exception during dispatch logs a reason and
runs the existing cascades in the same refresh. Use the on command to retry.
A driver that silently produces bad pixels may still need a manual switch back.

## Shared cascade optimizations

The [local visibility cache](radiance-probe-visibility.md) defaults to on
with either global solver. It reuses wall tests within a stable camera
patch and recalculates light and lamp positions on every refresh. Changing
the global solver keeps the local cache warm. Moving to a different patch
or editing a wall in the active height band resets the cache. At strategic
zoom there is no local patch to accelerate.

The sweep moves light between adjacent cells, so it has no parent-probe
paths to cache. It uses the same building mask as global cascades. At
unit gain the world and preview share one resolve even with `MosaicFBO`
disabled. The local cache adds 4 MiB once allocated, bringing the two
features to 20.25 MiB of extra texture storage while both are allocated.

To compare the global solvers, leave the cache setting unchanged. To time
the local improvement, leave sweeping on, zoom into a lit street and use
`/radiancelight cache off` and `/radiancelight cache on`. Check
`/radiancelight cache` for `reusing paths` before timing the warm case.

The eight-frame shader test matched the local cascades from `master`
(`a1ed9649`) byte for byte across 80 light and lamp outputs. It covered
moving lamps, edits to both wall masks and a change of patch. The
[synthetic benchmark](radiance-probe-visibility.md#regression-checks)
on eight llvmpipe threads took 581 ms uncached, 573 ms on first fill
and 331 ms with a warm cache (medians of 12 draws per mode). These
software timings cover local propagation and resolve only. Measure
the combined effect on frame time in Recoil with a fixed replay.

## Compare the two solvers

The [midnight benchmark and visual diagnostics](radiance-sweeping-results.md)
cover the original sweep at `105e0e56`. The [revised shader comparison](#revised-shader-comparison)
below uses the same lamp and wall tests.

1. Use the same nighttime replay and camera at strategic zoom. Choose a lit
   street with a solid wall, a narrow gap and a small bright source. Check
   the initial image, enable sweeping and switch back. At close zoom the
   camera-local field can hide most of the global difference.
2. Use `/radiancedebug propagation` and `/radiancedebug on` to compare the
   emission, occupancy and resolved textures. Look for light crossing walls,
   streaks on diagonals, missing tiny lights and seams every 32 cells. Use
   `/radiancedebug off` before measuring.
3. For timing, keep the scene and preview at the same height. A separate
   preview band triggers another solve. Exclude first-use compilation and
   compare GPU times on atlas refresh frames as well as overall frame times.
   The global atlas normally updates five times per second.
4. Zoom in and drive a car past a lamp. Check that the camera-local
   height-aware shadows, direct beams and live headlights still work. Check
   a rainy or foggy scene too. Both consumers borrow the global result.

## Implementation

[Jason McGhee's Radiance Sweeping](https://jason.today/radiance-sweeping-post)
inspired this implementation. The compute pass samples the existing 1024²
linear HDR emission atlas at 512² cell centres and uses the matching 512²
occupancy band. The camera-local cascade solver retains its two source
positions for mobile shadows. Window projection and direct lights keep their
own passes.

Each octant carries two interior directions and two boundary directions.
Each step interpolates the previous column's straight and diagonal neighbours.
A single occupancy gather checks the receiver and both sides of the diagonal.
Two touching walls close that path. An emitting wall can still send out its
own light. Open cells exchange a small amount of light between adjacent
directions. The exchanges conserve the sum in each colour channel. Sampling
and transfer weights were tuned on small lights at radii from 7 to 85 cells.
World-space angular coverage and step lengths account for rectangular maps.

One dispatch advances 32 columns. Each 64-lane group owns 32 rows and
recomputes up to 32 adjacent rows to satisfy diagonal dependencies in shared
memory. The two edge banks alternate between strips so adjacent groups
cannot overwrite data still in use. The first strip begins in darkness on
every solve. One 2048 × 1040 RGBA16F texture holds the eight weighted fields
and both banks, adding 16.25 MiB while active. Existing cascade resources
remain available for fallback.

Each band uses 16 sweep dispatches and one resolve. A separate preview
target needs one additional resolve. Transmission falls to 30% at 85 cells
on the shorter axis. The resolve mixes 42% of the incoming light with 58%
local emission before applying a five-cell tent filter that stops at walls.
It restores the original emission as a per-channel lower bound and writes
alpha 1. This separates the immediate glow from the longer-range spill.
The filter uses 6,400 bytes of shared memory per resolve group. Texture
allocation and dispatch counts are unchanged. There is no frame history,
CPU readback or per-light loop.

## Revised shader comparison

The original sweep, revised sweep and global cascades ran on the same
inputs with OpenGL 4.5 on Mesa llvmpipe. These are synthetic light fields
before scene shading. The original GTX 1050 Ti city captures were unavailable.

| Test | Cascades | Original sweep | Revised sweep |
| --- | ---: | ---: | ---: |
| Isolated lamp, brightest / dimmest at radius 40 | 1.13× | 9.80× | 1.16× |
| Lamp, standard deviation / mean at radius 40 | 4.24% | 34.98% | 3.35% |
| Lamp, mean linear intensity at radius 40 | 0.002097 | 0.002128 | 0.002055 |
| Light across a one-cell diagonal wall | 6.96% | 18.32% | 0% |
| Light outside the closed diamond | 2.95% | 24.19% | 0% |

The tests use the [original fixture definitions](radiance-sweeping-results.md#image-quality-and-correctness).
Both wall orientations still transmitted light through a one-cell opening.
Moving the source and walls by 21 and 29 cells across strip boundaries
changed the aligned RGB field by under 0.01% in summed absolute error.

Six additional layouts compared mean absolute linear luminance error
against cascades on open, non-emitting cells. The error fell by 19–24%
in three sparse layouts with 50 lights and 300 blockers, and by 55–58%
in three denser street grids with coloured signs, walls and gaps. Each
set included a 3:2 map. Small bright sources can still have stronger cores
and a different falloff than cascades. The two solvers remain distinct.

| Median time per global solve, software rendering | Cascades | Original sweep | Revised sweep |
| --- | ---: | ---: | ---: |
| Sparse layout | 75.35 ms | 33.06 ms | 38.58 ms |
| Dense layout | 89.82 ms | 31.31 ms | 35.75 ms |

The timing run used eight llvmpipe threads, one warm-up per solver and
36 measured solves per method per scene. All six method orders ran six
times. Timings bracket shader submission and completion with `glFinish`,
excluding uploads and readbacks. The revision retained 87–92% of the time
saved by the original sweep in this test. Recheck the original nighttime
replay on the GTX 1050 Ti for GPU timings and game frame rates.

## Local Recoil compatibility

Upstream Recoil already exposes the required calls. Check the output of
`/radiancelight sweep` first. All three bindings should print `function`.
The actual compile and first dispatch happen on `/radiancelight sweep on`.
A context below OpenGL 4.3 cannot run these GLSL 4.30 shaders as written.
If the local fork lacks a binding, compare the following upstream code at
`5dc5e16a47` before making any engine changes.

| What the widget uses | Where to check or backport |
| --- | --- |
| `gl.CreateShader({compute = source, uniformInt = samplers})` | [LuaShaders.cpp](https://github.com/beyond-all-reason/RecoilEngine/blob/5dc5e16a47d750e2602aa0d01e4f17a9fedf3c79/rts/Lua/LuaShaders.cpp#L646-L790) compiles and links a compute-only program, then applies sampler assignments. |
| `gl.BindImageTexture(0, texture, 0, nil, access, GL.RGBA16F)` | [LuaOpenGL.cpp](https://github.com/beyond-all-reason/RecoilEngine/blob/5dc5e16a47d750e2602aa0d01e4f17a9fedf3c79/rts/Lua/LuaOpenGL.cpp#L5269-L5404) resolves the Lua texture name, checks access and format, and binds mip 0. Use read/write for scratch and write-only for output. Release with `gl.BindImageTexture(0, nil, nil, nil, nil, GL.RGBA16F)`. |
| `gl.DispatchCompute(x, y, z)` and `gl.MemoryBarrier(bits)` | [LuaOpenGL.cpp](https://github.com/beyond-all-reason/RecoilEngine/blob/5dc5e16a47d750e2602aa0d01e4f17a9fedf3c79/rts/Lua/LuaOpenGL.cpp#L3083-L3134) validates group counts and forwards the calls. The widget uses explicit barriers so the optional fourth dispatch argument is unnecessary. |

For a fork missing these functions, also check the [LuaOpenGL declarations](https://github.com/beyond-all-reason/RecoilEngine/blob/5dc5e16a47d750e2602aa0d01e4f17a9fedf3c79/rts/Lua/LuaOpenGL.h#L250-L280),
[Lua registration](https://github.com/beyond-all-reason/RecoilEngine/blob/5dc5e16a47d750e2602aa0d01e4f17a9fedf3c79/rts/Lua/LuaOpenGL.cpp#L430-L455) and
[GL constants](https://github.com/beyond-all-reason/RecoilEngine/blob/5dc5e16a47d750e2602aa0d01e4f17a9fedf3c79/rts/Lua/LuaConstGL.cpp#L598-L630). Preserve the engine's draw
and texture checks. The widget uses an image-access barrier before scratch
reuse and between strips, a texture-fetch barrier before resolve, and
texture-fetch plus framebuffer barriers before downstream sampling or FBO
reuse. Rebuild the local engine, check the three bindings again and repeat
the comparison above.
