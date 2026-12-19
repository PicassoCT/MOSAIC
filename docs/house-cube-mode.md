# Solid cube houses

Enable **Options → Graphics → Solid cube houses** to replace residential house
models with opaque voxel shapes at every camera distance. The setting is local,
persistent (`MosaicHouseCubes`) and off by default. It takes precedence over the
separate strategic-zoom House holograms option. Disabling it restores the native
models and the previous hologram behaviour.

The existing House icon holograms renderer owns both modes. Cube mode reuses its
cached exposed voxel surfaces and draws one opaque pass with depth writes. It
does not allocate the screen-sized contour mask/depth targets, copy scene depth,
or render the translucent/outline passes. House geometry updates still follow
construction and damage. At most three new meshes are built per frame; a native
house remains visible until its replacement is available.

Colours approximate each house family's diffuse atlas, not every facade panel.
The palette is the RGB mean of non-black pixels (maximum channel greater than
35) after a 128×128 thumbnail of `house_asian_diffuse.dds`,
`house_europe_diffuse.dds`, or `house_arab_diffuse.dds`. Simple face shading makes
the volumes readable; there are no per-house texture samples or render targets.

Recoil's per-unit engine draw mask suppresses detailed house model passes,
including their native shadows and reflections. This diagnostic mode does not
add replacement cube shadow-map/reflection passes. It leaves gameplay, collision,
selection, building lighting sources and other units unchanged. Consequently an
FPS difference measures the whole simplified house presentation, not exclusively
triangle count. Other renderers may still use the houses as light/occlusion inputs.

LOS, cloak, noDraw and raid-interior hiding remain authoritative. Camera-hidden
cached houses submit no cube geometry. Disabling the mode or unloading the gadget
restores saved draw masks and icon states; unavailable engine suppression APIs
retain the original rendering. No detailed model is hidden before a valid cube
mesh exists.

Compare a fixed camera with the mode off/on and `/perflog on`. Both runs must use
the same shadow setting, resolution and game state. Automated coverage checks
switching, exact restoration, damage, visibility and raid hiding, framebuffer
lifetime, opaque shader pixels and preservation of the original hologram output.
