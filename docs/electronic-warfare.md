# Electronic warfare playtest

Build ECMs and Honeypots from a Hivemind or AI Core. When you select either,
orange circles mark visible Honeypots. A selected ECM also shows a blue circle
for its hijack range.

## Hack a civilian VTOL

1. Move an ECM within 180 horizontal elmos of a visible neutral air taxi.
   Use **Manual Fire** (labelled **Hack VTOL**) on the taxi or the ground
   beneath it. A ground click selects the closest eligible taxi within
   80 elmos of the cursor. Both the cursor and taxi must be in range.
   Military aircraft and player-owned flights are ineligible.
2. The one-second lock starts when the weapon fires. Keep the taxi in
   range and sight. **Stop** cancels the lock. Failed or cancelled hacks
   leave the ECM available. Only the winning ECM pays for a contested taxi.
3. **Success consumes one ECM and permanently transfers the taxi.** If the
   ECM was selected alone, selection follows the taxi. It keeps flying under
   your orders until destroyed or spent. It has no timer and cannot be hacked
   again. You can move it and wait as long as you like.
4. Use **Impact** on a visible enemy ground unit, enemy building or civilian
   house. Contact consumes the taxi and deals 600 damage to that one target.
   Move, Stop or losing sight breaks off the dive. You keep the taxi.

City traffic can replace captured aircraft up to its usual six neutral
flights. Captured taxis keep their citywide visibility and gain a team
marker, so opponents can spot a buildup. Crashing, landing and loaded
aircraft cannot be taken. Self-destruct, cargo commands and transfers
are unavailable on captured taxis.

## Honeypot

| Unit | Money | Material | Top speed in elmos/s | Effect |
| --- | ---: | ---: | ---: | --- |
| ECM | 1,500 | 1,000 | 1,800 after turning | 100 software range, 180 hijack range |
| Honeypot | 3,000 | 2,000 | 45 | 160 contact radius |

A completed Honeypot has no sight, blocks no traffic and takes no ordinary
damage. It absorbs every hostile ECM that enters its circle. No charge or
capacity limit applies. A hostile Honeypot in range removes both. Resolve
opposing pairs first, in unit ID order, then let survivors consume ECMs.
Allies are exempt. Crossing the edge between simulation frames counts.

## What the tests show

These are deterministic Lua 5.1 tests running the game gadgets with simulated
engine calls. The table gives seconds from the start of control to contact on
flat ground with uninterrupted vision, starting at altitude 542. The target
moves directly away at constant speed. The player issues Impact immediately.

| Initial horizontal distance | Stationary | 30 elmos/s | 60 elmos/s |
| ---: | ---: | ---: | ---: |
| 300 | 5.87 | 7.23 | 11.07 |
| 600 | 7.67 | 10.10 | 16.17 |
| 900 | 9.97 | 13.50 | 22.03 |
| 1,200 | 12.50 | 17.17 | 28.20 |
| 1,500 | 15.13 | 20.93 | 34.57 |

The old 15-second limit allowed 8 of 15 immediate attempts and 7 of 15
delayed attempts to connect. With permanent control all 30 connected.
For the delayed cases the target held its starting separation until the
order two seconds later. The slowest contact took 36.57 seconds after
transfer. These trials isolate the timer. They assume no interception
or loss of vision and cannot predict a match hit rate.

In separate tests, the taxi remained under player control after 121 seconds
and two LuaRules reloads. Failed transfers left the aircraft neutral and the
ECM ready to retry. Two simultaneous locks spent one ECM. A Honeypot that
arrived on the final lock frame stopped the hack. Arriving one frame later
left the captured taxi with its new owner. Another test spent two ECMs,
held both aircraft for three minutes, then used both against one building
for a combined 1,200 damage.

A full-health investigator (750 HP) survives one impact with 150 HP. An
800-HP walker keeps 200. Two impacts exceed a 1,000-HP safehouse's base
health. An Arab house (3,500 HP) takes six clean impacts to destroy. The
first leaves 2,900 HP, above its structural damage threshold of 2,800.
The second can start a visible collapse. These comparisons assume no other
damage, modifiers or repair.

One Honeypot absorbed two waves of 128 ECMs alone. With an allied Honeypot
present, a third wave of 128 was also absorbed. An attacking Honeypot opened
a path against one defender. Against two, the surviving defender ate the
escorting ECM. The result held across three creation orders.

## Balance judgment

A defender matches the cost of a Honeypot after absorbing two ECMs. If a
rival later has to spend a Honeypot to clear it, even one previous ECM kill
puts the defender ahead. The largest risk is parking a reserve at a production
exit where fresh traps can replace each trade. On open maps, switching lanes
is cheap for the ECM. Crossing 900 elmos takes a Honeypot at least 20 seconds
and an aligned ECM 0.5 seconds. A 90-degree ECM turn adds 4.5 seconds.

Permanent capture makes waiting and long pursuits practical. Each captured
taxi costs a fresh ECM. A pair of clean hits on a safehouse costs 3,000
money and 2,000 material, the price of one Honeypot. Six hits on an Arab
house cost 9,000 and 6,000. Losing a taxi before contact still costs the
entire ECM. At 250 HP and with its position visible, a captured taxi gives
the defender time to react on long approaches.

Honeypots matter most **before capture**. Once the transfer completes,
the defender has to deal with the aircraft itself. A Honeypot directly
under a taxi leaves a 20-elmo band where an ECM can still lock on. A taxi
moving directly away at 75 elmos/s can cross that margin in 0.27 seconds,
well inside the one-second lock.

The main live-play question is how often players can stockpile several
taxis for simultaneous impacts. Track the number held per team, the fraction
lost before impact and how often two or more hit the same building together.
Keep the current price and damage for the first trials. If stockpiling
dominates, test a higher ECM price while preserving permanent control.
Monitor production exits separately for repeated Honeypot trades.
