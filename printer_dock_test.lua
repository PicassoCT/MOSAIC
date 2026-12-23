-- Lua 5.1. Play the production dock with a simulated Recoil motion clock.
local f=assert(io.open("objects3d/objective_PrinterDock.dae","rb"))
local pieces,groups={},{}
for name in f:read("*a"):gmatch('<node name="([^"]+)"') do
    pieces[name]=name
    local prefix,index=name:match('^(.-)(%d+)$')
    if prefix then
        groups[prefix]=groups[prefix] or {}
        groups[prefix][tonumber(index)]=name
    end
end
f:close()
local paths=dofile('scripts/animation_printer_dock.lua')
local function check(p) assert(p and pieces[p],tostring(p)) end
local function noop() end
local now,active,cycles=0,0,0
local deliveries={0,0}
local lastRail,expectedRail,previousHeading
local directions={}
local cableDistance=0
local installed, launches, cooledAt = 0, 0, {}
local lastInstaller
local motions,visible,threads={}, {}, {}
local function value(p,axis,turn)
    local m=motions[p..(turn and 't' or 'm')..axis]
    if not m then return 0 end
    if now>=m.finish then return m.to end
    return m.from+(m.to-m.from)*(now-m.start)/(m.finish-m.start)
end
local function motion(p,axis,to,speed,turn)
    check(p)
    local from=value(p,axis,turn)
    local frames=speed and speed>0 and math.abs(to-from)*30/speed or 0
    motions[p..(turn and 't' or 'm')..axis]={start=now,finish=now+frames,from=from,to=to}
    if p=='Installer' and axis==1 and to<from then
        assert(speed<=.125,'installer races ahead of the printing pace')
        assert(installed<35 and cooledAt[installed+1],'installer starts before its rough section has cooled')
    end
    if p=='Printer' and axis==1 and speed and speed>0 then
        if to<from then
            assert(active==0 and to==paths[35].finish)
            cycles=cycles+1
            installed,cooledAt=0,{}
            lastInstaller=nil
        else
            assert(active==35 and math.abs(from-paths[35].finish)<.005)
            active=0
        end
    end
end
local function show(p)
    check(p);visible[p]=true
    local coolIndex=tonumber(p:match('^Cool0*(%d+)$'))
    if coolIndex then cooledAt[coolIndex]=now end
    local shipIndex=tonumber(p:match('^Ship0*(%d+)$'))
    if shipIndex then
        assert(shipIndex==installed+1,'finished hull appears out of order')
        assert(cooledAt[shipIndex] and cooledAt[shipIndex]<now,'rough stage was skipped')
        assert(not visible[groups.Cool[shipIndex]] and not visible[groups.CoolDown[shipIndex]])
        assert(not visible[groups.Slice[shipIndex]],'finished hull overlaps a hot slice')
        assert(math.abs(value('Installer',1)+13.42-paths[shipIndex].finish)<.002,
            'finished hull does not emerge at the installer curtain')
        installed=shipIndex
    elseif p=='Boat' then
        assert(installed==35,'launch skipped the final installation work')
        launches=launches+1
    end
    for i=1,2 do
        if p==groups.StackBPick[i] then expectedRail=3-i end
        if p==groups.RailContainerPlace[i] then
            assert(i==expectedRail and math.abs(value(p,1))<.001)
            assert(not visible[groups.RailContainerPlace[3-i]])
        end
        if p==groups.StackCPick[i] then
            assert(lastRail==3-i,'received the wrong variant')
            assert(math.abs(previousHeading-value('Installer',1)-81.872)<.051,'rail missed the moving crane')
            assert(math.abs(value('StackCPick1',1,true)+math.pi*.5)<.001)
            deliveries[i]=deliveries[i]+1
            directions[previousHeading>0 and 'right' or 'left']=true
            lastRail=nil
        end
    end
    if p:match('^Slice%d+$') then
        active=active+1
        assert(groups.Slice[active]==p)
        assert(math.abs(value('Printer',1)-paths[active].finish-value(p,1))<.005)
    end
end
local function hide(p)
    check(p)
    if visible[p] and p:match('^RailContainerPlace') then
        lastRail=tonumber(p:match('(%d+)$'))
        previousHeading=value(p,1)
    end
    visible[p]=nil
end
local function hideAll(t) for _,p in pairs(t) do hide(p) end end
local function showAll(t,a,b) for i=a or 1,b or #t do show(t[i]) end end
local function sleep(ms) coroutine.yield(math.max(1,math.floor(ms/33))) end
local function wait(p,a)
    local m=motions[p..'m'..a]
    if m and m.finish>now+1e-5 then coroutine.yield(math.ceil(m.finish-now-1e-5)) end
