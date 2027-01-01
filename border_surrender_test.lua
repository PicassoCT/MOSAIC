local service=dofile("luarules/gadgets/include/border_surrender.lua")
local guards=dofile("luarules/gadgets/include/refugee_exit_guards.lua")
local rolls=0
for i=0,1999 do
    if service.Selected(("1"):rep(8)..string.format("%08x",i)..("0"):rep(16)) then rolls=rolls+1 end
end
assert(rolls==100 and not service.Selected("invalid"))
local cmd={MOVE=10,STOP=0,FIRE_STATE=45,MOVE_STATE=50}
local units,phase,terrain,protected,hide={},{}
local S={
    GetGaiaTeamID=function() return 0 end,GetTeamAllyTeamID=function() return 0 end,
    ValidUnitID=function(id) return units[id]~=nil end,
    GetUnitDefID=function(id) return 2 end,
    GetUnitIsDead=function(id) return units[id].dead end,
    GetUnitTeam=function() return 0 end,GetUnitTransporter=function() end,
    GetUnitIsStunned=function() return false end,GetUnitIsCloaked=function()return false end,
    GetUnitIsTransporting=function()return {}end,GetUnitVelocity=function()return 0,0,0 end,
    GetUnitPosition=function(id)return units[id].x,10,units[id].z end,
    GetUnitLosState=function(id)return {los=id~=hide}end,
    GetGroundInfo=function()return 0,terrain end,GetGroundHeight=function()return 10 end,
    TestMoveOrder=function()return true end,SetUnitAlwaysVisible=function()end,
    CreateUnit=function(_,x,y,z)units[100]={x=x,z=z};return 100 end,
    DestroyUnit=function(id) assert(id==100,'scripted civilian death');units[id].dead=true end,
    SetUnitTarget=function(id,t)units[id].target=t end,
    GetUnitWeaponState=function()return 64 end,SetUnitWeaponState=function()end,
    GiveOrderToUnit=function(id,c,p)
        if c==cmd.MOVE then units[id].move=p elseif c==cmd.STOP then units[id].move=nil end
    end,
    UnitScript={GetScriptEnv=function(id)
        return {borderSurrender=function(mode)
            if mode~="check" then units[id].hands=mode=="surrender" end
            return true
        end}
    end, CallAsUnit=function(_,fn,...) return fn(...)end},
}
local function setup(surface,map,selected)
    units,phase,terrain,hide,protected={},{},surface,nil,nil
    local game={gameSpeed=30,mapSizeX=4000,mapSizeZ=4000,mapName=map}
    local api=guards.New(S,game,{[1]={maxWeaponRange=650}},{ground_tank_day={id=1}},cmd,
        function()return 25,1000 end,function(id)return id==protected end)
    if selected then api.EnableSurrender(service,function(mode)phase[#phase+1]=mode end) end
    for i,id in ipairs({4,8,12,13}) do
        units[id]={x=175,z=1400+i*30};api.RegisterWalker(id)
    end
    api.Step(false,1,0);api.Step(false,1,120);api.Step(false,1,240)
    return api
end
local function start()
    local api=setup("Ground","MOSAIC_LastDayOfDubai_V3",true)
    assert(phase[1]=="sweep" and not units[100].target and not units[13].hands)
    for _,id in ipairs({4,8,12}) do
        local u=units[id]
        assert(u.hands and api.ControlsMovement(id) and not api.CanEngage(id,100))
        u.x,u.z=u.move[1],u.move[3]
    end
    assert(units[8].z-units[4].z==48 and units[12].z-units[8].z==48)
    api.Step(false,1,255);assert(phase[2]=="hold")
    api.Step(false,1,480);assert(not units[100].target)
    return api
end
for _,test in ipairs({{"Ground","Generic",true},{"Street","MOSAIC_LastDayOfDubai_V3",true},{"Sand","Other",false}}) do
    setup(test[1],test[2],test[3]);assert(not phase[1] and units[100].target)
end
local api=start()
api.Step(false,1,495)
assert(units[100].target==4 and api.CanEngage(4,100) and not api.CanEngage(8,100) and not api.CanEngage(4,102))
for i,id in ipairs({4,8,12}) do
    assert(units[100].target==id)
    api.GuardHit(id,100);units[id].dead=true;api.UnitDestroyed(id)
    api.Step(false,1,495+i*15)
end
assert(phase[3]=="linger" and api.TurningBack(13))
for _,id in ipairs({16,20,24}) do units[id]={x=170,z=1400+id};api.RegisterWalker(id) end
api.Step(false,1,600);api.Step(false,1,840)
assert(#phase==3,"second scene in same match")
for _,stop in ipairs({"peace","safe","lost","guard"}) do
    api=start()
    if stop=="safe" then protected=8 elseif stop=="lost" then hide=8
    elseif stop=="guard" then units[100].dead=true;api.UnitDestroyed(100) end
    api.Step(stop=="peace",1,495)
    assert(phase[3]=="off" and not units[100].target)
    for _,id in ipairs({4,8,12}) do assert(not units[id].hands and not api.ControlsMovement(id)) end
end
api=setup("Desert","Other",true)
api.Step(false,1,900)
assert(phase[2]=="off" and not units[100].target,"an unreachable lineup must time out")
print("PASS: match roll, terrain, surrender, pause, weapon permissions, witness flight, cancellations and one scene per match")
