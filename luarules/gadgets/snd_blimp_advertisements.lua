function gadget:GetInfo()
    return {name="Blimp advertisement audio", desc="Per-player spoken blimp advertisement preference",
        author="MOSAIC", license="GPL3", layer=0, enabled=true}
end
if gadgetHandler:IsSyncedCode() then return false end

local spGetConfigInt = Spring.GetConfigInt
local spPlaySoundFile = Spring.PlaySoundFile
local action = "blimp_advertisement_audio"

local function playAdvertisement(_, file, volume)
    if spGetConfigInt("MosaicBlimpAdvertisements", 1) == 1 then
        spPlaySoundFile(file, volume)
    end
end

function gadget:Initialize()
    gadgetHandler:AddSyncAction(action, playAdvertisement)
end

function gadget:Shutdown()
    gadgetHandler:RemoveSyncAction(action)
end