end
local env
local function resume(thread,...)
    local ok,delay=coroutine.resume(thread,...)
    assert(ok,delay)
    if delay then threads[thread]=now+delay end
end
local function start(fn,...)
    if fn==env.turnSolarTowardsSun or fn==env.crane1Animation
        or fn==env.animateInstallerRobotsForTime or fn==env.boatTakingToSea then return end
    resume(coroutine.create(fn),...)
end
env=setmetatable({
    script={},unitID=11,Game={gameSpeed=30},x_axis=1,y_axis=3,z_axis=2,
    include=function(file) if file=='animation_printer_dock.lua' then return paths end end,
    Spring={UnitScript={GetPieceTranslation=function(p) return value(p,1),value(p,2),value(p,3) end},SetUnitRulesParam=noop},
    piece=function(n) return pieces[n] end,getPieceTableByNameGroups=function() return groups end,
    StartThread=start, Sleep=sleep, Move=motion, Turn=function(p,a,x,v) motion(p,a,x,v,true) end,
    WMove=function(p,a,x,v) motion(p,a,x,v);wait(p,a) end, WaitForMove=wait, WaitForTurns=noop,
    Spin=noop,spinRand=noop,stopSpins=noop,WTurn=function(p,a,x,v)
        motion(p,a,x,v,true)
        local remaining=motions[p..'t'..a].finish-now
        if remaining>1e-5 then coroutine.yield(math.ceil(remaining-1e-5)) end
    end,reset=noop,resetT=noop,resetAll=noop,
    Hide=hide,hideT=hideAll,Show=show,showT=showAll,HideRadiancePiece=hide,ShowRadiancePiece=show,
    HideRadiancePieces=hideAll,maRa=function() return math.floor(now/1200)%2==0 end,
    mapIndexToIndex=function(i,n,m) return math.max(1,math.ceil(i/n*m)) end,
},{__index=_G})
setfenv(assert(loadfile('scripts/objective_PrinterDockScript.lua')),env)()
env.script.Create()
local previous=value('Printer',1)
local count,flashes,subs=0,0,{}
while cycles<2 and now<120000 do
    local installer,bend=value('Installer',1),value('Bow',1)
    if env.boolPrinting and lastInstaller then
        assert(installer<=lastInstaller+.001,'installer reverses during construction')
        assert(lastInstaller-installer<=.125/30+.001,'installer jumps between sections')
    end
    lastInstaller=installer
    assert(math.abs(installer+2*bend)<.002,'cable escaped the rolling bend')
    cableDistance=math.max(cableDistance,bend)
    if active>0 and now<=motions.Printerm1.finish then
        local x=value('Printer',1)
        if now>0 and now<motions.Printerm1.finish then assert(x<previous,'gantry stopped during print') end
        previous=x
        assert(math.abs(x-paths[active].finish-value(groups.Slice[active],1))<.005,'extrusion drift')
        if active==1 then for i,p in ipairs(groups.Slice1Sub) do if visible[p] then subs[i]=true end end end
        for i=1,4 do
            local angle=value(groups.Arm[i],2,true)+value(groups.UpArm[i],2,true)+value(groups.Weld[i],2,true)
            assert(math.abs(angle)<.0001,'wrist pitch drift')
            if visible[groups.WeldSpot[i]] or visible[groups.WeldSpot[i+4]] then flashes=flashes+1 end
        end
        count=count+1
    else
        for _,p in ipairs(groups.WeldSpot) do assert(not visible[p]) end
        for i=1,4 do for _,p in ipairs(groups['Arm'..i..'Drop']) do assert(not visible[p]) end end
    end
    now=now+1
    local due={}
    for thread,frame in pairs(threads) do if frame<=now then due[#due+1]=thread end end
    for _,thread in ipairs(due) do threads[thread]=nil;resume(thread) end
end
assert(cableDistance>140 and cableDistance<145)
assert(launches==1,'full finishing pass did not complete')
assert(deliveries[1]>2 and deliveries[2]>2 and directions.left and directions.right)
print('PASS: rolling cable and moving installer, deliveries by variant',deliveries[1],deliveries[2])
print('PASS: slow installer, cooled rough sections, curtain-aligned finishing, all 35 sections before launch')
assert(cycles==2 and #subs==5 and count>60000 and flashes>count*3)
print('PASS: 35 dock sections, '..count..' continuous print frames, level wrists, five bridge stages, clean restart')
