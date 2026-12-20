# Game state debug command

Use `/gamestate` or `/gamestate status` in the in-game console to see the current phase and any persistent override. With LuaUI disabled, use `/luarules gamestate` followed by the same arguments.

For a local test, enable `/cheat`, then use one of the following commands. Only player 0 or the server can change the override while cheats are enabled.

| Command | Result |
| --- | --- |
| `/gamestate normal` | Hold the normal phase |
| `/gamestate launchleak` | Hold the launch leak phase |
| `/gamestate anarchy` | Hold anarchy |
| `/gamestate postlaunch` | Hold the post-launch phase |
| `/gamestate pacification` | Hold pacification |
| `/gamestate reset` | Clear the override and let automatic transitions resume |

The state machine applies the override on its next update, every 16 simulation frames. Resume a paused game to see it take effect. Use `reset` before turning cheats off. Reset preserves the current simulation, including elapsed timers and any units or missiles already in play. Forcing a phase does not create its usual triggering events.
