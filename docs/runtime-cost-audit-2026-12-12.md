# Optional and idle runtime work — 2026-12-12

Source audit of the working tree based on `bcad5411`, including its uncommitted
changes. Inventoried 107 top-level gadget files and 118 top-level widget files,
then traced promising callback, configuration, rendering, and consumer paths.
This is a focused audit, not a proof that every remaining function is used.
The findings below describe the initial audit snapshot. The follow-up changes
listed here supersede those specific findings; no visual systems were disabled.

## Implemented follow-up

- Removed the legacy Units on Fire widget's `Update` polling. Its optional
  `onFire` hook now resolves LUPS and checks the particle budget only when given
  a nonempty burning-unit list. Existing fire effects remain available. Shutdown
  now checks the actual LUPS reference instead of an unset `initialized` flag.
- HeatHaze remains enabled, but returns before any render work when its strength
  is zero or negative. Positive-strength rendering and pause behavior are retained.
- Other recommendations below, including texture-lifetime repairs, remain pending.

Findings below describe code paths and operation counts, not measured FPS.
`enabled = true` means enabled by default in source; it does not establish that
a module is currently active on a particular client. The inspected infolog
identifies engine `2025.01.6`, but did not establish the active widget list.

## Candidates to disable or gate

| System | Evidence of unused/idle work | Recommended next change | Expected scope of saving |
| --- | --- | --- | --- |
| Thrusters gadget | Its entire unit-effect configuration is empty | Return `false` when the resolved configuration is empty, or default-disable the gadget | Small CPU/callback saving; no current configured effects lost |
| Legacy Units on Fire widget | No LuaUI fire-hook producer found; polls full LUPS statistics regardless | Default-disable after confirming no external caller, or make it event-driven | Avoid statistics traversal and allocations every other Update when LUPS exists |
| Projectile Lups gadget | Only configured weapon is absent from the game's weapon definitions | Gate on the resolved weapon set being empty | Small event-dispatch/bookkeeping saving; no current configured projectile effect lost |
| HeatHaze widget | Runs the full-screen path at zero effect strength | Skip zero-strength rendering; fix texture lifetime and initialization exits | Avoid framebuffer copy and shader pass during inactive periods |
| Sepia Shader Filter | Still renders when its intensity is zero | Skip zero-strength rendering; fix texture lifetime | Avoid render-to-texture/composite work during inactive periods |
| Legacy custom unit shaders | Self-removes on newer engines; older-engine path looks in a directory absent from this checkout | Keep dormant; add an empty-material gate if old-engine support is retained | No ongoing saving when already self-removed; small idle overhead on an empty older-engine path |

### 1. Thrusters: empty configuration, live callbacks

[lups_thruster_fxs.lua](../luarules/configs/lups_thruster_fxs.lua) contains an
empty `tbl`; its example is commented out. The returned definition-ID dictionary
is therefore empty. [lups_thrusters.lua](../luarules/gadgets/lups_thrusters.lua)
still declares itself enabled, registers creation/destruction callbacks, scans
all units on its first `GameFrame`, and runs its frame dispatcher thereafter.
Every third simulation frame it traverses two empty tables. No configured unit
can reach `AddUnit` through `UnitCreated`.

An early `if not next(unitDefs) then return false end` after loading the
configuration would avoid registration while automatically restoring the system
when a real configuration is added. Default-disabling is also possible. This
removes a small idle cost, not a hidden GPU pass. Validate both an empty config
and a populated config if implementing the automatic gate.

### 2. Units on Fire: an unconnected hook with expensive polling

[gfx_lups_units_on_fire.lua](../luaui/widgets_mosaic/gfx_lups_units_on_fire.lua)
registers a LuaUI global `onFire` in `Initialize`. A repository Lua search found
no caller of that LuaUI hook. The identically named functions in corpse unit
scripts are local to those script environments and are not calls to LuaUI.
[game_fire.lua](../luarules/gadgets/game_fire.lua) already emits fire CEGs and
applies damage directly; it does not forward the burning-unit list to this hook.

