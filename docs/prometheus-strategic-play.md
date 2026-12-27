# Prometheus strategic play

Prometheus now runs MOSAIC-specific economy, reconnaissance and tactical managers.
The real controller submits construction, recruitment, upgrade, movement and attack
orders through the authenticated synced bridge. This replaces the old generic
frontline/GANN controller as the default; the legacy modules remain for reference
and their existing regression tests. No unit stats, prices, resource grants or
combat rules change. Runtime skirmish strength has **not** been validated in Recoil.

## Behavior

- Establish safehouses in separate neutral city houses. Respect the game's build
  mask, avoid known threats and keep at least one finished recruitment hub while
  another converts. Do not treat a queued building as a completed hub.
- Compare expansion districts by ground access, entrance count and width, usable
  houses, objective access, travel distance and exposure to known enemy starts.
  Narrow bridge entrances are attractive only when the district has usable
  building capacity. Penalize both nearby infrastructure and accumulated
  investment in the same district, including construction reservations. A strong
  island must not absorb the entire economy. Preserve factory/launcher separation
  and require a shared ground component for their convoy connection.
- Build propaganda income before an assembly. Increase the server target over
  time, rebuild losses, reserve costs within each decision pass, and use existing
  finite cybercrime recovery when funds cannot establish an economy.
- Resolve upgrades from the enabled UnitMorph command descriptor's destination
  texture. A safehouse conversion consumes that hub. Do not send `-serverDefID`
  as if the operative or safehouse could construct a server directly.
- Recruit operative, scout and assassin roles before optional escorts. Replace
  losses but stop at role limits. Hard/impossible: four main operatives, three
  assets, two scouts, two civilian agents and twelve mobile combat units;
  easy/medium: three main operatives, two assets, two scouts, two agents and eight
  mobile combat units. Individual escort types are limited to three.
- Scouts and civilian agents explore different city blocks. Idle main operatives
  scout too, but economy work can reclaim a scouting operative. LOS checks apply
  even to a spectator host. Enemy starting coordinates are known from GameStart
  and inform expansion risk; they do not reveal subsequent enemy positions,
  hidden buildings or the hidden safehouse graph.
- Raid exposed enemy network buildings. Approach cloaked, decloak to attack,
  and preserve an ongoing raid while waiting for its resolution. The existing
  synced raid minigame provides its normal AI fallback placement.
- Assassin assets approach exposed enemy operatives for targeted attacks rather
  than being misassigned to building raids. Anti-air trucks select airborne
  targets and anti-armour gunships select ground targets.
- In ordinary skirmishes start with three attackers per target, use offset
  approaches, prefer valuable low-threat targets, defend a threatened hub and
  withdraw units below 40% health or facing overwhelming visible threats.
- Attack hostile live public objectives and restore friendly destroyed ones.
  New `objective_protagon` and `objective_destroyed` rules expose the same state
  already present in the objective tooltip, without depending on localized text.
- Betrayal rescue retains priority. The strategy cannot commandeer a runner or
  overwrite its reserved receiver. Production intents expire; a failed building
  site is quarantined before a retry rather than trapping the operative forever.
  Prefer sites with fewer failed attempts before comparing travel distance, so
  two nearby failures cannot starve an untested third site. Repeated failures
  double the retry delay from one minute up to ten minutes; successful construction
  clears the site's failure history. Each timeout logs the site and retry frame.

Decisions run once per 90 simulation frames per team. Unit/site iteration is
sorted and no random strategy choice is introduced. Identical observed state
produces identical choices; the AI remains hosted by its team leader client.

Expansion geography is shared between locally hosted teams. The survey uses
terrain-only truck movement probes on a 64-unit grid (coarsened on maps wider
than 10,240 units), with at most 144 probes per frame. District analysis and
cached route searches advance by at most 1,024 cell operations per frame.
Placement remains available while the survey runs. Routes account for bridge
detours once their distance fields finish. This is a strategic approximation:
it ignores dynamic obstacles, and passages smaller than a sample cell may be
missed. Construction retries still handle actual local access failures.
The expansion log reports the selected house, district, entrance count/width
and existing investment. Tuning lives in `configs/prometheus/expansion.lua`.

