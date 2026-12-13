-- Run from repository root with Lua 5.1 or LuaJIT.
unpack=unpack or table.unpack
local synced=true
local dead,cloak,nodraw,inlos,fullview,visible=false,false,false,true,false,true
local x,viewX,frame=0,0,30
local drawn,deleted,lastOrigin,lastDirection,lastTime=0,0
local created=0
local cameraY,cameraZ,frustumTests,lastOpacity=10,100,0,0
local wind,velocity,lastDrift={0,0,0},{0,0,0},{}
local windCalls,velocityCalls=0,0
local lastLength,lastPad,lastLanding,lastElectric,lastHair,lastSeed,capturedDraws
local lastWidth,lastStrands,lastCurl,lastStiffness,lastGravity
local activeRenderer, lastSand
GG={}; Game={gameSpeed=30}; gadget={}
gadgetHandler={IsSyncedCode=function() return synced end,RemoveGadget=function() error('unexpected removal') end,
    AddChatAction=function() end,RemoveChatAction=function() end,
    AddSyncAction=function() end,RemoveSyncAction=function() end}
VFS={Include=function(p)
    local module=dofile(p)
    if p=='luarules/gadgets/include/smoke_ribbon_renderer.lua' then
        return function(...)
            local renderer,err=module(...)
            activeRenderer=renderer
            return renderer,err
        end
    end
    return module
end,LoadFile=function() return '' end}
Spring={ValidUnitID=function(id) return id==7 end,GetUnitIsDead=function() return dead end,
    GetWind=function() windCalls=windCalls+1;return unpack(wind) end,
    GetUnitVelocity=function() velocityCalls=velocityCalls+1;return unpack(velocity) end,
    GetUnitPieceMap=function() return {smoke=2,root=1} end,
    GetCameraPosition=function() return 0,cameraY,cameraZ end,GetSpectatingState=function() return false,fullview end,
    GetMyAllyTeamID=function() return 0 end,GetUnitLosState=function() return {los=inlos,radar=true} end,
    GetUnitIsCloaked=function() return cloak end,GetUnitNoDraw=function() return nodraw end,
    GetUnitTransporter=function() return nil end,IsUnitIcon=function() return false end,
    GetUnitPiecePosDir=function() return x,0,0,1,0,0 end,
    GetUnitPosition=function() return x,0,0 end,GetUnitViewPosition=function() return viewX,0,0 end,
    GetUnitVectors=function() return {1,0,0},{0,1,0},{0,0,-1} end,
    IsSphereInView=function() frustumTests=frustumTests+1;return visible end,GetGameFrame=function() return frame end,
    GetFrameTimeOffset=function() return 0.5 end,GetSelectedUnits=function() return {7} end,Echo=function() end}
GL={TRIANGLE_STRIP=5,ALL_ATTRIB_BITS=1,ONE=1,ONE_MINUS_SRC_ALPHA=2}
gl=setmetatable({CreateShader=function() return 1 end,GetUniformLocation=function(_,n) return n end,
    CreateList=function(fn) created=created+1;fn();return 1 end,BeginEnd=function(_,fn,...) fn(...) end,
    CallList=function()
        drawn=drawn+1
        if capturedDraws then
            capturedDraws[#capturedDraws+1]={seed=lastSeed,hair=lastHair,electric=lastElectric,
                landing=lastLanding,opacity=lastOpacity,origin=lastOrigin,direction=lastDirection,
                time=lastTime,drift=lastDrift,length=lastLength,width=lastWidth,strands=lastStrands,
                curl=lastCurl,stiffness=lastStiffness,gravity=lastGravity}
        end
    end,DeleteList=function() deleted=deleted+1 end,
    GetSun=function() return 0.3,0.3,0.3 end,
    Uniform=function(n,...)
        if n=='origin' then lastOrigin={...} elseif n=='direction' then lastDirection={...}
        elseif n=='effectTime' then lastTime=(...)
        elseif n=='orbitalSand' then lastSand=(...)
        elseif n=='strandOpacity' then lastOpacity=(...)
        elseif n=='plumeLength' then lastLength=(...)
        elseif n=='plumeWidth' then lastWidth=(...)
        elseif n=='strandCount' then lastStrands=(...)
        elseif n=='curl' then lastCurl=(...)
        elseif n=='stiffness' then lastStiffness=(...)
        elseif n=='gravity' then lastGravity=(...)
        elseif n=='landingPad' then lastPad={...}
        elseif n=='landingMode' then lastLanding=(...)
        elseif n=='electricMode' then lastElectric=(...)
        elseif n=='hairMode' then lastHair=(...)
        elseif n=='seed' then lastSeed=(...)
        elseif n=='directionalDrift' then lastDrift={...} end
    end}, {__index=function() return function() end end})
