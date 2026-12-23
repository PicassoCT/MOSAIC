-- Optional local RC source-position targets: allocation, MRT routing, fallback,
-- stale-data invalidation and cleanup. Run: texlua tests/mobile_radiance_lifecycle.lua
unpack=unpack or table.unpack
local function read(path) local f=assert(io.open(path));local text=f:read('*a');f:close();return text end
local function loadIn(path,env)
    local chunk=setfenv and setfenv(assert(loadfile(path)),env) or assert(loadfile(path,'t',env))
    return chunk()
end
local function harness(failure)
    failure=failure or {}
    local live, bound, shaders, textures, fbos = {},{},{},{},{}
    local uniforms, passes = {},{}
    local counts={shader=0,texture=0,fbo=0,mrt=0,rtt=0,sourceBytes=0}
    local activeShader, activeFBO, sampledVisibility
    local visibilityValid={}
    local alphaTest=true
    local function allocate(kind)
        counts[kind]=counts[kind]+1
        if failure[kind]==counts[kind] then return end
        local id=kind..counts[kind];live[id]=kind;return id
    end
    local function deleted(id,kind)
        assert(live[id]==kind,'unknown/double resource deletion: '..tostring(id))
        live[id]=nil
    end
    local gl={
        CreateShader=function(desc)
            if failure.heightShader and desc.fragment and desc.fragment:find('#define HEIGHT_AWARE 1',1,true) then return end
            local id=allocate('shader');if id then shaders[id]=desc end;return id
        end,
        DeleteShader=function(id) deleted(id,'shader') end,
        CreateTexture=function(w,h,opts)
            local id=allocate('texture');if not id then return end
            textures[id]={w=w,h=h,format=opts.format}
            if opts.format==0x8814 then counts.sourceBytes=counts.sourceBytes+w*h*16 end
            return id
        end,
        DeleteTexture=function(id)
            for fbo,desc in pairs(fbos) do
                assert(not live[fbo] or (desc.color0~=id and desc.color1~=id and desc.color2~=id),'texture deleted before its FBO')
            end
            deleted(id,'texture')
        end,
        CreateFBO=function(desc)
            local id=allocate('fbo');if not id then return end
            assert(live[desc.color0]=='texture' and live[desc.color1]=='texture')
            assert(textures[desc.color0].format==0x881A and textures[desc.color1].format==0x8814)
            assert(textures[desc.color0].w==textures[desc.color1].w and textures[desc.color0].h==textures[desc.color1].h)
            assert(desc.drawbuffers[1]==0x8CE0 and desc.drawbuffers[2]==0x8CE1,'MRT attachment routing wrong')
            if desc.color2 then
                assert(live[desc.color2]=='texture' and desc.drawbuffers[3]==0x8CE2,'visibility attachment routing wrong')
                local light,cache=textures[desc.color0],textures[desc.color2]
                assert(cache.w==light.w and cache.h==light.h,'visibility target size mismatch')
                assert(cache.format==(light.w==512 and 0x822D or 0x881A),'wrong visibility target precision')
            end
            fbos[id]=desc;return id
        end,
        IsValidFBO=function() return failure.invalidFBO~=counts.fbo end,
        DeleteFBO=function(id) deleted(id,'fbo') end,
        GetShaderLog=function() return 'mock capability failure' end,
        GetUniformLocation=function(shader,name) return shader..':'..name end,
        Uniform=function(location,...) uniforms[location]={...} end,
        UniformInt=function(location,...)
            uniforms[location]={...}
            if location:find(':visibilityValid',1,true) then visibilityValid[location]=... end
        end,
        Texture=function(unit,texture)
            if unit==7 and texture then
                assert(live[texture]=='texture','missing visibility input')
                if failure.resolveBind and textures[texture].w==512 then return false end
            end
            bound[unit]=texture
        end,
        GetNumber=function(key)
            if key==0x8827 then return failure.unrouted and 0 or activeFBO.drawbuffers[3] end
        end,
        UseShader=function(shader) activeShader=shader end,
        AlphaTest=function(value) alphaTest=value end,
        TexRect=function()
            assert(alphaTest==false,'cascade data inherited opacity rejection')
            if activeFBO then
                for _,tex in pairs(bound) do
                    assert(tex~=activeFBO.color0 and tex~=activeFBO.color1 and tex~=activeFBO.color2,'MRT feedback')
                end
                sampledVisibility=bound[7]
            end
        end,
        ActiveFBO=function(id,callback,...)
            local desc=assert(fbos[id])
            for _,tex in pairs(bound) do assert(tex~=desc.color0 and tex~=desc.color1,'paired target sampled itself') end
            activeFBO=desc
            counts.mrt=counts.mrt+1;callback(...)
            activeFBO=nil
            passes[#passes+1]={fbo=id,radiance=desc.color0,source=desc.color1,shader=activeShader,
                visibility=desc.color2,sampled=sampledVisibility,valid=visibilityValid[activeShader..':visibilityValid'],
                input=bound[0],coarse=bound[3],
                parent=bound[2],parentSource=bound[5],resolveSource=bound[3]}
        end,
        RenderToTexture=function(id,callback,...)
            for _,tex in pairs(bound) do assert(tex~=id,'ordinary target sampled itself') end
            counts.rtt=counts.rtt+1;callback(...)
        end,
        GetViewSizes=function() return 1280,720 end,
    }
    for _,name in ipairs({'MatrixMode','PushMatrix','LoadIdentity','PopMatrix','DepthTest',
        'DepthMask','Blending','Culling','Color'}) do gl[name]=function() end end
    if failure.missingAPI then gl[failure.missingAPI]=nil end
    local env=setmetatable({gl=gl,GL={},Game={mapSizeX=8192,mapSizeZ=4096},
        Spring={Echo=function() end,TraceScreenRay=function() return 'ground',{2560,0,2048} end,
            GetCameraPosition=function() return 2560,1000,2048 end}}, {__index=_G})
    env.VFS={LoadFile=read,Include=function(path) return loadIn(path,env) end}
    local factory=loadIn('luaui/widgets_mosaic/include/radiance_propagation.lua',env)
    return {factory=factory,env=env,live=live,bound=bound,counts=counts,textures=textures,
        shaders=shaders,fbos=fbos,passes=passes,uniforms=uniforms}
