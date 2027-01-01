# Host building repair

Both safehouses have **Repair host building**, a state button that repairs the
civilian host alongside recruitment or an upgrade. It starts off. Enable it
to repair the current host; click again or issue Stop to cancel. It switches
off at full health, so later damage requires a new repair order.

Assets, investigators and propagators have the same command with a unit target.
Select your safehouse, upgraded installation, or its civilian host. The operative
approaches within 90 world units of the host's bounding radius and repairs while
that order is current. Another order interrupts it; shift-queued orders wait.

Repair restores up to **25 host HP per second**, costing **1 supply per HP**.
It uses available partial supplies, pauses at zero, and resumes when supplies
return. Multiple repairers share the same 25 HP/second host limit. The repair
does not heal the hidden installation itself or restore destroyed buildings.
The actor and occupant must belong to the same team. Incomplete buildings,
city construction sites and installations disabled by counterintelligence are
ineligible. Stunned or transported repairers pause; destruction, capture and
loss/change of the occupancy link cancel the job.

Rules parameters expose private `host_repair_status`: 0 inactive, 1 active,
2 waiting for supplies, 3 incapacitated. Safehouse trace events record start
and finish, the host and repairer, total restored HP, supplies spent and reason.
Balance and eligibility are in `luarules/configs/host_building_repair.lua`.
No AI repair policy is added here. Test with a new match; running matches keep
their already-loaded gadgets.