local path='luarules/gadgets/gfx_smoke_ribbons.lua'
dofile(path); local producer=gadget;producer:Initialize()
local api=GG.SmokeRibbon
assert(not api.Set(7,'a','missing',{}),'unknown piece accepted')
assert(not api.Set(7,'a','smoke',{direction={0,0,0}}),'zero vector accepted')
assert(not api.Set(7,'a','smoke',{speed=0/0}),'NaN accepted')
local input={direction={0,2,0},speed=2}
assert(api.Set(7,'a','smoke',input));input.direction[2]=0
SYNCED=_G;synced=false;gadget={};dofile(path);gadget:Initialize()
gadget:DrawWorld();assert(drawn==1 and lastDirection[2]==1,'snapshot missing or aliased')
assert(lastTime==30.5/30*2,'animation does not use interpolated simulation clock')
viewX=9;gadget:DrawWorld();assert(lastOrigin[1]==9,'emitter draw interpolation absent')
local function hidden(check)
    local n=drawn;gadget:DrawWorld();assert(drawn==n,check)
end
inlos=false;hidden('radar-only unit leaks smoke');inlos=true
cloak=true;hidden('cloaked unit leaks smoke');cloak=false
nodraw=true;hidden('nodraw unit leaks smoke');nodraw=false
visible=false;hidden('offscreen plume drawn');visible=true
api.SetEnabled(7,'a',false);hidden('disabled effect drawn');api.SetEnabled(7,'a',true)
assert(api.Set(7,'a','smoke',{direction={0,0,1},directionSpace='unit'}))
gadget:DrawWorld();assert(lastDirection[1]==1,'unit-relative direction wrong')
assert(api.Set(7,'a','smoke',{directionSpace='emitter',speed=0}))
gadget:DrawWorld();assert(lastDirection[1]==1 and lastTime==0,'emitter axis or freeze wrong')
-- Size-based cutoff, continuous fade and cheap rejection before frustum work.
viewX=0;cameraY=0;cameraZ=1920
gadget:DrawWorld();assert(math.abs(lastOpacity-1.6/3)<1e-8,'fade starts too early')
cameraZ=2160;gadget:DrawWorld()
assert(math.abs(lastOpacity-0.8/3)<1e-8,'fade midpoint wrong')
cameraZ=2399;gadget:DrawWorld();assert(lastOpacity<1e-5,'cutoff would pop')
cameraZ=2400;local queries=frustumTests
hidden('default size drawn at cutoff');assert(frustumTests==queries,'distant plume reached frustum work')
cameraZ=3000;hidden('default size drawn beyond cutoff')
assert(api.Set(7,'a','smoke',{scale=2}));local before=drawn
gadget:DrawWorld();assert(drawn==before+1,'larger plume culled too soon')
assert(api.Set(7,'a','smoke',{scale=0.5}));cameraZ=1200;hidden('half-size cutoff wrong')
assert(api.Set(7,'a','smoke',{length=10,width=50}));cameraZ=3000;before=drawn
gadget:DrawWorld();assert(drawn==before+1,'wide plume size ignored')
assert(api.Set(7,'a','smoke',{distanceFactor=10}));cameraZ=600;hidden('custom distance factor lost')
cameraZ=100;before=drawn;gadget:DrawWorld();assert(drawn==before+1,'plume failed to return in range')
-- Finite attachments fade using the simulation clock without registry churn.
-- Expiry must survive a client reload even before the synced removal arrives.
local previousFrame=frame
frame=100
assert(api.Set(7,'a','smoke',{endFrame=190.5,fadeFrames=60}))
local lifetimeRevision=SmokeRibbonRevision
gadget:DrawWorld();assert(math.abs(lastOpacity-1.6/3)<1e-8,'finite effect faded before its final interval')
frame=160;gadget:DrawWorld()
assert(math.abs(lastOpacity-0.8/3)<1e-8,'finite effect did not fade at half its remaining interval')
cameraZ=2160;gadget:DrawWorld()
assert(math.abs(lastOpacity-0.4/3)<1e-8,'distance fade overwrote lifetime fade')
cameraZ=100;frame=190;hidden('effect was submitted at its expiry frame')
assert(SmokeRibbonRevision==lifetimeRevision,'lifetime progression rewrote the synced registry')
gadget:Shutdown();gadget={};dofile(path);gadget:Initialize()
hidden('client reload revived an expired attachment')
assert(not api.Set(7,'invalid_lifetime','smoke',{endFrame=0/0}),'invalid expiry was accepted')
frame=previousFrame
assert(api.Set(7,'a','smoke',{}));gadget:DrawWorld()
assert(math.abs(lastOpacity-1.6/3)<1e-8,'persistent attachment inherited an old lifetime')
-- Default wind, optional motion, both together and one sample per unit/draw.
wind={4,0,0};assert(api.Set(7,'a','smoke',{}));gadget:DrawWorld()
assert(math.abs(lastDrift[1]-0.84)<1e-8,'default wind disabled or incorrectly scaled')
assert(api.Set(7,'a','smoke',{windAffected=false}));gadget:DrawWorld()
assert(lastDrift[1]==0,'wind opt-out ignored')
velocity={0.2,0,0}
assert(api.Set(7,'a','smoke',{windAffected=false,motionAffected=true,trailTime=1}))
gadget:DrawWorld();assert(lastDrift[1]==-6,'motion must trail opposite velocity with frame conversion')
assert(api.Set(7,'a','smoke',{motionAffected=true,trailTime=1,windInfluence=1}))
gadget:DrawWorld();assert(lastDrift[1]==-2,'wind and motion do not combine')
assert(api.Set(7,'b','smoke',{motionAffected=true}));local wc,vc=windCalls,velocityCalls
gadget:DrawWorld();assert(windCalls==wc+1 and velocityCalls==vc+1,'duplicate wind/velocity reads')
api.Remove(7,'b');cameraZ=3000;wc,vc=windCalls,velocityCalls
hidden('distance culling failed with drift')
assert(windCalls==wc and velocityCalls==vc,'culled plume sampled wind or velocity')
cameraZ=100;velocity={1000,0,0};gadget:DrawWorld()
assert(math.abs(lastDrift[1])<=120+1e-8,'unbounded motion drift')
velocity={0,0,0};wind={0,0,0};gadget:DrawWorld()
assert(lastDrift[1]==0,'stationary plume retained motion drift')
-- Ground-fit configuration survives the synced/unsynced snapshot.
Spring.GetUnitPiecePosDir=function() return 0,128,0,1,0,0 end
Spring.GetGroundHeight=function(gx,gz) return gx > 0 and 30 or 10 end
wind={10,20,0};velocity={0,2,0}
assert(api.Set(7,'a','smoke',{groundDirected=true,windInfluence=1,trailTime=1,motionAffected=true}))
gadget:DrawWorld()
assert(lastDirection[2]==-1 and lastDrift[2]==0,'ground spray tilted by climb/wind')
assert(lastLength==98,'ground spray does not reach displaced terrain')
Spring.GetGroundHeight=function() return -100 end
gadget:DrawWorld();assert(lastLength==128,'ground spray ends below water')
cameraZ=6000;hidden('ground plume ignored distance culling');cameraZ=100
assert(api.Set(7,'a','smoke',{}));wind={0,0,0};velocity={0,0,0}
gadget:Shutdown();gadget={};dofile(path);gadget:Initialize()
local n=drawn;gadget:DrawWorld();assert(drawn==n+1,'reload lost registered effect')
api.Remove(7,'a');hidden('removed effect survives')
assert(api.Set(7,'a','smoke',{}));assert(api.Set(7,'b','smoke',{}))
producer:UnitDestroyed(7);hidden('destroyed unit retains slots')
gadget:TextCommand('smokeribbon smoke glow');n=drawn;gadget:DrawWorld();assert(drawn==n+1)
gadget:TextCommand('smokeribbon off');hidden('preview did not stop')
-- Hair uses the full animated piece basis and carries options over reloads.
Spring.GetUnitPiecePosDir=function() return 0,0,0,0,1,0 end
Spring.GetUnitPieceMatrix=function() return 1,0,0,0, 0,0,1,0, 0,-1,0,0, 0,0,0,1 end
viewX=0;x=0;wind={0,0,0};velocity={0,0,0}
-- Tank outlets follow the rotated hull, but their cold vapor still falls in world space.
assert(api.Set(7,'cold','smoke',{directionSpace='world',direction={0,-1,0},rootOffset={2,3,4}}))
gadget:DrawWorld()
assert(lastOrigin[1]==3 and lastOrigin[2]==-4 and lastOrigin[3]==2,'world vapor lost piece-local outlet')
assert(lastDirection[1]==0 and lastDirection[2]==-1 and lastDirection[3]==0,'outlet transform rotated world-down flow')
gadget:Shutdown();gadget={};dofile(path);gadget:Initialize();gadget:DrawWorld()
assert(lastOrigin[1]==3 and lastOrigin[2]==-4 and lastOrigin[3]==2 and lastDirection[2]==-1,'reload lost vapor attachment')
api.Remove(7,'cold');hidden('removed tank vapor survives')
-- Electrical mode and animated tip attachment survive the synced snapshot;
-- changing back to a flame must reset the shared shader's electric uniform.
local electric=dofile('scripts/lib_graphene_arc.lua').Options(19,{2,3,4})
assert(api.Set(7,'electric','smoke',electric))
gadget:DrawWorld()
assert(lastElectric==1 and lastOrigin[1]==3 and lastOrigin[2]==-4 and lastOrigin[3]==2,
    'electrical tip attachment or shader mode lost in the bridge')
