-- Joins the existing car-light captures. Owns one shader, no textures or FBOs.
return function(sources)
    local path='luaui/widgets_mosaic/shaders/radiancecascade/'
    local shader=gl.CreateShader({vertex=VFS.LoadFile(path..'combat_emission.vert'),
        fragment=VFS.LoadFile(path..'combat_emission.frag'),uniformInt={buildingOccupancy=0,firstLampTex=1}})
    if not shader then return nil,gl.GetShaderLog() end
    local loc={}
    for _,name in ipairs({'mapSize','lamp','radius','color','strength','hasOccupancy','heightRange','sourceMetadata','sourceOwner','lampAddress'}) do
        loc[name]=gl.GetUniformLocation(shader,name)
    end
    local self={}
    local function quad(l,y)
        local x,z,r=l.x,l.z,l.radius
        gl.Vertex(x-r,y,z-r);gl.Vertex(x+r,y,z-r);gl.Vertex(x+r,y,z+r);gl.Vertex(x-r,y,z+r)
    end
    function self:Capture(bottom,top,gain,night,metadata)
        gl.AlphaTest(false) -- source height/owner data must survive material cutouts
        gl.DepthTest(metadata and GL.LESS or false);gl.DepthMask(not not metadata)
        if metadata then gl.Blending(false) else gl.Blending(GL.ONE,GL.ONE) end
        gl.UseShader(shader);gl.Uniform(loc.mapSize,Game.mapSizeX,Game.mapSizeZ)
        gl.Uniform(loc.heightRange,bottom,top)
        local registry=type(metadata)=="table" and metadata
        gl.UniformInt(loc.sourceMetadata,registry and registry.pass or (metadata and 1 or 0))
        for _,l in ipairs(sources:Collect()) do
            local strength=l.strength*(gain or 1)*(l.nightOnly and (night or 0) or 1)
            if strength>0 and l.y+l.radius>bottom and l.y-l.radius<top
                and (not registry or registry:Intersects(l.x,l.z,l.radius)) then
                local y=math.max(bottom,math.min(top-1,math.max(0,Spring.GetGroundHeight(l.x,l.z))+1))
                local atlas=WG.GetVehicleLightOcclusion and WG.GetVehicleLightOcclusion(y)
                gl.Texture(0,atlas or false);gl.Uniform(loc.hasOccupancy,atlas and 1 or 0)
                gl.Uniform(loc.lamp,l.x,l.y,l.z);gl.Uniform(loc.radius,l.radius)
                gl.Uniform(loc.sourceOwner,l.unitID or -1)
                gl.Uniform(loc.color,l.color[1],l.color[2],l.color[3]);gl.Uniform(loc.strength,strength)
                if registry then gl.Uniform(loc.lampAddress,registry:Address(l.x,l.y,l.z,l.unitID)) end
                gl.BeginEnd(GL.QUADS,quad,l,y)
            end
        end
        gl.UseShader(0);gl.Texture(0,false);gl.Blending(false)
    end
    function self:Shutdown() if shader then gl.DeleteShader(shader);shader=nil end end
    return self
end
