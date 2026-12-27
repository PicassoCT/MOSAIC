-- Simulate both outcomes on the actual Y-up, scaled wreck hierarchy.
local noop=function() end
local function run(left,second,burn,water)
    local scale=3.809073
    local h,dx,peak,fire,turns=0,0,0,nil,{}
    local env=setmetatable({script={},include=noop,unitID=84,
        GG={GameConfig={military={wreckage={lifetimeMs=10000}}},WreckageTurretTankRotation={[84]=17}},
        Game={gameSpeed=30},lifeTime=noop,dustCloudPostExplosion=noop,
        piece=function(name)return ({Body1=1,Turret1=2,Cannon1=3})[name] end,
        getUnitGroundHeigth=function() return water and -10 or 10 end,
        Sleep=noop,EmitSfx=noop,StartThread=function(fn,...)fn(...)end,
        Explode=function()error("wreck exploded a piece")end,
        Move=function(id,axis,value,speed)
            assert(id==2 and speed>=0)
            if axis==1 then dx=value*scale
            elseif axis==2 then h=value*scale;peak=math.max(peak,h)
            else error("wrong vertical axis") end
        end,
        Turn=function(id,axis,target)turns[id*10+axis]=target end,
        math=setmetatable({random=function(a,b)return b==500 and burn or a end},{__index=math}),
        Spring={
            GetUnitTeam=noop,GetGaiaTeamID=noop,SetUnitNeutral=noop,SetUnitAlwaysVisible=noop,
            GetGameFrame=function()return 50 end,
            GetUnitPosition=function()return 100,10,200 end,
            GetUnitVectors=function()return {1,0,0},{0,1,0},{0,0,1}end,
            GetGroundHeight=function(x,z)
                local targetZ=200+(left and 1 or -1)*24*scale
                assert(math.abs(x-84)<.01 and math.abs(z-targetZ)<.01)
                return 22
            end,
            GetUnitPieceMatrix=function(id,p)
                if p==1 then return scale end
                return 1,0,0,0,0,1,0,0,0,0,1,0,0,34,-16,1
            end,
            SetUnitRulesParam=function(id,k,v)if k=='mosaic_fire_piece' then fire=v end end
        }},{__index=_G})
    local rolls={left,second}
    env.maRa=function()return table.remove(rolls,1)end
    setfenv(assert(loadfile('scripts/tankwreckagescript.lua')),env)()
    env.script.Create()
    assert(not env.GG.WreckageTurretTankRotation[84])
    if left==second and burn>1 and not water then
        assert(peak>80 and fire==1 and math.abs(dx)>80)
        assert(math.abs(34+h-12-6.6*scale)<.01)
        assert(turns[23] and turns[31]==0)
    else
        assert(dx==0 and peak==0 and not turns[23])
        assert(water and not fire or fire==2)
    end
end
run(true,true,80);run(false,false,80);run(false,true,80);run(true,true,0);run(true,true,80,true)
print("PASS tank cook-off: complete turret only, both sides, raised terrain, fire anchor, intact and submerged wrecks")
