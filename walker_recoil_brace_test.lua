-- Execute the production playback, including its axis conversion and turn speeds.
local env = setmetatable({x_axis=1,y_axis=3,z_axis=2,unitID=1,unitDefID=1,
    UnitDefNames={ground_walker_mg={id=1}},script={}}, {__index=_G})
local map, offsets, rotation, goals, elapsed, checks = {}, {}, {}, {}, 0, 0
local function key(p,a) return p..':'..a end
local function angleDelta(a,b) return (b-a+math.pi)%(2*math.pi)-math.pi end
function env.piece(name) map[name]=name; offsets[name]={0,0,0}; return name end
function env.include(path)
    if path=='animations_ground_walker.lua' then
        local chunk=assert(loadfile('scripts/'..path)); setfenv(chunk,env); return chunk()
    end
end
env.Spring={GetUnitPieceMap=function() return map end, Echo=error}
function env.Turn(p,a,target,speed)
    local k=key(p,a)
    if speed==0 then rotation[k]=target; goals[k]=nil else goals[k]={target,speed} end
end
env.toString=tostring
function env.Move() end
function env.StartThread() end
local firing=false
function env.Sleep(ms)
    for step=1,math.ceil(ms) do
        local dt=ms/math.ceil(ms)/1000
        elapsed=elapsed+dt
        for k,g in pairs(goals) do
            local delta=angleDelta(rotation[k] or 0,g[1]); local move=g[2]*dt
            rotation[k]=(rotation[k] or 0)+(delta<0 and -1 or 1)*math.min(math.abs(delta),move)
        end
        if firing and elapsed>=0.14 then
            for axis=1,3 do
                assert(math.abs(angleDelta(rotation[key('lowarm002',axis)] or 0,
                    rotation[key('lowarm003',axis)] or 0))<0.00001,
                    'rear brace still depends on previous gait')
            end
            checks=checks+1
        end
    end
end
local script=assert(loadfile('scripts/groundwalkerscript.lua')); setfenv(script,env); script()
env.constructSkeleton=function() return offsets end
env.setupAnimation()
for _,prior in ipairs({'RUNNING','REVERSE','UPRIGHT','SIT','IDLE','FIRE_HIGH'}) do
    rotation,goals={},{}
    firing=false
    env.PlayAnimation(prior,nil,1)
    -- Include opposite residual yaw/roll as well as the actual preceding gait.
    rotation[key('lowarm002',2)],rotation[key('lowarm003',2)]=0.3,-0.2
    for burst=1,3 do
        elapsed=0; firing=true
        env.PlayAnimation('FIRING',nil,3)
    end
end
assert(checks>1000)
print('PASS: both rear braces converge after six preceding poses and remain paired across repeated firing bursts')
