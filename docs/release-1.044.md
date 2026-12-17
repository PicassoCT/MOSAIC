# MOSAIC 1.044

This release brings together the recent combat, strategic AI, balance and
animation work. Both the standalone game archive and a Windows x64 portable
bundle are built from the same tagged source commit.

- Close combat gains paired reactions, ground recoveries, fighter-specific
  styles, disarms, knife struggles, finishers, heavier impacts and exhausted
  grappling. Counterattacks and hurt reactions vary, and environmental obstacles
  influence the arena's movement.
- Molotov attacks gain revised throwing and recovery motions and three broader
  flame streams at the impact point. Civilian weapon grips and crouched movement
  have been refined.
- Armed civilians and operatives retain walking animations while aiming and
  firing. Manual operative turning keeps priority over automatic aim. Civilian
  death animations stop the unit's movement immediately.
- Raids hide the whole host building, including retained damaged wall pieces,
  and restore its previous visibility when the raid ends.
- Strategic expansion evaluates defensible terrain, access, public objectives
  and enemy starting positions, while discouraging excessive concentration of
  infrastructure. Protagon material prices and threat discovery are rebalanced.
- Consumable ECM attacks can shut down launchers and factories. Warhead escorts
  respond to actual attackers, including hostile neutral units.
- Orbital arrival uses a sunlit cloud passage that opens onto the ungraded live
  scene, with exact native-resolution live pixels throughout the reveal.

The Windows bundle includes pinned Recoil, Skylobby, Java and Last Day of Dubai
map versions. Extract it and run `Start-Mosaic.cmd`. The standalone SD7 is for
players with a compatible engine and lobby already installed.

Automated packaging, gameplay and native Windows smoke results accompany the
release. The Windows smoke check covers runtime startup, payload integrity and
isolated game/map discovery; it does not certify rendered gameplay, lobby sign-in
or the minimum-25-FPS performance target.