gadget:Shutdown();gadget={};dofile(path);gadget:Initialize();gadget:DrawWorld()
assert(lastElectric==1 and lastLength==190,'reload lost the electric profile')
cloak=true;hidden('electrical canopy reveals a cloaked owner');cloak=false
assert(api.Set(7,'electric','smoke',{emission={4,2}}))
gadget:DrawWorld();assert(lastElectric==0,'ordinary flames inherited the electric shader mode')
api.Remove(7,'electric');hidden('removed electric canopy survives')
assert(not api.Set(7,'hair','smoke',{mode='invalid'}))
assert(api.Set(7,'hair','smoke',{mode='hair',rootOffset={2,3,4},direction={0,0,1},distanceFactor=100}))
gadget:DrawWorld()
assert(lastOrigin[1]==3 and lastOrigin[2]==-4 and lastOrigin[3]==2,'hair root lost piece transform')
assert(lastDirection[2]==-1 and lastLength==3,'hair direction/length lost')
local n=drawn;cloak=true;hidden('hair reveals cloak');cloak=false
frame=frame+1;gadget:DrawWorld()
Spring.GetUnitPieceMatrix=function() return 1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1 end
frame=frame+1;gadget:DrawWorld()
assert(math.abs(lastDrift[1])+math.abs(lastDrift[2])+math.abs(lastDrift[3])>0,'head turn produces no lag')
assert(lastDrift[1]^2+lastDrift[2]^2+lastDrift[3]^2<=(3*1.5)^2+1e-8,'hair drift unbounded')
local paused={unpack(lastDrift)};gadget:DrawWorld()
for i=1,3 do assert(lastDrift[i]==paused[i],'hair moves while paused') end
for i=1,90 do frame=frame+1;gadget:DrawWorld() end
assert(math.abs(lastDrift[1])+math.abs(lastDrift[2])+math.abs(lastDrift[3])<1e-6,'hair fails to settle')
api.Remove(7,'hair');hidden('removed hair survives')
-- A separate animated driver must rotate the lock without moving its scalp root.
Spring.GetUnitPieceMap=function() return {root=1,hairemit01=2,hairemit02=3,hairemit03=4,Tail1=5} end
local matrixCalls, rotated = {}, true
Spring.GetUnitPiecePosDir=function(_,piece) return piece*3,4,5,0,1,0 end
Spring.GetUnitPieceMatrix=function(_,piece)
    matrixCalls[piece]=(matrixCalls[piece] or 0)+1
    if piece==5 and rotated then return 1,0,0,0, 0,0,1,0, 0,-1,0,0, 900,800,700,1 end
    return 2,0,0,0, 0,2,0,0, 0,0,2,0, 300,200,100,1
