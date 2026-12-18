# Height-aware mobile radiance shadows

Cars and ground vehicles cast oriented box shadows. Pedestrians cast stretched
ellipsoid shadows. The live collision dimensions, model midpoint, collision
offset, interpolated position, and full unit orientation place each proxy. Unit
membership is centralized in `getMobileRadianceShadowTypeTable` in
`scripts/lib_mosaic.lua`; buildings, aircraft, software icons, and hidden operative
models are excluded. The visible civilian disguise supplies its own shadow.

## Lighting path

The camera-local capture writes both unshadowed emission and an emitter
anchor. Attached lamps use their world position. Compact mesh pieces use the
transformed center of their model bounds, up to a 24-elmo world radius.
Larger surfaces such as facades and the shore retain individual surface hits.
The capture stores luminance-weighted horizontal offsets from each texel and
the true source elevation. This keeps half-float coordinates accurate even on
the larger 2,048-elmo patch. The ordinary height moment still feeds the global
solver and the fallback for drivers without the extra attachment.

At each local cascade and at resolve, the shader combines repeated sources
before retaining two contributions. A pair fits into the existing RGBA32F
source texel using quantized world positions and an eight-bit split for each
RGB channel. Static visibility and the radiance carrier use the original
sampling and resolution. A source must pass the same wall and interpolation
tests as its contribution.

The scene pass reconstructs the actual receiver position from scene depth. It
traces a finite 3D segment from the retained source to that receiver through
oriented boxes or ellipsoids. A ray can pass above a car, intersect its side, or
clear the rounded shoulder of a pedestrian. Receiver height changes the result.
Unshadowed radiance remains available for elevated receivers; ground shadows are
not baked into the reused cascade texture.

Direct headlights, police strobes, fire and muzzle flashes share a table of
up to 192 lamp positions and owners in the unused tail of the caster texture.
The first depth pass finds the strongest lamp at each texel. With multiple
local candidates, a second pass ignores that winner and finds the runner-up.
The live half of the source atlas holds both addresses and compressed colors.
If the temporary framebuffer is unavailable, the single-lamp path stays active.

The receiver combines visible taps and ranks the contributions of local
cascade light, live direct light and objective beams together by luminance.
It traces at most two mobile visibility rays per pixel. The strongest gets a
full test. A second source qualifies at 20% of the combined light, with its
shadow fading in from 20% to 25% to avoid a hard threshold. Each visibility
result affects only the associated RGB contribution. The global blend and
the separate window projection stay outside this budget.

An attached lamp exempts its owning unit's simplified proxy, including when the
lamp sits above or outside the proxy. The police roof beacon is above its box;
requiring source containment caused its descending road rays to hit the broad
approximate roof and extinguished most of the red-blue footprint. This is an
explicit approximation: these coarse boxes do not model an attached lamp's
housing or its own vehicle's self-shadow. Exact owner identity limits the
exemption to that one unit. Neighboring units remain blockers at every height,
and unowned lamps receive no owner exemption. A proxy containing a visible
model receiver is omitted to avoid blackening the model. Deferred terrain
inside the same proxy still receives the shadow, including the road just
below the chassis. Depth-only mode cannot distinguish terrain from a model
and retains the containment exemption.

## Bounds and approximation

- The existing camera-local detail region is 1,024 or 2,048 elmos across, with
  its existing zoom hysteresis. Mobile casters are collected from that region
  plus a 512-elmo margin. Strategic zoom retains the ordinary global lighting.
- At most 128 nearby casters are uploaded. A 32 by 32 grid stores up to 16
  candidate indices per cell. A ray visits at most 65 cells, with early exits
  for empty cells, height clearance, and intersections. Over-budget selection is
  stable and prefers nearer units; diagnostic counters expose dropped entries.
- Visibility, position, and orientation refresh every draw. Spatial discovery
  normally scans every three simulation frames and invalidates on unit/LOS
  callbacks, camera jumps, ally/view changes, and paused-camera movement.
- Moving casters do not invalidate static building occupancy or window bakes.
  No per-unit shadow maps or per-frame texture allocations are introduced.
- The original mobile path uses about 18.125 MiB. The optional 1,024²
  RGBA16F anchor target adds 8 MiB and the 512² direct winner plus depth
  targets add about 5 MiB. These allocations are reused until shutdown.
  The scene still uses 16 samplers. Zooming out stops the local work but
  does not release its textures.

The bounded source selection approximates complex lighting. A local emission
texel receiving several additive lights stores their weighted anchor. Where
more than two lamps overlap, the two retained records approximate the split.
A light beyond the camera patch falls back to the coarse emission hit.
Static transport still uses height bands. The two-ray limit applies to mobile
visibility at the receiver, separate from building occupancy and the work of
capturing or propagating the light.

## In-game checks

The feature is enabled by default. These commands support comparison and budget
inspection:

```
/radiancelight shadows on
/radiancelight shadows off
/radiancelight shadows stats
```

At a close camera distance, drive a car past a low light and an elevated light,
walk a civilian through a headlight beam, and fire a tank beside another unit.
Check that ground shadows move each draw, elevated receivers clear low blockers,
and rooftop police lights and muzzle flashes remain visible. Cloaked,
transported, unfinished, and removed units must leave no shadow. The existing
`/radiancelight test on` command supplies full-intensity daytime diagnostics.

For an overlap test, place red and blue lamps on opposite sides of a road,
then move a truck between the red lamp and a patch lit by both. The blue
component should remain visible. Check the same view at both local detail
scales, then disable shadows and zoom out. The road underneath the truck
should stay shadowed in deferred mode.

The external suite's `mobile_radiance_shadows_gpu.py` and
`mobile_shadow_field_lifecycle.lua` cover two-source transport, the brightness
threshold, the lamp table, allocation fallback and road containment.
Automated validation also covers the actual GLSL proxy intersections, emission height
capture, paired cascade/resolve outputs, scene receiver heights, exact owner
clearance, visibility, resource lifetimes, and allocation failures. GPU fixtures
use EGL/llvmpipe in this workspace. They are not an in-game or GTX 1050 Ti frame
time measurement; visual tuning and hardware performance require the game.

## Lighting recovery

The optional mobile shader now has an ordinary scene-shader fallback. A missing
helper or rejected shader logs the actual failure and retains the existing
14-sampler lighting pass. Mobile collection is created only when its shader is
available. A failed mobile constructor, caster update, source capture, or local
detail capture is isolated from global radiance and direct lights; the failing
component is stopped once and its error is recorded in the infolog. Matrix
scopes are unwound before ordinary drawing continues.

All radiance/data capture passes explicitly disable alpha testing. Their alpha
channels encode height, transmittance, or source identity, rather than opacity.
The real Lua 5.1/OpenGL regression in `tests/radiance_capture_state_gpu.py`
demonstrates that inherited alpha testing discards these values without the
guard and preserves them with it. The engine normally starts drawing with alpha
testing disabled; this reproducer establishes a state vulnerability, not the
specific state of an unlogged game session.

The subsequent game log identified a separate startup failure: the mobile and
Light Effects configuration imports inherited `_G`, but Mosaic's LuaUI loader
copies `System` exports into each widget without exposing `_G`. Shared helpers
therefore failed with `pairs` missing. The same import in the city-name widget
failed with `VFS` missing. These imports now inherit their actual calling
environment (`getfenv(1)` in Lua 5.1), while keeping configuration definitions in
their own table. Regression fixtures copy the real LuaUI `System` exports and
intentionally provide no host `_G` fallback.
