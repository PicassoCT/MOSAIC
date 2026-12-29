# Terrain runoff in the rain shader

Hydraulic runoff is enabled by default on this branch. It uses Recoil's
global `$heightmap` for drainage and keeps the seeded split-and-rejoin
channels for close views. All water here is a local visual effect. The
heightmap, pathfinding, units, roof effects and ocean renderer are unchanged.

## Inspect a storm

1. On a dry map, aim at a valley or a hollow with a low outlet. Enter
   `/Weatherman on` and let the game run for 20–30 seconds.
2. Use `/rainview flow` to see the coarse field. Red increases toward +X
   and green toward +Z. Both scale with discharge. Blue shows water depth.
   Look for tributaries feeding the valley and pools growing behind sills.
3. Use `/rainview runoff` to inspect the combined channel and pool footprint.
   Pan away and back. The simulation includes terrain outside the camera.
4. Use `/rainview off` to restore shading. Compare with `/rainflow off`
   for the previous local channels. `/rainflow on` starts a fresh hydraulic
   field and retains the current rain intensity and wetness.
5. Use `/Weatherman off` to restore natural weather. When rain stops, residual
   water drains and infiltrates. Truly flat terrain without incoming flow
   should show puddles and impacts without a preferred stream direction.

## Water transport

`rainHydraulics.frag` adapts the virtual pipes in Jákó and Tóth's
[Fast Hydraulic and Thermal Erosion on GPU](https://doi.org/10.2312/EG2011/short/057-060).
It models the water transport stage only. Each tick uses two GPU passes.

1. Sample current terrain elevations at cell centres. Compare **ground plus
   water depth** across each of the four faces. Dampen previous outflow,
   accelerate down the pressure gradient and scale total outflow to at most
   80% of the available water. A filled depression can overtop its rim.
2. Gather matching neighbour outflows, subtract outgoing water and apply
   infiltration. Average opposing face transfers to obtain signed discharge.
   Smooth the vector before normalization so opposing currents cancel.

Map edges are closed. Cells at or below sea level absorb water. Each tick
adds up to 0.005 depth units of rain and removes 0.83% of the resulting
depth. These are visual tuning parameters. A uniformly wet plane remains
below the 0.62-unit threshold where low areas start to join into pools.

The rain pass samples the latest RGBA16F field on texture unit 6, using
world XZ divided by map size. RG gives the signed unit direction, B gives
a bounded discharge factor and A stores the retained depth. The renderer
blends two fixed, signed world projections with the local geometric slope.
Discharge widens the seeded 32-unit channels and affects foam and spray.
In flooded channels, two overlapping animation cycles carry glints along
the current. Still pools retain broad reflections and impact ripples.
The normal shoreline fade and scene-depth rejection apply to the result.

The procedural channel network in `surfaceWater.glsl` supersedes the
older baked bank atlas. The legacy `terrain-runoff.png` and its generator
in `tools/rain/` remain available. No atlas rebuild is required.

## Timing and cost

`include/rain_hydraulics.lua` uses a fixed 10 Hz clock with at most three
live ticks per draw. Pausing freezes transport. Long stalls drop excess
time. The grid targets 16 world units per cell and scales both dimensions
together to fit 384 × 384. Four half-float textures for the two pairs of
buffers use at most 4.5 MiB. The field survives viewport and quality changes.
Dry weather releases it after the wetness fade. A missing heightmap, shader
or offscreen target falls back to local channels. Toggle the effect off
and on to retry.

The existing wetness envelope has 8-second fill and 35-second drain time
constants. Crest motion integrates speed independently of changing rain.
`/rainsnap` pauses the live field and uses a separate temporary field
(up to another 4.5 MiB). Each successive wet level advances exactly 40
ticks, with no extra ticks for additional images at that level. Completion
and cancellation discard the temporary field.

The grid cannot resolve obstacles smaller than a cell or buildings absent
from the heightmap. Water shades existing surfaces without displacing their
geometry. For regression checks, run the external suite described in
`AGENTS.md`, especially `rain_quality_gpu.py`, `rain_network_gpu.py`,
`rain_flow_regimes_gpu.py` and the shore visibility and cutoff probes.
Use the storm sequence above to check appearance and frame time in Recoil.
