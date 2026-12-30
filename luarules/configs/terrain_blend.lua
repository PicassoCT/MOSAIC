-- Explicit map-unit membership: never recolour an arbitrary building base.
return {
    units = {decobuilding = {piecePattern = '^base%d+$'}},
    blendHeight = 12,
    grainStrength = 0.18,
    tileSize = 1024, -- SMF big square, in world units
    tilePixels = 128, -- SMF mip 3: colour matching, not a second high-res map
    tileLod = 3,
    tilesPerFrame = 2,
    maxAtlasSize = 4096,
}
