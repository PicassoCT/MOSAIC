-- Explicit map-unit membership: never recolour an arbitrary building base.
return {
    units = {decobuilding = {
        piecePatterns = {'^base%d+$', '^Foyer%d+$', '^Single%d+$'},
        -- Authored sand patch in house_europe_diffuse.dds. Some dune pieces
        -- also contain masonry: only sand UVs receive the ground overlay.
        -- Include the full patch: Foyer014 and mixed sand/masonry variants
        -- extend above V=.657 (the smaller base dunes' UV range) to V=.711.
        sandUV = {0.194, 0.629, 0.235, 0.714},
    }},
    blendHeight = 12,
    tileSize = 1024, -- SMF big square, in world units
    tilePixels = 128, -- SMF mip 3: colour matching, not a second high-res map
    tileLod = 3,
    tilesPerFrame = 2,
    maxAtlasSize = 4096,
}
