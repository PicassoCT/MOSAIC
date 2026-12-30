-- One immutable colour cache shared by all dunes. No screen captures/readback.
return function(config, mapX, mapZ, gl, Spring, GL)
    local columns, rows = math.ceil(mapX/config.tileSize), math.ceil(mapZ/config.tileSize)
    local width, height = columns*config.tilePixels, rows*config.tilePixels
    local atlas, staging, atlasFBO, copied, failed = nil, nil, nil, 0, false
    local cache = {}
    function cache.Release()
        if atlasFBO then gl.DeleteFBO(atlasFBO) end
        if staging then gl.DeleteTexture(staging) end
        if atlas then gl.DeleteTexture(atlas) end
        atlas, staging, atlasFBO, copied = nil, nil, nil, 0
    end
    local function fail()
        cache.Release()
        failed = true
        return nil, 'terrain colour cache unavailable; retaining authored dunes'
    end
    local function copyTile(x, z)
        gl.UseShader(0)
        gl.MatrixMode(GL.PROJECTION); gl.PushMatrix(); gl.LoadIdentity()
        gl.MatrixMode(GL.MODELVIEW); gl.PushMatrix(); gl.LoadIdentity()
        gl.DepthTest(false); gl.DepthMask(false); gl.Blending(false)
        gl.Fog(false); gl.Lighting(false); gl.AlphaTest(false)
        gl.ColorMask(true,true,true,true)
        gl.Culling(false); gl.Color(1,1,1,1)
        gl.Texture(staging)
        gl.TexRect(-1+2*x/columns, -1+2*z/rows,
            -1+2*(x+1)/columns, -1+2*(z+1)/rows, 0,0,1,1)
        gl.Texture(false)
        gl.PopMatrix()
        gl.MatrixMode(GL.PROJECTION); gl.PopMatrix(); gl.MatrixMode(GL.MODELVIEW)
    end
    function cache.Update()
        if failed then return end
        if copied == columns*rows then return atlas end
        if not atlas then
            if width > config.maxAtlasSize or height > config.maxAtlasSize then return fail() end
            local options={format=GL.RGBA8, min_filter=GL.LINEAR, mag_filter=GL.LINEAR,
                wrap_s=GL.CLAMP_TO_EDGE, wrap_t=GL.CLAMP_TO_EDGE}
            atlas=gl.CreateTexture(width,height,options)
            staging=gl.CreateTexture(config.tilePixels,config.tilePixels,{
                min_filter=GL.LINEAR, mag_filter=GL.LINEAR,
                wrap_s=GL.CLAMP_TO_EDGE, wrap_t=GL.CLAMP_TO_EDGE})
            if not atlas or not staging then return fail() end
            atlasFBO=gl.CreateFBO({color0=atlas})
            if not atlasFBO or not gl.IsValidFBO(atlasFBO) then return fail() end
        end
        for _=1,config.tilesPerFrame do
            local x,z=copied%columns,math.floor(copied/columns)
            gl.PushAttrib(GL.ALL_ATTRIB_BITS)
            if not Spring.GetMapSquareTexture(x,z,config.tileLod,staging) then
                gl.PopAttrib()
                return fail()
            end
            -- ActiveFBO restores the engine's scene target, including the
            -- offscreen world pipeline. RenderToTexture can reset it to zero.
            gl.ActiveFBO(atlasFBO,copyTile,x,z)
            gl.PopAttrib()
            copied=copied+1
            if copied == columns*rows then
                gl.DeleteTexture(staging); staging=nil
                gl.DeleteFBO(atlasFBO); atlasFBO=nil
                return atlas
            end
        end
    end
    function cache.Status() return copied,columns*rows,width,height end
    return cache
end
