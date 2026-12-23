-- Real benchmark controller with deterministic wall/draw/simulation clocks.
local function copy(t) local r = {}; for k,v in pairs(t) do r[k]=v end; return r end
local function fixture(options)
    options = options or {}
    local h = {now=0, frame=0, gameFrame=0, width=1280, height=720, calls=0,
        paused=false, speed=1, records={}, config={MosaicHouseCubes=options.cubes and 1 or 0,
            Shadows=1, ShadowMapSize=4096, VSync=0}, changed=false, setters=0}
    local originalCamera = {name='spring',mode=4,px=400,py=300,pz=500,rx=-.4,ry=.9}
    h.camera = copy(originalCamera)
    h.widgets, h.draws, h.radiance = {}, {}, {}
    local names = {'SSAO','HeatHaze','Raymarched Rain','Dhubai volumetric weather','GUI Shader'}
    for _, name in ipairs(names) do
        local target = {GetRenderBenchmarkActivity=function() return true end}
        for _, callIn in ipairs({'DrawWorld','DrawScreenEffects'}) do
            target[callIn] = function() h.draws[name]=(h.draws[name] or 0)+1 end
        end
        h.widgets[name]=target
    end
    for _, key in ipairs({'radiance','radiance_detail','mobile_shadows','moving_lights'}) do
        h.radiance[key]=true
    end
    local function radianceOptions()
        local result = {}
        for key, value in pairs(h.radiance) do
            local optionKey=key
            result[key]={value=value,active=value,set=function(newValue)
                h.radiance[optionKey]=newValue;h.setters=h.setters+1
            end}
        end
        return result
    end
    h.widgets['NeonLight Radiance Cascade']={GetRenderBenchmarkOptions=radianceOptions}
    local WG = {GetVehicleHeadlightWetness=function() return options.dry and 0 or 1 end,
        DhubaiWeather={GetState=function() return 'fog',1 end}}
    h.WG = WG
    local function query(value) h.calls=h.calls+1;return value end
    local env = setmetatable({widget={},WG=WG,
        Game={mapSizeX=8192,mapSizeZ=8192,mapName='Test city'},
        widgetHandler={FindWidget=function(_,name) return h.widgets[name] end},
        Spring={
            GetTimer=function() return query(h.now) end, DiffTimers=function(a,b) return a-b end,
            GetDrawFrame=function() return h.frame end, GetGameFrame=function() return h.gameFrame end,
            GetGameSeconds=function() return h.gameFrame/30 end,
            GetCameraState=function()
                local state=copy(h.camera)
                if options.metadata then state.internalClock=h.now end
                return query(state)
            end,
            SetCameraState=function(state)
                h.camera=copy(state)
                if h.camera.height then
                    h.camera.height=math.min(6000,h.camera.height)
                    h.camera.dx,h.camera.dy,h.camera.dz=0,-math.cos(h.camera.angle),-math.sin(h.camera.angle)
                    h.camera.fov=h.camera.fov or 45
                end
                return true
            end,
            SetCameraTarget=function(x,y,z,transition,dx,dy,dz)
                assert(transition<0,'must bypass the controller to fix the actual rendered view')
                h.actualPose={x,y,z,dx,dy,dz}
                h.renderDelta=0
            end,
            GetCameraPosition=function()
                if h.actualPose then return h.actualPose[1]+(h.renderDelta or 0),h.actualPose[2],h.actualPose[3] end
                return h.camera.px+(h.renderDelta or 0),h.camera.height or h.camera.py,h.camera.pz
            end,
            GetCameraDirection=function()
                if h.actualPose then return h.directionX or h.actualPose[4],h.actualPose[5],h.actualPose[6] end
                return h.directionX or 0,-1,.3
            end,
            GetCameraFOV=function() return h.fov or 45,75 end,
            GetCameraNames=function() return {ta=1,spring=4} end,
            TraceScreenRay=function() return 'ground',{1000,0,2000} end,
            GetViewGeometry=function() return h.width,h.height end,
            GetVisibleUnits=function(team,radius,icons)
                assert(team==-1 and radius==nil and icons==true);return {1,2,3}
            end,
            GetGameSpeed=function() return h.speed,h.speed,h.paused end,
            GetConfigInt=function(key,default)
                if h.config[key] ~= nil then return h.config[key] end
                return default
            end,
            SetConfigInt=function(key,value,overlay)
                assert(key=='MosaicHouseCubes' and overlay==true,
                    'benchmark must never persist graphics choices or modify shadow settings')
                if h.failSet then error('injected config failure') end
                h.config[key]=value
            end,
            GetUnitEngineDrawMask=function() return 255 end, SetUnitEngineDrawMask=function() end,
            IsGUIHidden=function() return h.hidden or false end,
            Echo=function(line)
                h.records[#h.records+1]=line
                if line:find('event=phase',1,true) then
                    h.changed=not line:find('case=baseline',1,true)
                end
            end,
        }}, {__index=_G})
    setfenv(assert(loadfile('luaui/widgets_mosaic/dbg_render_benchmark.lua')),env)()
    h.widget=env.widget
    local rememberEnv=setmetatable({widget={},Spring=env.Spring,WG=WG},{__index=_G})
    setfenv(assert(loadfile('luaui/widgets_mosaic/camera_remember_mode.lua')),rememberEnv)()
    h.cameraRemember=rememberEnv.widget
    function h:command(text) self.widget:TextCommand('renderbench '..text) end
    function h:tick(seconds)
        local iterations=math.floor((seconds or .1)*10+.5)
        for i=1,iterations do
            self.now=self.now+.1
            self.frame=self.frame+(self.changed and 2 or 1)
            if not self.paused then self.gameFrame=self.gameFrame+3 end
            -- Recoil has already applied input to the rendered camera here.
            -- Changing controller state alone must NOT clear this displacement.
            if self.beforeUpdate then self.beforeUpdate() end
            self.widget:Update()
            if self.afterUpdate then self.afterUpdate() end
            self.widget:DrawScreenPost()
        end
    end
    function h:untilRecord(pattern,limit)
        for i=1,(limit or 2000) do
            for _,line in ipairs(self.records) do if line:find(pattern,1,true) then return line end end
            self:tick()
        end
        error('No record: '..pattern..'\n'..table.concat(self.records,'\n'))
    end
    function h:restored()
        for key,value in pairs(originalCamera) do assert(self.camera[key]==value,'camera restore '..key) end
        if self.actualPose then
            assert(self.actualPose[1]==originalCamera.px and self.actualPose[2]==originalCamera.py and
                self.actualPose[3]==originalCamera.pz,'rendered camera was not restored immediately')
        end
        assert(self.config.MosaicHouseCubes==(options.cubes and 1 or 0))
        assert(self.config.ShadowMapSize==4096 and self.config.Shadows==1)
        assert(self.WG.MosaicRenderBenchmarkNoBlur==nil)
        assert(self.WG.MosaicRenderBenchmarkCamera==nil)
        for _,value in pairs(self.radiance) do assert(value==true) end
    end
    h.originalDraws={}
    for name,target in pairs(h.widgets) do
        h.originalDraws[name]={DrawWorld=target.DrawWorld,DrawScreenEffects=target.DrawScreenEffects}
    end
    function h:drawsRestored()
        for name,expected in pairs(self.originalDraws) do
            local target=self.widgets[name]
            if target then
                assert(target.DrawWorld==expected.DrawWorld,name..' DrawWorld not restored')
                assert(target.DrawScreenEffects==expected.DrawScreenEffects,name..' effect not restored')
            end
        end
    end
    return h
end

local h=fixture()
h.widget:Update();h.widget:DrawScreenPost()
assert(h.calls==0 and #h.records==0,'idle benchmark queried the engine')
assert(not h.widget:TextCommand('renderbench_other start'))
h:command('invalid');assert(h.calls==0)
h:command('start 3')
assert(h.cameraRemember:GetConfigData().name=='spring','temporary benchmark view leaked into saved camera preference')
h:tick(2.9)
for _,line in ipairs(h.records) do assert(not line:find('event=sample',1,true),'measured warmup') end
h:untilRecord('event=comparison view=close case=cube_houses')
local comparison=h:untilRecord('event=comparison view=close case=cube_houses')
assert(comparison:find('saved_ms=',1,true) and comparison:find('baseline_drift_percent=0.00',1,true))
local gain=tonumber(comparison:match('fps_change_percent=([%d%.]+)'))
assert(gain>90 and gain<110,'incorrect bracketed baseline calculation')
h:untilRecord('reason=complete',5000)
h:restored();h:drawsRestored()
local comparisons,samples,wide=0,0,false
for _,line in ipairs(h.records) do
    if line:find('event=comparison',1,true) then comparisons=comparisons+1 end
    if line:find('event=sample',1,true) then
        samples=samples+1
        assert(line:find('visible_units=3',1,true) and line:find('game_seconds=',1,true))
        assert(line:find('shadow_size=4096',1,true) and line:find('viewport=1280x720',1,true))
        assert(line:find('activities=',1,true))
        if line:find('case=baseline',1,true) then
            assert(line:find('p95_interval_ms=100.000',1,true),'frame interval measurements missing')
        end
    end
    if line:find('view=wide',1,true) then wide=true end
end
assert(comparisons==20 and samples==42 and wide,'not all independent cases and views measured')
local calls=h.calls;h:tick(10);assert(h.calls==calls,'completed benchmark keeps polling')

-- Every individual option restores after cancellation; no cumulative toggles.
for _,id in ipairs({'detailed_houses','radiance_detail_off','mobile_shadows_off','moving_lights_off',
    'radiance_off','ssao_off','gui_blur_off','heat_haze_off','rain_off','volumetric_weather_off'}) do
    local t=fixture({cubes=true})
    t:command('start 3')
    t:untilRecord('view=close case='..id..' warmup')
    if id=='detailed_houses' then assert(t.config.MosaicHouseCubes==0) end
    if id=='gui_blur_off' then assert(t.WG.MosaicRenderBenchmarkNoBlur==true) end
    if id=='ssao_off' then
        t.widgets.SSAO:DrawWorld();assert(not t.draws.SSAO,'SSAO still drawing during disabled case')
    end
    t:command('stop');t:restored();t:drawsRestored()
end

local stopped=fixture();stopped:command('start 3')
stopped:untilRecord('view=close case=rain_off warmup')
stopped.widget:Shutdown();stopped:restored();stopped:drawsRestored()

local moved=fixture({metadata=true});moved:command('start 3');moved:tick(1.2)
moved.camera.px=moved.camera.px+10;moved:tick()
assert(moved.camera.px==1000,'benchmark did not hold the planned shot against input')
moved:untilRecord('event=comparison view=close case=cube_houses')
for _,line in ipairs(moved.records) do
    assert(not line:find('event=camera_relock',1,true) and not line:find('event=finished',1,true),
        'controller metadata/input interrupted a stable rendered view')
end
moved:command('stop');moved:restored()

local scrolling=fixture();scrolling:command('start 3')
scrolling.beforeUpdate=function() scrolling.renderDelta=300+200*math.sin(scrolling.now) end
scrolling:untilRecord('reason=complete',5000)
for _,line in ipairs(scrolling.records) do
    assert(not line:find('event=camera_relock',1,true),'engine input reached rendered benchmark frames')
end
scrolling.beforeUpdate=nil;scrolling:restored()

local disrupted=fixture();disrupted:command('start 3')
disrupted.afterUpdate=function()
    if disrupted.now>=3.5 then
        disrupted.renderDelta=10
        disrupted.afterUpdate=nil
    end
end
disrupted:tick(6)
local relock=disrupted:untilRecord('event=camera_relock')
assert(relock:find('position_delta=10.0000',1,true),'camera correction lacks diagnostic deltas')
for _,line in ipairs(disrupted.records) do assert(not line:find('event=sample',1,true),'contaminated sample was published') end
disrupted:untilRecord('event=sample')
assert(disrupted.now>=9.5,'camera recovery did not repeat warmup and measurement')
disrupted:command('stop');disrupted:restored()

local jitter=fixture();jitter:command('start 3')
jitter.afterUpdate=function()
    jitter.renderDelta=.01*math.sin(jitter.now)
    jitter.directionX=.00001*math.sin(jitter.now)
    jitter.fov=45+.001*math.sin(jitter.now)
end
jitter:untilRecord('event=sample')
for _,line in ipairs(jitter.records) do assert(not line:find('event=camera_relock',1,true),'subpixel jitter restarted sample') end
jitter.afterUpdate=nil;jitter:command('stop');jitter:restored()

local conflict=fixture();conflict:command('start 3')
conflict.afterUpdate=function() conflict.renderDelta=10*conflict.now end
conflict:untilRecord('reason=camera_lock_conflict')
conflict.afterUpdate=nil
-- The competing fixture callback also runs after restoration in the last tick.
assert(conflict.WG.MosaicRenderBenchmarkCamera==nil and conflict.config.MosaicHouseCubes==0)
local resized=fixture();resized:command('start 3');resized.width=1920;resized:tick()
resized:untilRecord('reason=viewport_changed');resized:restored()
local paused=fixture();paused.paused=true;paused:command('start 3')
paused:untilRecord('event=sample');assert(paused:untilRecord('event=sample'):find('sim_fps=0.00',1,true))
paused.paused=false;paused:tick();paused:untilRecord('reason=simulation_speed_changed');paused:restored()

local broken=fixture();broken:command('start 3')
broken:untilRecord('view=close case=ssao_off warmup')
broken.widgets.SSAO=nil;broken:tick();broken:untilRecord('reason=error');broken:restored()
local failing=fixture();failing:command('start 3');failing.failSet=true
failing:untilRecord('reason=error');failing:restored()

local dry=fixture({dry=true});dry.widgets.SSAO=nil;dry.radiance.mobile_shadows=false
dry:command('start 3');dry:untilRecord('event=comparison view=close case=rain_off',2500)
assert(dry:untilRecord('event=comparison view=close case=rain_off'):find('inactive_at_baseline_endpoints=true',1,true))
dry:untilRecord('event=skip case=ssao_off');dry:untilRecord('event=skip case=mobile_shadows_off')
dry:command('stop');assert(dry.radiance.mobile_shadows==false,'changed an initially disabled feature')

local custom=fixture()
custom.camera={name='ta',mode=1,px=41,py=0,pz=51,height=800,angle=.5,flipped=-1}
custom:command('close')
custom.camera={name='ta',mode=1,px=42,py=0,pz=52,height=4000,angle=.4,flipped=-1}
custom:command('wide');custom:command('start 3')
assert(custom.camera.px==41 and custom.camera.height==800)
custom:untilRecord('view=wide case=baseline',3000)
assert(custom.camera.px==42 and custom.camera.height==4000)
custom:command('stop');assert(custom.camera.px==42 and custom.camera.height==4000)
print('PASS: independent close/wide benchmarks, bracketed deltas, camera ownership, raw-state/subpixel jitter tolerance, contaminated-sample retries, bounded camera conflicts, opt-in idle cost, cancellation/shutdown/errors, exact restoration, inactive/skipped effects and custom cameras')
