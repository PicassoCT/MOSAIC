-- Run from MOSAIC under Lua 5.1+.
local state, shared = {projector=50}, {}
local G={CivilianTable={}, CivilianServicePayloadVariants=state,DisguiseCivilianFor={[4]=99}}
local passengers={[50]=10,[5]=10}
local positions={[50]=0,[10]=0,[1]=25,[2]=33,[3]=34,[4]=1,[5]=2,[6]=3}
local nearby={10,6,5,4,3,2,1}
for _,id in ipairs(nearby) do G.CivilianTable[id]={defID=(id==2 or id==10) and 20 or 11} end
local swats, scans=0,0
local function no() return false end
local function yes() return true end
local function position(id) return positions[id],0,0 end
local S={
 GetUnitTransporter=function(id) return passengers[id] end,
 GetUnitTeam=function() return 7 end,
 GetUnitPosition=position,GetUnitViewPosition=position,
 GetUnitsInCylinder=function(x,z,r,team)
    assert(team==7 and r==132)
    scans=scans+1
    return nearby
 end,
 UnitScript={GetScriptEnv=function(id)
    assert(id~=4 and id~=5 and id~=2 and id~=10)
    return {hotelCardReaction=function(swat)
        if id==6 then return false end
        if swat then swats=swats+1 end
        return true
    end}
 end,CallAsUnit=function(id,fn,swat) return fn(swat) end}
}
local late=S.UnitScript
S.UnitScript={}
local api=dofile('luarules/gadgets/include/hotel_cards.lua')(S,G,shared,7,{[11]=true},{[20]=true})
S.UnitScript=late
api.Update(0)
assert(shared.HotelCardFlight.target==1)
for frame=12,84,12 do api.Update(frame) end
assert(scans==1 and swats==1 and shared.HotelCardFlight.swat==24)
api.Update(96)
assert(shared.HotelCardFlight.vehicle and shared.HotelCardFlight.target==2)
api.Update(120)
assert(swats==1)
positions[2]=250
nearby={1,3}
api.Update(132)
assert(shared.HotelCardFlight.target==1)
api.Update(228)
assert(shared.HotelCardFlight.target==3)
api.Remove(3)
assert(not shared.HotelCardFlight)
nearby={10,4,5,6}
api.Update(240)
assert(shared.HotelCardFlight and not shared.HotelCardFlight.target)
passengers[50]=nil
api.Update(252)
assert(not shared.HotelCardFlight)
passengers[50]=10
nearby={2,1};positions[2]=40
api.Update(264)
api.Remove(50)
assert(not state.projector and not shared.HotelCardFlight)
print('PASS: pedestrian and car visits, swat timing, exclusions, release and idle')
local calls, binds, distance, hidden, full=0,0,180,nil,false
local frame=302
local function noop() end
-- The PNG originals overflowed Recoil's standard bitmap pool in LuaRules
-- initialization. Exercise the runtime paths and require compressed sheets.
local loaded,aspect={},nil
local gl=setmetatable({
    TextureInfo=function(file)
        local path=assert(file:match('^:c:(unittextures/robotHotelCards%d%.dds)$'))
        local handle=assert(io.open(path,'rb'))
        local header=handle:read(128)
        handle:close()
        assert(header:sub(1,4)=='DDS ' and header:sub(85,88)=='DXT1')
        loaded[file]=true
    end,
    CreateShader=function(src)
        assert(src.fragment:find('uniform sampler2D sheet'))
        -- DDS is loaded bottom up. Reverse the final sheet V, not just
        -- the cell coordinate, so both banks keep their printed row order.
        assert(src.fragment:find('1.-sampleUV.y',1,true))
        return 1
    end,
    Scale=function(w,h)
        if calls>0 then assert(math.abs(w/h-aspect)<1e-6,'card lost portrait format') end
    end,
    CreateList=function(fn) fn();return 5 end,
    BeginEnd=function(_,fn) fn() end,
    CallList=function(n) assert(n==5);calls=calls+1 end,
    Texture=function(unit,file)
        if file then
            assert(unit==0 and loaded[file])
            aspect=file:find('Cards1') and .5 or .75
            binds=binds+1
        end
        return true
    end,
},{__index=function() return noop end})
S.GetGameFrame=function() return frame end
S.GetFrameTimeOffset=function() return .1 end
S.GetUnitLosState=function(id) return {los=id~=hidden} end
S.GetUnitDefID=function(id) return G.CivilianTable[id].defID end
S.GetUnitPieceMap=function() return {Head1=4} end
S.GetUnitPiecePosDir=function(id,p) assert(p==4);return positions[id],23,0 end
S.GetUnitDirection=function() return 1,0,0 end
S.GetUnitDefDimensions=function() return {maxz=30,minz=-30,maxy=19} end
S.IsSphereInView=yes
S.GetMyAllyTeamID=no
S.GetSpectatingState=function() return full,full end
S.IsUnitIcon=no;S.GetUnitIsCloaked=no;S.GetUnitNoDraw=no
S.GetCameraPosition=function() return 0,distance,0 end
local function read(path)
    local f=assert(io.open(path));local data=f:read('*a');f:close();return data
