# Environmental close combat

Live close-combat arenas now seek nearby building walls and stationary civilian
vehicles. The victim is turned toward the surface, the attacker drives them
into it, and both continue through a braced recoil and recovery before returning
to the existing fight repertoire. Wall impacts use a backward shoulder/back
reaction; vehicle impacts use a forward folding reaction. The exchange retains
the attacker's character tempo and uses one frame clock for impact timing.

The arena controls its own translation during the encounter. Each movement
segment is swept against nearby physical collision bounds expanded by the
animated fighters' body bounds. It also corrects overlap caused by a changing
pose. This works even for city houses that deliberately do not block normal
traffic. Body bounds exclude weapons and hidden model variants, and attachment
transforms account for the engine's delayed passenger-position update.
Short, capped pose prediction reserves clearance during fast body rotations.

House bounds use a shared spatial index refreshed once per second; nearby
vehicles and other static buildings are checked from a local spatial query.
Vehicle contact is cancelled if the vehicle moves, turns substantially, or is
destroyed. Neither the vehicle's orders nor its health are changed. A contact
cooldown and retreat prevent the arena from repeatedly playing the same slam.
Map edges, water and abrupt ground-height changes also stop arena travel.

These are paired animations with collision constraints, not ragdoll physics.
Existing fight health drain and winner/weapon restoration remain unchanged;
surface impacts do not add a second damage source. Existing ordinary exchanges
and authored fight variations remain reachable.

The visible surface follows the unit's collision envelope. A building or car
whose collision volume differs from its rendered mesh may need that volume
tuned for a closer-looking impact. The separate `combat_motion_test` remains a
stationary animation catalogue; environmental contacts run in the live arena.

Validation covers swept/rotated obstacles, asymmetric body bounds, terrain and
map limits, both victim slots, shared timing, target removal and recovery. The
native headless probe checks animated body clearance and wall/car exchanges;
rendered review is still needed for visual tuning, including brief overlaps
between transport updates.
