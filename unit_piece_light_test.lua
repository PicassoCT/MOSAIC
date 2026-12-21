local function noop() end
local textures,shaders={},{}
local allocations,copies,draws,frame,depth=0,0,0,1,0
local distance,icon,los,valid,fov=5000,false,true,true,45
local failAt
local artwork,enabled,textured=false,0,0
local function empty() return not next(textures) and not next(shaders) end
gl=setmetatable({
  CreateTexture=function(w,h)
    assert(w>0 and h>0 and w%1==0 and h%1==0)
    allocations=allocations+1
    if failAt==allocations then return nil end
    textures[allocations]={w,h}
    return allocations
  end,
  DeleteTexture=function(id) assert(textures[id]); textures[id]=nil end,
  CreateShader=function() local id={}; shaders[id]=true; return id end,
  DeleteShader=function(id) assert(shaders[id]); shaders[id]=nil end,
  PushMatrix=function() depth=depth+1 end,
  PopMatrix=function() depth=depth-1; assert(depth>=0) end,
  CopyToTexture=function(id,u,v,x,y,w,h)
    assert(textures[id] and x>=vpx and y>=vpy and x+w<=vsx+vpx and y+h<=vsy+vpy)
    copies=copies+1
  end,
  RenderToTexture=function(id,fn,...) assert(textures[id]);fn(...) end,
  GetUniformLocation=function(_,key) return key end,
  Texture=function(unit,handle)
    if unit==1 and handle~=nil then artwork=handle end
  end,
  UniformInt=function(key,value)
    assert(key=="useArtwork")
    enabled=value
  end,
  UnitPiece=function(id,piece)
    assert(id==555 and piece==65536)
    assert(enabled==(artwork and 1 or 0))
    if artwork then assert(artwork=="%184:0");textured=textured+1 end
    draws=draws+1
  end,
}, {__index=function() return noop end})
GL={}
local px,py=950,515
Spring={
  GetCameraPosition=function() return 0,0,0 end,GetCameraDirection=function() return 0,0,1 end,
  GetCameraFOV=function() return fov end, GetGameFrame=function() return frame end,
  GetUnitPiecePosDir=function() return 0,0,distance end,
  IsUnitIcon=function() return icon end, IsSphereInView=function() return true end,
  WorldToScreenCoords=function() return px,py end,
  ValidUnitID=function() return valid end,
  GetUnitPieceMatrix=function() return .02,0,0,0,0,.02,0,0,0,0,.02,0,0,0,0,1 end,
  GetUnitPieceInfo=function() return {min={0,0,0},max={2,2,2}} end,
}
function GetUnitLosState() return los end
vsx,vsy,vpx,vpy=1920,1031,30,8
dofile('lups/headers/general.lua')
local light=dofile('lups/ParticleClasses/UnitPieceLight.lua')
local function batch(...)
  light.BeginDraw()
  for i=1,select('#',...) do local item=select(i,...); if item:Visible() then item:Draw() end end
  light.EndDraw()
  assert(depth==0)
end
local options={unit=555,piecenum=65536,alwaysVisible=true,colormap={{1,1,1,1},{0,1,1,.5}},life=120}
local a,b=light.Create(options),light.Create(options)
assert(math.abs(a.radius - math.sqrt(12)*.02) < .00001)
batch(a,b);assert(empty() and allocations==0 and not a.alwaysVisible)
distance=400; icon=true;batch(a); icon=false;los=false;batch(b);los=true
assert(empty() and allocations==0)
distance=1400;assert(a:Visible() and a.fade>0 and a.fade<1)
distance=500;assert(a:Visible() and a.fade==1)
failAt=4;batch(a);assert(not next(textures) and copies==0)
batch(a,b);assert(copies==1 and draws==2 and allocations==9)
for i=1,100 do batch(a,b) end
assert(allocations==9 and copies==101 and draws==202)
b.artwork="%184:0"
batch(b,a,b)
assert(textured==2 and not artwork and enabled==0 and copies==102)
batch(a)
assert(textured==2 and not artwork and enabled==0)
a:Update(60);assert(a.r==.5)
px,py=1919,1030;batch(a)
px,py=0,0;batch(b)
for i=1,20 do vsx,vsy=109+i,101+i; batch(a) end
distance=4000;frame=40;a:Update(1);batch(a,b);assert(not next(textures))
distance=700;batch(a);assert(next(textures))
a:Destroy();assert(next(textures));b:Destroy();assert(not next(textures))
light.Finalize();light.Finalize(); assert(empty())
print('PASS: no startup or distant GPU work, LOS, icons, fade, shared batches, frame skips, large piece IDs, viewport edges, partial allocation failure, idle and shutdown')