end
local domain={x=1024,z=512,span=1024}
local function draw(s)
    return s:Draw('emission','occupancy',.3,128,256,false,domain,'coarse-emission','coarse-occupancy')
end
local function noLeaks(h) for id in pairs(h.live) do error('leaked '..id) end end

local h=harness();local solver=assert(h.factory(1024,true,true))
assert(solver.heightAware and not solver.ready and not solver.sourceReady)
assert(#solver.textures==4 and #solver.sourceTextures==4 and #solver.fbos==5)
assert(h.counts.texture==10 and h.counts.sourceBytes==8*1024*1024,'local provenance exceeded fixed 8 MiB budget')
local cdesc,rdesc=h.shaders[solver.cascadeShader],h.shaders[solver.resolveShader]
assert(cdesc.fragment:find('#define HEIGHT_AWARE 1',1,true) and rdesc.fragment:find('#define HEIGHT_AWARE 1',1,true))
assert(cdesc.uniformInt.parentSourceTex==5 and rdesc.uniformInt.cascadeSourceTex==3)
draw(solver);assert(solver.ready and solver.sourceReady and h.counts.mrt==5 and h.counts.rtt==0)
assert(h.counts.shader==4 and h.counts.fbo==5 and h.counts.texture==10,'direct Draw unexpectedly allocated a visibility cache')
for i=1,4 do
    local index=5-i;local pass=h.passes[i]
    assert(pass.radiance==solver.textures[index] and pass.source==solver.sourceTextures[index])
    if index<4 then assert(pass.parent==solver.textures[index+1] and pass.parentSource==solver.sourceTextures[index+1]) end
end
assert(h.passes[5].radiance==solver.unitTexture and h.passes[5].source==solver.unitSourceTexture
    and h.passes[5].resolveSource==solver.sourceTextures[1])
assert(h.uniforms[solver.resolveShader..':mapSize'][1]==1024 and h.uniforms[solver.resolveShader..':mapSize'][2]==1024)
assert(h.uniforms[solver.resolveShader..':domainOrigin'][1]==1024 and h.uniforms[solver.resolveShader..':domainOrigin'][2]==512)
for unit=0,5 do assert(h.bound[unit]==false,'sampler binding leaked: '..unit) end
local texCount=h.counts.texture;draw(solver);assert(h.counts.texture==texCount,'refresh allocated new provenance targets')
assert(solver:Draw('e','o',1,0,128,false,nil)==false and not solver.ready and not solver.sourceReady,
    'camera-local source data survived a missing domain')
draw(solver);solver:Shutdown();solver:Shutdown();assert(not solver.unitSourceTexture);noLeaks(h)

-- Neither the global path nor old single-output factories allocate provenance.
for _,mode in ipairs({{false,true},{true,false}}) do
    h=harness();solver=assert(h.factory(1024,mode[1],mode[2]))
    assert(not solver.heightAware and not solver.unitSourceTexture and h.counts.fbo==0 and h.counts.sourceBytes==0)
    assert(not h.shaders[solver.cascadeShader].uniformInt.parentSourceTex)
    draw(solver);assert(h.counts.mrt==0 and h.counts.rtt==(mode[1] and 5 or 6))
    solver:Shutdown();noLeaks(h)
end

-- Every partially allocated optional path releases its FBOs before textures.
for _,kind in ipairs({'shader','texture','fbo','invalidFBO'}) do
    local maxCount=kind=='shader' and 4 or (kind=='texture' and 10 or 5)
    for index=1,maxCount do
        h=harness({[kind]=index});local failed,reason=h.factory(1024,true,true)
        assert(not failed and reason,'failed allocation did not fail closed: '..kind..index);noLeaks(h)
    end
end
for _,api in ipairs({'CreateFBO','DeleteFBO','ActiveFBO','IsValidFBO'}) do
    h=harness({missingAPI=api});local failed,reason=h.factory(1024,true,true)
    assert(not failed and reason and h.counts.shader==0 and h.counts.texture==0);noLeaks(h)
end

-- The real Local module retries ordinary lighting once if optional source
-- targets are unsupported. A ready source pointer never survives refresh,
-- disabled/invalid domains, or shutdown.
for _,failure in ipairs({{}, {heightShader=true}, {texture=2}, {invalidFBO=1}, {missingAPI='ActiveFBO'}}) do
    h=harness(failure)
    local detail=loadIn('luaui/widgets_mosaic/include/radiance_local.lua',h.env).New()
    local captures=0
    local function capture()
        captures=captures+1
        assert(not detail.ready and detail.sourceTexture==nil,'refresh exposed stale source positions')
    end
    local function refresh() detail:Refresh(2,'coarse-emission','coarse-occupancy',capture,capture) end
    refresh();assert(detail.ready and detail.texture and captures==2,'optional failure removed local lighting')
    if next(failure) then
        assert(not detail.sourceTexture and not detail.solver.heightAware and detail.sourceFailure)
    else
        assert(detail.sourceTexture==detail.solver.unitSourceTexture and detail.solver.sourceReady)
    end
    local allocated=h.counts.texture;refresh();assert(detail.ready and h.counts.texture==allocated,'local fallback retried each refresh')
    detail.enabled=false;refresh();assert(not detail.ready and not detail.sourceTexture and not detail.domain)
    detail.enabled=true;refresh();assert(detail.ready)
    h.env.Spring.TraceScreenRay=function() return nil end
    refresh();assert(not detail.ready and not detail.sourceTexture)
    detail:Shutdown();detail:Shutdown();assert(not detail.sourceTexture and not detail.texture);noLeaks(h)
end
print('PASS: local paired source MRT, fixed 8 MiB provenance, sampler/domain routing, zero feedback, unchanged global path, allocation failure cleanup, lighting fallback and stale-source invalidation')

-- Drive the actual local camera and occupancy modules. Only C2..C0 and the
-- resolve may reuse visibility. Lighting and provenance are drawn every time.
local function localScene(mock)
    local occupancy=loadIn('luaui/widgets_mosaic/include/radiance_occupancy.lua',mock.env)
    local detail=loadIn('luaui/widgets_mosaic/include/radiance_local.lua',mock.env).New(occupancy.Draw)
    local scene={detail=detail,atlas=occupancy.New(8192,4096,1024,4,512),layer=2,x=2560,repairs=0}
    mock.env.Spring.TraceScreenRay=function() return 'ground',{scene.x,0,2048} end
    mock.env.Spring.GetCameraPosition=function() return scene.x,1000,2048 end
    local function capture(_,_,rect) if rect then scene.repairs=scene.repairs+1 end end
    function scene:refresh(expected,discarded)
        local start=#mock.passes+(discarded or 0)
        detail:Refresh(self.layer,'coarse-emission','coarse-occupancy',capture,capture,self.revision)
        local solver=detail.solver
        assert(detail.ready and solver.heightAware and solver.sourceReady and detail.sourceTexture==solver.unitSourceTexture,
            'cache path lost paired lighting')
        assert(#mock.passes==start+5 and not mock.bound[7],'visibility cache changed pass count or leaked a sampler')
        local mode='bypass'
        for i=1,5 do
            local pass=mock.passes[start+i]
            local desc=mock.shaders[pass.shader]
            local cached=desc.fragment:find('#define CACHE_VISIBILITY 1',1,true)~=nil
            assert(pass.radiance==(solver.textures[5-i] or solver.unitTexture)
                and pass.source==(solver.sourceTextures[5-i] or solver.unitSourceTexture),'cache replaced lighting attachments')
            assert(cached==(pass.visibility~=nil),'visibility output and shader disagree')
            if i==2 and cached then mode=pass.valid==1 and 'warm' or 'cold' end
            if i==1 or mode=='bypass' then
                assert(not cached and pass.shader==(i==5 and solver.resolveShader or solver.cascadeShader),
                    'C3 and bypass draws must use the original shader')
            else
                assert(cached and desc.uniformInt.visibilityTex==7 and pass.sampled and pass.valid==(mode=='warm' and 1 or 0),
                    'incorrect cache shader, sampler or integer validity')
                if mode=='warm' then
                    local last=mock.passes[start+i-5]
                    assert(last and last.visibility and pass.sampled==last.visibility,'cache did not read the previous output')
                    assert(pass.visibility~=last.visibility,'cache did not alternate targets')
                end
            end
        end
        assert(not expected or mode==expected,'expected '..tostring(expected)..', got '..mode)
        return mode
    end
    return scene
end

h=harness()
local scene=localScene(h)
scene:refresh('cold')
scene.x=scene.x+2 -- sub-cell movement retains the snapped patch
scene:refresh('warm')
scene:refresh('warm')
local seen={}
for i=2,5 do
    for _,id in ipairs({h.passes[i].visibility,h.passes[i+5].visibility}) do
        assert(not seen[id],'two passes shared a visibility target')
        seen[id]=true
    end
    assert(h.passes[i].visibility==h.passes[i+10].visibility,'expected two alternating visibility targets')
end
scene.x=scene.x+8
scene:refresh('bypass')
scene:refresh('cold')
scene:refresh('warm')
scene.layer=3
scene:refresh('cold')
scene:refresh('warm')
scene.revision=1
scene:refresh('cold')
scene:refresh('warm')
local function run(building,visit,bands,atlas)
    visit(building,-12,0,-12,12,24,12,bands,atlas)
end
local function addBlocker(id,x)
    local building={ux=x,uy=300,uz=2048,right={1,0,0},up={0,1,0},front={0,0,1}}
    assert(scene.atlas:Replace(id,building,run,scene.detail))
end
addBlocker(1,scene.x)
assert(scene.detail.occupancyUpdates,'missing local occupancy repair')
scene:refresh('cold')
scene:refresh('warm')
assert(scene.repairs==1,'did not apply the local occupancy repair')
-- Outside the patch the same band is still visible to coarse ray samples.
addBlocker(2,7400)
assert(not scene.detail.occupancyUpdates and scene.detail.visibilityDirty,'missed remote blocker')
scene:refresh('cold')
scene:refresh('warm')
scene.detail.cacheEnabled=false
scene:refresh('bypass')
scene.detail.cacheEnabled=true
scene:refresh('cold')
scene:refresh('warm')
scene.detail:Shutdown();scene.detail:Shutdown();noLeaks(h)

-- Discover the optional allocation ordinals from the successful run, leaving
-- the harness independent of capture texture and shader allocation order.
local function failCache(kind,id,discarded)
    local mock=harness({[kind]=id and assert(tonumber(id:match('%d+$'))) or true})
    local fallback=localScene(mock)
    fallback:refresh('bypass',discarded)
    if discarded then
        local restarted=mock.passes[discarded+1]
        assert(restarted.input==fallback.detail.emission and restarted.coarse=='coarse-emission',
            'fallback did not restore local and coarse emission')
        for i=2,discarded do assert(mock.passes[i].visibility,'expected a partially completed cache draw') end
    end
    local counts=mock.counts
    local shaders,textures,fbos=counts.shader,counts.texture,counts.fbo
    fallback:refresh('bypass')
    assert(counts.shader==shaders and counts.texture==textures and counts.fbo==fbos,'failed visibility allocation retried')
    fallback.detail:Shutdown();noLeaks(mock)
end
-- Unrouted colour 2 aborts after C3. A failed resolve binding discards all
-- four drawn levels. Both must re-run the entire original solve immediately.
failCache('unrouted',nil,1)
failCache('resolveBind',nil,4)
for id,desc in pairs(h.shaders) do
    if desc.fragment:find('#define CACHE_VISIBILITY 1',1,true) then failCache('shader',id) end
end
for id,desc in pairs(h.fbos) do
    if desc.color2 then
        failCache('texture',desc.color2)
        failCache('fbo',id)
        failCache('invalidFBO',id)
    end
end
print('PASS: visibility cache ping-pong, camera and geometry invalidation, disabled bypass and paired lighting fallback')
