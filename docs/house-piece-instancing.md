# Modular house rendering

Use the Recoil branch `feature/civilian-piece-instancing` with its matching
`base/springcontent.sdz`. The built-in GL4 unit renderer handles this path.
On an unmodified engine the unsynced gadget detects the missing API and exits.
Set `MosaicHouseInstancing = 0` in the engine configuration before startup
to keep normal whole-model submission on a supporting engine.

The gadget uses the structural house definition set, including split variants.
It learns the engine piece order from the first instance of each definition.
It passes one dense array to `gl.SetUnitDefPieceInstancing` and clears it on
shutdown. No per-frame Lua camera checks, visibility messages or unit scripts
are needed. The engine stores each model's existing triangle ranges and
groups the currently selected instances of each range within a texture bin.
The original vertex piece ID still addresses the owner's transform buffer.

The renderer tracks selected pieces from its script visibility matrices.
Moving or spinning a visible part changes its transform. Changing visibility
invalidates the selection cache, which is rebuilt on the next submission.
The renderer still updates the normal matrix buffer. This preserves existing
animation and damage behavior and keeps the simulation independent of zoom.

## Art direction

The threshold is the apparent vertical size of one world unit, expressed as
a fraction of camera height on screen. Blocks, roofs and their child pieces,
large silhouette decorations, ruins and unknown pieces retain their normal
visibility. Decorative attachments inherit their parent's fade timing.
Graffiti, placeables and smaller decorations enter over a range of roughly
5.5 to 11.5 percent of screen height per 100 world units. The small offset
per attachment staggers the transition. Outside the visible range the GPU
receives no instance for that decoration. Intermediate coverage is dithered
in the native model and shadow shaders. A camera cut can skip the transition.

Strategic holograms, standalones, Lua-drawn lighting and the radiance volume
system keep their own policies. Nanoframes and immediate preview draws use
the engine's normal full-model path.

## Validation

The external test `house_piece_instancing_test.lua` checks large model IDs,
variants, exclusion of standalones, decoration hierarchies and shutdown.
For timing, compare a paused dense city at close, intermediate and far views.
Hold the camera pose across samples. Measure whole-model submission, selected
pieces with zero thresholds, then the production thresholds. Include an
unmodified engine run to check the shared shader and submission overhead.