## Endgame

The strategy evaluates the last eight minutes of observed engagements on its
usual three-second tick. A win adds one, a loss subtracts one. Neither side
can read the other team's inventory or bank balance. The thresholds live in
`luarules/configs/prometheus/endgame.lua`.

**Protagon** enters **close the net** with a positive balance, 12 available
combatants, 8,000 spare material and an active, charged Helion with both
sentries in range. Perimeter construction can continue. Debt, a threat at
home or near the Helion, loss of protection, a negative balance, fewer than
eight available combatants or less than 3,000 spare material ends the push.
A 30-second delay prevents immediate re-entry.

After reserving guards, escorts and specialists, aim for 55% assault, 25%
flank cover and 20% defence. The assault waits for two thirds to assemble.
Wounded units fall back individually. Local opposition can force the group
to withdraw. Launch facilities and payloads come first, then rebuilding
operatives, safehouses, assemblies and income. An investigator can pursue
a production lead. The assault force can approach that block but cannot
fire on a suspect house or a graph position. With no priority leads, use
public buildings and sector visits to alternate sweeps with objective work.

**Antagon** enters **survive and launch** at a balance of −2 or worse with
five or fewer healthy combatants. Restore two Propagators first. Spread
new safehouses across safer districts. Preserve two income servers, skip
optional expansion and use the safehouse's delivery truck menu to pursue
the launch without requiring an assembly. Guards and escorts remain on duty.
After a minimum minute, recover normal play with nine healthy combatants or
a nonnegative balance.

The periodic `tactics` report lists decisions for available fighters. It
counts assignments, not successful hits. The assault count includes members
forming up. Reserved guards and active raids have separate owners.

## Operative routes near water

When scoring raid and assassination targets on separate land components,
Prometheus adds the distance the operative could walk during a minute of
lost cloak. For a new move order it samples the direct approach for water.
Swimming costs about 3.33 times the walking time for that portion, plus
60 seconds for the post-swim cloak cooldown. Shallow wading gets a smaller
five-second planning penalty.

The planner follows the existing terrain distance field toward the goal
and checks shortcuts for dry ground. It can also probe both sides of an
inlet while the survey is warming up. It sends at most eight intermediate
moves before the original destination. If a land route is unavailable or
too expensive, the operative can still swim. Narrow channels, moving targets
and engine path adjustments can change where the unit actually walks.

## Optional electronic warfare

Every strategy pass checks the existing establishment thresholds of 5,400
frames (three game minutes) and two propaganda servers. Both servers, a
faction assembly and a safehouse must be operational. Construction orders,
stunned buildings and safehouses converting into another facility do not
qualify. Debt or a shortfall in the safehouse replacement budget pauses new
orders. Existing construction, passive contacts and committed flights can
finish when the manager pauses.

The economy, security and containment managers spend first. Prometheus
protects their reserves plus the price of a safehouse (2,000 money and
2,000 material). It defers purchases during an attack near home, while a
core upgrade is wanted or when normal production is blocked for funds.
An observed opportunity can justify converting a spare safehouse into an
AI Core (Protagon) or Hivemind (Antagon). With only one safehouse it first
checks that it could afford the extra site and the conversion together.
The seven-minute upgrade uses normal game prices and menus.

Prometheus orders at most one new software unit per minute and aims to keep
one Honeypot and either one ECM or one captured taxi. Enemy software draws
a Honeypot first. It approaches hostile ECMs threatening the network and
otherwise trades with an opposing Honeypot. Conventional units ignore both
software icons. A visible captured enemy taxi counts as an air threat.

An ECM needs both a visible, empty civilian taxi and a visible enemy ground
target. It checks its route against visible Honeypots and leads moving
traffic. It issues Manual Fire only when the taxi is expected to stay in
range through the lock. After the game confirms ownership, the normal
attack order triggers Impact. A visible target stays selected throughout
the approach. The game still decides capture, interruption and damage.

The `electronic warfare` field in Prometheus diagnostics reports the
current decision. Run `tests/prometheus_orders_test.lua` and
`tests/prometheus_ew_factories_test.lua` through the external test harness.

