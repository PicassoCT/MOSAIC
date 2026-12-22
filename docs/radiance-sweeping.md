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

## Compare the two solvers

See the [midnight benchmark and visual diagnostics](radiance-sweeping-results.md)
for measured timings, diagonal light leaks and directional artefacts.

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

Eight octants each carry four directions. Each step interpolates the previous
column's straight and diagonal neighbours independently per direction. A dark
occupied cell stops transport. An emitting surface sends its own light onward.
A rectangular map changes the angular weights, slopes and step lengths.
Transmission falls exponentially to 5% at the usual 85-cell cascade range
on the shorter axis. This is a tuning choice. Expect differences in falloff,
softness and directional banding, especially around isolated lights.

One dispatch advances 32 columns. Each 64-lane group owns 32 rows and
recomputes up to 32 adjacent rows to satisfy diagonal dependencies in shared
memory. The two edge banks alternate between strips so adjacent groups
cannot overwrite data still in use. The first strip begins in darkness on
every solve. One 2048 × 1040 RGBA16F texture holds the eight weighted fields
and both banks, adding 16.25 MiB while active. Existing cascade resources
remain available for fallback.

Each band uses 16 sweep dispatches and one resolve. A separate preview
target needs one additional resolve. The resolve sums the eight fields,
masks dark walls, preserves surface emission and writes alpha 1 into the
existing RGBA16F output. No CPU readback or previous-frame history is needed.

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