end
assert(not api.Set(7,'hair1',2,{mode='hair',directionPiece='missing'}),'invalid driver accepted')
assert(not api.Set(7,'hair1',2,{directionPiece='Tail1'}),'world direction accepted a piece driver')
assert(api.Set(7,'hair1',2,{mode='hair',directionPiece='Tail1',rootOffset={1,0,0},windAffected=false}))
gadget:DrawWorld()
assert(lastOrigin[1]==6 and lastOrigin[2]==4 and lastOrigin[3]==7,'root offset used driver transform')
assert(lastDirection[2]==1,'driver basis did not rotate hair')
rotated=false;frame=frame+1;gadget:DrawWorld()
assert(lastDirection[1]==-1 and lastOrigin[3]==7,'driver rotation displaced scalp attachment')
gadget:Shutdown();gadget={};dofile(path);gadget:Initialize();gadget:DrawWorld()
assert(lastDirection[1]==-1 and lastOrigin[3]==7,'reload lost separate driver')
-- A raised/sideways ponytail still produces hanging scalp hair, with some sway.
assert(api.Set(7,'hair1',2,{mode='hair',directionPiece=5,hang=0.85,windAffected=false}))
for _,raised in ipairs({true,false}) do
    rotated=raised;frame=frame+1;gadget:DrawWorld()
    assert(lastDirection[2]<-0.98,'ponytail lift turned scalp hair into an upward spike')
    assert(lastOrigin[1]==6 and lastOrigin[2]==4 and lastOrigin[3]==5,'hanging hair displaced emitter')
