-- Run from repo root with Lua 5.4. Engine calls are mocked.
local function read(path) local f=assert(io.open(path));local s=f:read('*a');f:close();return s end
local source=read('luaui/widgets_mosaic/include/radiance_propagation.lua')
local function exercise(failShader,failTexture,singleOutput)
    local allocations, deleted, bound, passes={}, {}, {}, {}
    local shaders, textures=0,0
    local activeShader
    local uniforms={}
    local gl={
        CreateShader=function()
            shaders=shaders+1
            if shaders==failShader then return nil end
            local id='shader'..shaders;allocations[id]=true;return id
        end,
        CreateTexture=function(w,h,options)
            textures=textures+1
            if textures==failTexture then return nil end
            assert(w<=512 and h<=512 and options.fbo)
            local id='texture'..textures;allocations[id]=true;return id
        end,
        DeleteShader=function(id) assert(allocations[id] and not deleted[id]);deleted[id]=true end,
        DeleteTexture=function(id) assert(allocations[id] and not deleted[id]);deleted[id]=true end,
        GetShaderLog=function() return 'mock failure' end,
        GetUniformLocation=function(shader,name) return shader..':'..name end,
        UseShader=function(id) activeShader=id end,
        Uniform=function(loc,...) uniforms[loc]={...} end,
        UniformInt=function(loc,...) uniforms[loc]={...} end,
        Texture=function(unit,texture) bound[unit]=texture end,
        RenderToTexture=function(target,fn,...)
            for _,texture in pairs(bound) do assert(texture~=target,'Read/write feedback') end
            fn(...);passes[#passes+1]={target=target,shader=activeShader,index=uniforms['shader1:cascadeIndex'][1]}
        end,
    }
    setmetatable(gl,{__index=function() return function() end end})
    local env=setmetatable({gl=gl,GL={},Game={mapSizeX=8192,mapSizeZ=4096},VFS={LoadFile=function(path) return read(path) end}},{__index=_G})
    local factory=assert(load(source,'module','t',env))()
    local obj,reason=factory(1024,singleOutput)
    if failShader or failTexture then assert(not obj and reason) else
        assert(obj and not obj.ready)
        local domain=singleOutput and {x=1024,z=512,span=1024} or nil
        obj:Draw('emission','occupancy',0.3,128,256,false,domain,'coarseE','coarseO')
        assert(obj.ready and obj.heightMin==128 and obj.heightMax==256)
        assert(obj.baseInterval==8 and #passes==(singleOutput and 5 or 6))
        for i=1,4 do assert(passes[i].index==4-i and passes[i].target==obj.textures[5-i]) end
        assert(uniforms['shader2:intensity'][1]==(singleOutput and 1 or 0.3))
        assert(uniforms['shader1:localField'][1]==(singleOutput and 1 or 0))
        assert(uniforms['shader1:mapSize'][1]==(singleOutput and 1024 or 8192))
        assert(not bound[3] and not bound[4])
        assert(not bound[0] and not bound[1] and not bound[2] and activeShader==0)
        obj:Shutdown();assert(not obj.ready and not obj.texture and not obj.unitTexture)
        obj:Shutdown() -- idempotent cleanup
    end
    for id in pairs(allocations) do assert(deleted[id], 'Leaked '..id) end
end
exercise()
exercise(nil,nil,true)
for i=1,5 do exercise(nil,i,true) end
for i=1,4 do exercise(i,nil) end
for i=1,7 do exercise(nil,i) end
print('PASS: cascade ordering, no framebuffer feedback, intensity, readiness, bindings and cleanup at every allocation failure')

-- Whole widget wiring: default preview runs cascades, direct diagnostics are
-- opt-in, height changes reach capture/resolve, and WG/globals are removed.
local renders, captureUniforms, globals, serial=0, {}, {}, 0
local previewRects={}
local previewPosition={100,51,200}
local gameFrame, captureColor, missingMaterial=0,{},false
local env=setmetatable({widget={},WG={},UnitDefs={},Game={mapSizeX=8192,mapSizeZ=8192},GL={},Spring={
 ValidUnitID=function() return true end,GetUnitIsDead=function() return false end,
 GetGameFrame=function() return gameFrame end,GetUnitPiecePosDir=function() return table.unpack(previewPosition) end,
 GetSelectedUnits=function() return {42} end,
 GetUnitDefID=function() return 7 end,
 GetViewGeometry=function() return 1280,720,0,0 end,
 Echo=function() end,
},widgetHandler={RegisterGlobal=function(_,n,f) globals[n]=f end,
 DeregisterGlobal=function(_,n) globals[n]=nil end,RemoveWidget=function() error('Unexpected removal') end}}, {__index=_G})
env.gl=setmetatable({GetViewSizes=function() return 1280,720 end,
 CreateTexture=function() serial=serial+1;return serial end,
 CreateShader=function() serial=serial+1;return serial end,
 GetUniformLocation=function(_,name) return name end,
 Uniform=function(name,...) captureUniforms[name]={...} end,
 UniformInt=function(name,...) captureUniforms[name]={...} end,
 RenderToTexture=function(_,fn,...) renders=renders+1;fn(...) end,
 BeginEnd=function(_,fn,...) fn(...) end,
 Texture=function(slot,name) return not (missingMaterial and slot==1 and name=='%7:1') end,
 Color=function(...) captureColor={...} end,
 TexRect=function(...) previewRects[#previewRects+1]={...} end,
 GetShaderLog=function() return '' end,
}, {__index=function() return function() end end})
env.VFS={LoadFile=read,Include=function(path,includeEnv)
 return assert(load(read(path),path,'t',includeEnv or env))()
end}
sourceEnv=assert(load(read('luaui/widgets_mosaic/gfx_neonlights_radiancecascade.lua'),'widget','t',env));sourceEnv()
env.widget:Initialize();assert(env.WG.NeonRadiance and not env.WG.NeonRadiance.ready)
globals.RecieveAllNeonUnitsPieces({[42]={1}})
local captured={}
env.gl.UnitPiece=function(unit,piece)
 captured[#captured+1]={unit=unit,piece=piece,strength=captureUniforms.emissionStrength[1],project=captureUniforms.projectToBand[1],
  mask=captureUniforms.materialMasked[1],textured=captureUniforms.textured[1],color=captureColor}
end
globals.ReceiveObjectiveRadiancePieces({[43]={[7]=7}})

env.widget:Update(1);env.widget:DrawWorldPreUnit()
assert(renders==23 and env.WG.NeonRadiance.ready)
local objective,neon=false,false
for _,c in ipairs(captured) do
 if c.unit==43 then assert(c.strength==1 and c.project==1);objective=true end
 if c.unit==42 then assert(c.strength==0 and c.project==0);neon=true end
end
assert(objective and neon, 'daytime objective missing from emission capture')
local effects={
 [44]={[2]={piece=2,mode='material'}},
 [45]={[3]={piece=3,mode='cloud',preset='gasExplosion',born=0}},
 [46]={[4]={piece=4,mode='cloud',preset='steam',born=0}},
 [47]={[5]={piece=5,mode='cloud',preset='risingSmoke',born=0}},
}
local function captureEffects(frame)
 gameFrame=frame;captured={};globals.ReceiveObjectiveRadiancePieces(effects)
 env.widget:Update(1);env.widget:DrawWorldPreUnit()
 local byUnit={};for _,c in ipairs(captured) do byUnit[c.unit]=c end
 return byUnit
end
local hot=captureEffects(15)
assert(hot[44].mask==1 and hot[44].textured==1 and hot[44].strength==1)
assert(hot[45].mask==0 and hot[45].textured==0 and hot[45].color[1]==1 and hot[45].color[2]<1)
assert(hot[45].strength>0 and hot[47].strength>0 and not hot[46])
local cool=captureEffects(75)
assert(cool[45].strength<hot[45].strength,'explosion radiance did not cool')
assert(not captureEffects(120)[45],'expired explosion still emitted')
assert(not captureEffects(390)[47],'cold rising smoke still emitted')
missingMaterial=true
assert(not captureEffects(15)[44],'missing mask made the whole vehicle glow')
missingMaterial=false;gameFrame=0
assert(captureUniforms.materialMasked[1]==0,'material mask leaked into next capture')
-- Selected street furniture is masked and size-filtered in the real capture path.
env.unpack=table.unpack
env.Spring.GetUnitNoDraw=function() return false end
env.Spring.GetUnitIsCloaked=function() return false end
env.Spring.GetSpectatingState=function() return false,false end
env.Spring.GetUnitLosState=function() return {los=true} end
env.Spring.GetUnitPieceInfo=function(_,p)
 local size=p==10 and 100 or 4
 return {min={-size,-size,-size},max={size,size,size}}
end
env.Spring.GetUnitPieceMatrix=function() return 1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1 end
env.Spring.GetUnitVectors=function() return {0,0,1},{0,1,0},{-1,0,0} end
effects={ [48]={[10]={piece=10,mode='material',preset='placeable:10'}},
 [49]={[11]={piece=11,mode='material',preset='placeable:11'}} }
local street=captureEffects(0)
assert(street[48] and street[48].mask==1 and not street[49],'placeable size gate was bypassed')
env.Spring.GetUnitLosState=function() return {los=false,radar=true} end
assert(not captureEffects(0)[48],'placeable lit the scene outside LOS')
effects={ [48]={[10]={piece=10,mode='diffuse',preset='luxor_waterfall'}} }
assert(not captureEffects(0)[48],'waterfall leaked outside LOS')
env.Spring.GetUnitLosState=function() return {los=true} end
local water=assert(captureEffects(0)[48])
assert(water.color[3]>water.color[2] and water.color[2]>water.color[1] and water.strength>0 and water.strength<.25 and water.textured==0)
env.Spring.GetUnitLosState=function() return {los=false} end
local lampVertices=0
env.gl.Vertex=function() lampVertices=lampVertices+1 end
env.Spring.GetGroundHeight=function() return 0 end
effects={ [50]={[12]={piece=12,mode='lamp',preset='outpost_searchlight'}} }
local lamps=captureEffects(0)
assert(lampVertices==0,'roof lamp leaked outside LOS')
env.Spring.GetUnitLosState=function() return {los=true} end
lamps=captureEffects(0)
assert(lampVertices>0 and not lamps[50],'roof lamp rendered the structural mesh')
globals.ReceiveObjectiveRadiancePieces({})
captured={}
env.widget:Update(1);env.widget:DrawWorldPreUnit()
for _,c in ipairs(captured) do assert(c.unit~=43,'hidden objective still captured') end

assert(captureUniforms.heightRange[1]==0 and captureUniforms.heightRange[2]==128)
assert(captureUniforms.intensity[1]==1) -- source intensity is applied during capture
env.widget:TextCommand('radiancedebug height 256');env.widget:DrawWorldPreUnit()
assert(captureUniforms.heightRange[1]==256 and captureUniforms.heightRange[2]==384)
assert(env.WG.NeonRadiance.heightMin==256)
env.widget:DrawScreen()
env.widget:TextCommand('radiancedebug direct');renders=0
env.widget:Update(1);env.widget:DrawWorldPreUnit();assert(renders==16)
env.widget:DrawScreen()
-- All diagnostic panels must use the same bounded crop; exposure stays in preview.
env.widget:TextCommand('radiancedebug zoom 1024')
env.widget:DrawWorldPreUnit()
assert(captureUniforms.atlasSize[1]==1024 and captureUniforms.atlasSize[2]==1024)
assert(env.WG.NeonRadiance.heightMin==0)
env.widget:TextCommand('radiancedebug on')
local function checkPreview(cropped)
 previewRects={};env.widget:DrawScreen()
 assert(#previewRects==4)
 local first=previewRects[1]
 for _,rect in ipairs(previewRects) do
  for j=5,8 do assert(rect[j]==first[j] and rect[j]>=0 and rect[j]<=1) end
 end
 assert(math.abs(first[7]-first[5]-(cropped and 0.125 or 1))<1e-9)
 assert(captureUniforms.exposure[1]==8)
end
env.widget:TextCommand('radiancedebug exposure 8')
checkPreview(true)
-- Moving to the far map edge preserves crop size instead of stretching it.
previewPosition={8190,51,8190};checkPreview(true)
env.widget:TextCommand('radiancedebug zoom off');checkPreview(false)
previewPosition={100,300,200}
env.widget:TextCommand('radiancedebug emitter 42 1')
env.widget:DrawWorldPreUnit();assert(env.WG.NeonRadiance.heightMin==256)
-- Scene consumes its independent 0–128 band even after preview focus at 300.
env.widget:TextCommand('radiancelight test on')
env.widget:DrawWorld()
assert(captureUniforms.heightRange[1]==0 and captureUniforms.heightRange[2]==128)
assert(captureUniforms.nightIntensity[1]==1 and captureUniforms.strength[1]==2)
assert(captureUniforms.textured[1]==1)
env.widget:TextCommand('radiancelight strength 3');env.widget:DrawWorld()
assert(captureUniforms.strength[1]==3)
env.widget:TextCommand('radiancelight off')
captureUniforms.nightIntensity=nil;env.widget:DrawWorld();assert(not captureUniforms.nightIntensity)
env.widget:TextCommand('radiancelight on');env.widget:DrawWorldPreUnit();env.widget:DrawWorld()
assert(captureUniforms.nightIntensity[1]==1)
env.widget:TextCommand('radiancedebug off');previewRects={};env.widget:DrawScreen();assert(#previewRects==0)
env.widget:TextCommand('radiancelight test off')
captureUniforms.nightIntensity=nil;env.widget:DrawWorld();assert(captureUniforms.nightIntensity[1]==1)
-- The shared live field now contains per-source scaling (daylight fires remain lit).
assert(captureUniforms.headlightIntensity[1]==1)
local carGains,combatNight={},{}
env.WG.CaptureVehicleHeadlightEmission=function(_,_,gain) carGains[#carGains+1]=gain end
env.WG.CaptureCombatLightEmission=function(_,_,gain,night)
 assert(gain==1 or gain==.08);combatNight[#combatNight+1]=night
end
env.widget:DrawWorld()
assert(#carGains==0 and #combatNight>0 and combatNight[#combatNight]==0,'daylight source gating')
env.widget:TextCommand('radiancelight test on');env.widget:Update(.11);env.widget:DrawWorld()
assert(carGains[#carGains]==1 and combatNight[#combatNight]==1,'night gain applied twice')
env.WG.CaptureVehicleHeadlightEmission=nil;env.WG.CaptureCombatLightEmission=nil
env.widget:TextCommand('radiancelight test off')
-- Direct standalone sources are automatic but NEVER drawn into cascade emission.
env.UnitDefs={[7]={name='house_asian3'}}
env.Spring.GetAllUnits=function() return {42} end
env.Spring.GetUnitPosition=function() return 400,900,600 end
env.Spring.GetUnitRulesParam=function(_,key)
 if key=='mosaic_window_revision' or key=='mosaic_window_piece_count' or key=='mosaic_window_piece_1' then return 1 end
end
env.Spring.GetUnitTransformMatrix=function()return 1,0,0,0,0,1,0,0,0,0,1,0,400,900,600,1 end
env.Spring.GetUnitPieceMatrix=function()return 1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1 end
env.Spring.GetUnitPieceInfo=function()return {min={-30,0,-40},max={30,400,40}}end
env.gl.CreateFBO=function() return 'window-fbo' end
env.gl.IsValidFBO=function() return true end
env.gl.CreateList=function() return 'window-points' end
env.gl.ActiveFBO=function(_,fn,...) fn(...) end
env.Spring.GetGroundHeight=function()return 0 end
env.gl.ReadPixels=function(_,__,w,h)
 local p={}
 for x=1,w do p[x]={};for y=1,h do
  p[x][y]=w==2 and {x-1,y-1,0,1} or w==256 and {400+x,900+y,600+y,0} or {0,0,0,0}
 end end
 return p
end
local windowCaptures=0
env.gl.Unit=function(id) assert(id==42);windowCaptures=windowCaptures+1 end
env.widget:TextCommand('windowlight auto')
env.widget:TextCommand('windowlight test on')
env.widget:Update(1);env.widget:DrawWorldPreUnit()
-- The synced gadget sends removal for every destroyed unit, including units
-- which never supplied any shadow columns. City activity must not restart the
-- 16-frame window bake on every cascade refresh.
for i=1,20 do
 globals.ReceiveBuildingShadowColumnsRemove(99)
 globals.ReceiveBuildingShadowColumnsBegin(98,7,16,128)
 globals.ReceiveBuildingShadowColumnsEnd(98) -- empty, previously absent blocker
 env.widget:Update(0.21);env.widget:DrawWorldPreUnit()
end
env.widget:Update(0.21);env.widget:DrawWorldPreUnit()
assert(windowCaptures>0,'automatic standalone was never captured by the widget')
assert(captureUniforms.captureOrigin[1]>=400 and captureUniforms.captureOrigin[3]>=600)
env.widget:DrawWorld();assert(captureUniforms.windowGain[1]==1,'direct field was not added during scene composition')
local windowCount=windowCaptures
env.widget:Update(1);env.widget:DrawWorldPreUnit()
assert(windowCaptures==windowCount,'cascade refresh recaptured static windows')
assert(not captureUniforms.taperAmount,'removed taper still executed')
-- Real blocker changes still rebuild the field, retaining its last completed
-- presentation until the replacement is ready.
env.Spring.GetUnitBasePosition=function()return 500,0,500 end
env.Spring.TraceScreenRay=function()return "ground",{512,0,512} end
env.Spring.GetCameraPosition=function()return 512,900,512 end
env.widget:Update(0.21);env.widget:DrawWorldPreUnit()
local patch=assert(env.WG.GetRainRadiance().detail)
local maskDraws,renderTarget=0,env.gl.RenderToTexture
env.gl.RenderToTexture=function(target,...)
 if target==patch.occupancy then maskDraws=maskDraws+1 end
 return renderTarget(target,...)
end
for i=1,20 do
 globals.ReceiveBuildingShadowColumnsRemove(900+i)
 env.widget:Update(0.21);env.widget:DrawWorldPreUnit()
end
assert(maskDraws==0,'ordinary unit deaths or lighting refreshes redrew static buildings')
local function finishChangedBlockers()
 local initial=maskDraws
 env.widget:Update(0.21);env.widget:DrawWorldPreUnit();env.widget:DrawWorld()
 assert(captureUniforms.windowGain[1]>0,'changed blocker blanked the published window field')
 for i=1,16 do env.widget:DrawWorldPreUnit() end
 env.widget:Update(0.21);env.widget:DrawWorldPreUnit();env.widget:DrawWorld()
 assert(captureUniforms.windowGain[1]==1,'window bake failed to recover after a real blocker change')
 assert(windowCaptures==windowCount,'blocker update recaptured static facade geometry')
 assert(maskDraws==initial+1,'each building change must update the local mask exactly once')
end
local function addBlocker()
 globals.ReceiveBuildingShadowColumnsBegin(98,7,16,128)
 globals.ReceiveBuildingShadowColumn(98,0,0,0,1)
 globals.ReceiveBuildingShadowColumnsEnd(98)
 finishChangedBlockers()
end
addBlocker()
globals.ReceiveBuildingShadowColumnsRemove(98);finishChangedBlockers()
addBlocker()
globals.ReceiveBuildingShadowColumnsBegin(98,7,16,128)
globals.ReceiveBuildingShadowColumnsEnd(98);finishChangedBlockers()
env.gl.RenderToTexture=renderTarget
env.Spring.GetCameraPosition,env.Spring.TraceScreenRay=nil,nil
-- Fog explicitly requests an on-demand envelope; ground radiance alone is never enough.
local fogAPI=assert(env.WG.GetMosaicFogRadiance)
env.Spring.GetUnitDefDimensions=function() return {minx=-30,maxx=30,minz=-40,maxz=40,miny=-8,maxy=392} end
assert(not fogAPI(),'height field allocated without a fog consumer')
env.widget:Update(0.21);env.widget:DrawWorldPreUnit()
assert(not fogAPI(),'direct ground windows were incorrectly exposed as fog/cascade sources')
globals.ReceiveObjectiveRadiancePieces({[43]={[7]=7}})
env.widget:Update(0.21);env.widget:DrawWorldPreUnit()
local field=assert(fogAPI())
assert(field.version==1 and field.texture and field.heights and field.occupancy)
assert(captureUniforms.sourceY[1]==892 and captureUniforms.sourceY[2]==1292,'fog ignored unit world height')
env.widget:Update(1);env.widget:DrawWorldPreUnit();assert(not fogAPI(),'unused height field remained ready')
env.widget:Update(0.21);env.widget:DrawWorldPreUnit();assert(fogAPI(),'fog request did not restart metadata')
local benchmarkOptions=env.widget:GetRenderBenchmarkOptions()
for _,key in ipairs({'radiance_detail','mobile_shadows','moving_lights'}) do
 local option=benchmarkOptions[key]
 if option then
  option.set(false);assert(env.widget:GetRenderBenchmarkOptions()[key].value==false)
  option.set(option.value);assert(env.widget:GetRenderBenchmarkOptions()[key].value==option.value)
 end
end
benchmarkOptions.radiance.set(false)
local frozenRenders,frozenPreviews=renders,#previewRects
env.widget:Update(1);env.widget:DrawWorldPreUnit();env.widget:DrawWorld();env.widget:DrawScreen()
assert(renders==frozenRenders and #previewRects==frozenPreviews,'benchmark still submitted radiance draws')
assert(not fogAPI() and not env.WG.GetRainRadiance() and not env.WG.IsVehicleHeadlightCascadeActive(),
 'benchmark exposed stale radiance to consumers')
benchmarkOptions.radiance.set(true)
env.widget:Update(.21);env.widget:DrawWorldPreUnit()
assert(renders>frozenRenders and env.WG.GetRainRadiance(),'radiance did not recover after benchmark')
env.widget:TextCommand('radiancelight off');assert(not fogAPI(),'disabled cascade exposed stale fog light')
-- Sky releases use assembled shadow-column roofs, including ground elevation,
-- and stop seeing a roof as soon as that building is removed.
env.Spring.GetUnitBasePosition=function()return 100,25,200 end
env.Spring.GetUnitVectors=function()return {0,0,1},{0,1,0},{-1,0,0} end
globals.ReceiveBuildingShadowColumnsBegin(98,7,16,32)
globals.ReceiveBuildingShadowColumn(98,0,0,10,5) -- highest occupied level is three
assert(not globals.GetParadeRoofHeight(100,200,20),'partial roof exposed before assembly')
globals.ReceiveBuildingShadowColumnsEnd(98)
assert(globals.GetParadeRoofHeight(100,200,20)==131,'roof ignored voxel levels/base/world elevation')
assert(not globals.GetParadeRoofHeight(500,200,20),'distant roof influenced release')
globals.ReceiveBuildingShadowColumnsRemove(98)
assert(not globals.GetParadeRoofHeight(100,200,20),'destroyed building retained a roof')
env.widget:Shutdown();assert(not env.WG.NeonRadiance and next(globals)==nil)
assert(not env.WG.GetMosaicFogRadiance,'stale fog provider after shutdown')
print('PASS: widget propagation/default view, lazy direct diagnostics, height selection, day/night intensity, WG ownership and shutdown')

-- Deferred mode owns no screen textures; depth fallback owns at most one.
local function checkScene()
 local dimensions={1280,720,12,34}
 local deferred=false
 local textures,deleted,bound,uniforms={},{},{},{}
 local allocations,copies,draws=0,0,0
 local failAllocation=false
 local lastBlend,lastDepthMask,lastShader
 local sceneEnv=setmetatable({GL={ONE=1,SRC_ALPHA=2,ONE_MINUS_SRC_ALPHA=3},
  Game={mapSizeX=8192,mapSizeZ=8192},Platform={glSupportClipSpaceControl=true},
  VFS={LoadFile=read},Spring={
   GetViewGeometry=function() return table.unpack(dimensions) end,
   GetConfigInt=function() return deferred and 1 or 0 end,
   Echo=function() end,
  }},{__index=_G})
 sceneEnv.gl=setmetatable({
  CreateShader=function() return 1 end,DeleteShader=function(id) assert(id==1) end,
  GetUniformLocation=function(_,name) return name end,
  TextureInfo=function() return {xsize=dimensions[1],ysize=dimensions[2]} end,
  CreateTexture=function(x,y,opt)
   allocations=allocations+1;assert(x*y<=4*1024*1024 and not opt.fbo)
   if failAllocation then return nil end
   local id='depth'..allocations;textures[id]=true;return id
  end,
  DeleteTexture=function(id) assert(textures[id] and not deleted[id]);deleted[id]=true end,
  CopyToTexture=function(id,tx,ty,vpx,vpy,sx,sy)
   assert(textures[id] and not deleted[id] and tx==0 and ty==0)
   assert(vpx==12 and vpy==34 and sx==dimensions[1] and sy==dimensions[2]);copies=copies+1
  end,
  Uniform=function(name,...) uniforms[name]={...} end,
  UniformInt=function(name,...) uniforms[name]={...} end,
  UniformMatrix=function(name,value) uniforms[name]=value end,
  UseShader=function(id) lastShader=id end,
  Texture=function(unit,id) bound[unit]=id end,
  Blending=function(a,b) lastBlend={a,b} end,
  DepthMask=function(v) lastDepthMask=v end,
  TexRect=function()
   draws=draws+1;assert(bound[0]=='radiance' and bound[1]=='occupancy')
   assert(lastBlend[1]==1 and lastBlend[2]==1 and lastDepthMask==false)
   assert(uniforms.inverseProjection=='projectioninverse' and uniforms.inverseView=='viewinverse')
  end,
 },{__index=function() return function() end end})
 local factory=assert(load(read('luaui/widgets_mosaic/include/radiance_scene.lua'),'scene','t',sceneEnv))()
 local obj=assert(factory())
 local function draw(intensity) obj:Draw('radiance','occupancy',0,128,2,intensity or 0.25) end
 draw(0);assert(draws==0 and allocations==0)
 draw();assert(obj.mode=='depth copy' and copies==1 and allocations==1)
 draw();assert(copies==2 and allocations==1)
 local spot={x=10,y=80,z=30,range=300,direction={0,-1,0},outerCos=.98,color={1,.9,.7},gain=5}
 obj:Draw('radiance','occupancy',0,128,2,1,nil,nil,nil,nil,{spot})
 assert(uniforms.objectiveLightCount[1]==1 and uniforms['objectivePosRange[0]'][2]==80)
 assert(uniforms['objectiveDirCos[0]'][2]==-1 and uniforms['objectiveColorGain[0]'][4]==5)
 draw();assert(uniforms.objectiveLightCount[1]==0,'removed objective left a stale direct spotlight')
 assert(uniforms.nightIntensity[1]==0.25 and uniforms.clipZeroToOne[1]==1)
 for i=0,9 do assert(bound[i]==false) end
 assert(lastShader==0 and lastDepthMask==true and lastBlend[1]==2 and lastBlend[2]==3)
 deferred=true;draw();assert(obj.mode=='deferred' and deleted.depth1 and copies==4)
 assert(uniforms.deferred[1]==1 and allocations==1)
 deferred=false;dimensions={4096,2160,12,34};draw();draw()
 assert(obj.mode=='unavailable' and allocations==1,'Oversize depth texture allocated')
 dimensions={1920,1080,12,34};failAllocation=true;draw();draw()
 assert(allocations==2,'Failed allocation retried every frame')
 obj:Resize();failAllocation=false;draw();assert(allocations==3 and copies==5)
 obj:Shutdown();obj:Shutdown()
 for id in pairs(textures) do assert(deleted[id],'Leaked scene texture') end
end
checkScene()
print('PASS: scene buffer reuse, depth fallback, viewport, memory cap, failure recovery, day skip and GL cleanup')

-- Camera-local domain stability, one-time allocations and coarse input routing.
do
 local allocated,deleted,solves,captures=0,{},0,{}
 local zoom,x,z,layer,revision=1000,2560,2048,2,1
 local localEnv=setmetatable({Game={mapSizeX=8192,mapSizeZ=4096},GL={},
  Spring={Echo=function() end,TraceScreenRay=function() return "ground",{x,0,z} end,
   GetCameraPosition=function() return x,zoom,z end},
  gl={GetViewSizes=function() return 1280,720 end,
   CreateTexture=function(w,h) allocated=allocated+1;return "capture"..allocated end,
   DeleteTexture=function(id) assert(not deleted[id]);deleted[id]=true end,
   RenderToTexture=function(target,fn,...) fn(...) end},
  VFS={Include=function()
   return function(size,minimal)
    assert(size==1024 and minimal)
    return {unitTexture="fine",Shutdown=function() deleted.solver=true end,
     Draw=function(_,e,o,intensity,lo,hi,sceneOnly,domain,ce,co)
      solves=solves+1;assert(domain.span==1024 or domain.span==2048)
      assert(ce=="coarse-emission" and co=="coarse-occupancy" and lo==(layer-1)*128 and hi==layer*128)
     end}
   end
  end}},{__index=_G})
 local module=assert(load(read('luaui/widgets_mosaic/include/radiance_local.lua'),'local','t',localEnv))()
 local a=module.ChooseDomain(2560,2048,1000)
 local b=module.ChooseDomain(2563,2050,1000,1024)
 assert(a.x==b.x and a.z==b.z and a.span/512==2)
 assert(module.ChooseDomain(2560,2048,1500,1024).span==1024)
 assert(module.ChooseDomain(2560,2048,1700,1024).span==2048)
 assert(not module.ChooseDomain(2560,2048,4000,2048))
 local edge=module.ChooseDomain(8191,4095,1000)
 assert(edge.x+edge.span<=8192 and edge.z+edge.span<=4096)
 local detail=module.New()
 local function capture(layer,domain) captures[#captures+1]=layer end
 local function refresh() detail:Refresh(layer,"coarse-emission","coarse-occupancy",capture,capture,revision) end
 refresh();assert(detail.ready and allocated==2 and solves==1)
 assert(captures[1]==2 and captures[2]==1)
 refresh();assert(allocated==2 and solves==2)
 assert(#captures==3 and captures[3]==layer,'stationary lights must refresh without redrawing buildings')
 local function expectMask(dirty)
  local n=#captures
  refresh()
  assert(captures[n+1]==layer and #captures==n+(dirty and 2 or 1))
  if dirty then assert(captures[n+2]==layer-1) end
 end
 x,z=2563,2050;expectMask(false)
 x=2568;expectMask(true)
 z=2056;expectMask(true)
 layer=3;expectMask(true)
 revision=revision+1;expectMask(true);expectMask(false)
 zoom=1800;expectMask(true)
 zoom=1500;expectMask(false)
 local oldSolves=solves
 zoom=4000;refresh();assert(not detail.ready and solves==oldSolves)
 revision=revision+1;zoom=1800;expectMask(true)
 zoom=1000;expectMask(true);assert(detail.ready and allocated==2)
 detail.enabled=false;refresh();assert(not detail.ready)
 revision=revision+1;detail.enabled=true;expectMask(true)
 detail:Shutdown();detail:Shutdown();assert(deleted.solver and deleted.capture1 and deleted.capture2)
 assert(not detail.occupancyDomain)
 expectMask(true);assert(allocated==4);detail:Shutdown()
end
print('PASS: local patch snapping, zoom hysteresis, map-edge bounds, scene-band capture, reuse and cleanup')
