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


-- Keep the optional checkpoint calls positional and at the recorded pitch.
for _,clip in ipairs({"closed", "final", "return", "fire", "hold"}) do
    local path = "sounds/army/border/" .. clip .. ".ogg"
    if VFS.FileExists and VFS.FileExists(path) then
        Sounds.SoundItems[path] = {file=path, in3d=1, gainmod=0, pitchmod=0, dopplerscale=0}
    end
end

-- The blimp requests each spoken spot by its file path. Give these files
-- stable playback without loading their samples or changing other effects.
for _,path in ipairs(VFS.DirList('sounds/advertising/', 'advertisement*.ogg')) do
    if path:match('^sounds/advertising/advertisement%d+%.ogg$') then
        Sounds.SoundItems[path] = {file=path, in3d=0, gainmod=0, pitchmod=0}
    end
end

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
