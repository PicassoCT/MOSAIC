local now,full,lightTeam,lit,altitude,heliX,alive=0,false,0,true,180,180,true
local calls,vertices,lookup=0,0,0
local S={
    GetGameFrame=function()return now end,GetGaiaTeamID=function()return 0 end,
    GetGroundHeight=function()return 5 end,
    GetTeamUnitsByDefs=function(team,def)
        assert(team==0 and def==8)
        lookup=lookup+1
        return lightTeam==0 and {10} or {}
    end,
    GetUnitTeam=function()return lightTeam end,GetUnitDefID=function()return 8 end,
    GetUnitIsStunned=function()return false end,GetUnitTransporter=function()end,
    GetUnitPosition=function(id)
        if id==10 then return heliX,altitude,125 end
        return 175,5,160
    end,
    GetUnitPieceMap=function()return {turrret=4}end,
    GetUnitPiecePosDir=function(id,piece)assert(id==10 and piece==4);return heliX,altitude+3,125 end,
    GetSpectatingState=function()return full,full end,GetMyAllyTeamID=function()return 2 end,
    GetUnitLosState=function()return {los=lit} end,
    ValidUnitID=function()return true end,GetUnitIsDead=function(id)return id==10 and not alive end,
    IsSphereInView=function()return true end,IsPosInLos=function()return lit end
}
local function noop()end
local gl={Color=noop,DepthTest=noop,Blending=noop,
    BeginEnd=function(_,fn,...)
        calls=calls+1;vertices=0
        fn(...)
        assert(vertices==22)
    end,
    Vertex=function(x,y,z)
        if calls%2==1 and vertices==0 then assert(x==heliX and y==altitude+3 and z==125) end
        vertices=vertices+1
    end,
}
local api=dofile("luarules/gadgets/include/border_searchlight.lua")(S,{gameSpeed=30},{air_copter_blackhawk={id=8}},gl,{})
local function frame(t,n)
    now=t;calls=0;api.Draw();assert(calls==n,'frame '..t..' drew '..calls)
end
frame(0,0);assert(lookup==0)
api.Contact(nil,1,7);frame(1,2)
lit=false;frame(2,0)
full=true;api.Contact(nil,1,7);frame(3,2)
altitude=20;frame(4,0)
altitude=180;heliX=1000;api.Contact(nil,1,7);frame(5,0)
heliX=180;lightTeam=1;api.Contact(nil,1,7);frame(6,0)
lightTeam=0;api.Scene(nil,'sweep',1,175,160,1,7);frame(7,2)
api.Scene(nil,'hold',1,175,160,1,7);frame(45,2)
api.Scene(nil,'linger',1);frame(95,2);frame(165,0)
api.Scene(nil,'hold',1,175,160,1,7);api.Scene(nil,'off',1);frame(166,0)
api.Contact(nil,1,7);alive=false;frame(167,0)
print("PASS: airborne Gaia Blackhawk, belly origin, LOS, range, beam geometry, lingering pool and cleanup")
