-- Direct moving spotlights. No Recoil model-shader framework or engine setting changes.
local PATH = 'luaui/widgets_mosaic/shaders/headlights/'
local function screenQuad(x0, y0, x1, y1)
    gl.MatrixMode(GL.PROJECTION); gl.PushMatrix(); gl.LoadIdentity()
    gl.MatrixMode(GL.MODELVIEW); gl.PushMatrix(); gl.LoadIdentity()
    gl.TexRect(x0, y0, x1, y1)
    gl.PopMatrix(); gl.MatrixMode(GL.PROJECTION); gl.PopMatrix(); gl.MatrixMode(GL.MODELVIEW)
end
local function clamp(x, a, b) return math.max(a, math.min(b, x)) end
return function()
    if not gl.CreateShader or not gl.CopyToTexture or not gl.UniformMatrix then return nil end
    local self = {pieces = {}}
    self.shader = gl.CreateShader({fragment = VFS.LoadFile(PATH .. 'spotlight.frag'),
        uniformInt = {depthTex = 0, occupancyTex = 1}})
    self.glow = gl.CreateShader({fragment = VFS.LoadFile(PATH .. 'glow.frag')})
    self.coneShader = gl.CreateShader({vertex=VFS.LoadFile(PATH .. 'cone_emission.vert'),
        fragment=VFS.LoadFile(PATH .. 'cone_emission.frag'),uniformInt={buildingOccupancy=0,firstLampTex=1}})
    local capture, fogSources
    function self:Resize()
        if self.depth then gl.DeleteTexture(self.depth) end
        self.depth, self.width, self.height, self.failedSize = nil, nil, nil, nil
    end
    function self:Shutdown()
        if WG.CaptureVehicleHeadlightEmission == capture then WG.CaptureVehicleHeadlightEmission = nil end
        if WG.GetVehicleHeadlightFogSources == fogSources then WG.GetVehicleHeadlightFogSources = nil end
        if self.coneShader then gl.DeleteShader(self.coneShader); self.coneShader=nil end
        self:Resize()
        if self.shader then gl.DeleteShader(self.shader) end
        if self.glow then gl.DeleteShader(self.glow) end
    end
    if not self.shader or not self.glow then
        Spring.Echo('Headlights: shader unavailable; retaining legacy searchlights. ' .. (gl.GetShaderLog() or ''))
        self:Shutdown(); return nil
    end
    local loc = {}
    for _, name in ipairs({'inverseProjection','inverseView','viewport','viewportOrigin','mapSize',
        'lampLeft','lampRight','forward','right','up','lightRange','intensity','wetness',
        'clipZeroToOne','occlusionActive','occlusionHeight','glitterTime'}) do
        loc[name] = gl.GetUniformLocation(self.shader, name)
    end
    local function add(p, v, amount)
        return {p[1] + v[1] * amount, p[2] + v[2] * amount, p[3] + v[3] * amount}
    end
    local snapshotFrame, snapshotTypes, snapshotLights
    local cameraX, cameraY, cameraZ, dirX, dirY, dirZ
    local getDrawFrame, getCameraDirection = Spring.GetDrawFrame, Spring.GetCameraDirection
    local getCameraPosition = Spring.GetCameraPosition
    function self:Forget(id)
        self.pieces[id] = nil
        snapshotFrame = nil
    end
    local function lamps(id, def, front, up, right)
        local sx0,sy0,sz0=Spring.GetUnitPosition(id)
        if not sx0 then return end
        local x,y,z=sx0,sy0,sz0
        if Spring.GetUnitViewPosition then
            local vx,vy,vz=Spring.GetUnitViewPosition(id)
            if vx then x,y,z=vx,vy,vz end
        end
        local sx, sy, sz, ox, oy, oz = Spring.GetUnitCollisionVolumeData(id)
        sx, sy, sz = sx or 40, sy or 30, sz or 70
        local cp = def.customParams or {}
        -- Collision extents avoid enormous radii caused by decorative model pieces.
        local centre = add(add(add({x,y,z}, right, ox or 0), up, oy or 0), front, oz or 0)
        centre = add(centre, front, tonumber(cp.headlight_forward) or sz * 0.48)
        centre = add(centre, up, tonumber(cp.headlight_height) or sy * 0.32)
        local spacing = tonumber(cp.headlight_spacing) or sx * 0.32
        local a, b = add(centre, right, -spacing), add(centre, right, spacing)
        -- Optional named lamp anchors are exact even on animated vehicle bodies.
        local pieces = self.pieces[id]
        if not pieces or pieces.definition ~= def then
            local map = Spring.GetUnitPieceMap(id) or {}
            pieces = {map[cp.headlight_left_piece or 'headlight_left'], map[cp.headlight_right_piece or 'headlight_right'], definition = def}
            self.pieces[id] = pieces
        end
        for i = 1, 2 do
            local p = pieces[i]
            if p then
                local px, py, pz = Spring.GetUnitPiecePosDir(id, p)
                if px then
                    -- Piece API uses simulation position; apply the engine draw offset.
                    local pos={px+x-sx0,py+y-sy0,pz+z-sz0}
                    if i == 1 then a=pos else b=pos end
                end
            end
        end
        local range = clamp(tonumber(cp.headlight_range) or sz * 3.5, 100, 360)
        return a, b, range
    end
    -- Conservative projected cube bounds; camera/near-plane intersections use the
    -- full viewport. Cost elsewhere is limited to each car's screen footprint.
    local function bounds(a, b, front, range, w, h)
        local centre = {(a[1]+b[1])/2+front[1]*range/2,
            (a[2]+b[2])/2+front[2]*range/2, (a[3]+b[3])/2+front[3]*range/2}
        local radius = range * 0.85 + math.sqrt((a[1]-b[1])^2+(a[2]-b[2])^2+(a[3]-b[3])^2)
        local x0,y0,x1,y1 = w,h,0,0
        for x=-1,1,2 do for y=-1,1,2 do for z=-1,1,2 do
            local px,py,pz = Spring.WorldToScreenCoords(centre[1]+x*radius,centre[2]+y*radius,centre[3]+z*radius)
            if not pz or pz <= 0 or pz >= 1 then return -1,-1,1,1 end
            x0,y0,x1,y1 = math.min(x0,px),math.min(y0,py),math.max(x1,px),math.max(y1,py)
        end end end
        if x1<0 or y1<0 or x0>w or y0>h then return end
        return clamp(x0/w*2-1,-1,1),clamp(y0/h*2-1,-1,1),clamp(x1/w*2-1,-1,1),clamp(y1/h*2-1,-1,1)
    end
    local lightTypes, emissionStrength = {}, 1
    function self:SetEmissionOptions(types, strength, enabled)
        lightTypes=types
        emissionStrength=enabled and math.max(0,strength) or 0
    end
    local function collectLights(lightList,cx,cy,cz)
        local lights = {}
        for _, id in ipairs(Spring.GetVisibleUnits(-1, nil, false) or {}) do
            local defID = Spring.GetUnitDefID(id)
            local def = defID and UnitDefs[defID]
            if def and lightList[defID] and (def.speed or 0)>0 and not def.canFly
                and not Spring.GetUnitIsDead(id) and not Spring.GetUnitIsCloaked(id)
                and not Spring.GetUnitTransporter(id)
                and (not Spring.GetUnitRulesParam or
                    ((Spring.GetUnitRulesParam(id, 'city_parade_vehicle') or 0) == 0
                    and (Spring.GetUnitRulesParam(id, 'city_parade_retiring') or 0) == 0)) then
                local _,_,_,_,built = Spring.GetUnitHealth(id)
                local front, up, right = Spring.GetUnitVectors(id)
                if front and up and right and (not built or built >= 1) then
                    local a,b,range = lamps(id,def,front,up,right)
                    if a then
                        local d2 = (cx-a[1])^2+(cy-a[2])^2+(cz-a[3])^2
                        lights[#lights+1] = {unitID=id,a=a,b=b,front=front,up=up,right=right,range=range,d2=d2}
                    end
                end
            end
        end
        if #lights == 0 then return lights end
        table.sort(lights,function(a,b) return a.d2<b.d2 end)
        return lights
    end
    local coneLoc={}
    if self.coneShader then
        for _,name in ipairs({'mapSize','lamp','forward','lightRange','strength','hasOccupancy','sourceMetadata','sourceOwner','lampAddress'}) do
            coneLoc[name]=gl.GetUniformLocation(self.coneShader,name)
        end
    end
    local function coneVertices(p,fx,fz,range,y)
        local width=3+range*0.42
        gl.Vertex(p[1]-fz*3,y,p[3]+fx*3)
        gl.Vertex(p[1]+fz*3,y,p[3]-fx*3)
        gl.Vertex(p[1]+fx*range+fz*width,y,p[3]+fz*range-fx*width)
        gl.Vertex(p[1]+fx*range-fz*width,y,p[3]+fz*range+fx*width)
    end
    -- Share only the sorted lamps. Occlusion, source ownership, fog and
    -- surface passes still use their own targets, transforms and budgets.
    local function visibleLights(types)
        local frame = getDrawFrame and getDrawFrame()
        local cx,cy,cz = getCameraPosition()
        local x,y,z
        if getCameraDirection then x,y,z = getCameraDirection() end
        if frame and snapshotFrame == frame and snapshotTypes == types
            and cameraX == cx and cameraY == cy and cameraZ == cz
            and dirX == x and dirY == y and dirZ == z then
            return snapshotLights
        end
        snapshotLights = collectLights(types,cx,cy,cz)
        snapshotFrame, snapshotTypes = frame, types
        cameraX,cameraY,cameraZ,dirX,dirY,dirZ = cx,cy,cz,x,y,z
        return snapshotLights
    end
    fogSources=function()
        if not self.coneShader or emissionStrength<=0 then return nil end
        local captureLights = visibleLights(lightTypes)
        local sources={}
        for i=1,math.min(#captureLights,48) do sources[i]=captureLights[i] end
        return sources -- same visible lamps and budget as the cone emitter
    end
    capture=function(bottom,top,gain,metadata)
        if not self.coneShader or emissionStrength<=0 then return end
        -- Whole-map and local captures use exactly the same vehicle snapshot.
        local captureLights = visibleLights(lightTypes)
        gl.AlphaTest(false) -- source height/owner data is not surface coverage
        gl.DepthTest(metadata and GL.LESS or false);gl.DepthMask(not not metadata)
        if metadata then gl.Blending(false) else gl.Blending(GL.ONE,GL.ONE) end
        gl.UseShader(self.coneShader)
        gl.Uniform(coneLoc.mapSize,Game.mapSizeX,Game.mapSizeZ)
        gl.Uniform(coneLoc.strength,emissionStrength*(gain or 1))
        local registry=type(metadata)=="table" and metadata
        gl.UniformInt(coneLoc.sourceMetadata,registry and registry.pass or (metadata and 1 or 0))
        for i=1,math.min(#captureLights,48) do
            local l=captureLights[i]
            gl.Uniform(coneLoc.sourceOwner,l.unitID)
            local length=math.sqrt(l.front[1]^2+l.front[3]^2)
            if length>0.001 then
                local fx,fz=l.front[1]/length,l.front[3]/length
                for _,p in ipairs({l.a,l.b}) do
                    local y=math.max(0,Spring.GetGroundHeight(p[1],p[3]))+1
                    -- Enclose both the cone length and its widest far edge.
                    if y>=bottom and y<top and (not registry or registry:Intersects(p[1],p[3],l.range*1.1)) then
                        local atlas=WG.GetVehicleLightOcclusion and WG.GetVehicleLightOcclusion(y)
                        gl.Texture(0,atlas or false)
                        gl.Uniform(coneLoc.hasOccupancy,atlas and 1 or 0)
                        gl.Uniform(coneLoc.lamp,unpack(p));gl.Uniform(coneLoc.forward,fx,fz)
                        gl.Uniform(coneLoc.lightRange,l.range)
                        if registry then gl.Uniform(coneLoc.lampAddress,registry:Address(p[1],p[2],p[3],l.unitID)) end
                        gl.BeginEnd(GL.QUADS,coneVertices,p,fx,fz,l.range,y)
                    end
                end
            end
        end
        gl.UseShader(0);gl.Texture(0,false);gl.Blending(false)
    end
    if self.coneShader then WG.CaptureVehicleHeadlightEmission=capture end
    if self.coneShader and WG.GetVehicleHeadlightFogSources==nil then WG.GetVehicleHeadlightFogSources=fogSources end
    function self:Draw(lightList, intensity, drawGlow, drawSurface)
        if intensity<=0 then return end
        local lights=visibleLights(lightList)
        if #lights==0 then return end
        local cx,cy,cz=getCameraPosition()
        if WG.IsVehicleHeadlightCascadeActive and WG.IsVehicleHeadlightCascadeActive() then
            drawSurface=false -- avoid duplicate road lighting and its scene depth copy
        end
        local w,h,vpx,vpy = Spring.GetViewGeometry()
        if not w or w<1 or h<1 then return end
        local surface = false
        if drawSurface then
            if self.width ~= w or self.height ~= h then
                local sizeKey = w .. 'x' .. h
                if self.failedSize ~= sizeKey then
                    self:Resize()
                    if w*h <= 4*1024*1024 then
                        self.depth = gl.CreateTexture(w,h,{format=GL.DEPTH_COMPONENT24 or 0x81A6,
                            min_filter=GL.NEAREST,mag_filter=GL.NEAREST,wrap_s=GL.CLAMP_TO_EDGE,wrap_t=GL.CLAMP_TO_EDGE})
                    end
                    if self.depth then self.width,self.height=w,h else
                        self.failedSize=sizeKey
                        Spring.Echo('Headlights: depth copy unavailable or above 16 MiB; lamp glows only')
                    end
                end
            end
            if self.depth then
                gl.CopyToTexture(self.depth,0,0,vpx or 0,vpy or 0,w,h)
                surface = true
            end
        end
        gl.DepthMask(false); gl.Culling(false); gl.Color(1,1,1,1)
        if surface then
            gl.DepthTest(false); gl.Blending(GL.ONE,GL.ONE)
            gl.Texture(0,self.depth); gl.UseShader(self.shader)
            gl.UniformMatrix(loc.inverseProjection,'projectioninverse')
            gl.UniformMatrix(loc.inverseView,'viewinverse')
            gl.Uniform(loc.viewport,w,h); gl.Uniform(loc.viewportOrigin,vpx or 0,vpy or 0)
            gl.Uniform(loc.mapSize,Game.mapSizeX,Game.mapSizeZ)
            gl.Uniform(loc.intensity,intensity)
            gl.Uniform(loc.glitterTime,Spring.GetGameSeconds())
            gl.Uniform(loc.wetness,clamp((WG.GetVehicleHeadlightWetness and tonumber(WG.GetVehicleHeadlightWetness())) or 0,0,1))
            gl.UniformInt(loc.clipZeroToOne,Platform and Platform.glSupportClipSpaceControl and 1 or 0)
            -- Nearest 48 vehicles get road lighting; every visible vehicle retains bulbs.
            for i=1,math.min(#lights,48) do
                local l=lights[i]
                local x0,y0,x1,y1=bounds(l.a,l.b,l.front,l.range,w,h)
                if x0 then
                    gl.Uniform(loc.lampLeft,unpack(l.a)); gl.Uniform(loc.lampRight,unpack(l.b))
                    gl.Uniform(loc.forward,unpack(l.front)); gl.Uniform(loc.up,unpack(l.up)); gl.Uniform(loc.right,unpack(l.right))
                    gl.Uniform(loc.lightRange,l.range)
                    local atlas,bottom,top
                    if WG.GetVehicleLightOcclusion then atlas,bottom,top=WG.GetVehicleLightOcclusion((l.a[2]+l.b[2])*0.5) end
                    gl.Texture(1,atlas or false)
                    gl.UniformInt(loc.occlusionActive,atlas and 1 or 0)
                    gl.Uniform(loc.occlusionHeight,bottom or 0,top or 0)
                    screenQuad(x0,y0,x1,y1)
                end
            end
            gl.UseShader(0); gl.Texture(0,false); gl.Texture(1,false)
        end
        if drawGlow then
            gl.UseShader(self.glow); gl.DepthTest(true); gl.Blending(GL.SRC_ALPHA,GL.ONE)
            for _,l in ipairs(lights) do
                for _,p in ipairs({l.a,l.b}) do
                    local dx,dy,dz=cx-p[1],cy-p[2],cz-p[3]
                    local facing=(dx*l.front[1]+dy*l.front[2]+dz*l.front[3])/math.max(1,math.sqrt(dx*dx+dy*dy+dz*dz))
                    local gain=clamp((facing+0.15)/0.75,0,1)*intensity
                    if gain>0 then
                        gl.Color(1,0.92,0.8,gain)
                        gl.PushMatrix(); gl.Translate(p[1],p[2],p[3]); gl.Billboard()
                        gl.TexRect(-4,-4,4,4,0,0,1,1); gl.PopMatrix()
                    end
                end
            end
            gl.UseShader(0)
        end
        gl.Color(1,1,1,1); gl.Blending(GL.SRC_ALPHA,GL.ONE_MINUS_SRC_ALPHA)
        gl.DepthMask(true); gl.DepthTest(false)
    end
    return self
end


