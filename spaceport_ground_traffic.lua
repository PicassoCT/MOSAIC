-- Run the real ground crews and launch controller on a virtual clock.
-- Match the script header's axes and the SpaceHarbour model's pivot offsets.
local noop = function() end
unitID, script, x_axis, y_axis, z_axis = 42, {}, 1, 3, 2
local groups, shown, pos, turns, jobs, drops = {}, {}, {}, {}, {}, {}
local time, cycles, arrivals, rounds = 0, 0, 0, 0
local function vec(t, id)
    if not t[id] then t[id]={0,0,0} end
    return t[id]
end
piece=function(name) return name end
for name,count in pairs({Forklift=3,ForkLiftCargoUp=3,ForkLiftCargoDown=3,GroundFrontDoor=4,
    GroundRearDoor=5,CraneHeadClaw=4,FuelCrane=2,FuelCraneHead=2,CrawlerBooster=3,LandedBooster=3,RocketThrustPillar=3}) do
    groups[name]={}
    for i=1,count do groups[name][i]=name..i end
end
getPieceTableByNameGroups=function() return groups end
getScrapheapTypeTable=function() return {} end
getGameConfig=function() return {game={states={normal='normal'}}} end
GG={GlobalGameState='normal'}
Spring={GetGameFrame=function() return math.floor(time*30) end,PlaySoundFile=noop}
include=function(name)
    if name=='lib_civilian_crisis.lua' then return dofile('scripts/'..name) end
    return function() return {Start=noop,Stop=noop} end
end
local function doorAt(name,x)
    for _,p in ipairs(groups[name]) do if vec(pos,p)[1]~=x then return false end end
    return true
end
local function truckClear()
    assert(arrivals==3 and doorAt('GroundRearDoor',-600),'truck entered an active pad or closed gate')
end
local pending={}
local pad,turnEnds={},{}
local function near(a,b) assert(math.abs(a-b)<0.001,tostring(a)..' differs from '..tostring(b)) end
local function checkDrive(id,axis,target,speed)
    local i=tonumber(id:match('^Forklift(%d)$'))
    if not i or not speed or speed<=0 then return end
    local door=i==1 and 'GroundFrontDoor' or 'GroundRearDoor'
    assert(doorAt(door,-600),'forklift departed before the entire gate opened')
    assert(axis==y_axis,'forklift moved sideways without driving along the aisle')
    local from=vec(pos,id)
    local lateral=pending[id]
    local dx=lateral and lateral[2]-from[x_axis] or 0
    local dz=target-from[y_axis]
    if dz~=0 then
        local heading=vec(turns,id)[y_axis]
        assert(math.abs(math.tan(heading)-dx/dz)<1e-6,'forklift heading diverged from its track')
        if lateral then
            assert(lateral[1]==x_axis and math.abs(math.abs(dx)/lateral[3]-math.abs(dz)/speed)<1e-6,
                'steering axes must arrive together')
        end
    end
end
local function move(id,axis,target,speed)
    checkDrive(id,axis,target,speed)
    if id=='RocketCrane' and target==-4500 then
        assert(not pad.withdraw,'duplicate withdrawal')
        pad.withdraw=time
        -- A slow tower must delay ignition without delaying the capsule handoff.
        if cycles==2 then Sleep(90000) end
    elseif id=='CapsuleCrane' and target==0 then
        assert(shown.CraneCapsule and not shown.CapsuleRocket)
        pad.approach=time
    end
    if id=='FireTruckRotator' and speed>0 then
        truckClear()
        if target==-3000 then rounds=rounds+1 end
    elseif id:match('GroundRearDoor') and target==0 then
        assert(vec(pos,'FireTruckRotator')[3]==300,'gate closed before truck returned')
    end
    local v=vec(pos,id)
    if speed and speed>0 then Sleep(1000*math.abs(target-v[axis])/speed) end
    checkDrive(id,axis,target,speed)
    v[axis]=target
end
WMove=move
Move=function(id,axis,target,speed)
    if speed==0 then move(id,axis,target,0) else pending[id]={axis,target,speed} end
end
WaitForMove=function(id,axis)
    local p=assert(pending[id])
    assert(p[1]==axis)
    vec(pos,id)[axis]=p[2]
    pending[id]=nil
end
WTurn=function(id,axis,target,speed)
    if id=='FireTruckRotator' then truckClear() end
    local v=vec(turns,id)
    Sleep(1000*math.abs(target-v[axis])/speed)
    v[axis]=target
    if id=='CraneHead' and pad.withdraw and not pad.clear then pad.clear=time end
end
WaitForTurn=noop
Turn=function(id,axis,target,speed)
    local v=vec(turns,id)
    if speed and speed>0 then turnEnds[id]=time+math.abs(target-v[axis])/speed end
    if id=='FuelCrane1' and target==0 then
        assert(shown.MainStageRocket and not shown.CraneRocket,'fuel before seating')
        assert(vec(turns,'CraneHeadClaw1')[y_axis]>0 and turnEnds.CraneHeadClaw1<=time,'claw still closed')
        pad.connect=time
    end
    v[axis]=target
