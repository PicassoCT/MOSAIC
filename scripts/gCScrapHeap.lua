include "createCorpse.lua"
include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"
include "lib_mosaic.lua"
local motion = include "lib_scrapheap_excavator.lua"

center = piece "center"
GameConfig = getGameConfig()
distanceToGoDown = 90
TablesOfPiecesGroups = {}
local excavatorcenter, Base = piece("excavatorcenter"), piece("Base")
local Excavator, ExYaw = piece("Excavator"), piece("ExYaw")
local ExArm, ExArmLow, Shovell = piece("ExArm"), piece("ExArmLow"), piece("Shovell")
local ExcavatorTable = {excavatorcenter, Base, Excavator, ExYaw, ExArm, ExArmLow, Shovell}
-- These are model/engine axes. MOSAIC's header aliases y_axis=3, z_axis=2.
local SIDE, UP, FORWARD = 1, 2, 3
local joints = {
    {key="swing", piece=Excavator, axis=UP},
    {key="boom", piece=ExArm, axis=SIDE},
    {key="stick", piece=ExArmLow, axis=SIDE},
    {key="bucket", piece=Shovell, axis=SIDE},
}
local pose = {swing=0, boom=0, stick=0, bucket=0}
local selectedVisibility = {}
local geometry, origin, front, right, groundY
local parked, position

function script.Killed() end
function script.HitByWeapon(x, z, weaponDefID, damage) return damage end

local function randomizePieces(group)
    -- Same variants and coin flip as randHide, with visibility retained for the
    -- clearance snapshot. Hide does not hide descendants in Spring.
    foreach(group, function(id)
        local shown = math.random(0, 1) == 1
        selectedVisibility[id] = shown
        if shown then Show(id) else Hide(id) end
    end)
end

function script.Create()
    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
    Spring.PlaySoundFile("sounds/building/collapse/collapse"..math.random(1,4)..".ogg", 1.0)
    for _, name in ipairs({"scrapHeap", "corn", "girder", "wall", "winWall", "winDebB", "skyscrape"}) do
        randomizePieces(TablesOfPiecesGroups[name])
    end
    hideT(ExcavatorTable)
    Spring.SetUnitAlwaysVisible(unitID, true)
    StartThread(waitForAnEnd)
end

local function cacheGeometry()
    local infos, visible = {}, {}
    for name, id in pairs(Spring.GetUnitPieceMap(unitID)) do
        infos[name] = Spring.GetUnitPieceInfo(unitID, id)
        visible[name] = selectedVisibility[id]
    end
    geometry = motion.geometry(infos, visible)
    if not geometry then return false end
    local up
    front, up, right = Spring.GetUnitVectors(unitID)
    local x,y,z = Spring.GetUnitPosition(unitID)
    if not front or not up or not right or not x or up[2]<0.999 then return false end
    origin, groundY = {x=x,z=z}, y
    return true
end

local function worldPoint(x,z)
    -- Model matrices have the opposite X sign to Spring's object right vector.
    return origin.x-right[1]*x+front[1]*z, origin.z-right[3]*x+front[3]*z
end

local function groundAt(x,z)
    local wx,wz=worldPoint(x,z)
    if wx<8 or wz<8 or wx>Game.mapSizeX-8 or wz>Game.mapSizeZ-8 then return nil end
    local h=Spring.GetGroundHeight(wx,wz)
    if not h or h<=0 then return nil end
    return h-groundY
end

local groundSamples = {{0,0},{-24,-36},{24,-36},{-24,36},{24,36}}
local function supportAt(x,z,yaw)
    local low,high=math.huge,-math.huge
    local c,s=math.cos(yaw),math.sin(yaw)
    for _, p in ipairs(groundSamples) do
        local h=groundAt(x+c*p[1]+s*p[2],z-s*p[1]+c*p[2])
        if not h then return nil end
        low=math.min(low,h);high=math.max(high,h)
    end
    if high-low>3 then return nil end
    return high,low
end

local function sinkDepth()
    -- Read the actual animated centre, including continuous unmanaged sinking.
    local _, y = Spring.UnitScript.GetPieceTranslation(center)
    return math.max(0,-(y or 0))
end

local function setPose(target, duration)
    target.swing=target.swing or 0
    local from={};for _,j in ipairs(joints) do from[j.key]=pose[j.key] end
    -- Three native segments ease in/out, with all joints moving concurrently.
    local weights, times={0.15,0.85,1},{0.25,0.5,0.25}
    for phase=1,3 do
        local dt=duration*times[phase]
        for _,j in ipairs(joints) do
            local goal=from[j.key]+(target[j.key]-from[j.key])*weights[phase]
            if math.abs(goal-pose[j.key])>0.00001 then
                Turn(j.piece,j.axis,goal,math.abs(goal-pose[j.key])/dt)
            end
            pose[j.key]=goal
        end
        Sleep(dt*1000)
    end
    for _,j in ipairs(joints) do WaitForTurn(j.piece,j.axis) end
