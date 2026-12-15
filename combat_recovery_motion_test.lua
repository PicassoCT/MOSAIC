x_axis,y_axis,z_axis=1,2,3
function include(name)
    if name=='lib_animation_arm_retarget.lua' then
        return {new=function()return function(_,upper,lower)
            local function angles(v)return {v[1]*90,v[2]*90,v[3]*90}end
            return angles(upper),angles(lower)
        end end}
    end
    return dofile('scripts/'..name)
end
local bank={}
include('animations_melee_exchanges.lua').register(bank,1,{contactReactions=true})
local function value(frame,piece,axis)
    for _,c in ipairs(frame.commands) do if c.p==piece and c.a==axis then return c.t end end
    error('missing channel')
end
local hook,heavy=bank.MELEE_HOOK_ATTACK,bank.MELEE_HEAVY_HOOK_ATTACK
assert(hook[#hook].time==24 and heavy[#heavy].time==36,'hook recovery retained excessive downtime')
assert(math.abs(value(hook[1],'Torso',3))>0,'hook begins with another neutral hold')
for _,name in ipairs({'MELEE_HOOK_DEFEND','MELEE_HEAVY_HOOK_DEFEND'}) do
    for side=1,2 do
        local first=bank[name][1]
        local forward=-value(first,'UpArm'..side,2)-value(first,'LowArm'..side,2)
        assert(forward<math.rad(35),'guard still pushes both open palms toward the opponent')
    end
end
local now,turns,record=0,{},{}
local map={Torso=1,Head=2,UpArm1=3,UpArm2=4}
Spring={GetGameFrame=function()return math.floor(now)end,
    UnitScript={GetPieceRotation=function(piece)return unpack(turns[piece] or {0,0,0})end}}
unpack=unpack or table.unpack
function Turn(piece,axis,target,speed)
    assert(target==target and speed==speed and speed>0)
    turns[piece]=turns[piece] or {0,0,0};turns[piece][axis]=target
    record[#record+1]={piece=piece,axis=axis,target=target,frame=math.floor(now)}
end
function Move()error('breathing moved the whole body')end
function Sleep(ms)assert(ms>0);now=now+ms*.03 end
local breathModule=include('lib_combat_preview_breath.lua')
local function simulate(slot)
    now,turns,record=0,{},{}
    local breath=breathModule.new(map)
    breath.reset(slot)
    local commands={}
    for piece=1,4 do for _,axis in ipairs({1,3}) do
        commands[#commands+1]={c='turn',p=piece,a=axis,t=0,s=1}
    end end
    breath.segment(commands,0,0,36,1,18,36)
    assert(now>=36 and now<38,'breathing extended the exchange clock')
    local peak=0
    for _,c in ipairs(record) do
        peak=math.max(peak,math.abs(c.target))
        assert(math.abs(c.target)<math.rad(5),'breathing overwhelms the fight pose')
    end
    assert(peak>math.rad(.3),'recovery breathing is absent')
    return record
end
local a,b=simulate(1),simulate(2)
local different=false
for i,entry in ipairs(a) do if math.abs(entry.target-b[i].target)>math.rad(.2) then different=true end end
assert(different,'both fighters breathe in unison')
assert(not breathModule.styles[33] and not breathModule.styles[34],'breathing overrides execution or hurt choreography')
print('PASS: compact guards, immediate wind-up, shorter hooks and finite staggered skeletal breathing')
