function widget:GetInfo()
    return {name = "Eye for an Eye PSA", desc = "City announcements and public doctrine/strike markers",
        author = "MOSAIC", license = "GPL3", layer = 10, enabled = true}
end
local policy = VFS.Include("luarules/configs/eye_for_an_eye.lua")
local announcementKeys = {[1] = "activated", [2] = "defused", [3] = "ended"}
local spGetGameRulesParam = Spring.GetGameRulesParam
local spGetGameFrame = Spring.GetGameFrame
local serial, notice, noticeUntil = nil, nil, 0
local function value(name) return spGetGameRulesParam("standoff_"..name) or 0 end
function widget:Initialize()
    serial = value("announcement_serial")
end
function widget:GameFrame(frame)
    if frame % 6 ~= 0 then return end
    local latest = value("announcement_serial")
    if latest == serial then return end
    serial = latest
    local key = announcementKeys[value("announcement")]
    local announcement = key and policy.announcements[key]
    if not announcement then return end
    notice, noticeUntil = announcement.text, frame + 20*30
    Spring.Echo(announcement.text)
    if VFS.FileExists(announcement.file) then
        Spring.PlaySoundFile(announcement.file, 1, "ui")
    end
end
function widget:DrawScreen()
    if Spring.IsGUIHidden() then return end
    local frame = spGetGameFrame()
    local width, height = gl.GetViewSizes()
    local y = height*.82
    local replies = spGetGameRulesParam("launch_retaliation_count") or 0
    if replies > 0 then
        local deadline = spGetGameRulesParam("launch_retaliation_1_frame") or frame
        gl.Color(1,.35,.15,1)
        gl.Text("LAUNCH-SITE RETALIATION — "..math.max(0,math.ceil((deadline-frame)/30)).."s",
            width*.5,y,20,"oc")
        y = y-28
    end
    local deadline = value("strike_frame")
    if deadline > 0 then
        local remaining = math.max(0, math.ceil((deadline-frame)/30))
        gl.Color(1,.35,.15,1)
        gl.Text(remaining > 0 and ("ORBITAL RETALIATION — evacuate both sites: "..remaining.."s")
            or "ORBITAL RETALIATION — impacts imminent", width*.5, y, 20, "oc")
        y = y-28
    end
    if value("active") == 1 then
        gl.Color(1,.85,.3,1)
        gl.Text("EYE FOR AN EYE — mobile military withdrawing; missile defences active",
            width*.5, y, 18, "oc")
        y = y-28
    end
    if notice and frame < noticeUntil then
        gl.Color(1,1,1,1)
        gl.Text(notice, width*.5, y, math.min(15, width/105), "oc")
    end
    gl.Color(1,1,1,1)
end
local function circle(x,z,radius,red,green,blue)
    gl.Color(red,green,blue,.8)
    gl.DrawGroundCircle(x,Spring.GetGroundHeight(x,z)+3,z,radius,64)
end
function widget:DrawWorld()
    if Spring.IsGUIHidden() then return end
    gl.DepthTest(false)
    gl.LineWidth(3)
    if value("active") == 1 then
        local id = value("host")
        local x,_,z = Spring.GetUnitPosition(id)
        if x then circle(x,z,policy.installRange,1,.85,.2) end
    end
    if value("strike_frame") > 0 then
        for index = 1,2 do
            circle(value("strike_"..index.."_x"),value("strike_"..index.."_z"),768,1,.2,.1)
        end
    end
    for index = 1,(spGetGameRulesParam("launch_retaliation_count") or 0) do
        local prefix = "launch_retaliation_"..index.."_"
        local x,z = spGetGameRulesParam(prefix.."x"),spGetGameRulesParam(prefix.."z")
        if x and z then circle(x,z,768,1,.2,.1) end
    end
    gl.LineWidth(1)
    gl.DepthTest(true)
    gl.Color(1,1,1,1)
end