end

local function stow()
    local target=motion.solveArm(geometry,20,20,math.rad(55))
    if not target then return false end
    setPose(target,1.3)
    return true
end

local function place(x,z,height,speed,dt)
    local p=geometry.positions.Base
    local targets={x-p[1],height-geometry.trackBottom,z-p[3]}
    if not speed then
        for axis=1,3 do Move(excavatorcenter,axis,targets[axis],0) end
    else
        local previous={position.x-p[1],position.height-geometry.trackBottom,position.z-p[3]}
        for axis=1,3 do
            if math.abs(targets[axis]-previous[axis])>0.001 then
                Move(excavatorcenter,axis,targets[axis],math.abs(targets[axis]-previous[axis])/dt)
            end
        end
        Sleep(dt*1000)
        for axis=1,3 do WaitForMove(excavatorcenter,axis) end
    end
end

local function routeTo(depth)
    local tx,tz=parked.x+parked.dx*depth,parked.z+parked.dz*depth
    local distance=math.sqrt((tx-position.x)^2+(tz-position.z)^2)
    if distance<1 then return end
    if not stow() then return end
    local ax,az=position.x,position.z
    local steps=math.ceil(distance/motion.profile.travelStep)
    for i=1,steps do
        local x,z=ax+(tx-ax)*i/steps,az+(tz-az)*i/steps
        local height,low=supportAt(x,z,parked.yaw)
        if not height or not motion.pathClear(geometry,position.x,position.z,x,z,
            math.min(position.low,low),sinkDepth()) then return end
        local speed=(i==1 or i==steps) and 3 or motion.profile.travelSpeed
        local dt=(distance/steps)/speed
        place(x,z,height,speed,dt)
        position={x=x,z=z,height=height,low=low}
    end
end

