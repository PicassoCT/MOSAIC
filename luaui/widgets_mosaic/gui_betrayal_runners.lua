function widget:GetInfo()
    return {name="Betrayal runners", desc="Public chase markers and fading blood trails",
        author="MOSAIC contributors", license="GPL3", layer=10, enabled=true}
end
local tracked, trails = {}, {}
local dropDef=UnitDefNames.deaddropicon and UnitDefNames.deaddropicon.id
local fps=(Game and Game.gameSpeed) or 30
local ceil, floor, abs, format = math.ceil, math.floor, math.abs, string.format
local spGetUnitRulesParam,spGetUnitPosition = Spring.GetUnitRulesParam,Spring.GetUnitPosition
local spGetGameFrame,spIsSphereInView = Spring.GetGameFrame,Spring.IsSphereInView
local spWorldToScreenCoords = Spring.WorldToScreenCoords
local glColor,glText = gl.Color,gl.Text
local nextTrail=1
local MAX_TRAILS, TRAIL_FRAMES, SPACING = 256, 900, 22
local texture="bitmaps/ProjectileTextures/bloodsplat.tga"
local types={}
for _,name in ipairs({"operativepropagator","operativeinvestigator","operativeasset","civilianagent","deaddropicon"}) do
    if UnitDefNames[name] then types[UnitDefNames[name].id]=true end
end
local function track(id,def)
    -- DrawScreen can run before the next six-frame rules-param refresh.
    if not types[def] then return end
    local state=tracked[id] or {execution=0}
    tracked[id]=state
    if def==dropDef then
        state.drop=true
        state.expires=spGetUnitRulesParam(id,"betrayal_drop_expires")
    end
end
function widget:Initialize()
    for _,id in ipairs(Spring.GetAllUnits()) do track(id,Spring.GetUnitDefID(id)) end
end
function widget:UnitCreated(id,def) track(id,def) end
function widget:UnitEnteredLos(id,team,ally,def) track(id,def or Spring.GetUnitDefID(id)) end
function widget:UnitDestroyed(id) tracked[id]=nil end
function widget:GameFrame(frame)
    if frame%6~=0 then return end
    for id,state in pairs(tracked) do
        if state.drop then
            -- UnitCreated can arrive before the synced gadget sets the deadline.
            state.expires=state.expires or spGetUnitRulesParam(id,"betrayal_drop_expires")
        else
            local running=spGetUnitRulesParam(id,"betrayal_runner")==1
            local x,y,z=spGetUnitPosition(id)
            state.running=running
            state.pending=spGetUnitRulesParam(id,"betrayal_pending")==1
            state.execution=spGetUnitRulesParam(id,"betrayal_execution_frame") or 0
            if running and x then
                local hp,maxHP=Spring.GetUnitHealth(id)
                local ground=Spring.GetGroundHeight(x,z)
                if hp and hp<maxHP and ground>=0 and abs(y-ground)<24 and
                    (not state.x or (x-state.x)^2+(z-state.z)^2>=SPACING^2) then
                    local size=4+(id+frame)%4
                    trails[nextTrail]={x=x,y=ground,z=z,size=size,born=frame}
                    nextTrail=nextTrail%MAX_TRAILS+1
                    state.x,state.z=x,z
                end
            end
        end
    end
    for i,trail in pairs(trails) do
        if frame-trail.born>=TRAIL_FRAMES then trails[i]=nil end
    end
end
function widget:DrawWorldPreUnit()
    if next(trails)==nil then return end
    local frame=spGetGameFrame()
    gl.DepthTest(true)
    gl.DepthMask(false)
    gl.PolygonOffset(-2,-2)
    gl.Texture(texture)
    for _,t in pairs(trails) do
        if spIsSphereInView(t.x,t.y,t.z,t.size) then
            local alpha=0.8*math.min(1,(TRAIL_FRAMES-frame+t.born)/180)
            glColor(0.55,0.16,0.12,alpha)
            gl.DrawGroundQuad(t.x-t.size,t.z-t.size,t.x+t.size,t.z+t.size,false,true)
        end
    end
    gl.Texture(false)
    gl.PolygonOffset(false)
    -- DrawWorldPreUnit shares Recoil's read-only depth state across widgets.
    gl.DepthTest(false)
    glColor(1,1,1,1)
end
local function dropLabel(state, frame)
    if not state.expires or frame>=state.expires then return end
    local seconds=ceil((state.expires-frame)/fps)
    if seconds~=state.seconds then
        state.seconds=seconds
        state.label=format("DEAD DROP  %d:%02d",floor(seconds/60),seconds%60)
    end
    return state.label
end
function widget:DrawScreen()
    local frame=spGetGameFrame()
    local shown
    for id,s in pairs(tracked) do
        local text=s.running and "DEFECTOR - INTERCEPT / RECEIVE" or
            (s.drop and dropLabel(s,frame)) or
            (s.pending and "DEFECTOR - AWAITING CONTACT") or
            (s.execution>frame and ("TERMINATION: "..ceil((s.execution-frame)/fps).."s - CTRL+D TO CANCEL"))
        if text then
            local x,y,z=spGetUnitPosition(id)
            if x and spIsSphereInView(x,y,z,40) then
                local sx,sy,sz=spWorldToScreenCoords(x,y+55,z)
                if sz and sz<1 then
                    if s.drop then
                        -- Two ambushes can project onto the same spot at city zoom.
                        shown=shown or {}
                        local i=1
                        while i<=#shown do
                            local prior=shown[i]
                            if abs(sx-prior.sx)<148 and abs(sy-prior.sy)<17 then
                                sy=prior.sy+18
                                i=1
                            else i=i+1 end
                        end
                        s.sx,s.sy=sx,sy
                        shown[#shown+1]=s
                    end
                    if s.drop and s.seconds<=15 then glColor(1,0.3,0.2,1)
                    else glColor(1,0.65,0.3,1) end
                    glText(text,sx,sy,13,"oc")
                end
            end
        end
    end
    glColor(1,1,1,1)
end
function widget:Shutdown() tracked,trails={},{} end