end
assert(math.abs(lastDirection[1])>0.1,'hanging hair lost ponytail sway')
gadget:Shutdown();gadget={};dofile(path);gadget:Initialize();gadget:DrawWorld()
assert(lastDirection[2]<-0.98 and math.abs(lastDirection[1])>0.1,'reload lost hanging rest pose')
rotated=true
assert(api.Set(7,'hair1',2,{mode='hair',directionPiece=5,hang=0.5,windAffected=false}))
gadget:DrawWorld();assert(lastDirection[2]==-1,'opposed driver/gravity directions produced NaN')
rotated=false
for i=1,3 do
    assert(api.Set(7,'hair'..i,i+1,{mode='hair',directionPiece=5,windAffected=false}))
end
matrixCalls={};local wc=windCalls;gadget:DrawWorld()
assert(matrixCalls[5]==1 and not matrixCalls[2] and not matrixCalls[3] and not matrixCalls[4],
    'shared driver sampled repeatedly or zero-offset roots queried matrices')
assert(windCalls==wc,'inherited wind sampled again')
-- Generic hair ribbons still respond to wind with a fixed unit and rig.
producer:UnitDestroyed(7);gadget:DrawWorld()
for i=1,3 do
    assert(api.Set(7,'hair'..i,i+1,{
        mode='hair',directionSpace='piece',directionPiece=5,direction={0,0,-1},
        length=5,width=0.85,hang=0.85,windAffected=true,windInfluence=1.2,
        trailTime=0.3,distanceFactor=100,
    }))
end
wind={10,0,0};velocity={0,0,0}
local wc,vc=windCalls,velocityCalls
frame=frame+1;gadget:DrawWorld()
assert(windCalls==wc+1 and velocityCalls==vc,'stationary hair must sample wind once, without a velocity dependency')
assert(lastDrift[1]>3.5 and lastDrift[2]==0,'stationary wind is disabled or crushed by the drift clamp')
local root={unpack(lastOrigin)}
frame=frame+1;gadget:DrawWorld()
assert(lastDrift[1]>3.5,'stationary wind stopped after the first frame')
wind={-10,0,0};frame=frame+1;gadget:DrawWorld()
assert(lastDrift[1]<-3.5,'stationary hair ignored wind reversal')
for i=1,3 do assert(lastOrigin[i]==root[i],'wind displaced a scalp root') end
wind={0,0,0};frame=frame+1;gadget:DrawWorld()
assert(lastDrift[1]==0 and lastDrift[2]==0 and lastDrift[3]==0,'calm air retained stationary drift')
cameraZ=1000;matrixCalls={};hidden('distant hair drawn')
assert(next(matrixCalls)==nil,'culled hair queried animated matrices')
cameraZ=100;cloak=true;hidden('driver bypasses cloak');cloak=false
producer:UnitDestroyed(7);hidden('destroyed hair retains driver')
-- A canopy crosses the actual synced snapshot and uses pinned-material motion,
-- including MoveCtrl translation even when the engine velocity remains zero.
local oldPiecePosition=Spring.GetUnitPiecePosDir
Spring.GetUnitPiecePosDir=function() return x,40,0,0,1,0 end
x=0;viewX=0;velocity={0,0,0};wind={0,0,0}
local canopy={mode='canopy',directionSpace='piece',directionPiece=5,direction={0,0,-1},
    length=30,width=12,strands=2,stiffness=0.2,curl=1.3,speed=0.8,
    windAffected=false,motionAffected=true}
assert(api.Set(7,'canopy',2,canopy))
gadget:DrawWorld()
assert(lastHair==2 and lastElectric==0 and lastOpacity==1 and lastLength==30,
    'canopy mode or material opacity was lost crossing the synced snapshot')
gadget:Shutdown();gadget={};dofile(path);gadget:Initialize();gadget:DrawWorld()
assert(lastHair==2 and lastOpacity==1,'client reload lost the canopy material')
local vc=velocityCalls
x=3;viewX=x;frame=frame+1;gadget:DrawWorld()
assert(lastOrigin[1]==x and lastDrift[1]<0 and velocityCalls==vc,
    'MoveCtrl canopy must follow its piece and trail position changes without an engine velocity')
