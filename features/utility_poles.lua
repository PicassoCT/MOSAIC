local function pole(model, description)
    return {
        name = model, description = description, object = model .. ".dae",
        blocking = false, noselect = true, upright = true, indestructible = true,
        reclaimable = false, autoreclaimable = false, resurrectable = 0,
        flammable = false, metal = 0, energy = 0, damage = 1,
        footprintX = 1, footprintZ = 1,
        customParams = {nohealthbars = true, utility_pole = true},
    }
end

return lowerkeys({
    utility_pole_wood = pole("utility_pole_wood", "Timber distribution pole"),
    utility_pole_relay = pole("utility_pole_relay", "Ceramic grid relay"),
})
