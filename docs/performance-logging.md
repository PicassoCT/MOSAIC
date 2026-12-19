# Optional performance logging

Enter `/perflog on` in game chat to write a `[MOSAIC performance]` line to
`infolog.txt` every seven wall-clock seconds. `/perflog off` stops sampling;
`/perflog status` reports its state. Logging starts off on each LuaUI load and
does not persist across games. Commands are handled locally, not sent as chat.

Each sample contains the engine's FPS reading, average draw-frame rate over
the actual sample interval, simulation-frame rate, visible-unit count, camera
mode, position, direction, vertical/horizontal field of view, viewport size,
pause state, requested/actual game speed and whether the GUI is hidden.
The visible-unit count includes icons and follows local LOS, noDraw and camera
frustum filtering; it is not a pixel-occlusion count or the total world population.
Camera and unit counts are snapshots at the end of the interval.

No unit/camera queries or timers run while logging is off. While on, only a
timer check runs between samples. A stalled client logs once when it resumes,
including the longer elapsed interval, without flooding the log.

For comparisons, hold the camera and resolution steady and compare the same
scene with `/radiancelight shadows on` and `off`. Keep the game foregrounded:
these samples do not record window focus. Average FPS does not measure CPU/GPU
cost separately or capture every individual hitch; use Frame Grapher or a
profiler for that. A running game must reload LuaUI (`/luaui reload`) once to
discover a newly installed widget; subsequent games load it automatically.
