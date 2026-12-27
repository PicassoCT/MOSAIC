-- Feed the real unit script the same pavement geometry in each build facing.
local function close(a,b)
    assert(math.abs(a-b)<.00001,tostring(a)..' vs '..tostring(b))
end
for facing=0,3 do
    local angle=facing*math.pi/2
    local s,c=math.sin(angle),math.cos(angle)
    local turns,pos,stationary={},{},{}
    local function walker(id,x,z)
        pos[id]={500+c*x+s*z,12,400-s*x+c*z}
    end
    local env=setmetatable({
        unitID=42,script={},x_axis=1,y_axis=3,z_axis=2,piece=function(name)return name end,
        Turn=function(id,axis,target,speed) turns[id]={axis,target,speed} end,
        Spring={
            SetUnitBlocking=function(id,b) assert(id==42 and b==false) end,
            GetUnitPosition=function(id)
                if id==42 then return 500,12,400 end
                return unpack(pos[id])
            end,
            GetUnitVectors=function()return {s,0,c},{0,1,0},{-c,0,s} end,
            GetUnitAllyTeam=function()return 9 end,
            IsPosInLos=function(x,y,z,ally) assert(ally==9);return y==17 end,
            GetUnitVelocity=function(id)return stationary[id] and 0 or .5,0,0 end
        }
    },{__index=_G})
    setfenv(assert(loadfile('scripts/mass_surveillance.lua')),env)()
    env.script.Create()
    walker(1,24,71);walker(2,71,-24);walker(3,-24,-71);walker(4,-71,24)
    walker(5,-16,48);stationary[5]=true
    walker(6,-18,36);pos[6][2]=30
    env.surveillanceSweep(6,{1,2,3,4,5,6},6)
    for i=1,4 do
        local pan,eye=turns['Pan'..i],turns['Eye'..i]
        assert(pan[1]==2 and eye[1]==({1,3,1,3})[i])
        close(pan[2],math.atan2(24,60))
        close(eye[2],({1,-1,-1,1})[i]*math.atan2(38,math.sqrt(60^2+24^2)))
    end
    walker(1,-24,71)
    env.surveillanceSweep(12,{1,2,3,4},1)
    close(turns.Pan1[2],-math.atan2(24,60))
    walker(1,40,261)
    env.surveillanceSweep(30,{1,6},2)
    close(turns.Pan1[2],-math.atan2(24,60))
    env.surveillanceSweep(36,{},0)
    close(math.abs(turns.Pan1[2]),.68)
    env.surveillanceSweep()
    for i=1,4 do
        close(turns['Pan'..i][2],0)
        close(math.abs(turns['Eye'..i][2]),math.rad(63))
    end
end
print('PASS surveillance tracking in all facings, moving pedestrians, sight, idle and shutdown')
