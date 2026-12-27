-- Real widget + map/local solvers, isolated GL handles and settings.
local root = 'luaui/widgets_mosaic/'
local function noop() end
local function run(optimized, saved, reject)
    local settings={MosaicFBO=optimized, MosaicRadianceQuality=saved}
    local live,serial,near,draws={},0,false,0
    local function alloc(kind,value)
        serial=serial+1
        live[serial]={kind=kind,value=value}
        return serial
    end
    local function release(kind)
        return function(id)
            assert(live[id] and live[id].kind==kind, 'unknown or already deleted '..kind)
            live[id]=nil
        end
    end
    local function count()
        local n=0
        for _ in pairs(live) do n=n+1 end
        return n
    end
    WG,widget,GL,UnitDefs,Game={},{},{},{},{mapSizeX=8192,mapSizeZ=4096}
    widgetHandler={RegisterGlobal=noop,DeregisterGlobal=noop}
    Spring={GetConfigInt=function(k,d) return settings[k] or d end,SetConfigInt=function(k,v) settings[k]=v end,
        GetGameFrame=function() return 14400 end,Echo=noop,
        TraceScreenRay=function() return 'ground',{1024,0,1024} end,
        GetCameraPosition=function() return 1024, near and 800 or 5000,1024 end}
    gl=setmetatable({
        GetViewSizes=function() return 1280,720 end,
        CreateTexture=function(w,h,opts)
            if reject=='paired' and w==384 and opts.format==0x8814 then return nil end
            return alloc('texture',w)
        end,
        CreateShader=function(src)
            local n=tonumber(src.fragment:match('#define BASE_PROBES (%d+)'))
            if reject and n==reject then return nil end
            return alloc('shader',n)
        end,
        GetShaderLog=function() return 'mock failure' end,
        CreateFBO=function(desc) return alloc('fbo',desc) end, IsValidFBO=function() return true end,
        DeleteTexture=release('texture'),DeleteShader=release('shader'),DeleteFBO=release('fbo'),
        RenderToTexture=function(id,draw,...) assert(live[id]);draw(...) end,
        ActiveFBO=function(id,draw,...)
            assert(live[id])
            if draw==true then local fn=...;fn(select(2,...)) else draw(...) end
        end,
        TexRect=function() draws=draws+1 end,
        BeginEnd=function(_,draw,...) draw(...) end
    },{__index=function() return noop end})
    VFS={LoadFile=function(path)
        local f=assert(io.open(path)); local src=f:read('*a'); f:close();return src
    end,Include=function(path)
        if path==root..'include/window_lighting.lua' or path==root..'include/headlight_live_field.lua' then return noop end
        if path==root..'include/radiance_scene.lua' then return function() return {Shutdown=noop} end end
        return dofile(path)
    end}
    local listCalls = 0
    gl.CreateList=function(draw,batch) draw(batch);return alloc('list') end
    gl.CallList=function(id)assert(live[id].kind=='list');listCalls=listCalls+1 end
    gl.DeleteList=release('list')
    if optimized==1 then
        local include=VFS.Include
        VFS.MAP='map'
        VFS.FileExists=function(path,mode)return path=='mosaic/lights.lua' and mode==VFS.MAP end
        VFS.Include=function(path,env,mode)
            if path~='mosaic/lights.lua' then return include(path,env,mode) end
            assert(mode==VFS.MAP)
            return {{x=100,z=200,y=10,color={1,.5,0},nightOnly=false}}
        end
    end
    local q=dofile(root..'include/radiance_quality.lua')
    dofile(root..'gfx_neonlights_radiancecascade.lua')
    widget:Initialize()
    assert(q.read()==2)
    if saved==5 then assert(settings.MosaicRadianceQuality==2) end
    reject=nil
    local function check(solver,n)
        assert(live[solver.cascadeShader].value==n and #solver.textures==4 and n%8==0)
        for i,tex in ipairs(solver.textures) do
            assert(live[tex].value==2*n)
            if solver.heightAware then assert(live[solver.sourceTextures[i]].value==2*n) end
        end
        assert(solver.ready and solver.baseInterval==8 and live[solver.unitTexture].value==512)
        if solver.heightAware then assert(live[solver.unitSourceTexture].value==512) end
    end
    local set=assert(WG.SetMosaicRadianceQuality)
    widget:DrawWorldPreUnit()
    check(WG.NeonRadiance,128)
    assert(WG.SetMosaicMapLights)
    assert((listCalls>0)==(optimized==1),'only configured maps should draw lights')
    local initial,old=count(),serial
    assert(set(2)==2 and set(6)==2 and serial==old)
    assert(set(3)==3 and count()==initial and not WG.GetRainRadiance())
    widget:DrawWorldPreUnit()
    check(WG.NeonRadiance,160)
    assert(not WG.GetRainRadiance().detail)
    near=true
    widget:Update(.21);widget:DrawWorldPreUnit()
    local patch=assert(WG.GetRainRadiance().detail)
    local mask,total=patch.occupancy,count()
    check(patch.solver,160)
    for _,failure in ipairs({192,'paired'}) do
        reject=failure
        local world,detail=WG.NeonRadiance,patch.solver
        assert(set(4)==3 and q.read()==3 and count()==total)
        assert(WG.NeonRadiance==world and WG.GetRainRadiance().detail.solver==detail)
        check(world,160);check(detail,160)
    end
    reject=nil
    for level,n in ipairs({96,128,160,192,256}) do
        assert(set(level)==level and q.read()==level)
        assert(not WG.GetRainRadiance() and not WG.NeonRadiance.ready)
        widget:DrawWorldPreUnit()
        check(WG.NeonRadiance,n)
        check(WG.GetRainRadiance().detail.solver,n)
        assert(count()==total and patch.occupancy==mask)
        local before=draws
        widget:Update(.19);widget:DrawWorldPreUnit()
        assert(draws==before,'quality changed lighting frequency')
    end
    local before=listCalls
    assert(WG.SetMosaicMapLights('port',{{x=10,z=20,y=90,color={0,1,1},nightOnly=false}}))
    assert(not WG.SetMosaicMapLights('port',{{x=-10,z=20,y=90,color={0,1,1}}}))
    widget:Update(.21);widget:DrawWorldPreUnit()
    assert(listCalls>=before+2,'missing coarse or local source')
    assert(count()==total+(optimized==1 and 0 or 1),'unexpected additional lists or FBOs')
    assert(WG.SetMosaicMapLights('port',nil))
    widget:Update(.21);widget:DrawWorldPreUnit()
    assert(count()==total)
    widget:Shutdown()
    assert(not WG.SetMosaicMapLights)
    assert(not WG.SetMosaicRadianceQuality and not WG.GetRainRadiance and not next(live))
end
run(0,99)
run(1,5,256)
print('PASS: all cascade sizes, Low startup, lazy zoom, paired sources, cached masks, failed swaps and cleanup')
