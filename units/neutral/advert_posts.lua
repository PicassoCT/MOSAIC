local function post(name, model)
    return {
        name = name,
        description = "Roadside advertising",
        objectName = model .. ".dae",
        script = "advert_post_script.lua",
        buildPic = "placeholder.png",
        category = [[GROUND BUILDING]],
        footprintX = 1, footprintZ = 1,
        blocking = false, levelGround = false, upright = true,
        pushResistant = true, reclaimable = false,
        maxDamage = 6660, mass = 18020,
        sightDistance = 0,
        collisionVolumeType = "CylY",
        collisionVolumeScales = "6 66 6",
        collisionVolumeOffsets = "0 33 0",
        usePieceCollisionVolumes = false,
        customParams = {},
    }
end

return lowerkeys({
    advert_billboard = post("Advertising billboard", "advert_billboard"),
    advert_signpost = post("Stacked advertising signs", "advert_signpost"),
})
