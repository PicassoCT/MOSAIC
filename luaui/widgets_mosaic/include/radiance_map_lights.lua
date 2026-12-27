-- Map-authored emitters share the existing world and camera-local emission passes.
-- See docs/map-lights.md. No units, per-lamp uniforms or extra render targets.
local path = "mosaic/lights.lua"
local limit = 4096
local glVertex, glColor = gl.Vertex, gl.Color
local glUniform, glUniformInt = gl.Uniform, gl.UniformInt
local spGetGroundHeight = Spring.GetGroundHeight

local function within(n, low, high)
    return type(n) == "number" and n >= low and n <= high
end

local function normalize(light)
    if type(light) ~= "table" then return nil, "expected a light table" end
    local x,z,c = light.x, light.z, light.color
    if not within(x,0,Game.mapSizeX) or not within(z,0,Game.mapSizeZ) then
        return nil, "x and z must be on the map"
    end
    if type(c) ~= "table" or not within(c[1],0,1) or not within(c[2],0,1) or not within(c[3],0,1) then
        return nil, "color must be {red, green, blue} in [0,1]"
    end
    local radius, strength, y = light.radius, light.strength, light.y
    if radius == nil then radius = 8 end
    if strength == nil then strength = 1 end
    if not within(radius,1,128) or not within(strength,0,16) then
        return nil, "radius must be 1..128 and strength 0..16"
    end
    if light.nightOnly ~= nil and type(light.nightOnly) ~= "boolean" then
        return nil, "nightOnly must be a boolean"
    end
    if y == nil then
        local height = light.height
        if height == nil then height = 8 end
        if not within(height,0,2048) then return nil, "height must be 0..2048" end
        y = spGetGroundHeight(x,z) + height
    elseif light.height ~= nil then
        return nil, "choose y or height"
    end
    if not within(y,-2048,8192) then return nil, "invalid world height" end
    return {x=x, y=y, z=z, radius=radius, night=light.nightOnly ~= false,
        r=c[1]*strength, g=c[2]*strength, b=c[3]*strength}
end

local function vertices(batch)
    for i=1,#batch do
        local l = batch[i]
        local x,y,z,r = l.x,l.y,l.z,l.radius
        -- Normalize vertex colors so fixed-function color clamping cannot lose HDR.
        glColor(l.r/batch.scale,l.g/batch.scale,l.b/batch.scale,1)
        glVertex(x-r,y,z-r); glVertex(x+r,y,z-r); glVertex(x+r,y,z+r)
        glVertex(x-r,y,z-r); glVertex(x+r,y,z+r); glVertex(x-r,y,z+r)
    end
end

local function draw(batch)
    gl.BeginEnd(GL.TRIANGLES, vertices, batch)
end

local function release(batch)
    if batch and batch.list then gl.DeleteList(batch.list) end
end

return function()
    local groups, total, dirty = {}, 0, false
    local steady, night
    local function set(name, lights)
        if type(name) ~= "string" or name == "" then return false, "expected a group name" end
        local remaining = total - (groups[name] and #groups[name] or 0)
        local new
        if lights ~= nil then
            if type(lights) ~= "table" then return false, "expected an array of lights" end
            new = {}
            local n = #lights
            if remaining+n > limit then return false, "map light limit exceeded (4096)" end
            for key in pairs(lights) do
                if not within(key,1,n) or key%1 ~= 0 then return false, "expected an array of lights" end
            end
            for i=1,n do
                local light, reason = normalize(lights[i])
                if not light then return false, "light "..i.." in "..name..": "..reason end
                new[i] = light
            end
            if n == 0 then new = nil end
        end
        if new or groups[name] then
            groups[name], total, dirty = new, remaining + (new and #new or 0), true
        end
        return true
    end

    local function refresh()
        if not dirty then return end
        dirty = false
        release(steady); release(night)
        steady, night = {scale=1}, {scale=1}
        local keys = {}
        for name in pairs(groups) do keys[#keys+1]=name end
        table.sort(keys)
        for _,name in ipairs(keys) do
            for _,light in ipairs(groups[name]) do
                local batch = light.night and night or steady
                batch.scale = math.max(batch.scale, light.r, light.g, light.b)
                batch[#batch+1] = light
            end
        end
        if gl.CreateList and gl.CallList and gl.DeleteList then
            for _,batch in ipairs({steady,night}) do
                if #batch > 0 then
                    local list = gl.CreateList(draw, batch)
                    if list and list ~= 0 then batch.list = list end
                end
            end
        end
    end
    local function emit(batch, blend, shader)
        if blend <= 0 or #batch == 0 then return end
        glUniform(shader.emissionStrengthLoc, blend*batch.scale)
        if batch.list then gl.CallList(batch.list) else draw(batch) end
    end
    local function capture(shader, blend)
        if not steady or total == 0 or (#steady == 0 and blend <= 0) then return end
        -- Same height projection as objective lamps. Preserve actual source y.
        glUniformInt(shader.projectToBandLoc,1)
        glUniformInt(shader.texturedLoc,0)
        glUniformInt(shader.materialMaskedLoc,0)
        if shader.anchorLoc then glUniform(shader.anchorLoc,0,0,0,0) end
        emit(steady,1,shader)
        emit(night,blend,shader)
        glColor(1,1,1,1)
        glUniform(shader.emissionStrengthLoc,1)
        glUniformInt(shader.projectToBandLoc,0)
    end
    local function shutdown()
        if WG.SetMosaicMapLights == set then WG.SetMosaicMapLights = nil end
        release(steady); release(night)
        steady,night = nil,nil
    end
    if VFS.FileExists and VFS.FileExists(path,VFS.MAP) then
        local ok, lights = pcall(VFS.Include,path,{},VFS.MAP)
        local valid, reason
        if ok and type(lights) == "table" then valid,reason = set("map",lights) end
        if not valid then Spring.Echo("MOSAIC "..path.." ignored: "..tostring(reason or lights)) end
    end
    WG.SetMosaicMapLights = set
    return {Refresh=refresh,Capture=capture,Shutdown=shutdown}
end
