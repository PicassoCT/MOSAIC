# Combat motion preview

In a new developer game, use `/cheat` and `/give combat_motion_test`.
The invisible arena creates its own actors and repeats:

1. Civilian cover-running: unarmed, rifle-carrying, then Molotow-carrying;
   each takes four short strides out at 1x and back at 1.6x.
2. Three civilian Molotow throws: wind-up, forward stroke, release and recovery.
3. Paired civilian struggle: the seven shared exchanges plus elbow checks,
   resisting chokeholds, body throws, heavy hooks and driving kicks, both roles.
4. Paired operative-asset struggle: the same exchanges plus the original
   authored `FIGHTING` animation, both roles.
5. Paired propagator survivor struggle, including a rough head check.
6. Paired investigator military struggle, including a close knee check.

For immediate review of the new procedural duets, use
`/give combat_motion_test_parametric`. It starts with the firearm disarm, then
the variable strikes, body checks, ground attacks and travelling exhausted
clinch, for each of the four character rigs. The original test retains its
complete sequence above and also includes the new moves.

`animations_melee_parametric.lua` adds a slipping straight, raking body hook,
driving palm, body-check assault, grounded body kick and elbow drop. The arena
chooses the lead side, intensity, arc, exhaustion and shared tempo once per
exchange. Hand/boot targets follow the partner's live head or torso; measured
two-link chains clamp unreachable positions rather than stretching limbs.
Targets update every three source frames only while that exchange is active.
The defender's recoil starts at contact on the same absolute frame clock.

The body check prefers the heavier actor; equal-mass preview partners take
turns. Relative mass and exhaustion determine drive and resistance. Shoulder
contact leads to a contested push, shared fall, grounded kick, elbow drop and
the existing ground struggle/recovery. Weapon-loss rules still apply.

Exhausted clinches move the arena through the environment collision helper:
long sideways stumbles, reversals and renewed surges while the pair remains
coupled. This is the preview phase with the most arena travel. Buildings,
parked cultural trucks, terrain and map edges constrain that movement, and
interruption releases movement ownership. The new duets remain preview-only.

Propagators hunch into a wider, ragged guard, favour shoves and clinging
exchanges, and show larger loss-of-balance reactions. Investigators retain a
more stable guard and favour direct combinations, checks and off-balancing.
Assets use tighter turns and quicker exchanges. All three still recoil,
scramble and cling when under pressure; training does not remove desperation.
The ordered preview sequences retain all seven ordinary exchanges and each
operative's original fight variation. In live arenas, identity weights the
choice of existing exchanges without removing any move or allowing immediate
repeats. Both partners share the attacker's tempo so reactions stay in phase.
Exchange playback is 25% faster: civilian 1.25x, survivor 1.275x, military
1.40x and asset 1.60x. The same tempo drives paired preview carrier movement.
The live operative banks also receive the character-specific posture and
arm-direction treatment. The extended ground/heavy-impact demonstration is
still preview-only; these changes do not replace the live arena controller.
Live arenas additionally support [wall and vehicle contacts](combat-environment.md).

Each pair starts with its actual firearm props visible: a gun/rifle and a
pistol where present. Both rush together; the contact sequence knocks the
props out as native falling model pieces. Loss persists through all animations
and recoveries within that encounter. On resolution the winner keeps a held
weapon, or regains its starting firearm if it was disarmed. An interrupted
encounter uses the same explicit resolution; late drop callbacks cannot disarm
the winner afterwards. The preview shows the armed winner before its next group.
The live operative controllers also restore the surviving unit's firearm when
the arena disappears after a win or external intervention. The asset's delayed
pistol drop is tied to that encounter rather than unit creation.
Resolution now eases the winner into a guarded pose and settles the loser on
the ground. It does not reset either body to the bind pose. Ground-support
updates stop two seconds after resolution, including interrupted previews.
The propagator's two weapon props are scaled to 65% at their hand attachment;
their existing muzzle children follow the same transform.

Knife exchanges depend on an actual knife piece in the model. A retained
knife can be drawn after the firearm is lost. Both armed and mixed pairs use
blade pressure/evasion clips and changes of distance, then weapon-loss beats.
The remaining blade can be lost during the ground struggle; the next ground
key changes to unarmed animation without resetting the exchange. A model
without a knife does not receive an invisible knife or perform blade attacks.
The currently installed `civilian0_western.dae` and `operative_asset.dae`
expose no named knife piece. The source investigator pack contains a knife
asset, but its installed DAE also needs a separately addressable knife piece
before it can demonstrate these branches. Both-knife and mixed inventories
are exercised with explicit knife pieces in the external regression fixtures.

