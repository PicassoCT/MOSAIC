# Operative swimming and scanner reports

Assets, investigators and propagators cannot cloak or use a civilian disguise
in water. Entering swimming depth (more than eight world units below the water
surface) arms a 60-second cloak cooldown, starting when the operative leaves
the water. A longer swim still incurs a full minute after exit. Shallow wading
blocks cloak while in water but does not itself arm the swimming cooldown.

The unit scripts and engine cloak/command gates share the wet state and expiry
through `swim_cloak_pending` and `swim_cloak_until` unit rules parameters.
These are written on entry/exit only and survive Lua policy reloads. Simulation
frames determine expiry, so pausing also pauses the cooldown.

Beginning a swim publishes “Figure entered water to swim” on the police scanner.
The report stores the sampled entry location, with no swimmer identity or live
tracking. It does not create a crime, exposure or police pursuit. Continued
swimming, shallows and temporarily suspended stroke animations do not repeat
the report; leaving the water and swimming again creates a new event.

After the ordinary eight-second report delay, police reuse the closest available
`house_spinner`, or dispatch that existing unit type from a remote city location
if none is free. At most two water searches are pending/active, within the normal
police population limit. Reports within 240 units of an existing search merge.
The spinner hovers near the fixed entry point for up to sixty seconds. At night,
the existing Night widget's cone and surface-pool geometry illuminates that
point, including when modern vehicle headlights are enabled.

Nearby violence, a bomber charge or hostage killing within 1,200 units takes
priority: the spinner releases its hover and joins ordinary police pursuit.
It investigates the incident location and only attacks a suspect under the
normal visibility rules. Neither reassignment nor another swim resets its
ordinary randomly selected one- or two-minute service lifespan.

At service expiry, the spinner abandons its assignment, holds fire and returns
to the nearest available authored VTOL pad. It aligns above the roof and descends
vertically onto the live pad-piece position, then retires after touchdown. Pad
reservations prevent civilian flights from selecting the same pad. Missing or
destroyed pads cause a retry; captures and aircraft crashes relinquish scripted
control. Service retirement does not count as a killed officer.

External tests: `operative_swimming_test.lua`, `police_response_test.lua` and
`police_scanner_test.lua`. These check transitions, cooldown boundaries, direct
and automatic cloak requests, disguise guards, fixed report coordinates and
scanner navigation. In-engine animation and visual checks remain necessary.
`police_water_search_test.lua`, `police_spinner_lifetime_test.lua` and
`police_spinner_searchlight_test.lua` cover reuse/interruption, normal lifespans,
real pad landings and the production night drawing path. The response test also
exercises a real gadget dispatch from swimming to a nearby visible attacker.