end
local env=setmetatable({gadget={},Spring=S,SYNCED=shared,Game={gameSpeed=30},
    UnitDefs={[20]={name='truck_arab6'}},gadgetHandler={IsSyncedCode=no},gl=gl,GL={},
    VFS={LoadFile=read,Include=dofile}},{__index=_G})
local path='luarules/gadgets/gfx_hotel_cards.lua'
if setfenv then setfenv(assert(loadfile(path)),env)() else assert(loadfile(path,'t',env))() end
env.gadget:Initialize()
local function check(n,b)
    calls,binds=0,0
    env.gadget:DrawWorld()
    assert(calls==n and binds==b, calls..' calls, '..binds..' binds')
end
check(0,0)
shared.HotelCardFlight={source=50,carrier=10,target=1,start=264,swat=288}
check(5,2)
shared.HotelCardFlight={source=50,carrier=10,target=2,start=264,vehicle=true}
check(5,2)
distance=1400;check(2,1)
distance=1850;check(0,0)
distance=240;hidden=10;check(0,0)
full=true;check(5,2)
passengers[50]=nil;check(0,0)
env.gadget:Shutdown()
print('PASS: close, distant, detached, spectator and fog-of-war draw paths')
x_axis,y_axis,z_axis=1,2,3
local clip={}
dofile('scripts/animations_civilian_conversation.lua').register(clip)
local swat=assert(clip.UPBODY_SWAT_AD)
local hasArm,hasHead
for _,kf in ipairs(swat) do
    for _,cmd in ipairs(kf.commands) do
        assert(cmd.c=='turn' and not cmd.p:find('Leg') and not cmd.p:find('Feet') and cmd.p~='center')
        if cmd.p=='UpArm1' and math.abs(cmd.t)>.8 then hasArm=true end
        if cmd.p=='Head1' and math.abs(cmd.t)>.1 then hasHead=true end
    end
end
assert(hasArm and hasHead)
local reaction=assert(read('scripts/civilianscript.lua'):match('(function hotelCardReaction.-\nend)'))
local cues=0
local C=setmetatable({unitID=1,eAnimState={standing=1,walking=2,idle=3},UpperAnimationState=2,
    boolUpperStateWaitForEnd=false,bodyConfig={},damagedCoolDown=0,gatheringFreeHands=yes,
    gatheringParticipation={OwnsUpperBody=no},isPrayerGestureActive=no,passengerTransport={IsActive=no},
    civilianIntercepts={IsDetained=no,IsStunned=no},GG=G,Spring=S,uppperBodyAnimations={[3]={'idle'}},
    showHideProps=noop,animationStateMachineUpper=noop,UpperAnimationStateFunctions={},
    GameConfig={civilians={activityStates={started=1}}},
    StartThread=function(fn,t,swat) assert(fn==noop and swat); cues=cues+1 end},{__index=_G})
if setfenv then setfenv(assert(loadstring(reaction)),C)() else assert(load(reaction,'reaction','t',C))() end
assert(C.hotelCardReaction(false) and cues==0)
assert(C.hotelCardReaction(true) and cues==1)
for _,flag in ipairs({'surrendering','boolDying','boolStartFleeing','boolStunImpact','humanShieldCarrier','boolUpperStateWaitForEnd'}) do
    C[flag]=true;assert(not C.hotelCardReaction(true));C[flag]=false
end
C.gatheringFreeHands=no;assert(not C.hotelCardReaction(true));C.gatheringFreeHands=yes
G.CivilianUnitInternalLogicActive={[1]={state=1,behaviour='filming'}}
assert(not C.hotelCardReaction(true) and cues==1)
print('PASS: swat animation, hands, filming, surrender and priority states')