## Trace and diagnostics

`main.lua` resolves the faction from side, startUnit or an existing operative and
initializes `team.lua`. The team schedules betrayal rescue, then `strategy.lua`:
owned inventory/visible contacts -> economy -> reconnaissance -> tactics.
`GiveOrderToUnit` in `framework.lua` returns true for an enqueued order. The
framework batches it into a LuaRules message; its synced receiver verifies the
sender, current ownership and runner restrictions before calling the engine.

New packets use marker 214 with 32-bit unit IDs, command IDs and rounded integer
parameters. Legacy marker-213 packets remain readable. Separate option/count
bytes avoid truncating high IDs, large-map coordinates and custom commands.
Packets remain limited to 8192 bytes and 256 packets per frame. Malformed packets
execute no partial batch. Parameter rounding remains to the nearest world unit.

The first five strategy summaries (30-second intervals) report manager ticks,
queued/rejected submission counts and reasons for strategic waiting. Faction
warnings and each bridge failure reason also stop after five messages by default.
`/luarules prometheus` toggles continued strategy diagnostics.

Synced summaries and public team counters distinguish:

| Counter | Meaning |
| --- | --- |
| `prometheus_orders_dispatched` | Engine API returned success; not proof of completed construction or combat |
| `prometheus_orders_rejected` | Engine returned false/threw, or ownership/leader/runner check rejected an order |
| `prometheus_orders_unconfirmed` | Engine API returned nil; dispatch result remains unknown |

Counters are published every 900 frames. Manager ticks without queued orders,
combined with waiting reasons, separate resource/site/menu/roster waiting from a
missing update loop. Successful packet submission alone is never logged as a
completed game action.

## Verification and remaining acceptance

Run with Lua 5.1 (or `lupa.lua51`):

```
lua tests/prometheus_startup_test.lua
lua tests/prometheus_orders_test.lua
lua tests/prometheus_expansion_test.lua
lua tests/prometheus_betrayal_test.lua
lua tests/civic_objectives_test.lua
lua tests/objective_income_test.lua
lua tests/objective_security_test.lua
```

`prometheus_orders_test.lua` loads real main/team/strategy/bridge code, actual
unit menus/costs and faction morph definitions. Only engine APIs and their
normalized UnitDef representation are simulated. Selected production units must
have actual definitions, not placeholder costs. Scenarios verify both-faction
construction/recruitment/morph dispatch, scouting, raids, LOS privacy, retreat,
resource and missing-menu waiting, bounded logs, two separate three-unit attacks,
stalled production recovery, public objective restoration, full roster limits,
engine rejection, ownership races and high-ID/large-coordinate serialization.
These tests do not simulate navigation, attachment, weapons or raid outcomes.

No Recoil executable is available in the implementation environment. Required
skirmish acceptance for each faction, with a human opponent and normal resources:

1. Inspect infolog: faction resolves once, manager ticks rise and the synced bridge
   reports dispatched orders rather than only successful initialization.
2. Inspect actual unit queues: starting operative builds a legal house-attached
   safehouse; another hub converts to propaganda while recruitment continues.
   Observe attachment survival, sufficient resources and later assembly creation.
3. Observe at least two separated scouts, exposed-network raids and objective
   pressure. Verify attacks cause actual weapon/raid effects, and operators finish
   raids instead of repeatedly resetting them.
4. Damage a squad and attack a hub; observe retreat and defensive response. Kill
   builders and a server; check replacement, stalled-site recovery and no queue
   spam. Try an initially delayed city/operative spawn and a midgame gadget reload.
5. Test fog-of-war, spectator-host and multiplayer command authority. Verify no
   hidden enemy targeting, ownership-race commands or runner interference.
6. Play 15–20 minutes against easy/medium and hard, record outcomes, active
   economy/operations, unit losses and frame time. Confirm the role caps prevent a
   massed attack and evaluate challenge through distributed pressure. Difficulty
   tuning and a claim of competitive strength require these gameplay results.

Advanced orbital interception, launcher/warhead logistics, discretionary bribery,
vehicle theft and active sniper placement are not added to this controller. They
remain future strategic extensions, rather than commands issued without a tested
legal path.
