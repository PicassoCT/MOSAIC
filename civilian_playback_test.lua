-- Lua 5.1 and 5.4. Exercise both callers with a shared per-model animation.
local function read(path)
    local f=assert(io.open(path))
    local src=f:read('*a')
    f:close()
    return src
end
local function run(src,env)
    if setfenv then return setfenv(assert(loadstring(src)),env)() end
    return assert(load(src,'civilian playback','t',env))()
end
local function extract(src,name)
    local first=assert(src:find('function '..name..'(',1,true))
    return src:sub(first,assert(src:find('\nend',first,true))+3)
end

local function turn(p,r)
    return {p=p,a=1,t=3,s=2,c='turn',r=r}
end
local clip={
    {time=1,commands={turn(3)}},
    {time=2,commands={turn(0),{p=3,c='move',a=2,t=1,s=5,r=.4,rl=-.2,ru=.2},turn(1,.1)}},
    {time=6,commands={turn(3),turn(1),turn(0)}},
}
for _,script in ipairs({'civilianscript','civilianagentscript'}) do
    local source=read('scripts/'..script..'.lua')
    local clock,draws,writes,callbacks=0,{},{},{}
    local function random(lo,hi)
        draws[#draws+1]={lo,hi}
        return hi
    end
    local function write(p,a,t,s)
        writes[#writes+1]={p,a,t,s}
    end
    local env=setmetatable({
        math=setmetatable({random=random},{__index=math}),
        upperBodyPieces={[3]=3}, lowerBodyPieces={[0]=0,[1]=1},
        animCmd={turn=write,move=write}, Animations={test=clip},
        previousConversationClip={}, ConversationAnimations={select=function(k)return k end},
        spGetGameFrame=function()return clock end,
        Sleep=function(ms)clock=clock+math.max(1,math.floor(ms/33)) end,
        isPrayerGestureActive=function()return false end,
        Signal=function()end,SetSignalMask=function()end,
        addBagsSwingImpulse=function()end,
        bagAlignment=dofile('scripts/lib_bag_alignment.lua'),
    },{__index=_G})
    env.playback=run(read('scripts/lib_civilian_playback.lua'),env)
    run(extract(source,'PlayAnimation')..'\n'..extract(source,'setAnimationState'),env)
    local function onFrame(i)callbacks[i]=clock end
    local duration=env.PlayAnimation('test',env.upperBodyPieces,1,onFrame)
    assert(duration==5 and callbacks[1]==0 and callbacks[2]==1 and callbacks[3]==5)
    assert(#draws==3 and draws[1][1]==-40 and draws[2][2]==20 and draws[3][2]==10)
    assert(#writes==4 and writes[1][1]==0 and writes[2][3]==3.1)
    local filtered=assert(clip.withoutUpper)
    assert(#filtered[1].commands==0 and #clip[1].commands==1)
    assert(filtered==env.playback.selectFrames(clip,env.upperBodyPieces,env.upperBodyPieces,env.lowerBodyPieces))
    local customClip,customFilter=env.playback.selectFrames(clip,{[3]=3},env.upperBodyPieces,env.lowerBodyPieces)
    assert(customClip==clip and customFilter[3]==3)
    -- A per-unit filter can change while a clip is playing.
    writes={}
    local custom={[3]=true}
    env.PlayAnimation('test',custom,1,function(i)
        if i==3 then custom[3]=nil;custom[0]=true end
    end)
    assert(#writes==4 and writes[3][1]==3 and writes[4][1]==1)
    writes={}
    env.PlayAnimation('test',env.lowerBodyPieces,1,function(i)
        if i==3 then env.isPrayerGestureActive=function()return true end end
    end)
    assert(#writes==2 and writes[1][1]==3 and writes[2][1]==3)
    if script=='civilianscript' then
        env.isPrayerGestureActive=function()return false end
        local n=0
        env.boolStunImpact=true
        env.Sleep=function()n=n+1;env.boolStunImpact=false end
        env.PlayAnimation('test',env.upperBodyPieces,1,function(i)
            if i==1 then env.humanShieldCarrier=100 end
        end)
        assert(n==2 and #writes==2)
        env.humanShieldCarrier=nil
    end

    -- A shop visit can finish between two keyframes. Only legs keep moving.
    env.isPrayerGestureActive=function()return false end
    env.unitID,env.ShoppingBag,env.Handbag=2,15,16
    env.eAnimState={idle=1}
    env.uppperBodyAnimations={{'SLAVED','UPBODY_PHONE','UPBODY_CONSUMPTION'}}
    env.Hide=function()end
    env.bagAlignment={remove=function()end,add=function()return {}end,wake=function()end,
        beginPose=function()end}
    run(extract(source,'externalSetCivilianBags'),env)
    for _,name in ipairs({'UPBODY_CONSUMPTION','UPBODY_PHONE','UPBODY_SWAT_AD','WALKCYCLE_UNLOADED'}) do
        for _,kind in ipairs({'shopping','luggage'}) do
            local prop,lowered,bag,steps=true,false,nil,0
            env.bodyConfig={boolLoaded=false}
            env.showHideProps=function(index,visible)assert(index==3);prop=visible end
            env.noTPoses=function(_,speed)lowered=speed==0 and env.bodyConfig.boolLoaded end
            env.Show=function(piece)assert(not prop and lowered);bag=piece end
            env.Animations[name]=clip
            writes={}
            env.PlayAnimation(name,nil,1,function(i)
                steps=steps+1
                if i==2 then assert(env.externalSetCivilianBags(kind)) end
            end)
            assert(steps==3 and bag==(kind=='shopping' and 15 or 16))
            assert(#writes==5 and writes[1][1]==3)
            for i=2,#writes do assert(writes[i][1]~=3,'raised the bag during '..name) end
            assert(env.externalSetCivilianBags('none') and not env.bodyConfig.boolLoaded)
            writes={}
            env.PlayAnimation(name,nil,1)
            assert(#writes==7,'empty hands stayed locked')
        end
    end

    local function handoff(state,expected)
        local waits,ticks=0,0
        env.boolLowerAnimationEnded=false
        env.Sleep=function(ms)
            waits=waits+1
            ticks=ticks+math.max(1,math.floor(ms/33))
            assert(ticks<=6)
            if ticks==6 then env.boolLowerAnimationEnded=true end
        end
        env.setAnimationState(nil,state)
        assert(env.LowerAnimationState==state and ticks==6 and waits==expected)
        assert(env.boolLowerStateWaitForEnd==false)
    end
    handoff('walking',3)
    handoff(true,6)
end

-- The longest in-flight movement determines the lifetime of the bag worker.
local reads,queries,tick,worker,starts=0,0,0,nil,0
local function readPose()reads=reads+1;return 0,0,0 end
local e=setmetatable({
    Spring={GetUnitPieceInfo=function()return {min={0,-1,0},max={0,0,0}}end,
        UnitScript={GetPieceRotation=readPose,GetPieceTranslation=readPose},
        GetGameFrame=function()queries=queries+1;return tick end,
        GetUnitPieceMatrix=function()return nil end},
    StartThread=function(fn)
        starts=starts+1;worker=coroutine.create(fn);assert(coroutine.resume(worker))
    end,
    Sleep=function(ms)assert(ms==100);coroutine.yield()end,
    SetSignalMask=function()end,
},{__index=_G})
local bags=run(read("scripts/lib_bag_alignment.lua"),e)
assert(not bags.beginPose())
bags.add(1,15)
queries=0
assert(bags.beginPose()[15])
for axis=1,3 do bags.trackCommand(1,axis,1,1,'turn') end
assert(reads==1)
bags.trackCommand(1,3,1,0,'turn')
bags.trackCommand(1,2,1,1,'turn')
bags.trackCommand(1,1,5,1,'move')
bags.trackCommand(1,2,1,1,'move')
bags.trackCommand(2,1,1,1,'move')
bags.finishPose()
assert(queries==1 and reads==4 and starts==1)
tick=180
assert(coroutine.resume(worker) and coroutine.status(worker)=='suspended')
tick=183
assert(coroutine.resume(worker) and coroutine.status(worker)=='dead')
bags.wake(1000)
assert(starts==2)
bags.remove(15)
tick=186
assert(coroutine.resume(worker) and coroutine.status(worker)=='dead')
print('PASS: shared playback, RNG, callbacks, zero piece ID, overrides, pose batching and wake times')
