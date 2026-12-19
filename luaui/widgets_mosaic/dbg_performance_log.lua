function widget:GetInfo()
    return {
        name = "Performance Log",
        desc = "Optional seven-second FPS, camera and visible-unit log: /perflog on|off|status",
        author = "MOSAIC contributors",
        license = "GNU GPL, v2 or later",
        layer = 0,
        enabled = true,
    }
end

local SAMPLE_SECONDS = 7
local spGetTimer = Spring.GetTimer
local spDiffTimers = Spring.DiffTimers
local spGetFPS = Spring.GetFPS
local spGetDrawFrame = Spring.GetDrawFrame
local spGetGameFrame = Spring.GetGameFrame
local spGetCameraState = Spring.GetCameraState
local spGetCameraPosition = Spring.GetCameraPosition
local spGetCameraDirection = Spring.GetCameraDirection
local spGetCameraFOV = Spring.GetCameraFOV
local spGetViewGeometry = Spring.GetViewGeometry
local spGetVisibleUnits = Spring.GetVisibleUnits
local spGetGameSpeed = Spring.GetGameSpeed
local spIsGUIHidden = Spring.IsGUIHidden
local spEcho = Spring.Echo
local format = string.format
local tostring = tostring

-- The widget stays loaded to receive commands, but logging starts disabled.
local logging = false
local previousTimer, previousDrawFrame, previousGameFrame

local function beginWindow()
    previousTimer = spGetTimer()
    previousDrawFrame = spGetDrawFrame()
    previousGameFrame = spGetGameFrame()
end

function widget:TextCommand(command)
    local name, argument = command:match("^%s*(%S+)%s*(.-)%s*$")
    if name ~= "perflog" then return false end
    if argument == "on" then
        if not logging then
            logging = true
            beginWindow()
        end
    elseif argument == "off" then
        logging = false
        previousTimer = nil
    elseif argument ~= "status" and argument ~= "" then
        spEcho("[MOSAIC performance] Usage: /perflog on|off|status")
        return true
    end
    spEcho("[MOSAIC performance] logging=" .. tostring(logging) .. " interval=7s")
    return true
end

function widget:Update()
    if not logging then return end
    local now = spGetTimer()
    local elapsed = spDiffTimers(now, previousTimer)
    if elapsed < SAMPLE_SECONDS then return end

    local drawFrame, gameFrame = spGetDrawFrame(), spGetGameFrame()
    local camera = spGetCameraState(false)
    local x, y, z = spGetCameraPosition()
    local dx, dy, dz = spGetCameraDirection()
    local verticalFOV, horizontalFOV = spGetCameraFOV()
    local width, height = spGetViewGeometry()
    local wantedSpeed, actualSpeed, paused = spGetGameSpeed()
    -- Include iconified units; the engine applies local LOS, noDraw and camera
    -- frustum filtering. This is not a count of occlusion-tested visible pixels.
    local units = spGetVisibleUnits(-1, nil, true) or {}
    spEcho(format("[MOSAIC performance] fps=%.1f window_fps=%.1f sample_seconds=%.2f " ..
        "frame=%d sim_fps=%.1f visible_units=%d camera=%s " ..
        "pos=(%.1f,%.1f,%.1f) dir=(%.4f,%.4f,%.4f) fov=(%.1f,%.1f) " ..
        "viewport=%dx%d paused=%s speed=%.2f wanted_speed=%.2f gui_hidden=%s",
        spGetFPS(), (drawFrame - previousDrawFrame) / elapsed, elapsed,
        gameFrame, (gameFrame - previousGameFrame) / elapsed, #units, camera,
        x, y, z, dx, dy, dz, verticalFOV, horizontalFOV, width, height,
        tostring(paused), actualSpeed, wantedSpeed, tostring(spIsGUIHidden())))

    -- A stall produces one sample covering the actual interval, never a burst
    -- of catch-up records. Wall time continues while simulation is paused.
    previousTimer, previousDrawFrame, previousGameFrame = now, drawFrame, gameFrame
end
