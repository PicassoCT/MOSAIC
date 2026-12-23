-- Run through run.sh -- lua tests/house_icon_holograms_lifecycle.lua
-- Use the real renderer and mesh with Recoil's actual icon API spelling.
local function read(path)
    local f = assert(io.open(path)); local s = f:read('*a'); f:close(); return s
end
local source = read('luarules/gadgets/gfx_house_icon_holograms.lua')
local function fixture(options)
    options = options or {}
    local s = {icon=true, drawIcon=true, enabled=1, los=true, draws=0,
        vertices=0, lists=0, deleted=0, messages={}, grids={}, masks=0, contours=0,
        textures=0, textureAttempts=0, deletedTextures=0, fbos=0, deletedFBOs=0, shaders=0, deletedShaders=0,
        width=640, height=480, originX=17, originY=23, cubeOption=options.cubes and 1 or 0,
        drawMask=255, inView=true, gameFrame=0}
    local function noop() end
    local spring = {
        UnitIconSetDraw=function(id, draw) assert(id==7); s.drawIcon=draw end,
        IsUnitIcon=function() return s.icon end,
        ValidUnitID=function() return true end,
        GetAllUnits=function() return {7} end,
        GetUnitDefID=function() return 1 end,
        GetConfigInt=function(name)
            if name=='MosaicHouseCubes' then return s.cubeOption end
            return s.enabled
        end,
        GetUnitEngineDrawMask=function() return s.drawMask end,
        SetUnitEngineDrawMask=function(_,mask) s.drawMask=mask end,
        UnitIconGetDraw=function() return s.drawIcon end,
        GetUnitRulesParam=function(_,name)
            if name=='raid_interior_hidden' then return s.raid and 1 or 0 end
        end,
        IsGUIHidden=function() return s.hidden end,
        GetSpectatingState=function() return false,false end,
        GetMyAllyTeamID=function() return 0 end,
        IsUnitInView=function() return s.inView end,
        GetUnitIsCloaked=function() return s.cloaked end,
        GetUnitNoDraw=function() return s.noDraw or false end,
        GetUnitLosState=function() return {los=s.los} end,
        GetViewGeometry=function() return s.width,s.height,s.originX,s.originY end,
        GetGameSeconds=function() return 1 end,
        GetGameFrame=function() return s.gameFrame end,
        GetUnitNoSelect=function() return s.noSelect or false end,
        SetUnitNoSelect=function(_,value) s.noSelect=value end,
        SetUnitNoDraw=function(_,value) s.noDraw=value end,
        GetUnitBasePosition=function() return 0,0,0 end,
        GetUnitVectors=function() return {0,0,1},{0,1,0},{-1,0,0} end,
        Echo=function(message) s.messages[#s.messages+1]=message end,
    }
    if options.missingAPI then spring.UnitIconSetDraw=nil end
    if options.missingDrawMaskAPI then spring.SetUnitEngineDrawMask=nil end
    local gl = setmetatable({
        CreateShader=function(spec)
            assert(spec.vertex:find('gl_Position') and spec.fragment:find('fragColor'))
            s.shaderAttempted=true
            s.shaders=s.shaders+1
            if not options.shaderFailure and not (options.contourFailure and s.shaders==2) then return s.shaders end
        end,
        GetShaderLog=function() return 'test shader failure' end,
        DeleteShader=function() s.deletedShaders=s.deletedShaders+1 end,
        GetUniformLocation=function(_,name) return name end,
        Uniform=function(name,value,x)
            if name=='maskPass' then s.pass=value end
            if name=='cubeMode' then s.cubeShader=value end
            if name=='cubeColor' then s.cubeRed=value end
            if name=='viewportOrigin' then assert(value==s.originX and x==s.originY) end
        end,
        CreateTexture=function(w,h,spec)
            assert(w==s.width and h==s.height)
            -- Match the engine's default: a missing format creates RGBA8.
            -- BAR105 omits sized texture formats from the Lua GL table.
            local expected=s.textureAttempts%2==0 and 0x8058 or 0x81A6
            s.textureAttempts=s.textureAttempts+1
            assert((spec.format or 0x8058)==expected, 'depth attachment must use a depth texture')
            if options.textureFailure then return nil end
            s.textures=s.textures+1; return s.textures
        end,
        DeleteTexture=function() s.deletedTextures=s.deletedTextures+1 end,
        CreateFBO=function(spec)
            assert(spec.color0 and spec.depth)
            s.fbos=s.fbos+1; return s.fbos
        end,
        IsValidFBO=function() return not options.fboFailure end,
        DeleteFBO=function() s.deletedFBOs=s.deletedFBOs+1 end,
        CopyToTexture=function(_,dx,dy,x,y,w,h)
            assert(dx==0 and dy==0 and x==s.originX and y==s.originY)
            assert(w==s.width and h==s.height)
            s.copied=true
        end,
        ActiveFBO=function(_,fn,...)
            assert(s.copied, 'copy scene depth before mask rendering')
            s.inMask=true; fn(...); s.inMask=false
        end,
        Clear=function(bits) assert(s.inMask and bits==1, 'never clear copied scene depth') end,
        DepthMask=function(write)
            assert(not write or s.inMask or s.cubeOption==1,
                'only solid replacement cubes may write to main scene depth')
        end,
        TexRect=function() s.contours=s.contours+1 end,
        CreateList=function(fn) fn(); s.lists=s.lists+1; return s.lists end,
        DeleteList=function() s.deleted=s.deleted+1 end,
        BeginEnd=function(_,fn,...) fn(...) end,
        Vertex=function() s.vertices=s.vertices+1 end,
        CallList=function()
            if s.pass==1 then assert(s.inMask); s.masks=s.masks+1
            else assert(not s.inMask); s.draws=s.draws+1 end
        end,
    }, {__index=function() return noop end})
    if options.missingContourAPI then gl.CreateFBO=false end
    local env=setmetatable({gadget={}, Spring=spring, gl=gl,
        GL=options.exportedFormats and {QUADS=7,COLOR_BUFFER_BIT=1,RGBA8=0x8058,DEPTH_COMPONENT24=0x81A6}
            or {QUADS=7,COLOR_BUFFER_BIT=1}, GG={HouseIconShadowGrids=s.grids},
        UnitDefs={[1]={name='house_western0'}},
        VFS={Include=dofile, LoadFile=read},
        gadgetHandler={IsSyncedCode=function() return false end,
            RemoveGadget=function() s.removed=true end},
    }, {__index=_G})
    local f
    if setfenv then f=assert(loadstring(source)); setfenv(f,env)
    else f=assert(load(source,'house icon renderer','t',env)) end
    f(); s.gadget=env.gadget; s.gadget:Initialize()
    function s:loadRaid()
        local raidEnv=setmetatable({gadget={}}, {__index=env})
        local text=read('luarules/gadgets/gfx_raid_interiors.lua')
        local chunk
        if setfenv then chunk=assert(loadstring(text));setfenv(chunk,raidEnv)
        else chunk=assert(load(text,'raid interiors','t',raidEnv)) end
        chunk()
        return raidEnv.gadget
    end
    function s:frame() self.gadget:DrawWorldPreUnit(); self.gadget:DrawWorld() end
    function s:geometry()
        self.grids[7]={dx=10,dy=10,dz=10,columns={{x=0,z=0,base=0,mask=1}}}
    end
    return s
end

local s=fixture()
assert(s.shaderAttempted and not s.removed, 'renderer must load with UnitIconSetDraw')
s:frame()
assert(s.drawIcon and s.draws==0, 'keep regular icon while geometry is unavailable')
s:geometry(); s:frame()
assert(not s.drawIcon and s.draws==1 and s.vertices==24, 'zoomed-out house must draw its voxel mesh')
s:frame()
assert(not s.drawIcon and s.draws==2 and s.lists==1, 'retain mesh and icon suppression across frames')
s.icon=false; s:frame()
assert(s.drawIcon and s.draws==2, 'zooming in must restore ordinary rendering')
s.icon=true; s:frame()
assert(not s.drawIcon and s.draws==3, 'zooming out must reactivate hologram')
s.enabled=0; s:frame()
assert(s.drawIcon and s.draws==3, 'option off must restore icon')
s.enabled=1; s:frame(); s.hidden=true; s:frame()
assert(s.drawIcon and s.draws==4, 'hidden GUI must stop the hologram')
s.hidden=false; s:frame(); s.los=false; s:frame()
assert(s.drawIcon and s.draws==5, 'LOS loss must stop the hologram')
s.los=true; s:frame(); s.cloaked=true; s:frame()
assert(s.drawIcon and s.draws==6, 'cloaking must stop the hologram')
s.cloaked=false; s:frame(); s:geometry(); s:frame()
assert(s.lists==2 and s.deleted==1, 'changed geometry must replace the cached mesh')
assert(s.masks==s.draws and s.contours==s.draws, 'each visible frame adds a mask and contour')
assert(s.textures==2 and s.fbos==1, 'reuse targets between frames')
s.gadget:ViewResize(); s.width=800; s.height=600; s:frame()
assert(s.textures==4 and s.deletedTextures==2 and s.deletedFBOs==1, 'resize releases old targets')
s.gadget:Shutdown()
assert(s.deletedTextures==s.textures and s.deletedFBOs==s.fbos and s.deletedShaders==2)
assert(s.drawIcon and s.deleted==2, 'shutdown must restore icon and release meshes')

local missing=fixture({missingAPI=true})
assert(missing.removed and not missing.shaderAttempted and missing.drawIcon)
assert(missing.messages[1]:find('Spring.UnitIconSetDraw',1,true), 'missing API must produce a diagnostic')
local exported=fixture({exportedFormats=true})
exported:geometry(); exported:frame()
assert(exported.masks==1 and exported.contours==1, 'also support engines exporting sized formats')
exported.gadget:Shutdown()
local failed=fixture({shaderFailure=true})
assert(failed.removed and failed.drawIcon and failed.messages[1]:find('Shader failed',1,true))
for _,option in ipairs({'missingContourAPI','contourFailure','textureFailure','fboFailure'}) do
    local fallback=fixture({[option]=true})
    fallback:geometry(); fallback:frame(); fallback:frame()
    assert(not fallback.removed and not fallback.drawIcon and fallback.draws==2, option..': retain original material')
    assert(fallback.masks==0 and fallback.contours==0, option..': skip unavailable contour')
    if option=='fboFailure' then
        assert(fallback.fbos==1 and fallback.deletedFBOs==1, 'do not retry failed allocation every frame')
    end
    fallback.gadget:Shutdown()
    assert(fallback.drawIcon and fallback.deletedTextures==fallback.textures)
end
local recoveryOptions={fboFailure=true}
local recovery=fixture(recoveryOptions)
recovery:geometry(); recovery:frame()
recoveryOptions.fboFailure=false
recovery.gadget:ViewResize(); recovery:frame()
assert(recovery.masks==1 and recovery.contours==1 and recovery.draws==2, 'resize retries a failed contour allocation')
recovery.gadget:Shutdown()
print('house icon hologram lifecycle: passed (two passes, fallback, resize, cleanup)')

local cubes=fixture({cubes=true})
cubes.icon=false
cubes:frame()
assert(cubes.drawMask==255 and cubes.drawIcon, 'never hide a house before its replacement is ready')
cubes:geometry(); cubes:frame()
assert(cubes.drawMask==0 and not cubes.drawIcon and cubes.draws==1)
assert(cubes.cubeShader==1 and cubes.cubeRed==0.5255)
assert(cubes.textures==0 and cubes.masks==0 and cubes.contours==0,
    'cube mode must not allocate or render contour targets')
cubes.hidden=true; cubes.enabled=0; cubes:frame()
assert(cubes.drawMask==0 and cubes.draws==2, 'solid houses remain with GUI and holograms disabled')
cubes.inView=false; cubes:frame()
assert(cubes.draws==2 and cubes.drawMask==0, 'cached offscreen models stay suppressed without cube submissions')
cubes.inView=true; cubes.los=false; cubes:frame()
assert(cubes.drawMask==255 and cubes.drawIcon and cubes.draws==2, 'LOS loss restores native ownership')
cubes.los=true; cubes:frame(); cubes.cloaked=true; cubes:frame()
assert(cubes.drawMask==255 and cubes.draws==3, 'cloaked houses must not be exposed')
cubes.cloaked=false; cubes:frame(); cubes.raid=true; cubes.noDraw=true; cubes:frame()
assert(cubes.drawMask==255 and not cubes.drawIcon and cubes.draws==4,
    'raid hiding takes precedence and its icon must not be restored')
cubes.raid=false; cubes.noDraw=false; cubes.drawIcon=true
cubes:frame(); cubes:geometry(); cubes:frame()
assert(cubes.lists==2 and cubes.deleted==1, 'damage refreshes cube geometry')
cubes.cubeOption=0; cubes:frame()
assert(cubes.drawMask==255 and cubes.drawIcon, 'turning off cubes restores normal models')
cubes.cubeOption=1; cubes:frame(); cubes.gadget:Shutdown()
assert(cubes.drawMask==255 and cubes.drawIcon and cubes.deleted==cubes.lists)

local originalMask=fixture({cubes=true})
originalMask.drawMask=73; originalMask.drawIcon=false
originalMask:geometry(); originalMask:frame(); originalMask.gadget:Shutdown()
assert(originalMask.drawMask==73 and not originalMask.drawIcon,
    'restore exact previous mask and icon state')
local hiddenModel=fixture({cubes=true})
hiddenModel.drawMask=0; hiddenModel:geometry(); hiddenModel:frame()
assert(hiddenModel.draws==0 and hiddenModel.drawMask==0, 'do not expose a house hidden by another renderer')
local missingMask=fixture({cubes=true,missingDrawMaskAPI=true})
missingMask.icon=false; missingMask:geometry(); missingMask:frame()
assert(missingMask.drawMask==255 and missingMask.draws==0, 'missing suppression API retains native models')
local switched=fixture()
switched:geometry(); switched:frame(); switched.cubeOption=1; switched:frame()
assert(switched.deletedTextures==switched.textures and switched.drawMask==0)
switched.cubeOption=0; switched:frame()
assert(switched.drawMask==255 and switched.masks==2, 'normal holograms recover after cube mode')
switched.gadget:Shutdown()
print('solid house cubes: passed (replacement, no contour FBOs, visibility, raid hiding, damage, exact restoration and switching)')
local raidHouse=fixture({cubes=true})
raidHouse:geometry();raidHouse:frame()
local raid=raidHouse:loadRaid()
raidHouse.raid=true;raid:Update();raidHouse:frame()
assert(raidHouse.noDraw and raidHouse.noSelect and not raidHouse.drawIcon)
raidHouse.raid=false;raidHouse.gameFrame=6;raid:Update();raidHouse:frame()
assert(not raidHouse.noDraw and not raidHouse.noSelect and raidHouse.drawMask==0)
raidHouse.cubeOption=0;raidHouse.enabled=0;raidHouse:frame()
assert(raidHouse.drawIcon and raidHouse.drawMask==255, 'raid completion must not leave the original icon suppressed')
raidHouse.gadget:Shutdown();raid:Shutdown()
print('solid house cubes: real raid renderer restores underlying icon state after overlapping suppression')
