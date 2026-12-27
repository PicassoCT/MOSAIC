-- Two lamps on one moving owner plus a detached emitter on the same unit.
local camera, origin, emitter, fov = 0, 5000, 5000, 45
local los, icon = true, false
local poses, reads, styles, views, checks = 0, 0, 0, 0, 0
gl, GL = {}, {}
Spring = {
    GetCameraPosition=function() views=views+1; return 0,0,camera end,
    GetCameraDirection=function() return 0,0,1 end,
    GetCameraFOV=function() return fov end,
    GetGameFrame=function() return 23 end, -- paused
    GetUnitDrawPosition=function() reads=reads+1; if origin then return 0,0,origin end end,
    GetUnitPiecePosDir=function() poses=poses+1; return 0,0,emitter end,
    GetUnitPieceMatrix=function() return 1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1 end,
    GetUnitPieceInfo=function() return {min={0,0,0},max={1,1,1}} end,
    IsUnitIcon=function() return icon end,
    IsSphereInView=function() return true end,
}
function GetUnitLosState() checks=checks+1; return los end
dofile('lups/headers/general.lua')
local light=dofile('lups/ParticleClasses/UnitPieceLight.lua')
local pieces={[65536]=true}
local function create(offset)
    return light.Create({
        unit=4, maxPieceOffset=offset, radius=5, colormap={{1,1,1,1}},
        pieceSetSource=function() styles=styles+1; return pieces end,
        pieceStyle=function() return 1 end,
    })
end
local a,b,plane=create(1024),create(1024),create()
assert(not a:Visible(1) and not b:Visible(1))
assert(views==1 and reads==1 and checks==0 and styles==0 and poses==0)
emitter=500
assert(plane:Visible(1) and not a:Visible(1))
assert(views==1 and reads==1 and checks==1 and styles==1 and poses==1)
-- A tower origin can be beyond the fade while its light remains in view.
camera,emitter=2500,4400
assert(a:Visible(2) and b:Visible(2) and plane:Visible(2))
assert(views==2 and reads==2 and checks==2 and styles==4 and poses==4)
assert(a.members[65536].fade==plane.members[65536].fade and a.members[65536].fade>0)
camera,emitter,fov=0,5000,20
assert(a:Visible(3))
fov=45
assert(not a:Visible(4))
origin,emitter=600,600
los=false
assert(not a:Visible(5) and not b:Visible(5))
los,icon=true,true
assert(not a:Visible(6))
icon=false
assert(a:Visible(7))
origin=nil
assert(a:Visible(8)) -- no origin available, use exact piece pose
camera=9000
assert(not a:Visible())
camera=0
assert(a:Visible())
a:Destroy();b:Destroy();plane:Destroy()
print('PASS: shared owner queries, distant bypass, detached lights, fade edge, paused FOV and camera changes, LOS and icons')