local function chooseDepth()
    local safe={0};local x,z,low=parked.x,parked.z,parked.low
    local sink=sinkDepth()
    for depth=motion.profile.travelStep,motion.profile.maxAdvance,motion.profile.travelStep do
        local nx,nz=parked.x+parked.dx*depth,parked.z+parked.dz*depth
        local height,nextLow=supportAt(nx,nz,parked.yaw)
        if not height or not motion.pathClear(geometry,x,z,nx,nz,math.min(low,nextLow),sink) then break end
        safe[#safe+1]=depth;x,z,low=nx,nz,nextLow
    end
    return safe[#safe]
end

local function digTarget()
    local base,shoulder=geometry.positions.Base,geometry.positions.ExArm
    local sx,sz=shoulder[1]-base[1],shoulder[3]-base[3]
    local c,s=math.cos(parked.yaw),math.sin(parked.yaw)
    local shoulderY=position.height-geometry.trackBottom+shoulder[2]
    local first=math.random(1,#motion.profile.reach)
    for i=1,#motion.profile.reach do
        local reach=motion.profile.reach[(first+i-2)%#motion.profile.reach+1]
        local x=position.x+c*sx+s*(sz+reach)
        local z=position.z-s*sx+c*(sz+reach)
        local ground=groundAt(x,z)
        if ground then
            local height,debris=motion.surfaceHeight(geometry,x,z,ground,sinkDepth())
            if debris and height-position.height<=motion.profile.digHeightLimit then
                local function target(r,angle,lift)
                    return motion.solveArm(geometry,r,height-shoulderY-motion.bucketBottom(geometry,angle)+lift,angle)
                end
                local reachPose=target(reach,math.rad(-10),7)
                local bite=target(reach,math.rad(-25),0.5)
                local curl=target(reach-7,math.rad(45),1)
                local lift=target(reach-10,math.rad(45),16)
                if reachPose and bite and curl and lift then
                    return {reach=reachPose,bite=bite,curl=curl,lift=lift}
                end
            end
        end
    end
end

local function workingDepth()
    local deepest=chooseDepth()
    local previous=position
    local first=math.random(0,2)
    for i=0,2 do
        local depth=math.max(0,deepest-((first+i)%3)*motion.profile.travelStep)
        local x,z=parked.x+parked.dx*depth,parked.z+parked.dz*depth
        local height,low=supportAt(x,z,parked.yaw)
        position={x=x,z=z,height=height,low=low}
        local target=digTarget()
        position=previous
        if target then return depth end
    end
    return deepest
end

local function dust(angle, sound)
    local x,y,z=Spring.GetUnitPiecePosDir(unitID,Shovell)
    if not x then return end
    y=y+motion.bucketBottom(geometry,angle)
    Spring.SpawnCEG("excavator_dust",x,y,z,0,1,0)
    if sound then Spring.PlaySoundFile("sounds/physics/stone_impacts/stone_building_ground_01_stone_grit.ogg",0.12,x,y,z) end
end

function excavator()
    if not cacheGeometry() then return end
    local sites=motion.parkingSites(geometry)
    while true do
        -- Some variants have only tall ruins left by arrival time. Retry the outer
        -- lanes as they sink; do not spawn inside debris or commit to an idle lane.
        while not parked do
            local first=math.random(1,#sites)
            for i=1,#sites do
                local site=sites[(first+i-2)%#sites+1]
                local x,z=site.x-site.dx*24,site.z-site.dz*24
                local height,low=supportAt(x,z,site.yaw)
                local siteHeight,siteLow=supportAt(site.x,site.z,site.yaw)
                if height and siteHeight and motion.pathClear(geometry,x,z,site.x,site.z,math.min(low,siteLow),sinkDepth()) then
                    parked=site;parked.low=siteLow
                    local depth=chooseDepth()
                    local px,pz=site.x+site.dx*depth,site.z+site.dz*depth
                    local ph,pl=supportAt(px,pz,site.yaw)
                    position={x=px,z=pz,height=ph,low=pl}
                    if digTarget() then
                        position={x=x,z=z,height=height,low=low}
                        Turn(Base,UP,site.yaw,0);place(x,z,height)
                        if not stow() then return end
                        showT(ExcavatorTable)
                        routeTo(depth)
                        break
                    end
                    parked=nil
                end
            end
            if not parked then Sleep(20000) end
        end
        while true do
            routeTo(workingDepth())
            local wx,wz=worldPoint(position.x,position.z)
            local completed=0
            local dumpSign=math.random(0,1)==0 and -1 or 1
            local dumpAngle=math.random(55,70)
            for i=1,math.random(5,15) do
                local target=digTarget()
                if not target then break end
                if completed==0 then
                    Spring.PlaySoundFile("sounds/building/construction/construction"..math.random(1,7)..".ogg",0.08,wx,groundY+position.height,wz)
                end
                completed=completed+1
                local tempo=math.random(90,110)/100
                setPose(target.reach,1.2*tempo)
                setPose(target.bite,0.9*tempo)
                dust(math.rad(-25),i%2==1)
                setPose(target.curl,1.5*tempo)
                Sleep(250)
                setPose(target.lift,1.0*tempo)
                local swing=math.rad(dumpAngle+math.random(-5,5))*dumpSign
                local loaded={boom=target.lift.boom,stick=target.lift.stick,bucket=target.lift.bucket,swing=swing}
                setPose(loaded,1.5*tempo)
                local dump={boom=loaded.boom,stick=loaded.stick,swing=swing}
                -- Absolute bucket angle = -(boom+stick+bucket).
                dump.bucket=math.rad(65)-dump.boom-dump.stick
                setPose(dump,0.85*tempo);dust(math.rad(-65),false)
                Sleep(300)
                setPose(loaded,0.7*tempo)
                setPose(target.lift,1.4*tempo)
                Sleep(math.random(150,350))
            end
            if completed==0 then break end
            stow();Sleep(math.random(1000,2200))
        end
        -- Leave by the same clear corridor when this lane is exhausted. A later
        -- arrival can use another outer lane without driving through the ruin.
        routeTo(-24)
        hideT(ExcavatorTable)
        parked=nil
        Sleep(10000)
    end
end

function waitForAnEnd()
    hideT(ExcavatorTable)
    Sleep(10)
    -- Restore the original one-minute arrival without delaying the city's
    -- rubble clock or taking ownership of reconstruction/removal.
    StartThread(function()
        Sleep(60 * 1000)
        excavator()
    end)
    -- City rubble has one clock, owned by the plot lifecycle. Never self-delete
    -- it or run an independent sink timer during combat/anarchy.
    if GG.CityRubble and GG.CityRubble[unitID] then
        while GG.CityRubble[unitID] do
            local plot = GG.CityRubble[unitID]
            local progress = math.min(1, plot.elapsed / GameConfig.city.rubble.decayFrames)
            Move(center, z_axis, -distanceToGoDown * progress, 0)
            Sleep(500)
        end
        return
    end
    -- Unmanaged decorative rubble keeps its finite lifetime.
    local duration = GameConfig.city.rubble.disappearanceTimeMs
    Move(center, z_axis, -distanceToGoDown, distanceToGoDown / (duration / 1000))
    Sleep(duration)
    Spring.DestroyUnit(unitID, true, false)
end
