# Radiance sweeping at midnight

Measured on 22 December 2026 with MOSAIC `105e0e56`, based on `56738933`.
See [how to switch the global renderer](radiance-sweeping.md).

**Keep cascades as the default.** On a GTX 1050 Ti, sweeping saved about
10 ms per global lighting update in the fixed scene. At five updates per
second that is roughly 50 ms of GPU work per second. During live play the
gain was about half a frame per second in both views. The 32-direction
sweep produced visible spokes around small lights and leaked more light
through diagonal walls. It also left the camera-local cascades in place.

The [camera-local lighting investigation](#follow-up-investigation-into-camera-local-lighting)
shows how reusing wall visibility could speed up cascades.

## What the player sees

The live match continued during the comparison. The fixed comparison held
the simulation at tick 14,401, one tick after midnight, with 560 units.
The camera, lamps and walls were held constant within each fixed view.
The GPU still rendered frames and refreshed the lighting.

| Scene | Global renderer | Frames | Updates | FPS | Mean frame (ms) | P95 frame (ms) | Global solve (ms) | Full refresh (ms) |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Live close | Cascades | 379 | 192 | 9.71 | 103.00 | 137.67 | 11.13 | 59.82 |
| Live close | Sweep | 399 | 195 | 10.23 | 97.76 | 137.10 | 1.13 | 51.64 |
| Live wide | Cascades | 219 | 187 | 5.62 | 177.83 | 217.93 | 11.16 | 62.92 |
| Live wide | Sweep | 238 | 183 | 6.14 | 163.00 | 191.44 | 1.01 | 53.77 |
| Fixed close | Cascades | 437 | 194 | 11.22 | 89.14 | 126.68 | 11.04 | 61.58 |
| Fixed close | Sweep | 473 | 193 | 12.12 | 82.49 | 114.74 | 1.00 | 51.61 |
| Fixed wide | Cascades | 220 | 193 | 5.63 | 177.64 | 216.03 | 11.32 | 65.52 |
| Fixed wide | Sweep | 235 | 192 | 6.04 | 165.48 | 200.59 | 1.01 | 55.07 |

The last two columns are median GPU intervals per update. The full refresh
includes the global solve. FPS uses all retained frame intervals in each
row. P95 is the time that 95% of the frames met or beat.

Live FPS rose 5.4% close and 9.1% wide. Individual windows could favour
either renderer. The close live P95 barely changed. The 91% reduction in
global solve time applied to only one part of the frame.

## Why the hitch moves between frames

The [widget](../luaui/widgets_mosaic/gfx_neonlights_radiancecascade.lua)
targets a 200 ms interval in elapsed time. With the game paused and
cascades active, 184 of 190 gaps between close updates were two or three
frames long. In the wide view 164 of 189 gaps were one frame. A fixed
frame count would miss this pattern.

| Fixed view | Renderer | Frame after an ordinary frame (ms) | Frame after an update (ms) | Swap after an ordinary frame (ms) | Swap after an update (ms) |
| --- | --- | ---: | ---: | ---: | ---: |
| Close | Cascades | 59.7 | 120.7 | 40.2 | 110.7 |
| Close | Sweep | 59.5 | 111.1 | 40.8 | 100.9 |
| Wide | Cascades | 115.5 | 181.9 | 93.1 | 159.0 |
| Wide | Sweep | 117.6 | 172.0 | 94.3 | 149.5 |

These are medians, grouped by the **preceding** frame's update flag.
The swap call is part of the frame interval. It includes driver and
presentation waits. The timing is consistent with the CPU queuing GPU
work and waiting on the following frame. The pattern persisted while
the simulation was stopped. GPU load averaged 99.8–100% in the fixed views.

The first capture grouped everything after the global solve into one
interval. It measured 38.9 ms close and 42.4 ms wide with cascades,
and 38.8 ms and 42.4 ms with the sweep. That interval included local
capture, local propagation, resolve and any fog height work.

## Image quality and correctness

At each zoom, the paired 1024 × 1024 emission inputs and 512 × 512
occupancy masks matched exactly. In both renders all 7,157 occupied,
non-emitting cells stayed dark at a linear luminance threshold of 0.0001.
That test alone misses light that crosses a wall and lands in an open cell.

The wide global field showed stronger contrast under sweeping. Among open
cells with no emitter, median linear luminance fell from 0.00464 to 0.00359
and the 90th percentile rose from 0.01799 to 0.02382. These values describe
the light map before scene shading. Camera-local lighting can mask some of
the difference on screen.

### Diagonal leakage

The [sweep shader](../luaui/widgets_mosaic/shaders/radiancecascade/sweep.comp)
combines the preceding straight and diagonal samples. The diagonal path
can pass between two occupied cells meeting at a corner. An isolated
shader test discarded the diagonal contribution when **both** adjacent
cells were occupied.

| Barrier | Cascades | Sweep | Sweep with corner check |
| --- | ---: | ---: | ---: |
| Straight wall, one cell thick | 0% | 0% | 0% |
| Diagonal wall, one cell thick | 6.97% | 18.32% | 0% |
| Diagonal wall, two cells thick | 0% | 0% | 0% |
| Closed diamond | 2.94% | 24.19% | 0% |
| Axis-aligned box | 0% | 0% | 0% |

Each value is the sum of red-channel light on the far side divided by the
same sum with the wall removed, using the same solver. A white source
covered the 2 × 2 emission texels of cell (251, 256). On the 512² grid
the diagonal wall used `x = z` with `x > z` as the far side. The thicker
wall also occupied `x = z - 1`. The diamond enclosed the source at Manhattan
radius six. The box used the same radius along each axis.

The corner check changed only 0.042% of the saved wide field by summed
absolute luminance difference divided by original total luminance. It
addresses a real leak but explains little of the overall visual change.

### Spokes around an isolated lamp

A white 4 × 4 source centred in an otherwise empty 1024² emission texture
lit an open 512² grid. The test compared cells at radius 40 ± 0.5 around
the centre (255.5, 255.5).

| Method | Brightest / dimmest | Standard deviation / mean |
| --- | ---: | ---: |
| Cascades, GPU | 1.13× | 4.3% |
| 32-direction sweep, GPU | 9.80× | 35.0% |
| 64-direction sweep, CPU reference | 1.50× | 8.1% |

More angles reduced the visible spokes around the isolated lamp. In the
wide city data the mean absolute difference from cascades in open,
non-emitting cells barely moved, from 0.004704 to 0.004696 rounded to six
decimal places. Source sampling, filtering and falloff still differ.
The corner check and 64-direction variant were diagnostic experiments.
Neither ships in this revision. The 64-direction variant has no GPU timing.

### Cross-checks

An independent full-width CPU calculation used double precision, without
the shader's shared rows or strip boundaries. Across both sweep captures
the sum of absolute RGB errors divided by the sum of reference RGB was
below 0.07%. Errors did not concentrate at the 32-cell seams. Replaying
the original shaders on the same GPU reproduced all four saved RGB
outputs exactly. Clearing all inputs after a bright field produced black.
These checks support the implementation of the specified transport formula.
They cannot establish that the lighting model is physically accurate.

## Capture method

- Recoil `105.1.1-3884-gfcf7b17 local/mosaic-icon-atlas`, stripped Linux
  release, no Tracy. GTX 1050 Ti, NVIDIA 580.178.04, OpenGL 4.6.
- One rainy Prometheus versus Prometheus spectator match on
  `MOSAIC_LastDayOfDubai_V3 1`, Arabic culture, 1920 × 1080, VSync and
  sound off. TA camera at (4296, 4200), heights 600 and 2200.
- Four 9.75-second windows per method, zoom and simulation state, cycling
  the order. The 32 windows retained 2,600 frames and 1,529 refreshes.
  Live lighting varied from 63% to nearly full intensity. The fixed scene
  measured 99.99%. Tick 14,400 is midnight on the 28,800-tick lighting clock.
  The earlier 0:45, 15:00 and 34:00 profiling checkpoints were in daylight.
- Allow 3.1 seconds to settle. Exclude first-use compilation, screenshots,
  texture readbacks and the first frame interval of each block. Verify the
  active solver on every update. All requested sweep windows ran on the
  compute path without fallback.
- Collect OpenGL timestamp queries asynchronously around global propagation
  and the atlas refresh inside `DrawWorldPreUnit`. Record frame intervals
  and swap durations around SDL buffer swaps. GPU intervals may include
  dependencies and idle gaps. CPU and GPU intervals can overlap.
- The spectator build menu logged its existing initialization error in
  `gui_buildmenu.lua` at line 937. Results describe one GPU, map and match.
  A moving camera, different weather or a different light distribution can
  change both cost and image quality.

## Follow-up investigation into camera-local lighting

**The most promising experiment keeps cascades.** The current renderer
remembers where the walls are. The prototype also remembers which paths
between fixed lighting samples those walls block. A car can drive along
the street with its headlights on. The amount of light at each sample
changes, but an unchanged wall still blocks the same path between two
fixed samples. The renderer can look up that answer while recomputing
the light and the shadows of moving objects.

A second match used the same build, settings, map and camera targets with
cascades enabled throughout. Additional GPU timestamps separated the
passes inside the broad interval measured above. The simulation paused
at tick 14,402 with 566 units. The close camera covered a 1,024-unit patch
and the wide one covered a 2,048-unit patch.

### Where the time went

Each timing column gives the median GPU time in milliseconds per
refresh. C3 is the farthest cascade. C0 is the nearest. Solve covers C3
through resolve, and local also includes capturing the light sources and
maintaining the local building mask.

| View | Frames | Updates | Capture | C3 | C2 | C1 | C0 | Resolve | Solve | Local |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Fixed close | 207 | 89 | 10.32 | 2.94 | 14.41 | 6.66 | 2.23 | 1.87 | 28.45 | 38.92 |
| Fixed wide | 105 | 89 | 10.36 | 3.08 | 14.95 | 4.67 | 2.22 | 1.99 | 27.17 | 37.71 |
| Live close | 343 | 170 | 9.69 | 2.96 | 13.90 | 6.37 | 1.97 | 1.86 | 27.56 | 37.43 |
| Live wide | 114 | 83 | 9.42 | 2.94 | 15.35 | 4.55 | 1.83 | 1.91 | 27.02 | 36.22 |

The [local renderer](../luaui/widgets_mosaic/include/radiance_local.lua)
already caches its building mask across updates with the same snapped patch,
layer and unchanged building geometry. The renderer reused the mask on
all 431 timed refreshes across 769 retained frame intervals. The camera
settled before timing began, so these counts exclude patch transitions.
Light capture and propagation continued every update. C2 was the most
expensive cascade in all four views.

A schedule that runs half an update on the next displayed frame has a
limited budget. In the fixed close view 86 of 87 gaps between updates
spanned at least two frames. In the wide view 71 of 87 gaps were single
frames. With 5 Hz lighting at about 6 FPS, dividing each update into two
successive frames would require overlapping work, adding latency or
accepting a lower lighting rate. No frame scheduling changes were tested
in the game.

### What can safely be reused?

Separate windows recorded coarse and local emission and occupancy,
emitter anchors, four cascade levels, resolved light, and the paired
source records used for mobile shadows. Each zoom had two runs of 24
consecutive refreshes during live play. This gives 46 adjacent pairs per
zoom. Reading these textures back affected the cadence, so the timing
table excludes all snapshot windows.

Both occupancy inputs stayed identical within each run. Local light
inputs changed in every pair. Small input changes can reach distant
receivers. A dirty rectangle around a lamp would miss some of its light.

| Median change between successive captures | Close | Wide |
| --- | ---: | ---: |
| Simulation ticks between snapshots | 7 | 8 |
| Local emission texels with any change | 0.41% | 0.86% |
| Resolved pixels with a channel change above 0.001 | 51.79% | 18.74% |
| 16 × 16 output tiles containing such a pixel | 76.27% | 30.81% |
| Relative RGB error from reusing the entire previous light field | 11.39% | 8.32% |
| Relative RGB error from reusing only C3 and recomputing lower levels | 3.85% | 5.36% |

For the last two rows the error per pair is the sum of absolute RGB
differences divided by the sum of the current RGB. The replay used the
previous capture from the same camera patch. Even reusing only the
farthest cascade can leave stale lighting. This is a measurement of
changes in the light field before scene shading.

### Reuse visibility through walls

For each local cascade that reads a parent, the
[propagation shader](../luaui/widgets_mosaic/shaders/radiancecascade/propagate.frag)
tests the path from the child probe to the entry point of each contributing
parent ray. The [resolve shader](../luaui/widgets_mosaic/shaders/radiancecascade/resolve.frag)
tests short paths from a receiver to neighbouring probes. These tests read
geometry and grid positions. Light colours, emitter choices and mobile
shadow casters do not decide whether a path crosses a building.

An offline GPU prototype stored 16 visibility flags per texel for C0–C2
in three 256² RGBA8 textures, and four per receiver in one 512² R8 texture.
That takes 1 MiB. It recomputed lighting and both source records on each
update. Only the paths through the static geometry came from the cache.

The unchanged shader replay first reproduced every captured level. Then
the prototype built the visibility cache once at the start of each of the
four sequences and reused it for the next 23 snapshots. Across all **96
captures**, every texel in the four intermediate light textures, four
source textures and both resolved textures matched the recorded data
byte for byte. This covers two fixed patches and the sampled lighting
states. Moving cameras and changing building geometry still need tests.

#### GPU replay cost

Median milliseconds on the same GTX 1050 Ti. Each view used six distinct
snapshots with six timed repetitions each, alternating method order after
warm-up. Timings cover propagation and resolve with textures already on
the GPU. They exclude capture, uploads, validation readbacks, simulation
and the rest of the scene. The cold column times creation of the masks
and their use together, with textures already allocated.

| View | Original | Cache parent paths only | Cache resolve paths only | Cache both, warm | Build masks only | Cache both, cold |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Close | 31.16 | 13.76 | 30.19 | 12.53 | 24.10 | 36.26 |
| Wide | 28.29 | 13.26 | 27.32 | 12.10 | 17.32 | 29.63 |

A warm cache saved **18.63 ms close (59.8%)** and **16.19 ms wide (57.2%)**
per local solve in this replay. The parent paths accounted for most of
the improvement. A cold update cost more than an ordinary solve. With
these medians the first subsequent use recovered that extra cost. A
camera that changes patches every update could lose performance. The
prototype ran outside Recoil. Its effect on live FPS remains unmeasured.

### Next in-engine test

- Keep the existing path during rapid camera motion. Test building the
  cache once the camera settles on a snapped patch. Measure the first
  frame after a pan, zoom, destruction or layer change as well as steady use.
- Invalidate on a change of patch origin or span, layer, grid parameters,
  or **either** occupancy input. A ray can leave the patch and sample the
  whole-map mask. Regional mask repairs also count, even when the
  total building count stays the same.
- Preserve direct lights, moving shadows, emitter anchors and both source
  records. Keep ordinary cascades available on unsupported hardware or if
  texture allocation fails. Test long pans, dense traffic, day transitions
  and building damage before drawing conclusions about live FPS.