Console messages and the stage's public `combat_motion_phase` rule identify
each case. Major groups have five-second holds. Within a fight, exchanges chain
without standing resets: the free hand stays engaged, the other fighter
resists and counters, and the pair circles and rocks together. A contested
exhausted clinch after the ground exchanges gives an uneven breathing lull;
neither actor releases its guard. A denied separation restarts the exchange.
The attacker closes to contact before recoil starts. Chokeholds alternate
resistance; throws lead into sustained dirt fighting and a separate recovery.
Ground choreography has unequal roles: pressure, retreat, a failed rise,
and reversal. Recovery breaks contact with an off-line roll and alternates a
floor kick with a leg sweep. The pursuer reacts on the counter's contact beat;
the grounded fighter stays low through the roll and floor counter, then plants
a hand and foot, pushes up, and springs back outside immediate reach. Planting
and pushing are separate beats before the short escape step. Its shared cue
timeline drives both actor tracks and the carrier. The center rotates the
whole pair about their coupled grip; individual rotators compensate for the
carrier tilt to preserve the intended posture relative to the ground. During
the reversal both partners pass through low poses, without a standing reset.
Throws and chokeholds use this same
paired cue system: resisted loading and turning precede the fall, while wrist
peeling and elbow checks oppose the hold. Contact anchors guide horizontal
placement; each body's support height comes from terrain, so an unreachable
grip cannot hoist the fighter off the ground. One hand stays engaged while the
other guards, checks or posts. Wrist-to-torso and wrist-to-head contacts replace
the hand-to-hand lock; contact changes blend over nine frames. The exhausted
clinch retains its breathing lull with bracing and grip resistance rather than
wide, matching side-to-side sway. Wider split stances and forearm frames make
the partners' opposing weight more readable.
Heavy hooks and kicks use larger anticipation and recoil for the overhead
camera. The defender recoils at contact and the attacker follows after the
initial displacement; these are stylized animations, not rigid-body dynamics.
Each preview exchange shares an absolute game-frame clock across both actors
and the arena. Short waits cannot accumulate frame-rounding error and move
the defender's reaction ahead of the contact beat at faster tempos.
Throughout paired combat, transformed body-piece bounds are checked against
terrain; props and hidden accessories do not set the support height. The carrier
uses attachment matrix origins, matching UnitAttach, rather than emitter vertices.
The loser settles into a flatter side/back pose with a lowered arm and less
tucked legs instead of holding a seated guard.
Melee uses the existing arena model and opposing attachment points, without
health drain. Separation comes from arm reach and the current exchange, rather
than model height (which includes unrelated props). The stage does not wander
or run city behaviour. These are animation previews, not changes to combat AI.

Transport capacity accounts for both actors' footprint usage. The script
checks each attachment: an unattached actor otherwise stays at its spawn point
and faces away while the first fighter follows the arena normally.

The civilian cover preview uses `animations_civilian_cover_run.lua`: a lowered
pelvis, deeply bent knees, forward-hunched torso and tucked head. Only unarmed
actors draw a protective forearm near the head and the other toward the chest.
Armed actors use separate native grip poses from
`animations_civilian_cover_carry.lua`: a two-handed rifle hold with palms at the
trigger grip and handguard, or a tucked bottle hold with the free arm low.
Wrist rotations and small weapon translations fit the civilian0_western mesh;
the armed gait leaves these channels alone so both hands follow the torso
together. Leaving cover resets those offsets before the throw or melee pose.
These fixed profiles apply to the preview's civilian rig. The foot's planted
phase matches stage travel; short, quicker recovery steps stay low. Consecutive
strides never reset to the standing pose. The existing `WALKCYCLE_COVERWALK`
bank remains intact. The production civilian cover state still chooses the
wounded lower-body clip; this preview does not change that dispatch. Civilian melee is
the shared paired choreography retargeted to `UpBody`/`Head1` and the civilian
arm binds. It does not add a new civilian combat AI.

The throw uses `animations_civilian_throw.lua`: a lead-foot planting step,
raised rear wind-up, pelvis shift onto the planted leg, torso unwind, forward
arm stroke and downward follow-through. The free arm counterbalances the
throw; the rear foot then steps in during recovery. Native leg lengths set the
knee bend and pelvis height, preserving ankle support through the key poses.
Limb directions are sampled every two frames before conversion to native joint
angles, avoiding the sideways detour from interpolating widely spaced Euler
poses. The throw still takes 72 frames and releases at the same contact beat.
At frame 34, after the forward stroke, the held bottle disappears and
the real `molotow` weapon projectile is spawned at the bottle's world position.
Its native model, flight, impact, damage and fire effects remain active: place
the preview in an empty area, away from gameplay units and buildings. This
does not replace the ordinary civilian weapon callback, which is still a stub.
The arena and preview actors explicitly disable projectile collision as well
as path blocking. Hiding the arena and disabling path blocking alone leaves
its collision volume active, causing bottles released inside it to explode
at the thrower. Ground and ordinary world collisions remain active.

Delete the stage to remove its actors. Actor watchdogs also clean up after
reclaim/removal paths that bypass `script.Killed`. Already released projectiles
finish their normal flight. The helper actor definitions are not build options
and do not belong to civilian or operative gameplay type sets.

Molotov impacts burn for 15 seconds. The weapon's 50-unit spill radius
controls the damage search and the visible pool. Up close, the renderer uses
the nearest map or model depth to place burning fuel along the road and up
low walls. The central plume and three FlamePainter streams share the existing
64-ribbon budget. Each stream has its own cached slope samples.

Between 600 and 1450 world units from the camera the fire fades into eight
overlapping additive discs. Beyond that distance the pool needs one display
list and no depth textures. If deferred depth is unavailable the discs also
provide the base under the close flames. Burning units carry a smaller glow
and their visible health bars pulse until the damage timer expires.

Playback advances on the clip's timeline rather than waiting indefinitely for
every asynchronous piece turn. The original cover clip contains slow head
turns which can outlast the entire preview request. The new throw includes a
finite recovery and empty terminal key. The regression scheduler models timed
piece movement and checks the full cycle, uninterrupted exchanges and throws.
An external isolated engine probe checks actual transport facing, firearm
loss, ground support and distant projectile impacts; geometry probes inspect
the installed civilian arm rig. The visual reference is the Bourne/Desh fight
in Tangier, especially its changing disadvantage and tight physical contact:
[DGA scene stills and director commentary](https://www.dga.org/craft/dgaq/issues/1501-winter-2015/shot-to-remember-the-bourne-ultimatum).
