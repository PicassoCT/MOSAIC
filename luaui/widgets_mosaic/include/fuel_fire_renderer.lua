-- Only admitted FlamePainter records reach this pass. No scene copy or FBO.
local mapDepth,modelDepth='$map_gbuffer_zvaltex','$model_gbuffer_zvaltex'
local function disc(i)
    gl.Vertex(-1,-1,i);gl.Vertex(1,-1,i);gl.Vertex(1,1,i);gl.Vertex(-1,1,i)
end
local function mesh(first,last)
    return gl.CreateList(function()
        gl.BeginEnd(GL.QUADS,function() for i=first,last do disc(i) end end)
    end)
end
local function bindDepth()
    if not gl.TextureInfo or not Spring.GetConfigInt or not Spring.GetViewGeometry
        or Spring.GetConfigInt('AllowDeferredMapRendering',0)==0
        or Spring.GetConfigInt('AllowDeferredModelRendering',0)==0 then return false end
    local w,h,x,y=Spring.GetViewGeometry()
    local a,b=gl.TextureInfo(mapDepth),gl.TextureInfo(modelDepth)
    if not a or not b or a.xsize~=w or a.ysize~=h or b.xsize~=w or b.ysize~=h then return false end
    if not gl.Texture(0,mapDepth) or not gl.Texture(1,modelDepth) then
        gl.Texture(1,false);gl.Texture(0,false)
        return false
    end
    return true,x or 0,y or 0
end
return function()
    local path='luaui/widgets_mosaic/shaders/fuel_fire.'
    local shader=gl.CreateShader({vertex=VFS.LoadFile(path..'vert'),fragment=VFS.LoadFile(path..'frag'),
        uniformInt={mapDepth=0,modelDepth=1}})
    if not shader then return nil,gl.GetShaderLog() end
    local self,loc={},{}
    for _,key in ipairs({'fire','style','viewport','clockTime','slope'}) do loc[key]=gl.GetUniformLocation(shader,key) end
    local patch,discs,glow=mesh(-1,-1),mesh(0,7),mesh(1,4)
    function self:Shutdown()
        if patch then gl.DeleteList(patch) end
        if discs then gl.DeleteList(discs) end
        if glow then gl.DeleteList(glow) end
        gl.DeleteShader(shader)
    end
    if not (patch and discs and glow) then self:Shutdown();return nil,'fuel mesh allocation failed' end
    function self:Draw(flames,first)
        local depth
        gl.PushAttrib(GL.ALL_ATTRIB_BITS)
        gl.DepthTest(true);gl.DepthMask(false);gl.Culling(false);gl.AlphaTest(false)
        gl.Blending(GL.ONE,GL.ONE)
        gl.UseShader(shader)
        gl.Uniform(loc.clockTime,(Spring.GetGameFrame()+(Spring.GetFrameTimeOffset() or 0))/(Game.gameSpeed or 30))
        for i=first,#flames do
            local f=flames[i]
            if f.fuelRadius or f.burnRadius then
                gl.Uniform(loc.fire,f.x,f.y,f.z,f.fuelRadius or f.burnRadius)
                if f.burnRadius then
                    gl.Uniform(loc.slope,0,0)
                    gl.Uniform(loc.style,f.seed,0,f.opacity,1)
                    gl.CallList(glow)
                else
                    gl.Uniform(loc.slope,f.slope[1],f.slope[2])
                    if f.detail>0 and depth==nil then
                        local x,y
                        depth,x,y=bindDepth()
                        if depth then gl.Uniform(loc.viewport,x,y,Platform and Platform.glSupportClipSpaceControl and 1 or 0) end
                    end
                    local detail=depth and f.detail or 0
                    if detail>0 then
                        gl.Uniform(loc.style,f.seed,detail,f.opacity,0)
                        gl.CallList(patch)
                    end
                    if detail<1 then
                        gl.Uniform(loc.style,f.seed,0,f.opacity*(1-detail),0)
                        gl.CallList(discs)
                    end
                end
            end
        end
        if depth then gl.Texture(1,false);gl.Texture(0,false) end
        gl.UseShader(0);gl.PopAttrib()
    end
    return self
end
