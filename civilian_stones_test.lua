local Stones=dofile('luarules/gadgets/include/civilian_stones.lua')
local function check(name,fn) fn();print('PASS: '..name) end
local function fixture()
    local f={frame=0,next=10,nextFeature=1000,projectiles={},features={},created=0,destroyed=0}
    local S={GetGroundHeight=function() return f.water and -10 or 0 end,
        GetUnitPieceMap=function() return f.noPiece and {} or {stone1=4,stone2=5} end,
        GetUnitPiecePosDir=function(_,piece) f.piece=piece;return 100,30,100 end,
        GetUnitPosition=function() return f.far and 1000 or 260,0,100 end,
        GetUnitRadius=function() return 10 end,GetUnitTeam=function() return 0 end,
        GetGaiaTeamID=function() return 0 end,GetGameFrame=function() return f.frame end,
        SpawnProjectile=function(def,params) f.next=f.next+1;f.projectiles[f.next]={def=def,params=params};return f.next end,
        DeleteProjectile=function(id) f.projectiles[id]=nil;f.deleted=id end,
        GetProjectilePosition=function(id) local p=f.projectiles[id];if p then return p.params.pos[1],p.params.pos[2],p.params.pos[3] end end,
        GetProjectileVelocity=function(id) local p=f.projectiles[id];if p then return unpack(p.params.speed) end end,
        CreateFeature=function(name,x,y,z) f.nextFeature=f.nextFeature+1;f.created=f.created+1;f.features[f.nextFeature]={name=name,x=x,y=y,z=z};return f.nextFeature end,
        SetFeatureBlocking=function(id,value) assert(value==false) end,
        SetFeatureRulesParam=function(id,key,value) f.features[id][key]=value end,
        ValidFeatureID=function(id) return f.features[id]~=nil end,
        DestroyFeature=function(id) f.features[id]=nil;f.destroyed=f.destroyed+1 end,
        GetAllFeatures=function() local ids={};for id in pairs(f.features) do ids[#ids+1]=id end;return ids end,
        GetFeatureRulesParam=function(id,key) return f.features[id][key] end,
        GetProjectilesInRectangle=function() local ids={};for id in pairs(f.projectiles) do ids[#ids+1]=id end;return ids end,
        GetProjectileDefID=function(id) return f.projectiles[id].def end,
        PlaySoundFile=function() error('stone audio bypassed the unsynced notification path') end}
    local game={gravity=120,gameSpeed=30,mapSizeX=1000,mapSizeZ=1000}
    f.events={}
    f.S=S;f.game=game;f.api=Stones.New(S,game,{31,32},function(kind,x,y,z,id,bounce)
        f.sound=(f.sound or 0)+1;f.events[#f.events+1]={kind=kind,x=x,y=y,z=z,id=id,bounce=bounce}
    end)
    function f:throw(variant) assert(self.api:Throw(1,900,variant or 1,{range=220,minRange=40}));return self.next end
    function f:explode(id,y)
        assert(self.api:Explosion(id,250,y or 0,100));self.api:Destroyed(id);self.projectiles[id]=nil
    end
    function f:tick(n) self.frame=n;self.api:Frame(n) end
    return f
end
unpack=unpack or table.unpack
check('release uses the matching hand piece, gravity, short range and a bounded ballistic flight',function()
    local f=fixture();local id=f:throw(2);local p=f.projectiles[id]
    assert(f.piece==5 and p.def==32 and p.params.owner==1 and p.params.pos[2]==30)
    assert(p.params.gravity<0 and p.params.ttl==180 and p.params.speed[2]>0)
    f.far=true;assert(not f.api:Throw(1,900,1,{range=220,minRange=40}))
    f.far=false;f.noPiece=true;assert(not f.api:Throw(1,900,1,{range=220,minRange=40}))
end)
check('terminal ground contact produces one matching nonblocking feature after damage callins',function()
    local f=fixture();local id=f:throw(2);f:explode(id);assert(f.created==0)
    f:tick(1);assert(f.created==1 and f.features[f.nextFeature].name=='civilianstone2')
    f:tick(2);assert(f.created==1)
end)
check('unit/feature impacts, airborne expiration and water never leave ground debris',function()
    for _,kind in ipairs({'unit','feature','air','expired','water'}) do
        local f=fixture();local id=f:throw()
        if kind=='expired' then f.frame=180 end
        if kind=='water' then f.water=true end
        f:explode(id,kind=='air' and 40 or 0)
        if kind=='unit' or kind=='feature' then f.api:Hit(id) end
        f:tick(f.frame+1);assert(f.created==0,kind)
    end
end)
check('stationary stones delete without another impact; native bounce produces a clatter',function()
    local f=fixture();local id=f:throw();local p=f.projectiles[id].params
    p.pos={100,1,100};p.speed={0,-1,0};f:tick(1)
    p.speed={.5,.4,0};f:tick(2);assert(f.sound==1)
    p.speed={0,.01,0};f:tick(3);assert(f.deleted==id and f.created==1)
    f.api:Destroyed(id);f:tick(4);assert(f.created==1)
end)
check('impact audio waits for damage classification and survives projectile destruction',function()
    for _,kind in ipairs({'vehicle','person','building_ground'}) do
        local f=fixture();local id=f:throw();f:explode(id,35)
        assert(#f.events==0)
        f.api:Hit(id,kind);f:tick(1)
        assert(#f.events==1 and f.events[1].kind==kind and f.events[1].id==id)
        assert(f.events[1].y==35 and not f.events[1].bounce and f.created==0)
        f:tick(2);assert(#f.events==1)
    end
    local f=fixture();local id=f:throw();f.api:Hit(id,'person');f:explode(id,35);f:tick(1)
    assert(#f.events==1 and f.events[1].kind=='person')
end)
check('ground contacts notify once; expiration, water and airborne cleanup are silent',function()
    local f=fixture();local id=f:throw();f:explode(id);f:tick(1)
    assert(#f.events==1 and f.events[1].kind=='building_ground')
    for _,kind in ipairs({'expired','water','air'}) do
        f=fixture();id=f:throw()
        if kind=='expired' then f.frame=180 end
        if kind=='water' then f.water=true end
        f:explode(id,kind=='air' and 40 or 0);f:tick(f.frame+1)
        assert(#f.events==0,kind)
    end
    f=fixture();id=f:throw();local p=f.projectiles[id].params
    p.pos={100,1,100};p.speed={0,-1,0};f:tick(1)
    f.api:Explosion(id,100,0,100);p.speed={.5,.4,0};f:tick(2)
    assert(#f.events==1 and not f.events[1].bounce,'terminal contact also emitted a bounce')
end)
check('oldest debris cap, lifetime and reload preserve bounds without duplicating rocks',function()
    local f=fixture()
    for i=1,110 do local id=f:throw();f:explode(id);f:tick(i) end
    assert(#f.api.debris==96 and f.destroyed==14)
    local active=f:throw();f.projectiles[999]={def=999,params={}}
    local recovered=Stones.New(f.S,f.game,{31,32});recovered:Recover()
    assert(not f.projectiles[active] and f.projectiles[999] and #recovered.debris==96)
    recovered:Frame(10000);assert(#recovered.debris==0 and f.destroyed==110)
end)
check('weapon definitions use direct damage only and declining native bounce coefficients',function()
    lowerkeys=function(t) return t end
    local defs=dofile('weapons/civilianstone.lua')
    for _,def in pairs(defs) do
        assert(def.impactOnly and def.areaOfEffect==0 and def.damage.default==4 and def.fireStarter==0)
        assert(def.numBounce==3 and def.bounceRebound>0 and def.bounceRebound<1 and def.bounceSlip>0 and def.bounceSlip<1)
    end
end)
