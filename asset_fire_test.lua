-- Real weapon selection and CEG direction. A miss still interrupts a defusal.
local function noop() end
local function read(path)
    local f=assert(io.open(path));local s=f:read('*a');f:close();return s
end
local s=read('scripts/operativeassetscript.lua')
local distance,flashes,interruptions=0,0,0
local function target() return 1,true,7 end
local S={GetUnitWeaponTarget=target,GetUnitDefID=function()return 1 end,
 GetUnitWeaponVectors=function(id,slot)
    assert(id==5 and slot>=1 and slot<=3)
    return 40,50,60,-.6,0,.8
 end,
 SpawnCEG=function(name,x,y,z,dx,dy,dz)
    assert(x==40 and y==50 and z==60 and dx==-.6 and dy==0 and dz==.8)
    assert(name==(flashes==0 and 'pistolmuzzle' or 'gunmuzzle'))
    flashes=flashes+1
 end,PlaySoundFile=noop}
local e=setmetatable({script={},Spring=S,unitID=5,UnitDefs={{}},houseTypeTable={},
    validTargetType={[1]=true},spGetUnitWeaponTarget=target,spGetUnitTeam=function()return 3 end,
    gaiaTeamID=0,GG={WarheadDefusal={Interrupt=function(id)assert(id==5);interruptions=interruptions+1 end}},
    distanceUnitToUnit=function()return distance end,hasHumanShield=function()return false end,
    showFireArm=noop,showSniperRifle=noop,StartThread=noop,spawnCegAtPiece=noop,piece=noop,
    WeaponDefNames={},WeaponsTable={{aimfunc=function()return true end},{aimfunc=function()return true end}},
    lowerkeys=function(t)return t end},{__index=_G})
for _,file in ipairs({'pistol','submachinegun','sniperrifle'}) do
    for name,w in pairs(assert(load(read('weapons/'..file..'.lua'),file,'t',e))()) do
        assert(w.impactOnly,'native bullet hits must bypass blast falloff')
        e.WeaponDefNames[name]=w
    end
end
assert(e.WeaponDefNames.pistol.damage.default==100)
local body=assert(s:match('(local spGetUnitWeaponVectors = .-)WeaponsTable = {}'))
local aim=assert(s:match('(local pistolRange = .-function script.AimWeapon%b().-\nend)'))
assert(load(body..'\n'..aim,'asset fire','t',e))()
for _,d in ipairs({140,175,199,200,225,249,250})do
    distance=d
    assert(e.script.AimWeapon(1,0,0)==(d<200))
    assert(e.script.AimWeapon(2,0,0)==(d>=200))
end
assert(interruptions==0 and flashes==0)
e.pistolFireFunction(1);e.gunFireFunction(2);e.sniperFireFunction(3);e.sniperFireLaserFunction(5)
assert(flashes==3 and interruptions==3)
print('PASS weapon range handoff, direct damage, muzzle direction and interruption on discharge only')
