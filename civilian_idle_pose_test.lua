local function read(path)
    local f=assert(io.open(path)); local s=f:read('*a'); f:close(); return s
end
local function execute(source, env)
    setmetatable(env,{__index=_G})
    if setfenv then return setfenv(assert(loadstring(source)),env)() end
    return assert(load(source,'idle regression','t',env))()
end
local function extract(source,name)
    return assert(source:match('(function '..name..'%([^\n]*\n.-\nend)'))
end
local function near(a,b) assert(math.abs(a-b)<1e-8) end
local idle=dofile('scripts/lib_civilian_idle_pose.lua')
local pieces={x_axis=1,y_axis=2,z_axis=3,Head1=0,UpBody=1,
    UpArm1=2,UpArm2=3,LowArm1=4,LowArm2=5}
local angles,writes={},0
local function turn(p,a,t,s)
    assert(p>=0 and p<=5,'idle touched legs or a prop')
    assert(s==0 or s==3 or s==2.5)
    angles[p]=angles[p] or {}; angles[p][a]=t; writes=writes+1
end
local function apply(id,carrying,calibration)
    angles={};writes=0
    local name=idle.apply(pieces,id,0,turn,calibration or {45,45},carrying)
    assert(writes==18,'missing an axis, including piece zero')
    return name
end
local seen={}
for id=0,4 do
    local name=apply(id,false);assert(not seen[name]);seen[name]=true
    assert(apply(id+5,false)==name,'idle changes on each visit')
    assert(apply(id,true)=='relaxed','bag carrier chose a folded-arm pose')
    near(angles[2][2],math.rad(-33));near(angles[3][2],math.rad(33))
end
-- Different bind angles must produce the same resting upper-arm inclination.
for _,bind in ipairs({18,33,45}) do
    local calibration=idle.calibrate({
        GetUnitPieceMap=function()return pieces end,
        GetUnitPieceInfo=function(_,p)
            return {offset={p==4 and -100 or 100,0,-100*math.tan(math.rad(bind))}}
        end,
    },12)
    near(calibration[1],bind);near(calibration[2],bind)
    apply(0,false,calibration)
    near(bind-math.deg(angles[2][2]),78)
    near(bind+math.deg(angles[3][2]),78)
end
for _,path in ipairs({'scripts/civilianscript.lua','scripts/civilianagentscript.lua'}) do
    local source=read(path)
    local env={unitID=1,IdlePoses=idle,idleCalibration={45,45},bodyConfig={},
        Turn=turn,bagAlignment={owns=function()return false end,poseCommand=function()end},
        carriesShoppingBag=function()return false end,Sleep=function()end,
        lowerBodyPieces={},showHideProps=function()end}
    for k,v in pairs(pieces) do env[k]=v end
    execute(assert(source:match('(local idlePieces = {.-\n})'))..'\nexport=idlePieces',env)
    env.idlePieces=env.export
    execute(extract(source,'noTPoses'),env)
    env.noTPoses(15,0);assert(writes>0)
    for _,field in ipairs({'boolLoaded','boolHandbag'}) do
        env.bodyConfig[field]=true;env.noTPoses(15,0)
        near(angles[2][2],math.rad(-33));env.bodyConfig[field]=false
    end
    env.carriesShoppingBag=function()return true end
    env.noTPoses(15,0);near(angles[3][2],math.rad(33))
    writes=0;env.boolDying=true;env.noTPoses(15,0);assert(writes==0)
    env.boolDying=false
    if not path:find('agentscript',1,true) then
        env.humanShieldCarrier=123;env.noTPoses(15,0);assert(writes==0)
        env.humanShieldCarrier=nil
        env.passengerTransport={IsActive=function()return true end}
        env.noTPoses(15,0);assert(writes==0);env.passengerTransport=nil
    end
    local played,callbacks=0,0
    env.PlayAnimation=function(name,filter,_,onFrame)
        assert(name=='UPBODY_LOADED' and filter==env.lowerBodyPieces)
        played=played+1;if onFrame then onFrame() end
    end
    execute(extract(source,'playUpperBodyIdleAnimation'),env)
    env.bodyConfig={boolLoaded=true,boolHandbag=true}
    env.playUpperBodyIdleAnimation(function()callbacks=callbacks+1 end)
    assert(played==0 and callbacks==1,'bag rest lost the chat callback or used the baby pose')
    env.bodyConfig={boolLoaded=true,boolCarrysBaby=true}
    env.playUpperBodyIdleAnimation();assert(played==1,'baby carrying animation lost')
    env.bodyConfig={boolLoaded=true,boolTrolley=true}
    env.playUpperBodyIdleAnimation();assert(played==2,'trolley carrying animation lost')
end
-- Registration cannot leak one model's calibrated rest into another bank.
x_axis,y_axis,z_axis=1,2,3
local conversations=dofile('scripts/animations_civilian_conversation.lua')
local calibrated,defaults={},{}
conversations.register(calibrated,idle.conversationRest({18,33}))
conversations.register(defaults)
local function shoulder(bank,piece)
    for _,c in ipairs(bank.UPBODY_NORMAL_TALK_EXPLAIN[1].commands) do
        if c.p==piece and c.a==z_axis then return c.t end
    end
end
near(shoulder(calibrated,'UpArm1'),math.rad(-60))
near(shoulder(calibrated,'UpArm2'),math.rad(45))
near(shoulder(defaults,'UpArm1'),math.rad(-33))
print('PASS: five stable idle poses, rig calibration, bag-safe arms, carrying animations, ownership guards and isolated conversation rest')
