-- Build the two main conductors and thinner service drops only when their
-- endpoints change. Native features own the supports and their shadows.
local spGetFeatureRulesParam = Spring.GetFeatureRulesParam
local spGetFeaturePosition = Spring.GetFeaturePosition
local spGetFeatureDirection = Spring.GetFeatureDirection
local spGetFeatureDefID = Spring.GetFeatureDefID
local spGetAllFeatures = Spring.GetAllFeatures
local spGetCameraPosition = Spring.GetCameraPosition
local spGetGroundHeight = Spring.GetGroundHeight
local spIsSphereInView = Spring.IsSphereInView
local glVertex, glBeginEnd = gl.Vertex, gl.BeginEnd
local glDeleteList, glCreateList, glCallList = gl.DeleteList, gl.CreateList, gl.CallList
local glPushAttrib, glPopAttrib = gl.PushAttrib, gl.PopAttrib
local glDepthTest, glDepthMask, glCulling = gl.DepthTest, gl.DepthMask, gl.Culling
local glColor, glBlending = gl.Color, gl.Blending
local sqrt, min, max, floor = math.sqrt, math.min, math.max, math.floor
local tile = 512

-- Crossed ribbons keep their thickness when viewed along the street.
local function span(x,y,z,tx,ty,tz,width,sag)
    local dx,dz = tx-x,tz-z
    local len = sqrt(dx*dx+dz*dz)
    if len < 1 then return end
    local sx,sz = -dz*width/len,dx*width/len
    local a,b,c = x,y,z
    for i=1,8 do
        local t = i/8
        local u,v,w = x+dx*t, y+(ty-y)*t - 4*t*(1-t)*sag, z+dz*t
        glVertex(a-sx,b,c-sz); glVertex(a+sx,b,c+sz)
        glVertex(u+sx,v,w+sz); glVertex(u-sx,v,w-sz)
        glVertex(a,b-width,c); glVertex(a,b+width,c)
        glVertex(u,v+width,w); glVertex(u,v-width,w)
        a,b,c = u,v,w
    end
end

local function cables(group)
    for _,p in ipairs(group) do
        local q = p.toward
        if q then
            local reverse = p.rx*q.rx + p.rz*q.rz < 0 and -1 or 1
            for sign=-1,1,2 do
                local d = sign*4.65
                span(p.x+d*p.rx,p.y+38,p.z+d*p.rz,
                    q.x+d*q.rx*reverse,q.y+38,q.z+d*q.rz*reverse,.145,5.5)
            end
        end
        for _,h in ipairs(p.drops) do
            span(p.x,p.y+31,p.z,h[1],h[2],h[3],.09,3.8)
        end
    end
end

return function(gadget, types, changed)
    local batches, dirty = {}, true
    local function clear()
        for _,b in ipairs(batches) do glDeleteList(b.list) end
        batches = {}
    end
    local function rebuild()
        clear()
        local poles, groups = {}, {}
        for _,id in ipairs(spGetAllFeatures()) do
            if types[spGetFeatureDefID(id)] then
                local x,y,z = spGetFeaturePosition(id)
                local _,_,_,rx,_,rz = spGetFeatureDirection(id)
                if x and rx then poles[id] = {x=x,y=y,z=z,rx=rx,rz=rz,drops={}} end
            end
        end
        for id,p in pairs(poles) do
            p.toward = poles[spGetFeatureRulesParam(id,"power_next")]
            for i=1,3 do
                if (spGetFeatureRulesParam(id,"drop_home"..i) or 0) > 0 then
                    local x = spGetFeatureRulesParam(id,"drop_x"..i)
                    local y = spGetFeatureRulesParam(id,"drop_y"..i)
                    local z = spGetFeatureRulesParam(id,"drop_z"..i)
                    if x and y and z then p.drops[#p.drops+1] = {x,y,z} end
                end
            end
            if p.toward or #p.drops > 0 then
                local key = floor(p.x/tile)*65536+floor(p.z/tile)
                local group = groups[key] or {}
                group[#group+1] = p
                groups[key] = group
            end
        end
        for _,group in pairs(groups) do
            local p = group[1]
            local list = glCreateList(function() glBeginEnd(GL.QUADS,cables,group) end)
            if list then
                batches[#batches+1] = {list=list,x=(floor(p.x/tile)+.5)*tile,
                    y=p.y+30,z=(floor(p.z/tile)+.5)*tile}
            end
        end
        dirty = false
    end

    local function mark() dirty=true end
    function gadget:Initialize()
        gadgetHandler:AddSyncAction(changed,mark)
    end
    function gadget:Shutdown()
        gadgetHandler:RemoveSyncAction(changed)
        clear()
    end
    function gadget:DrawWorld()
        if not dirty and #batches == 0 then return end
        local x,y,z = spGetCameraPosition()
        local altitude = y-spGetGroundHeight(x,z)
        if altitude >= 1550 then return end
        if dirty then rebuild() end
        local drawing = false
        for _,b in ipairs(batches) do
            if (b.x-x)^2+(b.z-z)^2 < 2300^2 and spIsSphereInView(b.x,b.y,b.z,660) then
                if not drawing then
                    glPushAttrib(GL.ALL_ATTRIB_BITS)
                    glDepthTest(true)
                    glDepthMask(false)
                    glCulling(false)
                    glBlending(GL.SRC_ALPHA,GL.ONE_MINUS_SRC_ALPHA)
                    glColor(.064,.061,.056,.95*min(1,max(0,(1550-altitude)/500)))
                    drawing=true
                end
                glCallList(b.list)
            end
        end
        if drawing then glPopAttrib() end
    end
end
