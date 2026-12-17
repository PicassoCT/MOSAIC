# Prometheus production capacity

Production capacity can grow without losing an engagement. Both factions retain
combat-response adaptation, but a separate economic growth level can raise the
same bounded ceilings when there is sustained money and material available.

The initial expansion requires two income servers, an existing assembly, no
collateral debt, and at least 10,000 money / 8,000 materials after strategic
reserves. It unlocks a second assembly and larger military and specialist rosters.
A further 20,000 / 16,000 sustained surplus can unlock the existing maximum of
three assemblies. Purchase affordability, pending orders, reserves and site
selection still govern whether and where the additional facilities are built.

A surplus must persist for 30 simulation seconds when production is busy or a
role ceiling has been reached, or 60 seconds otherwise. Known strategic
production intelligence reduces the observation to 15 seconds and the surplus
thresholds to 75%. This uses the AI's existing information, not hidden enemies.
Spending the investment does not erase the capacity already earned.

Additional assemblies take priority over additional income servers once the
initial production economy exists. Strategic launcher/warhead upgrades retain
priority. Factory and per-unit-type limits use the combined production level;
tactical combat learning keeps its own response tier.

For the next test game, inspect the existing 30-second AI report:
`production_tier`, `growth_reason`, `assembly_limit`, `combat_limit`,
`combat_units`, `producers_busy`, `roster_limited`, and `response_tier`.
A rich undefeated team should reach `production_tier=3`, `assembly_limit=2`
while `response_tier=0`, then order another assembly when a suitable safehouse
and builder are available. Confirm that resources become production and useful
pressure in the live test before making the next release.
