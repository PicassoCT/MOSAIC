-- Real renderer admission, upload lifetime, culling and resource handling.
local frame,los,full,visible=0,true,false,true
local actions,deleted,uploads,draws,removed={},0,0,0,0
local snow=0
local active,radius,ground,instances,depth
local function noop() end
local function buffer()
    return {Define=noop,Upload=function()end,Delete=function()deleted=deleted+1 end}
end
function fresh()
    gadget={}
    dofile('luarules/gadgets/gfx_heavy_impacts.lua')
    gadget:Initialize()
end
gadgetHandler={IsSyncedCode=function()return false end,
    AddSyncAction=function(_,name,fn) actions[name]=fn end,
    RemoveSyncAction=function(_,name) actions[name]=nil end,
    RemoveGadget=function()removed=removed+1 end}
WeaponDefNames={cm_airstrike={id=1},cm_antiarmor={id=2},cm_transport={id=3},cm_airtransport={id=4},breachingcannon={id=5}}
Spring={GetGameFrame=function()return frame end,GetFrameTimeOffset=function()return 0 end,
    GetGroundHeight=function()return 10 end,GetGroundNormal=function()return 0,1,0 end,
    GetSpectatingState=function()return full,full end,GetMyAllyTeamID=function()return 2 end,
    IsPosInLos=function(_,_,_,team)assert(team==2);return los end,
    IsSphereInView=function()return visible end,Echo=noop}
VFS={LoadFile=function(path)local f=assert(io.open(path));local src=f:read('*a');f:close();return src end}
GL={ARRAY_BUFFER=1,TRIANGLES=4,ONE=1,ONE_MINUS_SRC_ALPHA=2}
gl={TextureInfo=function()return {}end,CreateShader=function()return 42 end,GetUniformLocation=noop,
    GetVBO=function(_,dynamic)
        local b=buffer()
        if dynamic then b.Upload=function(_,data,attr,base,first,last)
            assert(attr==-1 and base==0 and first==1 and last<=32*12 and #data>=last)
            uploads=uploads+1;radius=data[5];ground=data[8];active=last/12
        end end
        return b
    end,
    GetVAO=function()
        local v=buffer()
        v.AttachVertexBuffer=noop;v.AttachInstanceBuffer=noop
        v.DrawArrays=function(_,mode,n,base,count,first)
            if base==354 then
                assert(mode==4 and n==512*6 and count==1 and first==active-1 and not depth)
                snow=snow+1;return
            end
            assert(mode==4 and n==354 and base==0 and count==active and not depth)
            draws=draws+1;instances=count
        end
        return v
    end,
    UseShader=noop,DeleteShader=function()deleted=deleted+1 end,
    PushAttrib=function()depth=true end,PopAttrib=function()depth=true end,
    DepthTest=noop,DepthMask=function(b)depth=b end,Culling=noop,Blending=noop,
    UniformMatrix=noop,Uniform=noop,GetSun=noop,Texture=noop}
fresh()
for i=2,6 do assert(not actions.explosion_light(nil,10,10,10,i)) end
los=false
actions.tank_blast(nil,10,10,10);actions.explosion_light(nil,10,10,10,1)
los=true;actions.explosion_light(nil,10,-10,10,1)
gadget:DrawWorld();assert(draws==0 and uploads==0)
assert(not actions.explosion_light(nil,10,10,10,1))
visible=false;gadget:DrawWorld();assert(uploads==0)
visible=true;gadget:DrawWorld();assert(draws==1 and instances==1 and radius==108 and ground==1 and depth)
gadget:DrawWorld();assert(uploads==1)
frame=1;actions.tank_blast(nil,10,10,10);gadget:DrawWorld();assert(instances==2)
frame=114;gadget:DrawWorld();assert(instances==1 and radius==108)
frame=157;gadget:DrawWorld();assert(draws==4)
los=false;full=true;actions.tank_blast(nil,10,100,10);gadget:DrawWorld()
assert(instances==1 and radius==43 and ground==0)
for i=1,70 do actions.tank_blast(nil,i,10,10) end
gadget:DrawWorld();assert(instances==32)
frame=500;gadget:DrawWorld();assert(draws==6 and uploads==5)
actions.nuclear_blast(nil,10,10,10)
gadget:DrawWorld();assert(snow==0 and radius==410)
frame=645;gadget:DrawWorld();assert(snow==1)
frame=760;local old=draws;gadget:DrawWorld();assert(snow==2 and draws==old)
visible=false;frame=800;gadget:DrawWorld();assert(snow==2)
visible=true;frame=1880;gadget:DrawWorld();assert(snow==2 and draws==old)
gadget:Shutdown();assert(not next(actions) and deleted==4)
gl.GetVBO=nil;fresh();assert(removed==1 and not next(actions))
print("PASS GL4 heavy impacts: standard cruise missile only, tank blast, fog, capacity, upload, cleanup, fallback")