Nevertheless the widget's `Update` calls `Lups.GetStats()` every other update
once LUPS is available. [GetStats in lups.lua](../lups/lups.lua) visits layer
slots -50 through 50, walks registered classes/units/effects, and allocates an
effect-summary table. The widget only uses the first returned particle count.
The cost grows with unrelated LUPS activity even if `onFire` never runs.

This is the strongest apparently unused polling candidate found here. Confirm
that no external map/widget calls the global before default-disabling it. If
the hook is intentionally retained, acquire LUPS on demand and expose/use a
cheap particle count instead of constructing full statistics. Particle IDs also
accumulate without pruning after effects expire if the hook is used. Keep the
actual synced fire/damage gadget enabled.

### 3. Projectile Lups: unresolved legacy weapon name

[lups_projectile_fxs.lua](../luarules/configs/lups_projectile_fxs.lua) configures
only `cflamethrower`. No matching name was found in the current `weapons/` or
`units/` sources. Resolution through `WeaponDefNames` skips missing definitions,
so this game's configuration resolves to an empty weapon dictionary unless an
external source supplies that weapon.

[lups_projectiles.lua](../luarules/gadgets/lups_projectiles.lua) still registers
projectile callbacks on the synced side and two sync actions on the unsynced
side. An empty set installs no weapon watches itself; callback cost depends on
the events delivered by the engine, including watches installed elsewhere.
There is no full-screen pass or permanent frame loop in this gadget.

Prefer an empty-set gate on both sides after configuration resolution. This
preserves compatibility with a future matching weapon. Do not disable the
whole LUPS service: other cloak, shockwave, and effect consumers exist.

### 4. Heat haze: rendering work when the effect is inactive

In [gfx_heathaze.lua](../luaui/widgets_mosaic/gfx_heathaze.lua),
`calculateHeatHazeStrength` can return zero, but `DrawScreenEffects` only guards
shader availability and pause state. It still uploads uniforms, copies the
screen texture, binds inputs, and draws a full-screen rectangle.
[heatShader.frag](../luaui/widgets_mosaic/shaders/heatShader.frag) also divides
by `10.0 * heatHazeStrength`, so zero is a numerical problem as well as an idle
rendering opportunity.

Recommended fix: return before rendering when strength is zero. Retain the
effect at active strengths. `ViewResize` replaces `screenTex` without deleting
the old texture, and `Shutdown` deletes only the shader; repair that ownership
as part of a follow-up. `Initialize` also continues after requesting removal on
an unsupported map or shader failure, so those branches need immediate returns.

The intended map gate matches `mosaic_lastdayofdubai_v`; this is conditional
content, not evidence that the effect is unused. Verify dawn/night, pause,
resize, unsupported maps, shader failure, and active daytime appearance.

### 5. Sepia: zero-intensity passes and texture lifetime

[gfx_mapSpecificSepiaShader.lua](../luaui/widgets_mosaic/gfx_mapSpecificSepiaShader.lua)
sets intensity to zero outside the daytime interval. `DrawScreenEffects` still
uses the shader, renders into a texture, and draws a screen rectangle. Skip
that path when the effect contributes nothing, after confirming the intended
compositing behavior in-engine. Resize replaces the texture without deleting
its predecessor, and shutdown deletes only the shader.

Despite the name `TARGET_MAPS`, matching `lastdayofdubai` or `tabula` causes this
widget to remove itself. It is active on other map names. Consequently this is
not an expected ongoing cost on a matching Dubai map. Preserve that existing
map behavior during a performance-only change; changing the gate is a separate
visual decision. Test both map branches, daytime/nighttime, resize, and reload.

### 6. PBR and custom materials: distinguish dormant from active

[api_pbr_enabler.lua](../luarules/gadgets/api_pbr_enabler.lua) already has
`enabled = false`. When enabled, it creates the BRDF and environment LUTs,
performs the BRDF pass once, and calls the environment LUT's `Execute` from
`DrawWorldPreUnit`. When disabled through the handler, those initialization and
draw callbacks do not run. Merely keeping these files on disk does not add
their shader passes to each frame.

