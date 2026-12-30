# Burning car: one broad upward FlamePainter flame

To inspect `vehiclecorpse`, start a fresh game. Spawn on dry open ground with `/cheat 1`, then
`/give vehiclecorpse`.

The car script still does not emit recurring SFX 1025 (`custom:flames`). The
initial explosions, falling debris, smoke/ash
calls, and randomized burn/wreck lifetimes are unchanged. The LOS-scoped
`mosaic_fire_broad=1` opt-in replaces the obsolete `mosaic_fire_flames` count.
The emitter piece and expiry parameters keep their existing meaning.

The client reshapes the existing car ribbon into one broad upward column:
90 elmos long, 20 wide, direction `{0,1,0}`, speed 3, curl 0.28, wind influence
0.18, and trail time 0.7. Four internal mesh strands provide detail within that
single emitter; there are no offset sibling flames. Flame emission is
`{3.5,0.35}` and source-glow alpha is 0.55. The original interpolated anchor,
stable per-wreck seed, colours, and end-of-burn fade are retained.

One radiance light keeps its previous position, strength, radius, colour and
flicker. Flame size does not enlarge or brighten that light. Each burning car
now reserves one ribbon rather than three. The removed sibling fanout no longer
queries vehicle heading. `extraFlames` remains in use for Cinder side streamers;
the existing light and renderer budgets are unchanged.

Tank wrecks keep their cook-off jet and 1.5-scale ribbon. The burn gadget
applies damage and panic while LuaUI draws flames from the visible burn
snapshot. A Molotov hitting an already burning wreck uses the existing
emitter. Once that emitter expires, any remaining burn follows the ordinary
unit glow path.

Checks: `texlua tests/vehicle_wreck_flames.lua` and
`texlua tests/combat_effect_events.lua`. The first runs the actual car script and
combat collector with unrelated modules isolated; the second runs the actual
combat event bridge and both wreck scripts. These are Lua/source regressions,
not Recoil visual or target-hardware performance acceptance. In-game, inspect
one broad upward flame, preserved smoke, normal burnout, and an unchanged tank
wreck. Check a second wreck inside a Molotov spill for overlapping fire effects.
