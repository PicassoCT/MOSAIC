# Helion and launcher decoys

Helion uses the authored `helion.dae` export and its `helion.dae.lua` sidecar.
The sidecar binds `building_helion_diffuse.png` and
`building_helion_material.png`. The latter packs the supplied emission image
into Spring's red self-illumination channel, with zero specular and opaque alpha.
The unit definition references `building_helion_normal.png`.

## Military-base prerequisite

The Investigator cannot build Helion directly. Convert a military base through
its morph menu. Conversion takes ninety seconds and costs 3,000 money.
Protagon pays 4,200 material (1.4×) until it discovers an enemy warhead or
launcher. After discovery, the base rate of 3,000 material applies to all
remaining work, including conversions in progress.

The conversion consumes the base and starts with an empty magazine. The
existing safehouse-to-military-base prerequisite remains in place. Prometheus
follows this chain and reserves resources for the prerequisite base.

## Authored pieces and firing sequence

- `BuildingBase` is the build origin and remains visible.
- `CupolaPetal01` through `CupolaPetal08` rotate down into the building around
  their exported pivots. There are no translations or edits to the DAE.
- `CamHead1`, `CamHead002`, `CamHead003`, and `CamHead004` swivel toward the
  selected hostile rocket. Their corresponding `CamSwivel` pieces track elevation.
  The exported yaw axes are local Z, not conventional Y-up turret axes.
- `Turret` and `HelionLaser` aim the laser. `Emitor` supplies the actual beam origin.
  None of these authored mesh pieces is treated as an invisible helper cube.

One target is selected per battery per frame. Cameras track even with no stored
intercepts and during reload, provided the building is operational. A finite
engagement thread opens the petals; shots and charge spending wait until all
opening rotations finish and the laser has finished aiming. After three seconds
without an eligible target, the laser returns upright and the cupola closes.
A new target interrupts closing and reopens it before firing.

The new model does not contain the placeholder's `buildspot`, `charge1`,
`charge2`, or `charge3` pieces. Stored charge count remains available through
the unit tooltip and RulesParams; the script no longer requests those missing
meshes. Stock capacity remains three, with a one-second interval between shots. Each
replacement intercept takes ninety seconds to manufacture; sustained one-minute
decoys can therefore outpace one battery's replenishment.

## Launcher decoy

The Antagon launcher can build **Decoy missile** directly in its build menu.
Defaults are 150 money, 100 material, and sixty seconds at the launcher's normal
build speed. Values live in `luarules/configs/launcher_decoy.lua`.

The product stays hidden until construction finishes, then launches publicly
using the existing ICBM model and exhaust. Helion treats the completed decoy as
an interceptable rocket and spends one charge on it. An unfinished decoy never
attracts a shot. Intercepted real ICBMs and cruise missiles show a conventional
explosion without triggering their original payload. Intercepted decoys lose
powered ascent, tumble along an arc toward the city with a smoke trail, and hit
the ground with dust and an impact sound. The unarmed wreck causes no payload
damage. It consumes only one intercept; falling decoys stay excluded after
capture or reload. The crash route is persisted in unit RulesParams.

An unintercepted decoy ascends and expires after fifteen seconds
without damage or a payload.

Launching either a decoy or a real missile permanently removes the source
launcher's ability to cloak. The flag survives ownership changes and Lua reloads;
destroying the launcher clears source links so recycled unit IDs are safe. Helion
remains uncloaked from construction onward. Going quiet does not restore secrecy.

Decoys do not require a warhead, advance launcher stages, enter the strategic
launch state machine, win the game, consume the launcher, or register nuclear
launch retaliation. Real ICBM launches retain their existing twenty-second reply.
RPGs, mortars, and godrods remain excluded from Helion targeting.

## Validation

The external `helion_test.lua` exercises the interceptor lifecycle, saturation,
capture/reload, incomplete decoys, delayed firing, moving sensor targets,
interrupted closing, decoy launch/expiry, interception effects, and decoy crash
flight/reload. The external launch-retaliation and Prometheus order tests cover
permanent launcher exposure and the AI military-base morph chain. The strategic
separation suite also runs the actual factory morph generator against the runtime
morph gadget, including the faction lookup for `armybase`. Existing outpost
piece/camouflage checks also pass.

`/home/picasso/MosaicDev/Tools/helion/check_authored_export.py` verifies piece
bindings, finite coordinates, folded-petal bounds against the exported axes,
and material-channel packing without modifying the model. The resulting
`authored-export-validation.json` records its hash and bounds. These are source
and geometry checks; live animation, texture orientation, and firing appearance
still need an in-game check.