end
WaitForTurnT=function(group)
    local untilTime=time
    for _,id in pairs(group) do untilTime=math.max(untilTime,turnEnds[id] or time) end
    if untilTime>time then Sleep(1000*(untilTime-time)) end
end
local origins={-8101.55,-7985.33,-7985.33}
local downOrigins={-8105,-7993,-7982}
local function checkCargo(i)
    local lift=vec(pos,'Forklift'..i)
    local ground=vec(pos,'ForkLiftCargoDown'..i)
    assert(ground[1]==lift[1] and math.abs(ground[3]+downOrigins[i]-lift[3]-origins[i])<1,'pallet shifted on handoff')
    assert(ground[2]==vec(pos,'ForkLiftCargoUp'..i)[2],'pallet height mismatch')
    assert(math.abs(lift[1])<=750 and math.abs(lift[3])<=6000)
    if math.abs(lift[3])>2600 and (i~=1 or lift[3]>4000) then
        assert(doorAt(i==1 and 'GroundFrontDoor' or 'GroundRearDoor',-600))
        drops[i]=(drops[i] or 0)+1
    end
end
Show=function(id)
    shown[id]=true
    if id=='CapsuleRocket' then
        assert(not shown.CraneCapsule and vec(pos,'CapsuleCrane')[x_axis]==0)
        near(time-pad.approach,30)
        near(pad.approach,pad.connect)
        near(pad.withdraw,pad.connect)
        assert(vec(turns,'FuelCrane1')[z_axis]==0 and vec(turns,'FuelCrane2')[x_axis]==0)
        pad.fitted=time
    end
    local i=id:match('^ForkLiftCargoDown(%d)$') or id:match('^ForkLiftCargoUp(%d)$')
    if i then checkCargo(tonumber(i)) end
end
Hide=function(id) shown[id]=nil end
ShowRadiancePiece,HideRadiancePiece,hideAll,hideT,showT,Spin,foreach=noop,noop,noop,noop,noop,noop,noop
Sleep=function(ms) return coroutine.yield(ms/1000) end
StartThread=function(fn,...)
    local args={...}
    jobs[#jobs+1]={at=time,co=coroutine.create(function() fn(unpack(args)) end)}
end
dofile('scripts/objective_spaceportscript.lua')
local setup=initialSetup
resetAll,SetRadiancePiece=noop,noop
initialSetup=function()
    cycles=cycles+1
    pad={}
    setup()
    assert(vec(turns,'FuelCrane1')[z_axis]<0 and vec(turns,'FuelCrane2')[x_axis]>0)
end
vtolLoop,traffic=noop,noop
spinUpTurbine,plattFormFireBloom,destroyUnitsNearby,plattformFireBloomCleanup=noop,noop,noop,noop
cloudFallingDown,UnloadBooster=noop,noop
getRandomizedPlumageTable=function() return {} end
randSign=function() return 1 end
liftRocketShowStage=function()
    assert(pad.fitted and time>=pad.fitted+10 and vec(pos,'CapsuleCrane')[x_axis]==-5000)
    assert(pad.clear and pad.clear<=time and vec(pos,'RocketCrane')[z_axis]==-4500)
    if cycles~=2 then assert(pad.clear<pad.fitted+10,'tower did not clear during fitting') end
    for _,p in ipairs({'FuelCrane1','FuelCrane2','FuelCraneHead1','FuelCraneHead2'}) do
        assert(turnEnds[p]<=time and turnEnds[p]>=pad.clear,'fuel disconnected early or still moving')
    end
    assert(doorAt('GroundRearDoor',0) and doorAt('GroundFrontDoor',0),'ignition before closure')
    for i=1,3 do
        assert(shown['ForkLiftCargoDown'..i] and not shown['ForkLiftCargoUp'..i])
        local z=origins[i]+pos['Forklift'..i][3]
        assert(z > -6805 and z < -4500,'forklift still on apron')
    end
    arrivals=0
end
landBooster=function(i)
    -- Third return deliberately outlasts the old 90-second watchdog.
    Sleep(i==3 and 180000 or 1000)
    boosterArrivedTravelIntoHangar(i)
    arrivals=arrivals+1
end
math.randomseed(812)
script.Create()
for step=1,20000 do
    local k=1
    for i=2,#jobs do if jobs[i].at<jobs[k].at then k=i end end
    local job=assert(table.remove(jobs,k))
    time=job.at
    local ok,delay=coroutine.resume(job.co)
    assert(ok,delay)
    if coroutine.status(job.co)~='dead' then
        job.at=time+delay
        jobs[#jobs+1]=job
    end
    if cycles==4 then break end
end
assert(cycles==4 and rounds==3,'recovery stalled or truck patrol missing')
for i=1,3 do assert(drops[i] and drops[i]>=6,'missing cargo transfers') end
print('PASS: three launch cycles, loaded/empty transfers, delayed boosters, gate and truck interlocks')
