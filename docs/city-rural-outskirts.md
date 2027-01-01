# Rural outskirts

After initial city placement, a supplemental pass adds four civilian houses
as two pairs mirrored through the map centre (180-degree symmetry). This also
runs for map-authored cities. It preserves the original city layout and its
building budget; rural houses are additional plots, not replacements.

Every added house is at least 1,024 world units from existing city houses,
land objectives and the other added houses, with a 384-unit map-edge margin.
Candidate pairs are considered together, preferring locations farther from the
city. Both footprints must pass the existing land, slope and road-clearance
checks, and both must have an engine truck path from the city. Creation is
paired: if the second house cannot be created, the first is removed without
leaving reconstruction rubble, then another pair is tried.

These are the existing culture-appropriate ordinary houses, retaining their
procedural model variation. They get rural ground decoration and are exempt
from initial ruin/arcology substitution. Their positions have no independent
jitter, and pair facings differ by 180 degrees. They participate in addresses,
traffic routes, safehouse occupancy and the existing destruction/rebuilding
lifecycle. Reconstruction retains their rural status.

The pass runs once. Reloading does not duplicate houses or replace ones lost
later in play. Its count is excluded from the city's normal plot budget on
reload. Selection uses no additional global random draws; house assembly
continues to use the usual model variation.

Settings are in `luarules/configs/city_rural_outskirts.lua`. The candidate grid
and path checks are bounded. Maps without two suitable reachable pairs report
`insufficient-valid-pairs`; the pass never forces houses into water, cliffs,
roads or the dense city just to reach four. Look for `[MOSAIC countryside]` in
the log, or `mosaic_city_rural_plots` and `mosaic_city_rural_status` game rules.

External tests `city_rural_outskirts_test.lua` and `city_reload_test.lua` cover
pair symmetry, spacing, rectangular/blocked maps, connectivity rejection,
creation rollback, authored maps, separate budgets and reload persistence.