local pausedCanopy={unpack(lastDrift)}
gadget:DrawWorld()
for axis=1,3 do assert(lastDrift[axis]==pausedCanopy[axis],'paused canopy accumulated motion') end
canopy.windAffected=true;assert(api.Set(7,'canopy',2,canopy))
wind={1e9,1e9,1e9};frame=frame+1;gadget:DrawWorld()
assert(lastDrift[1]^2+lastDrift[2]^2+lastDrift[3]^2<=(canopy.length*1.5)^2+1e-8,
    'canopy wind escaped the fixed-material drift bound')
cameraZ=5000;matrixCalls={}
local queries,wc=frustumTests,windCalls
hidden('distant canopy reached GPU submission')
assert(next(matrixCalls)==nil and frustumTests==queries and windCalls==wc,
    'culled canopy reached direction, frustum or wind work')
cameraZ=100;wind={0,0,0}
cloak=true;hidden('canopy mode bypassed cloak');cloak=false
inlos=false;hidden('canopy mode bypassed LOS');inlos=true
producer:UnitDestroyed(7);hidden('destroyed canopy retains material records')
-- Electrical branches share the moving carbon path, not just its piece root.
-- Equal shader inputs must survive the real snapshot, movement history and
-- reload, otherwise an initially attached discharge separates during descent.
local pairedOptions={mode='canopy',directionSpace='piece',directionPiece=5,
    direction={0.6,0.2,-1.1},rootOffset={1.25,0.5,-0.25},
    length=30,width=12,strands=3,stiffness=0.28,curl=1.3,gravity=0.18,
    seed=57,speed=0.8,windAffected=true,windInfluence=1.2,
    motionAffected=true,motionInfluence=0.7,trailTime=0.45}
