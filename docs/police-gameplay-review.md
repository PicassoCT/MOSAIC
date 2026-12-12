# Police gameplay and plausibility

Reviewed 2026-12-12 against the incident controller, bribery/hostage helpers,
police car script and riot officer script. These are code findings, not claims
about a measured playtest.

## Routine patrols implemented

During normalcy, at most two separate patrols visit passable city blocks. The
first visit starts after 45 seconds; further departures are spaced 90 seconds
apart. A car parks silently, two riot officers exit and walk one circuit, then
return. The car can move on to another block. Water, blocked circuits and
unreachable parking are rejected or time out. New visits stop outside normalcy;
existing foot patrols return. A destroyed car leaves surviving officers alive.

The investigation and hostage dispatchers cannot commandeer these patrols.
They have their own population allowance, route and lifetime. Bribery retains
control of affected officers. Routine cars do not play sirens, start emergency
flashers or run the car script's wandering/riot-deployment behavior. Their fire
state is Return Fire, so an ordinary visit does not start indiscriminate combat.
Boarding is not counted as a police casualty.

## Close passes after a crime

An investigating police car can take one short detour past a cloaked operative
who is moving away from the reported crime. This is a presentation-driven near
miss, not extra police knowledge: it does not expose the suspect, target the
civilian disguise, or update the waypoint as the operative moves. Ordinary
visibility can still interrupt the detour and resume pursuit.

Eligible encounters have a 35% chance, at most once per incident and once every
90 seconds per suspect team. The car must already be nearby. The sampled route
must be on passable land and retain at least 140 units of separation from the
operative's sampled position. A blocked route is skipped; a detour ends after
20 seconds at most. Routine block patrols, hostage cordons and bribed police keep
their separate behavior. The player can continue escaping instead of being
repeatedly steered toward police.

## What already helps the game

- Reports wait eight seconds before dispatch. Cars arrive from elsewhere rather
  than appearing directly on the offender. This gives the player time to react.
- Pursuit requires local distance, visibility and an uncloaked target. Losing
  sight sends officers to the last known location and a finite search.
- Bribes, disguises and hostage roadblocks give alternatives to shooting police.
- Keeping ordinary patrols separate preserves both readable street activity and
  the player's ability to predict an investigation response.

## Recommended follow-up changes, not implemented here

1. **Separate a report from identification.** Damage currently identifies and
   exposes its attacker without requiring a witness. A sound-only report should
   identify a location; a visible witness/camera should be required to name the
   suspect. Otherwise supposedly fallible police still know too much initially.
2. **Tie sirens to each responding car.** Non-routine cars still use the global
   action sound interval, so a distant incident can make an idle car sound urgent.
3. **Do not count ordinary expiry as a casualty.** The general officer destruction
   handler adds escalation when a response unit is removed after its lifetime.
   Routine boarding is exempt now; the broader expiry behavior should also be
   distinguished from an actual killing before tuning escalation thresholds.
4. **Use a warning/arrest progression for lesser offences.** Visible violence can
   justify force immediately. Other reports currently flow into the same attack
   response. Commands, a compliance interval and an arrest opportunity would make
   escalation clearer and create player choices.
5. **Make crisis misconduct legible.** The legacy hit-car riot deployment orders
   its spawned officer to attack nearby Gaia civilians. That is a deliberate
   oppressive behavior, but without an order/announcement it reads like a target
   selection bug. Preserve it as an identifiable crisis policy if desired.
6. **Keep patrols infrequent.** Two armored riot officers are credible for this
   city's tense setting, less so as everyday civilian policing. Adding more
   patrols would also expand Gaia sight coverage and make covert travel harder;
   treat patrol density as a gameplay balance parameter.

Files: `luarules/gadgets/game_police.lua`,
`luarules/gadgets/include/police_patrols.lua`,
`luarules/gadgets/include/police_bribery.lua`,
`luarules/gadgets/include/police_hostages.lua`,
`scripts/Policetruckscript.lua`, `scripts/policescript.lua`.
