# MOSAIC coding style

This document records the project's coding preferences: readable domain names,
local API caches, local decision sets, and less unnecessary work. Apply it to
the code being changed; a style task does not authorize a wholesale rewrite or
the removal of authored content. The detailed [decision-set guide](decision-set-style.md)
and [repository instructions](../AGENTS.md) complement these rules.

## Localize stable functions for speed

Cache frequently used Spring, gl, and Lua library functions in locals within
their owning module or unit-script environment. Use the cached functions
consistently in callbacks and loops. This saves repeated global/table lookups;
it does not make the underlying engine call or GPU operation cheaper.

```lua
local spGetUnitPosition = Spring.GetUnitPosition
local spGetUnitDefID = Spring.GetUnitDefID
local mathMax = math.max
local glTexture = gl.Texture
```

- Reuse an existing alias and its naming convention. Do not introduce a second
  alias for the same function in the same scope.
- Before deleting an apparently unused alias, search for qualified calls below
  it. Replace those calls with the alias when they refer to the same API.
- Declare aliases before their consumers, after the API becomes available, and
  in the correct synced/unsynced environment. Preserve fallback behavior.
- Localize stable function references, not changing results such as position,
  ownership, visibility, health, or game phase.
- Do not freeze replaceable `GG`/`WG` services at file load. Resolve them at the
  appropriate lifecycle point and handle replacement/removal when supported.
- Keep aliases understandable: `spGetUnitPosition`, not `gup`. Retain existing
  readable aliases instead of renaming a whole file for cosmetic consistency.

## Express decisions with local sets and dictionaries

Use a named local lookup set for membership, a dictionary for key-to-value
mapping, and a profile dictionary for related per-kind settings. Use a function
dictionary for exact-key dispatch when signatures and defaults fit. Keep
priority-sensitive branches explicit.

**Prefer game-specific rule dictionaries over a tag cloud.** A named set should
directly encode "this rule applies to these units", following the property-set
and profile patterns in `scripts/lib_mosaic.lua`. The policy's membership should
be reviewable in one place. Do not scatter generic tags over unit definitions
and reconstruct the rule through combinations of those tags at each consumer.

For example, `standoffExemptMilitaryDefIDs` names an actual rule;
`special`, `military`, and `defensive` tags combined differently by several
gadgets leave its membership implicit. Use explicit members or an existing
game-specific set builder with exact semantics. Keep separate dictionaries for
separate rules even if they happen to contain the same units today. This does
not forbid engine-required fields or custom parameters carrying real data;
it specifies how MOSAIC expresses gameplay applicability.

```lua
local evacuationVehicleNames = {
    civilianBus = true,
    refugeeTruck = true,
}

local function isEvacuationVehicle(unitName)
    return evacuationVehicleNames[unitName] == true
end
```

The names above illustrate the pattern; use actual definitions and the exact
membership required by the gameplay policy. Extend the table when adding a
member instead of appending `or name == ...` beside the lookup.

- Construct stable sets once per owning environment, or once after definitions
  exist. Do not allocate an identical table inside a per-frame predicate.
- Match keys to callers. Prefer a precomputed definition-ID set when callbacks
  supply definition IDs. Distinguish it from a name-keyed set in the name.
- Reuse `lib_mosaic.lua` helpers only when their semantics and membership match.
  Do not merge unrelated policies because their current members overlap.
- Treat shared profiles as read-only; keep per-unit mutable state separately.
- Keep live eligibility checks live. A static type set cannot decide current
  health, ownership, range, cloak state, or whether a launcher is ready.
- A lookup must preserve missing-key behavior, exact accepted values, and return
  types. `false` is not `nil`; `0` is truthy in Lua; `value or default` loses a
  deliberate `false` value.
- Sets do not preserve priority or sequence. Preserve ordered arrays, RNG
  consumption, and engine-call order wherever they affect behavior.

See [Decision set style](decision-set-style.md) for profile, dispatch, and
equivalence examples. Ordinary short guards and range checks do not need a
generic rule engine.

## Reduce candidate sets before downstream filtering

**Filter broad sets first using the applicable restriction that eliminates the
most candidates. Pass that reduced set to every later stage.** Start from the
smallest available candidate population that is guaranteed to contain every
valid result, instead of scanning everything and rejecting most of it late.

Here, the biggest reduction means the most selective applicable restriction,
not the lookup table with the most entries. An existing type, team, spatial,
or visibility index can provide that reduction without a full-world scan.

For example, when a visual effect applies only to visible trucks, use the
visible-unit list (with the required visibility semantics), reject non-truck
definition IDs through a local set, then query position, health, piece data,
and shader parameters for the survivors. Do not fetch those values for every
visible building and pedestrian before checking the truck set.

