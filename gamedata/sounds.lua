--- Valid entries used by engine: IncomingChat, MultiSelect, MapPoint
--- other than that, you can give it any name and access it like before with filenames
local Sounds = {
	SoundItems = {
		IncomingChat = {
			--- always play on the front speaker(s)
			file = "sounds/incoming_chat.wav",
			in3d = "false",
		},
		MultiSelect = {
			--- always play on the front speaker(s)
			file = "sounds/multiSelect.wav",
			in3d = "false",
		},
		MapPoint = {
			--- respect where the point was set, but don't attuenuate in distace
			--- also, when moving the camera, don't pitch it
			file = "sounds/beep3.wav",
			rolloff = 0,
			dopplerscale = 0,
		},
		FailedCommand = {
			file = "sounds/beep3.wav",
		},

		default = {
			--- new since 89.0
			--- you can overwrite the fallback profile here (used when no corresponding SoundItem is defined for a sound)
			gainmod = 0.35,
			pitchmod = 0.1,
		},

	},
}


-- Fixed pitch/gain keeps playback windows at the recordings' authored duration.
local profiles=VFS.Include('gamedata/weapon_fire_audio_defs.lua').families
local function register(clip)
    Sounds.SoundItems[clip.name]={file=clip.file,in3d=1,
        pitchmod=0,gainmod=0,dopplerscale=0,maxconcurrent=8}
end
for _,profile in pairs(profiles) do
    local clips=VFS.Include(profile.clips)
    register(clips.short)
    for _,sequence in ipairs(clips.merged) do
        for _,clip in ipairs(sequence) do register(clip) end
    end
end

return Sounds