There **are** PBR consumers in
[1_normalmapping.lua](../materials/1_normalmapping.lua),
[3_features_wrecks.lua](../materials/3_features_wrecks.lua), and
[4_features_trees.lua](../materials/4_features_trees.lua). They directly call
`GG.GetBrdfTexture()` and `GG.GetEnvTexture()`. These dependencies are why the
entire PBR tree should not be labelled unreferenced or deleted indiscriminately.

However, [api_custom_unit_shaders.lua](../luarules/gadgets/api_custom_unit_shaders.lua)
loads `ModelMaterials/`, while this checkout's files are in `materials/`.
No `ModelMaterials/` directory was found in the game checkout. External VFS
archives could still supply it. The gadget also removes itself in `Initialize`
when `IsCurrentVersionNewerThan(105, 500)` is true. The repository's
[version comparison](../luarules/utilities/versionCompare.lua) treats the logged
`2025.01.6` engine version as newer.

On that newer-engine path there is no continuing custom-material callback
overhead after removal. On an older-engine path with no supplied materials,
the gadget would still dispatch `DrawGenesis`, `GameFrame`, and `Update`, query
engine state, and maintain object IDs despite empty material dictionaries.
An empty-material gate is preferable to reviving the legacy loader accidentally.
If the directory is ever corrected, restore or guard the PBR texture providers
at the same time: the material files currently call them without nil checks.

The local `/home/picasso/.spring/springsettings.cfg` still contains
`CubeTexGenerateMipMaps = 1` and `CubeTexSizeReflection = 1024`. Disabling the
gadget does not restore previously written engine settings. Any resulting
engine reflection cost is separate from the disabled Lua callbacks; changing
these settings may affect other rendering. They were not changed by this audit.

## Active features that should not be called dead

- [SSAO](../luaui/widgets_mosaic/gfx_ssao.lua) runs its occlusion/blur/composite
  path from `DrawWorld`. It is a real optional graphics-quality cost. Disabling
  it changes visible shading; it is a useful profiling comparison, not a
  demonstrated unused system.
- [Tank camouflage](../luarules/gadgets/gfx_tank_camouflage.lua) serves tanks and
  the smuggler netting. It scans visible units for candidates before framebuffer
  capture. It has active consumers; optimize candidate filtering if profiling
  warrants it rather than removing the effect.
- [House holograms](../luarules/gadgets/gfx_house_icon_holograms.lua), radiance,
  and objective lighting have explicit gameplay/visual consumers. Rarity in one
  camera view does not prove they are unused across a match.
- [Slow-motion rendering](../luaui/widgets_mosaic/gfx_slowMoShader.lua) already
  skips its draw paths at inactive strength. Its existence alone is not evidence
  of a permanent full-screen rendering penalty.
- Bloom, depth of field, relative unit scaling, and nano spray already default
  to disabled. Their remaining files are not current frame-cost reductions
  merely waiting to be deleted. See the historical
  [disabled-elements audit](disabled-elements-audit.txt) for older findings.

## Verification and recommended order

Verified by reading configurations, callback bodies, loader/version gates, and
searching Lua consumers across the checkout with `rg --no-ignore`. The game's
ignore rules otherwise hide many Lua files. No live GPU capture, frame-time
benchmark, external VFS inventory, or behavioral changes were made.

Start with the empty-config gates and the unconnected fire widget. Then fix
zero-intensity passes and texture ownership while preserving active visuals.
Leave already dormant PBR/custom-material code alone unless compatibility work
is intended. Profile SSAO and other active effects separately as quality choices.

For implementation validation, use the same map, camera, resolution, simulation
speed, and comparable unit/effect counts before and after each change. Record
CPU and GPU frame time separately where available; do not infer FPS gains from
file size or source line count. Exercise reactivation, reload, and cleanup paths
as well as the empty case. Prefer flags or configuration gates over commenting
out large implementations; document any intentional content loss before approval.
