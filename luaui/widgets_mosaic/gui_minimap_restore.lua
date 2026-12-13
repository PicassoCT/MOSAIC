function widget:GetInfo()
    return {
        name = "Restore Minimap",
        desc = "Return the expanded minimap to its previous size and position",
        author = "MOSAIC contributors",
        license = "GPL3",
        layer = -100000000000, -- handle the button before SmartSelect starts a drag
        enabled = true,
    }
end

local spGetMiniMapGeometry = Spring.GetMiniMapGeometry
local spGetViewGeometry = Spring.GetViewGeometry
local spGetMouseState = Spring.GetMouseState
local spIsGUIHidden = Spring.IsGUIHidden
local spSendCommands = Spring.SendCommands
local glColor, glRect = gl.Color, gl.Rect
local floor, min, max = math.floor, math.min, math.max
local pressed = false

-- Recoil can put its normal buttons below the viewport when maximized.
-- Prefer the right gutter, keeping the hit area off playable map pixels.
local function buttonBounds()
    local x, y, width, height, minimized, maximized = spGetMiniMapGeometry()
    if not maximized or minimized or spIsGUIHidden() then return end
    if WG.options and WG.options.isvisible and WG.options.isvisible() then return end
    local viewWidth, viewHeight = spGetViewGeometry()
    local size = max(26, floor(viewHeight * 0.03 + 0.5))
    local gap = floor(size / 4)
    if width < size + 2 * gap or height < size + 2 * gap then return end
    local right = min(viewWidth, x + width)
    local left = right + gap
    if left + size + gap > viewWidth then left = right - gap - size end
    local top = min(viewHeight - 2 * size, y + height - gap)
    return left, max(gap, top - size), size
end

local function contains(mx, my, x, y, size)
    return x ~= nil and mx >= x and mx < x + size and my >= y and my < y + size
end

function widget:IsAbove(mx, my)
    return contains(mx, my, buttonBounds())
end

function widget:GetTooltip()
    return "Restore minimap size"
end

function widget:MousePress(mx, my, button)
    if button ~= 1 or not self:IsAbove(mx, my) then return false end
    pressed = true
    return true
end

function widget:MouseRelease(mx, my, button)
    if button ~= 1 then return end
    local restore = pressed and self:IsAbove(mx, my)
    pressed = false
    if restore then spSendCommands("minimap maximize 0") end
end

function widget:DrawScreen()
    local x, y, size = buttonBounds()
    if not x then
        pressed = false
        return
    end
    local mx, my = spGetMouseState()
    local hover = contains(mx, my, x, y, size)
    glColor(0, 0, 0, 0.95)
    glRect(x, y, x + size, y + size)
    if hover then glColor(1, 0.81, 0.32, 1) else glColor(0.9, 0.94, 1, 1) end
    glRect(x + 1, y + 1, x + size - 1, y + size - 1)
    local shade = hover and (pressed and 0.08 or 0.27) or 0.14
    glColor(shade, shade, shade, 1)
    glRect(x + 2, y + 2, x + size - 2, y + size - 2)

    -- Two overlapping windows, drawn on whole pixels at any resolution.
    local inset, offset = floor(size * 0.21), floor(size * 0.16)
    for i = 1, 0, -1 do
        local left, bottom = x + inset + i * offset, y + inset + i * offset
        local side = size - 2 * inset - offset
        glColor(1, 1, 1, 1)
        glRect(left, bottom, left + side, bottom + side)
        glColor(shade, shade, shade, 1)
        glRect(left + 2, bottom + 2, left + side - 2, bottom + side - 3)
    end
    glColor(1, 1, 1, 1)
end
