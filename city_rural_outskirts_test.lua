local cfg=dofile('luarules/configs/city_rural_outskirts.lua')
local planner=dofile('luarules/gadgets/include/city_rural_outskirts.lua')
local function fixture(width,height,existing,options)
    options=options or {}
    local live,calls,removed={},0,0
    local attempts,pathChecks=0,0
    local api={
        Valid=function(x,z) return not options.terrain or options.terrain(x,z) end,
        Reachable=function(x,z)
            pathChecks=pathChecks+1
            return not options.route or options.route(x,z)
        end,
        Create=function(x,z,pair,facing)
            attempts=attempts+1
            if options.failSecond and attempts==2 then return end
            calls=calls+1;live[calls]={x=x,z=z,pair=pair,facing=facing};return calls
        end,
        Remove=function(id) assert(live[id]);live[id]=nil;removed=removed+1 end,
    }
    local n,status=planner.Place(width,height,cfg,existing,api)
    local points={}
    for _,p in pairs(live) do points[#points+1]=p end
    table.sort(points,function(a,b) if a.pair~=b.pair then return a.pair<b.pair end;return a.facing<b.facing end)
    assert(#points==n and n%2==0)
    assert(pathChecks<=cfg.maxPathChecks*2)
    for i,p in ipairs(points) do
        assert(p.x>=cfg.edgeMargin and p.x<=width-cfg.edgeMargin)
        assert(p.z>=cfg.edgeMargin and p.z<=height-cfg.edgeMargin)
        for _,q in ipairs(existing) do assert((p.x-q.x)^2+(p.z-q.z)^2>=cfg.separation^2) end
        for j,q in ipairs(points) do
            if i~=j then assert((p.x-q.x)^2+(p.z-q.z)^2>=cfg.separation^2) end
        end
        if i%2==1 then
            local q=points[i+1]
            assert(p.x+q.x==width and p.z+q.z==height,'pair lost exact central symmetry')
            assert(p.pair==q.pair and p.facing==0 and q.facing==2)
        end
    end
    return n,status,points,removed
end
local existing={}
for x=3000,5000,281 do for z=3000,5000,281 do existing[#existing+1]={x=x,z=z} end end
local random=math.random
math.random=function() error('countryside planner consumed city RNG') end
local n,status,first=fixture(8192,8192,existing)
assert(n==4 and status=='complete')
local _,_,second=fixture(8192,8192,existing)
for i,p in ipairs(first) do assert(p.x==second[i].x and p.z==second[i].z) end
-- Rectangular maps, rejected cliff/water footprints and unreachable positions.
n,status=fixture(10240,8192,existing,{terrain=function(x,z) return x>1500 and x<8740 end,
    route=function(x,z) return z>1000 and z<7192 end})
assert(n==4 and status=='complete')
n,status=fixture(8192,8192,existing,{terrain=function() return false end})
assert(n==0 and status=='insufficient-valid-pairs')
n,status=fixture(768,768,{})
assert(n==0 and status=='insufficient-valid-pairs')
local removed
n,status,_,removed=fixture(8192,8192,existing,{failSecond=true})
assert(n==4 and status=='complete' and removed==1,'failed mirror left an orphan or prevented retry')
math.random=random
print('PASS: four supplemental rural plots, exact mirrored pairs, spacing, terrain, routes, bounded work, RNG isolation and creation rollback')
