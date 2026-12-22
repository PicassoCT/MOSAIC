# Radiance sweeping at midnight

Measured on 22 December 2026 with MOSAIC `105e0e56`, based on `56738933`.
See [how to switch the global renderer](radiance-sweeping.md).

**Keep cascades as the default.** On a GTX 1050 Ti, sweeping saved about
10 ms per global lighting update in the fixed scene. At five updates per
second that is roughly 50 ms of GPU work per second. During live play the
gain was about half a frame per second in both views. The 32-direction
sweep produced visible spokes around small lights and leaked more light
through diagonal walls. It also left the camera-local cascades in place.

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