```lua
-- eligibleVehicleDefIDs is constructed once from the effect's exact policy.
for _, unitID in ipairs(visibleUnitIDs) do
    local unitDefID = spGetUnitDefID(unitID)
    if eligibleVehicleDefIDs[unitDefID] then
        -- Expensive live checks and piece queries belong after this reduction.
        updateVehicleEffect(unitID)
    end
end
```

- When intersecting indexed sets, normally iterate the smaller candidate set and
  use constant-time membership checks against the others. Maintain counts if
  needed; do not recount all sets every frame merely to choose a loop.
- Prefer cheap, selective rejection before costly engine queries, allocations,
  sorting, geometry construction, or rendering. Consider both selectivity and
  evaluation cost: an expensive filter is not automatically worth running first.
- Do not construct a fresh intersection table when a guarded loop can process
  survivors directly. Materialize a reduced list when downstream reuse pays for
  its allocation or a stable snapshot is required.
- Apply required validity guards first. Preserve short-circuit dependencies,
  side effects, ordered selection, random draws, and synced determinism.
- A candidate filter must not discard a valid result. Camera visibility is valid
  for many local visual effects, but cannot filter authoritative simulation
  decisions. Spatial queries must include the actual interaction bounds.
- Maintain indexes on creation, destruction, transfer, and reload as applicable.
  Stale indexes are correctness bugs, even when they make a loop faster.

## Make names and structure readable

Use domain terms that explain what a value means: `targetUnitID`,
`militaryDefIDs`, `evacuationCheckpointIDs`, `reloadFrames`, and
`armingDurationMs`. Distinguish unit IDs from definition IDs, frames from
milliseconds, world positions from model-piece coordinates, and squared
distances from distances. Boolean names should read as conditions, such as
`isArmed`, `hasPayload`, or `canEvacuate`.

Keep existing public names and model-piece names compatible. Do not rename a
call-in, RulesParam, command, `GG`/`WG` export, or string-dispatched script
function without checking all consumers. Short `x`, `y`, `z` coordinates and
small loop indices are fine; unexplained abbreviations for gameplay concepts
are not.

Use locals by default, including intermediate results. Globals should be
intentional engine entry points or documented shared APIs. Keep cohesive helpers
small enough to understand, use early returns for invalid/inapplicable cases,
and avoid deep nesting or dense multi-operation lines. Match the surrounding
indentation and line endings; avoid unrelated formatting churn. Comments should
explain a constraint, unit convention, or reason, rather than repeat the code.

## Avoid recurring work without a consumer

- Prefer lifecycle events and maintained active sets over repeated full-world
  scans. A one-time scan for reload recovery is different from a per-frame scan.
- Use existing call-ins before adding new ones. In unit scripts, use bounded
  `StartThread` jobs with `Sleep` for delayed work when appropriate, preserving
  signal/cancellation rules. Never sleep inside a gadget callback.
- Do not add a permanent polling coroutine per unit for something already
  available through events. Judge costs by live instances × wake rate × work.
- Put inactive/empty guards before texture capture, render-target allocation,
  shader activation, and draw submission. Skip a zero-strength effect if that
  path is truly an identity operation and no downstream consumer needs it.
- Cache stable geometry, classification, and uniform locations. Refresh dynamic
  data at the cadence required by its behavior, with explicit invalidation.
- Release owned textures, FBOs, display lists, shaders, particles, and callbacks
  on resize/replacement/shutdown. Remove destroyed-unit entries from caches.
- Keep diagnostics available, but make expensive diagnostics opt-in. Avoid
  per-frame log spam and computing full statistics for one cheap count.
- Prefer explicit feature flags or empty-configuration gates to large blocks of
  commented-out code. Document dependencies and how to reactivate the feature.

## Preserve behavior and validate claims

Unused-looking code may be called through engine call-ins, `CallAsUnit`, a
string-dispatch table, model pieces, includes, `GG`/`WG`, or an external widget.
Trace those paths before declaring it dead. Inspect runtime enable gates as
well as `GetInfo().enabled`: disabled source can still execute top-level code
during loading, and saved configuration may override defaults.

Preserve authored dialogue, procedural alternatives, variation, effects, and
gameplay during a performance refactor. Reducing existing content requires
explicit user approval under [AGENTS.md](../AGENTS.md). Prefer avoiding idle work
over deleting rarely triggered content.

Describe the actual saving: fewer queries, fewer allocations, fewer wake-ups,
or fewer rendering passes. Report FPS or CPU/GPU improvements only when measured
under comparable conditions. Prioritize avoidable scans and passes before tiny
lookup savings, while retaining useful local caches.

Run the relevant existing checks for behavioral changes. Keep tests in
`/home/picasso/MosaicDev/tests/MOSAIC` and authoring/validation tools in
`/home/picasso/MosaicDev/Tools`, following the external runner and suite-pin rules
in AGENTS.md. Documentation-only edits need link/content checks, not new gameplay
tests. Report what was checked and any in-engine validation still outstanding.
