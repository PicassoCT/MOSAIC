local now,hp=15,100
local S={GetUnitHealth=function()return hp end,GetGameFrame=function()return now end,
    GetGroundHeight=function(x)return x==900 and -12 or 4 end,
    GetUnitDefID=function(id)return id%10 end,GetUnitPosition=function(id)return id*100,10,17 end}
gadget={};GG={};Spring=S;Game={gameSpeed=30}
S.Echo=function()end
gadgetHandler={IsSyncedCode=function()return true end,AddChatAction=function()end}
VFS={Include=dofile}
local flashes=0
SendToUnsynced=function()flashes=flashes+1 end
dofile('luarules/gadgets/gfx_cloud_volumes.lua');gadget:Initialize()
local objectives={[3]='land',[9]='water'}
local a=dofile('luarules/gadgets/include/strike_aftermath.lua')(S,GG,objectives,{true},{[2]=true})
a.Hit(1,1);a.Destroyed(1);assert(not next(CloudVolumeRecords))
hp=-5;a.Hit(1,1);a.Destroyed(1)
local r=CloudVolumeRecords['burst:1'];assert(r.preset=='ruinFire' and r.y==4)
a.Mark(2);a.Destroyed(2);assert(CloudVolumeRecords['burst:2'])
a.Mark(3,nil,10);now=25;a.Destroyed(3);assert(CloudVolumeRecords['burst:3'])
a.Mark(4);a.Destroyed(4);a.Mark(9);a.Destroyed(9);assert(CloudVolumeRecords['burst:4'].y==0)
a.Mark(11,1,10);now=36;a.Destroyed(11);a.Destroyed(1)
GG.CloudVolume.Burst('ruinFire',110,4,10)
assert(not CloudVolumeRecords['burst:5'],'duplicate, nonbuilding or stale kill')
a.LoadedLauncher(17);a.Impact(18,0,0,0);a.Impact(17,0,0,0);a.Impact(17,0,0,0)
assert(flashes==1 and CloudVolumeRecords['burst:5'].preset=='impact' and CloudVolumeRecords['burst:6'].preset=='nuclear')
now=1845;gadget:GameFrame(now);assert(not next(CloudVolumeRecords))
print('PASS strike damage attribution, delayed kills, footprint deduplication and loaded launcher')
