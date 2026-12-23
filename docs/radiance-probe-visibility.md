# Static wall visibility in local radiance cascades

The local solver remembers whether a building blocks a path between probes.
It still computes light colour, transmittance and the two contributing lamp
records on every refresh. Moving headlights, mobile shadows and changes in
emission use current data. Whole-map cascades keep their existing shaders.

## Check the cache in Recoil

The cache defaults to on for local lighting with paired lamp targets. Use
`/radiancelight detail on` and zoom into a lit street. The camera must be
close enough for a local patch, with the screen centre on the ground.

| Command | Effect |
| --- | --- |
| `/radiancelight cache` | Report the current state or the reason for fallback. |
| `/radiancelight cache off` | Run the ordinary local solver. Keep the allocated targets for comparison. |
| `/radiancelight cache on` | Clear the validity of saved paths and fill them on the next eligible update. |

For a performance comparison, hold the camera steady over the same traffic
and replay segment. Compare the GPU time of the four local cascades and
resolve with the cache off, during the first fill, and after the status
reads `reusing paths`. Repeat in the opposite order. Record frame times
separately. Local lighting normally updates every 0.20 seconds.

Also pan continuously, stop, zoom between patch sizes and destroy a
building in the light path. Check for light leaking through surviving walls
and for shadows left behind by removed walls. When the local patch is out
of range there is no local solve to accelerate.

## What gets reused

- C0 through C2 store four parent directions with four interpolation taps
  each. C3 has no parent. The final resolve shares four receiver paths
  across all angular tiles.
- Separate known and open bits distinguish an untested path from a blocked
  one. A dark tap can become lit later. The shader traces each required
  path on first use and writes its bits in the same pass as the light.
- Two alternating sets of three 256×256 RGBA16F targets and one 512×512
  R16F target cost **4 MiB** total. Each channel stores an exact integer
  from 0 to 255. The local solver reads the old set on texture unit 7 and
  writes the new set through colour attachment 2. There is no extra draw
  or GPU readback in the normal update.
- When the snapped patch moves the ordinary solver runs. The first stable
  update fills paths, then subsequent updates reuse them. A change of
  height band, patch, map dimensions, occupancy texture or geometry in the
  active band resets visibility. This includes edits outside the patch
  because a connector can cross into the whole-map occupancy texture.
- If the extra shaders or targets fail, the ordinary local solver remains
  available. A detected error partway through a cached draw retries the
  whole local solve immediately. The failed cache stays disabled for the
  lifetime of that solver.

## Regression checks

Run these commands from the external `mosaic-tests` checkout with
`MOSAIC_GAME_ROOT` pointing to the game. The GPU check requires a
compatibility-profile EGL context, Python, ModernGL and NumPy.

```sh
bash run.sh -- lua5.1 tests/mobile_radiance_lifecycle.lua
MESA_GL_VERSION_OVERRIDE=3.3COMPAT bash run.sh -- python3 tests/radiance_visibility_gpu.py
```

Append `--benchmark` to the Python command for a synthetic comparison
of uncached, cold and warm solves. Use the same GPU and driver for all
runs and check the reported renderer. The timer excludes scene capture,
simulation, shader compilation, uploads and readbacks. The earlier GTX
1050 Ti results in the sweeping experiment measured a separate offline
prototype with prebuilt masks. Measure this implementation independently.
