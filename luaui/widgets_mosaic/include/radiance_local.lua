-- Camera-local capture + solve. Fixed textures; no screen-size allocations.
-- Outside the patch, rays read the current scene-band whole-map inputs.
local M={}
function M.ChooseDomain(x,z,distance,previousSpan)
    local span
    if distance<1300 or previousSpan==1024 and distance<1600 then span=1024
    elseif distance<3000 or previousSpan==2048 and distance<3400 then span=2048
    else return nil end
    span=math.min(span,Game.mapSizeX,Game.mapSizeZ)
    local step=span/128
    return {span=span,
        x=math.max(0,math.min(Game.mapSizeX-span,math.floor((x-span*0.5)/step)*step)),
        z=math.max(0,math.min(Game.mapSizeZ-span,math.floor((z-span*0.5)/step)*step))}
end
function M.New(drawUpdates, probes)
    local self={ready=false,enabled=true,occupancySize=512}
    function self:Shutdown()
        self.ready=false
        self.texture,self.sourceTexture,self.domain=nil,nil,nil
        self.occupancyDomain,self.occupancyLayer,self.occupancyRevision=nil,nil,nil
        self.occupancyUpdates=nil
        if self.solver then self.solver:Shutdown();self.solver=nil end
        if self.captureFBO then gl.DeleteFBO(self.captureFBO);self.captureFBO=nil end
        for _,key in ipairs({"emission","occupancy","anchors"}) do
            if self[key] then gl.DeleteTexture(self[key]);self[key]=nil end
        end
    end
    function self:CameraDomain()
        if not self.enabled or self.failed or not Spring.TraceScreenRay or not Spring.GetCameraPosition then return nil end
        local sx,sy=gl.GetViewSizes()
        local kind,pos=Spring.TraceScreenRay(math.floor(sx/2),math.floor(sy/2),true,false)
        if kind~="ground" or type(pos)~="table" or not pos[1] or not pos[2] or not pos[3] then return nil end
        local cx,cy,cz=Spring.GetCameraPosition()
        if not cx or not cy or not cz then return nil end
        local distance=math.sqrt((cx-pos[1])^2+(cy-pos[2])^2+(cz-pos[3])^2)
        return M.ChooseDomain(pos[1],pos[3],distance,self.domain and self.domain.span)
    end
    local function newSolver(heightAware, count)
        local factory=VFS.Include("luaui/widgets_mosaic/include/radiance_propagation.lua")
        return factory(1024, true, heightAware, nil, count)
    end
    -- A zoomed-out camera must not allocate a local field just to change
    -- quality. Keep existing capture targets and the cached building mask.
    function self:SetProbes(count)
        if self.solver then
            local replacement, reason = newSolver(self.solver.heightAware, count)
            if not replacement then return false, reason end
            self.solver:Shutdown()
            self.solver = replacement
            self.ready, self.texture, self.sourceTexture = false, nil, nil
        end
        probes = count
        return true
    end
    function self:Allocate()
        if self.solver then return true end
        local reason
        self.solver,reason=newSolver(true, probes)
        if not self.solver and probes and probes > 128 then
            -- A larger paired field may exceed the driver budget on first zoom.
            self.solver,reason=newSolver(true, 128)
            if self.solver then Spring.Echo("Neon local detail using Low: paired targets unavailable at selected quality") end
        end
        if not self.solver then
            -- Keep local lighting on drivers without paired float32 targets.
            self.sourceFailure=reason
            self.solver,reason=newSolver(false, probes)
        end
        if self.solver then
            local opts={format=GL.RGBA16F or 0x881A,min_filter=GL.NEAREST,mag_filter=GL.NEAREST,
                wrap_s=GL.CLAMP_TO_EDGE,wrap_t=GL.CLAMP_TO_EDGE,fbo=true}
            self.emission=gl.CreateTexture(1024,1024,opts)
            -- Optional second output. Reuse the normal emission target if
            -- multiple capture attachments are unavailable on this driver.
            if self.emission and self.solver.heightAware and gl.Viewport then
                opts.fbo=false
                local anchors=gl.CreateTexture(1024,1024,opts)
                local fbo=anchors and gl.CreateFBO({color0=self.emission,color1=anchors,
                    drawbuffers={0x8CE0,0x8CE1}})
                if fbo and gl.IsValidFBO(fbo) then
                    self.anchors,self.captureFBO=anchors,fbo
                else
                    if fbo then gl.DeleteFBO(fbo) end
                    if anchors then gl.DeleteTexture(anchors) end
                end
                opts.fbo=true
            end
            opts.format=GL.RGBA8 or 0x8058
            self.occupancy=gl.CreateTexture(self.occupancySize,self.occupancySize,opts)
        end
        if not self.solver or not self.emission or not self.occupancy then
            self:Shutdown();self.failed=true
            Spring.Echo("Neon local detail disabled: "..tostring(reason or "capture allocation failed"))
            return false
        end
        return true
    end
    function self:Refresh(layer,coarseEmission,coarseOccupancy,captureEmission,captureOccupancy,buildingRevision)
        self.ready=false
        self.sourceTexture=nil
        local domain=self:CameraDomain()
        if not domain or not self:Allocate() then self.domain=nil;return end
        if self.captureFBO then
            gl.ActiveFBO(self.captureFBO,captureEmission,layer,domain)
        else
            gl.RenderToTexture(self.emission,captureEmission,layer,domain)
        end
        -- The building mask is static within a snapped camera patch. Emission
        -- and the lighting solve still run every refresh for moving lights.
        local cached=self.occupancyDomain
        if not cached or cached.x~=domain.x or cached.z~=domain.z or cached.span~=domain.span
            or self.occupancyLayer~=layer or self.occupancyRevision~=buildingRevision then
            gl.RenderToTexture(self.occupancy,captureOccupancy,layer-1,domain)
            self.occupancyDomain,self.occupancyLayer,self.occupancyRevision=domain,layer,buildingRevision
        elseif self.occupancyUpdates then
            drawUpdates(self.occupancyUpdates,self.occupancy,gl.RenderToTexture,captureOccupancy,layer,domain)
        end
        self.occupancyUpdates=nil
        self.solver:Draw(self.emission,self.occupancy,1,(layer-1)*128,layer*128,
            false,domain,coarseEmission,coarseOccupancy,self.anchors)
        if self.solver.ready==false then self.domain=nil;return end
        self.domain=domain;self.texture=self.solver.unitTexture;self.ready=true
        if self.solver.sourceReady then self.sourceTexture=self.solver.unitSourceTexture end
    end
    return self
end
return M
