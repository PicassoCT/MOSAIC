-- Run with Lua 5.1. Capture the actual strips emitted by the unsynced gadget.
local frame,offset,visible,fullView=100,0,true,false
local shift,depth=0,.85
local draws,stack,brightness,green,vertices=0,0,0,0,{}
local function noop() end
Game={gameSpeed=30}
Spring={Echo=noop,GetGameFrame=function()return frame end,GetFrameTimeOffset=function()return offset end,
    GetSpectatingState=function()return fullView,fullView end,GetMyAllyTeamID=function()return 7 end,
    IsPosInLos=function(x,y,z,ally) assert(ally==7 and y==10 and z==512);return visible end,
    WorldToScreenCoords=function(x,y,z)return x+shift,200,depth end}
GL={ALL_ATTRIB_BITS=1,ONE=1,TRIANGLE_STRIP=5}
local r,g,b
gl={PushAttrib=function()stack=stack+1 end,PopAttrib=function()stack=stack-1 end,
    AlphaTest=noop,DepthMask=noop,DepthTest=noop,Blending=function(a,b)assert(a==1 and b==1)end,
    BeginEnd=function(mode,f,...)assert(mode==5 and stack==1);draws=draws+1;f(...)end,
    Color=function(red,gr,bl,a)
        assert(red>=gr and gr>=bl and a==0)
        r,g,b=red,gr,bl
        if r>brightness then brightness,green=r,g end
    end,
    Vertex=function(x,y)vertices[#vertices+1]={x,y,r,g,b}end}
gadget={}
gadgetHandler={IsSyncedCode=function()return false end,AddSyncAction=noop,RemoveSyncAction=noop}
local renderer={Draw=noop,Shutdown=noop}
VFS={Include=function(path)
    if path:find('cloud_volume_renderer',1,true) then return function()return renderer end end
    return dofile(path)
end}
local records={{preset='nuclear',x=256,y=10,z=512,born=100},{preset='impact',unitID=12,born=100}}
SYNCED={CloudVolumeRevision=1,CloudVolumeRecords=records}
dofile('luarules/gadgets/gfx_cloud_volumes.lua')
gadget:Initialize()
local function draw(count)
    draws,brightness,green,vertices=0,0,0,{}
    gadget:DrawWorld()
    gadget:DrawScreenEffects(1920,1080)
    assert(draws==count*2 and stack==0 and #vertices==count*32)
    if count==1 then
        local left,right=vertices[7],vertices[9]
        assert((left[1]+right[1])/2==600+shift and left[2]==200)
        assert(vertices[24][2]>800 and vertices[24][3]==0,'trail must taper to black')
    end
    return brightness,green,vertices
end
draw(0)
records[3]={preset='impact',x=600,y=10,z=512,born=100}
SYNCED.CloudVolumeRevision=2
local initial,hot=draw(1)
assert(initial==1 and hot>.5 and renderer.records[3].x==600)
shift=120
frame=145
local mid,amber=draw(1)
assert(mid==.5 and amber/mid<.4)
visible=false;draw(0)
fullView=true;draw(1)
depth=1.1;draw(0)
depth=.85;shift=-700;draw(0)
shift=0
records[4]={preset='impact',x=600,y=10,z=512,born=145}
SYNCED.CloudVolumeRevision=3
draw(2)
frame=189;offset=.75;draw(2)
frame=190;offset=0;assert(draw(1)==mid)
frame=235;draw(0)
SYNCED.CloudVolumeRevision=4;draw(0)
gadget:Shutdown()
print('PASS Godrod afterglow: hit anchor, orange fade, LOS, frustum, overlaps, three-second expiry, no restart')