assert(api.Set(7,'paired_cloud',2,pairedOptions))
pairedOptions.mode='canopy_arc'
assert(api.Set(7,'paired_arc',2,pairedOptions),'attached canopy electrical mode was rejected')
local function pairedDraw(check)
    capturedDraws={};gadget:DrawWorld()
    assert(#capturedDraws==2,check..': paired cloud/electric record missing')
    assert(capturedDraws[1].seed==pairedOptions.seed and capturedDraws[1].electric==0
        and capturedDraws[2].seed==pairedOptions.seed and capturedDraws[2].electric==2,
        check..': equal-distance charge was drawn behind its carbon cloud')
    local cloud,arc
    for _,draw in ipairs(capturedDraws) do
        assert(draw.hair==2 and draw.landing==0,check..': pinned canopy profile was lost')
        if draw.electric==0 then cloud=draw
        elseif draw.electric==2 then arc=draw
        else error(check..': attached branch used the free electric profile') end
    end
    assert(cloud and arc,check..': one profile was submitted twice')
    assert(math.abs(cloud.opacity-math.sqrt(2/3))<1e-8,
        check..': extra cloud strips accumulated unnormalized opacity')
    assert(math.abs(arc.opacity-1.6/3)<1e-8,check..': branch coverage normalization was lost')
    for _,field in ipairs({'origin','direction','drift'}) do
        for axis=1,3 do
            assert(math.abs(cloud[field][axis]-arc[field][axis])<1e-8,
                check..': branch detached from moving carbon '..field)
        end
    end
    for _,field in ipairs({'time','length','width','strands','curl','stiffness','gravity','seed'}) do
        assert(cloud[field]==arc[field],check..': branch changed shared path '..field)
    end
    capturedDraws=nil
    return cloud,arc
end
local pair=pairedDraw('initial snapshot')
local drawBudget=activeRenderer.maxVisible
activeRenderer.maxVisible=1
capturedDraws={};gadget:DrawWorld()
assert(#capturedDraws==1 and capturedDraws[1].seed==pairedOptions.seed
    and capturedDraws[1].hair==2 and capturedDraws[1].electric==0,
    'draw budget retained isolated charge instead of its equal-distance carbon cloud')
capturedDraws=nil;activeRenderer.maxVisible=drawBudget
pair=pairedDraw('restored draw budget')
local vc=velocityCalls
x=x+3;viewX=x;frame=frame+1
pair=pairedDraw('MoveCtrl translation')
assert(pair.drift[1]<0 and velocityCalls==vc,'attached discharge used generic engine velocity trailing')
local pausedPair=pair
pair=pairedDraw('paused frame')
for axis=1,3 do assert(pair.drift[axis]==pausedPair.drift[axis],'paired material drifts while paused') end
assert(pair.time==pausedPair.time,'paired material advances time while paused')
rotated=true;frame=frame+1
pairedDraw('animated support rotation')
wind={15,3,-8}
for i=1,5 do frame=frame+1;pairedDraw('wind response') end
gadget:Shutdown();gadget={};dofile(path);gadget:Initialize()
pairedDraw('client reload')
cloak=true;hidden('attached branches bypassed cloak');cloak=false
inlos=false;hidden('attached branches bypassed LOS');inlos=true
nodraw=true;hidden('attached branches bypassed owner no-draw');nodraw=false
cameraZ=5000;hidden('attached branches bypassed size-based culling');cameraZ=100
api.Remove(7,'paired_cloud')
gadget:DrawWorld()
assert(lastHair==2 and lastElectric==2,'removing carbon also removed its independent branch record')
assert(api.Set(7,'paired_arc',2,{mode='smoke'}))
gadget:DrawWorld()
assert(lastHair==0 and lastElectric==0,'replacing an attached branch leaked canopy/electric uniforms')
assert(api.Set(7,'paired_arc',2,pairedOptions))
gadget:DrawWorld();assert(lastHair==2 and lastElectric==2,'restoring an attached branch lost its profile')
producer:UnitDestroyed(7);hidden('destroyed chute retained its attached branch')
wind={0,0,0};rotated=false
-- Sharing a shader in one frame must reset the specialized material uniforms
-- for each draw, regardless of record/sort order.
local modes={canopy={hair=2,electric=0,opacity=1},canopy_arc={hair=2,electric=2,opacity=0.8},
    hair={hair=1,electric=0,opacity=1},
    smoke={hair=0,electric=0,opacity=0.8},electric={hair=0,electric=1,opacity=0.8}}
local expected={}
for i,mode in ipairs({'canopy','canopy_arc','hair','smoke','electric'}) do
    local seed=100+i
    expected[seed]=modes[mode]
    assert(api.Set(7,'mixed_'..mode,2,{mode=mode,seed=seed,strands=2,length=30,width=12,
        directionSpace='world',direction={0,1,0},windAffected=false,motionAffected=false}))
end
capturedDraws={};gadget:DrawWorld()
assert(#capturedDraws==5,'mixed material scene lost a visible effect')
for _,draw in ipairs(capturedDraws) do
    local wanted=expected[draw.seed]
    assert(wanted and draw.hair==wanted.hair and draw.electric==wanted.electric
        and draw.landing==0 and math.abs(draw.opacity-wanted.opacity)<1e-8,
        'canopy material uniforms contaminated another ribbon mode')
    expected[draw.seed]=nil
end
assert(next(expected)==nil,'mixed material scene submitted a mode twice')
capturedDraws=nil
producer:UnitDestroyed(7);hidden('destroyed mixed scene retains effects')
Spring.GetUnitPiecePosDir=oldPiecePosition
x=0;viewX=0
-- A rocket piece remains visible above the iconified ground building, without
-- the usual plume-distance fade. LOS/cloak/frustum rules remain in force.
Spring.IsUnitIcon=function() return true end
cameraZ=150000
assert(api.Set(7,'launch',2,{length=320,distanceCulling=false,drawInIcon=true}))
local n=drawn;gadget:DrawWorld();assert(drawn==n+1 and lastOpacity==1.6/3,'ascent exhaust faded out')
inlos=false;hidden('icon override bypassed LOS');inlos=true
cloak=true;hidden('icon override bypassed cloak');cloak=false
visible=false;hidden('distance override bypassed frustum');visible=true
api.Remove(7,'launch')
do
    local reads, amount, available = 0, 0.8, true
    local previousScript = Script
    Script={LuaUI=setmetatable({GetHologramSandstormStrength=function()
        reads=reads+1; return amount
    end},{__call=function(_,name) return available and name=='GetHologramSandstormStrength' end})}
    for _,slot in ipairs({'rayA','rayB'}) do
        assert(api.Set(7,slot,2,{mode='orbital',length=1900,drawInIcon=true,distanceCulling=false}))
    end
    inlos=false;hidden('orbital beam through fog');inlos=true
    assert(reads==0)
    gadget:DrawWorld();assert(lastSand==0.8 and reads==1)
    amount=0;gadget:DrawWorld();assert(lastSand==0 and reads==2)
    amount=1;gadget:DrawWorld();assert(lastSand==1 and reads==3)
    available=false;gadget:DrawWorld();assert(lastSand==0 and reads==3)
    api.Remove(7,'rayA');api.Remove(7,'rayB')
    Script=previousScript
end
-- Sample the actual raised pad bounds, including model scale and view offset.
Spring.GetUnitPieceInfo=function() return {min={-20,-5,-30},max={20,15,30}} end
Spring.GetUnitPiecePosDir=function(_,piece) return 10,100,30,0,1,0 end
viewX=7;x=0;matrixCalls={}
assert(not api.Set(7,'landing',2,{mode='landing'}),'missing landing pad accepted')
assert(not api.Set(7,'landing',2,{mode='landing',padPiece='unknown'}),'unknown landing pad accepted')
local options={mode='landing',padPiece='Tail1',direction={0,-1,0},length=640,width=84,
    distanceCulling=false,drawInIcon=true}
assert(api.Set(7,'landing',2,options))
assert(api.Set(7,'landing2',3,options))
gadget:DrawWorld()
assert(lastLanding==1 and lastPad[1]==17 and lastPad[2]==90 and lastPad[3]==30,'pad bottom lost transform or interpolation')
assert(math.abs(lastPad[4]-math.sqrt(40^2+60^2))<1e-8,'pad contact radius lost model scale')
assert(matrixCalls[5]==1,'nozzles repeatedly sampled the same pad matrix')
gadget:Shutdown();gadget={};dofile(path);gadget:Initialize()
n=drawn;gadget:DrawWorld();assert(drawn==n+2 and lastLanding==1 and lastPad[2]==90,'reload lost landing pad/mode/visibility')
api.Remove(7,'landing');api.Remove(7,'landing2')
options.padLocal={2,-3,4,50}
assert(api.Set(7,'airport',2,options))
options.padLocal[2]=900 -- Registration owns an independent copy.
gadget:DrawWorld()
assert(lastPad[1]==25 and lastPad[2]==94 and lastPad[3]==34 and lastPad[4]==100,
    'explicit deck contact lost scale, orientation, interpolation or copied options')
gadget:Shutdown();gadget={};dofile(path);gadget:Initialize();gadget:DrawWorld()
assert(lastPad[2]==94 and lastPad[4]==100,'reload lost explicit airport deck contact')
options.padLocal=nil
producer:UnitDestroyed(7);hidden('destroyed booster retains landing flames')
-- Launch adds a deck fan without changing the original free-flight flame.
assert(not api.Set(7,'fan',2,{mode='pad'}),'deck-only mode accepted no pad')
local nozzleX,nozzleY=10,100
Spring.GetUnitPiecePosDir=function(_,piece)
    if piece==5 then return 10,100,30,0,1,0 end
    return nozzleX,nozzleY,30,0,1,0
end
options.mode='pad';options.strands=4
assert(api.Set(7,'fan',2,options))
n=drawn;gadget:DrawWorld()
assert(drawn==n+1 and lastLanding==2 and math.abs(lastOpacity-0.4)<1e-8,'deck fan missing at ignition')
nozzleY=90+640*0.425;gadget:DrawWorld()
assert(math.abs(lastOpacity-0.2)<1e-8,'deck fan did not fade as the rocket lifted away')
nozzleY=90+640*0.55;hidden('deck fan followed rocket into free flight')
assert(api.Set(7,'flight',2,{direction={0,-1,0},length=320,width=42,curl=0.3,
    distanceCulling=false,drawInIcon=true}))
n=drawn;gadget:DrawWorld()
assert(drawn==n+1 and lastLanding==0 and lastLength==320,'clearing the pad lost the original flight flame')
api.Remove(7,'flight')
nozzleY=100;nozzleX=1000;hidden('deck fan drew outside pad footprint')
nozzleX=10
local bounds=Spring.GetUnitPieceInfo
Spring.GetUnitPieceInfo=function() return nil end
hidden('deck fan drew without valid pad bounds')
Spring.GetUnitPieceInfo=bounds
gadget:Shutdown();gadget={};dofile(path);gadget:Initialize()
n=drawn;gadget:DrawWorld();assert(drawn==n+1 and lastLanding==2,'reload lost deck-only fan')
producer:UnitDestroyed(7);hidden('destroyed launch retains pad fan')
gadget:Shutdown();assert(deleted==created,'mesh resources leaked')
producer:Shutdown();assert(GG.SmokeRibbon==nil)
print('PASS: ribbon lifecycle, hair piece transform, turn lag, pause, settling, separate driver/root transforms, canopy bridge/reload/MoveCtrl lag, attached cloud/arc motion parity, normalized canopy coverage, mixed-material uniform reset, shared matrix cache and culling')
