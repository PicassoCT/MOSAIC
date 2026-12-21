-- Irregular neighbourhoods, authored asphalt and navigation names.
local roads=dofile('scripts/lib_city_roads.lua')
math.random=function() error('Street generation must never consume engine RNG') end
local plots={{x=480,z=480},{x=900,z=600},{x=1300,z=820},{x=620,z=1080},{x=1100,z=1300},{x=1580,z=1450}}
local function blocked(x,z) return z<192 or x>2100 end
local a=roads.infer(plots,4096,4096,blocked,'arabic','fixture',112)
local reversed={};for i=#plots,1,-1 do reversed[#reversed+1]=plots[i] end
local b=roads.infer(reversed,4096,4096,blocked,'arabic','fixture',112)
assert(roads.encode(a)==roads.encode(b),'Plot order changed street geometry or names')
assert(#a.roads>0,'Irregular city generated no streets')
local curved=false
for _,r in ipairs(a.roads) do
    assert(not r.name:find('lane/') and not r.name:find('%d'),'Internal IDs leaked into street labels')
    for _,p in ipairs(r.points) do
        assert(p[1]<2300 and p[2]<2200,'Street crossed empty outer city')
        assert(not blocked(p[1],p[2]),'Street crossed forbidden terrain')
        for _,house in ipairs(plots) do
            assert(math.abs(p[1]-house.x)>96 or math.abs(p[2]-house.z)>96,'Street ran through house footprint')
        end
    end
    for i=3,#r.points do
        local p,q,t=r.points[i-2],r.points[i-1],r.points[i]
        if (q[1]-p[1])*(t[2]-q[2])~=(q[2]-p[2])*(t[1]-q[1]) then curved=true end
    end
end
assert(curved,'City roads remained a rectangular grid')
-- Each avenue should stay straight through its intersections, even when
-- integer plot coordinates perturb the underlying neighbourhood orientation.
local mesh=dofile('luaui/widgets_mosaic/include/city_road_mesh.lua')
for _,angle in ipairs({0,15,27,42,45}) do
    local c,s=math.cos(math.rad(angle)),math.sin(math.rad(angle))
    for _,jitter in ipairs({0,3,7,12}) do
        local lots={}
        for i=-3,3 do for j=-2,2 do
            lots[#lots+1]={
                x=math.floor(2048.5+281*(i*c-j*s)+jitter*math.sin(13*i+j*44)),
                z=math.floor(2048.5+281*(i*s+j*c)+jitter*math.cos(3*i+j*7)),
            }
        end end
        local net=roads.infer(lots,4096,4096,nil,'international','avenues')
        assert(#net.roads==10,'A through street broke into separate roads')
        local wire=roads.encode(net)
        assert(roads.encode(roads.decode(wire))==wire)
        local display=mesh.build(net)
        assert(#display.junctions==24 and #display.strips==58,'Disconnected or missing crossings')
        for _,road in ipairs(net.roads) do
            local p=road.points
            local dx,dz=p[#p][1]-p[1][1],p[#p][2]-p[1][2]
            local length=math.sqrt(dx*dx+dz*dz)
            assert(length>1200,'Short spur replaced an avenue')
            for _,v in ipairs(p) do
                local offset=math.abs((v[1]-p[1][1])*dz-(v[2]-p[1][2])*dx)/length
                assert(offset<1.5,'Fitted avenue still zigzags between intersections')
            end
        end
    end
end
-- A forbidden strip passing between junctions must actually break the road.
local bank={}
for x=1,5 do for z=1,2 do bank[#bank+1]={x=281*x,z=281*z} end end
local function river(x,z) return x>810 and x<880 end
local divided=roads.infer(bank,2048,1024,river,'western','river')
local west,east=false,false
for _,road in ipairs(divided.roads) do
    local side=road.points[1][1]<810
    for _,p in ipairs(road.points) do
        assert(not river(p[1],p[2]) and (p[1]<810)==side,'Fitted route bridged forbidden terrain')
    end
    west,east=west or side,east or not side
end
assert(west and east,'Clipping erased a whole bank')
assert(#roads.infer({{x=300,z=300}},1024,1024,nil,'western','isolated').roads==0)
-- A straight main street keeps its name across a perpendicular junction.
local mask={};local n=40
for z=1,n do for x=1,n do if (z>=19 and z<=21) or (x>=19 and x<=21) then mask[(z-1)*n+x]=true end end end
local cross=roads.trace(mask,n,n,32,'arabic','cross')
local horizontal={}
for _,r in ipairs(cross.roads) do
    local p,q=r.points[1],r.points[#r.points]
    if math.abs(q[1]-p[1])>math.abs(q[2]-p[2]) then horizontal[#horizontal+1]=r end
end
assert(#horizontal==2 and horizontal[1].name==horizontal[2].name,'Junction renamed a continuous street')
assert(horizontal[1].street_id==horizontal[2].street_id,'Continuous street has split address identity')
local authored=roads.normalize(dofile('scripts/city_roads/dhubai.lua'))
assert(#authored.roads>100 and #authored.roads<500)
for _,r in ipairs(authored.roads) do for _,p in ipairs(r.points) do assert(p[1]>=0 and p[1]<=8192 and p[2]>=0 and p[2]<=8192) end end
assert(roads.sector(0,0,8192,8192)=='A1')
assert(roads.sector(1024,2048,8192,8192)=='B3')
assert(roads.sector(8192,8192,8192,8192)=='H8')
assert(roads.sector(26*1024,0,30000,8192)=='AA1')
print('PASS: organic plot clearance, sparse outskirts, terrain exclusion, junction naming and Dhubai authored roads')

-- Regional routes leave through existing street ends and are generated once.
local connect=dofile('scripts/lib_regional_roads.lua')
local function towns(centres)
    local lots={}
    for _,c in ipairs(centres) do
        for x=-2,2 do for z=-2,2 do lots[#lots+1]={x=c[1]+x*281,z=c[2]+z*281} end end
    end
    return lots
end
local function regional(lots,terrain)
    local net=roads.infer(lots,10240,8192,terrain,'international','test',96,connect)
    local routes,vertices={},{}
    for _,line in ipairs(net.roads) do
        if line.id:find('^region/') then
            routes[#routes+1]=line
        else
            for _,p in ipairs(line.points) do vertices[roads.key(p[1],p[2])]=true end
        end
    end
    for _,line in ipairs(routes) do
        local p=line.points
        for _,v in ipairs({p[1],p[#p]}) do
            assert(vertices[roads.key(v[1],v[2])],'Connector has a floating end')
        end
        for i=2,#p do
            local a,b,c=p[i-1],p[i],p[i-2]
            if c then
                local x,z,u,v=b[1]-a[1],b[2]-a[2],a[1]-c[1],a[2]-c[2]
                assert((x*u+z*v)/math.sqrt((x*x+z*z)*(u*u+v*v))>0.97,'Abrupt bend')
            end
            if terrain then
                for j=0,64 do
                    assert(not terrain(a[1]+(b[1]-a[1])*j/64,a[2]+(b[2]-a[2])*j/64),'Unsafe link')
                end
            end
        end
    end
    return routes,roads.encode(net)
end
local pair=towns({{1190,3072},{9050,3072}})
local function hill(x,z)
    local h=math.max(0,1-((x-5120)/1680)^2-((z-2800)/1700)^2)
    return false,h*.10,100+h*450
end
local routes,encoded=regional(pair,hill)
assert(#routes==1 and routes[1].width==36 and routes[1].name:find('Highway'))
local detour=false
for _,p in ipairs(routes[1].points) do
    if math.abs(p[2]-3072)>1100 then detour=true end
end
assert(detour,'Short climb won over the gentler route')
local reverse={}
for i=#pair,1,-1 do reverse[#reverse+1]=pair[i] end
assert(select(2,regional(reverse,hill))==encoded,'Settlement order changed roads')
assert(#regional(pair,function(x,z) return (x>3600 and x<3900 and z<4000)
    or (x>6350 and x<6650 and z>2280) end)==1,'No route around two inlets')
assert(#regional(pair,function(x,z) return x>3100 and x<3900 end)==0,'Highway crossed a channel')
assert(#regional(towns({{1500,1400},{7800,1400},{4600,6750}}))==3,'No alternative for a long detour')
local rural=regional({{x=900,z=2000},{x=1181,z=2000},{x=6700,z=2000},{x=6981,z=2000}})
assert(#rural==1 and rural[1].width==18,'Rural connection missing')
print('PASS: regional curves, connected avenues, grade preference, water, alternatives and deterministic links')
