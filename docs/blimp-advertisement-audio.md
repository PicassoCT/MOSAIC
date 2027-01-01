# Blimp spoken advertisements

Settings → Audio → **Blimp spoken advertisements** is enabled by default.
`MosaicBlimpAdvertisements` stores each player's preference in their local
engine configuration (1 on, 0 off). It applies to recorded advertisements and
the blimp's assembled commercials, weather and public-notice broadcasts.

The blimp's schedule, sound locks, random choices and pauses remain synced and
unchanged. Each clip is sent to an unsynced playback handler, which checks the
listener's preference before playing it. Muting one client does not mute other
players or alter the simulation. Holograms and other game audio keep working.
Shared announcement helpers retain their normal playback when called without
the optional blimp playback callback.

Changes take effect on the next clip without restarting. An already-playing
clip can finish: the engine's one-shot sound API has no individual stop handle.
Music playback is not reused or interrupted to implement this setting.
