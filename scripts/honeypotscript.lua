include "lib_UnitScript.lua"
include "lib_mosaic.lua"

-- This Y-up mesh uses the engine vertical axis. The shared y_axis alias is 3.
local UP = 2

local center, rim, core = piece("center"), piece("rim"), piece("core")

local function pulse()
    while true do
        Move(core, UP, 4, 6)
        WaitForMove(core, UP)
        Move(core, UP, -4, 6)
        WaitForMove(core, UP)
    end
end

function script.Create()
    Spring.SetUnitNeutral(unitID, true)
    Spring.SetUnitBlocking(unitID, false, false, false)
    Move(center, UP, getGameConfig().presentation.icons.hoverGroundOffset, 0)
    Spin(rim, UP, math.rad(18), 0)
    StartThread(pulse)
end

function script.Killed() return 0 end
