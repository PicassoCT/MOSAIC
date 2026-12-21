-- Shared by MOSAIC and CityLights. Pure Lua 5.1; no engine RNG or unit IDs.
local M = {SCHEMA = 1}
local floor, sqrt = math.floor, math.sqrt
function M.hash(s)
    local h = 0
    for i = 1, #s do h = (h * 131 + s:byte(i)) % 2147483647 end
    return h
end
local function integer(v)
    assert(type(v) == 'number' and v == v and math.abs(v) < 100000000, 'Invalid road coordinate')
    return floor(v + 0.5)
end
function M.clean(s)
    s=tostring(s or ''):gsub('[%z\1-\31\127]', '')
    local n=math.min(160,#s)
    while n>0 and s:byte(n+1) and s:byte(n+1)>=128 and s:byte(n+1)<192 do n=n-1 end
    return s:sub(1,n)
end
function M.key(x, z) return integer(x) .. ':' .. integer(z) end
-- Map-fixed spoken sectors: letters west-to-east, numbers north-to-south.
-- Camera rotation and zoom never change the reference.
M.SECTOR_SIZE=1024
function M.sector(x,z,sizeX,sizeZ)
    local column=floor(math.max(0,math.min(sizeX-1,x))/M.SECTOR_SIZE)+1
    local row=floor(math.max(0,math.min(sizeZ-1,z))/M.SECTOR_SIZE)+1
    local letters,n='',column
    repeat n=n-1;letters=string.char(65+n%26)..letters;n=floor(n/26) until n==0
    return letters..row,letters,row
end
local names = {
    western = {'Oak Street', 'River Street', 'Market Street', 'Garden Street', 'Station Road', 'Park Avenue'},
    arabic = {'Al Noor Street', 'Al Salam Street', 'Al Quds Street', 'Al Amal Street', 'Al Zahra Street'},
    asian = {'Sakura Street', 'Jade Street', 'Lotus Street', 'Bamboo Street', 'Sunrise Street'},
    international = {'Market Street', 'River Street', 'Garden Street', 'Station Road', 'Park Avenue'},
}
function M.name(id, culture, seed)
    local pool = names[culture] or names.international
    local roots = {'Cedar', 'Palm', 'Olive', 'Harbour', 'Canal', 'Old Market', 'Jasmine', 'Cypress', 'Acacia', 'Saffron', 'Silver', 'Fountain', 'Lantern', 'Orchard', 'Willow', 'Temple', 'Crescent', 'Rose', 'Amber', 'Juniper', 'Silk', 'Copper', 'Westgate', 'Eastgate', 'Citadel', 'Oasis', 'Fig', 'Myrtle', 'Hill', 'Meadow', 'Beacon', 'Pearl'}
    local h=M.hash(tostring(seed)..':'..id)
    if h % 8 == 0 then return pool[(floor(h/8) % #pool)+1] end
    if culture=='arabic' then roots={'Al Noor','Al Salam','Al Quds','Al Amal','Al Zahra','Al Nakheel','Al Waha','Al Bahr','Al Souq','Al Yasmin','Al Ward','Al Safa','Al Rimal','Al Mina','Al Bustan','Al Qamar','Al Shams','Al Zaytun','Al Lulu','Al Nahr','Al Fajr','Al Sahl','Al Jabal','Al Rayan','Al Bahar','Al Rawda','Al Manar','Al Hamra','Al Khaleej','Al Madina','Al Hilal','Al Sadr'} end
    local endings={'Street','Road','Lane','Walk','Way','Avenue','Crescent','Terrace'}
    return roots[(floor(h/8)%#roots)+1]..' '..endings[(h%#endings)+1]
end
-- Canonical point direction makes odd/even sides and stationing independent
-- of OSM way direction. Different ways keep distinct IDs even with equal names.
function M.normalize(network)
    assert(network.schema == M.SCHEMA and type(network.roads) == 'table', 'Unsupported city roads')
    assert(#network.roads <= 4096, 'Too many city roads')
    local out = {schema=M.SCHEMA, generation=network.generation, roads={}}
    local seen, total = {}, 0
    for _, r in ipairs(network.roads) do
        local id = M.clean(r.id)
        assert(id ~= '' and not seen[id], 'Duplicate road ID'); seen[id] = true
        local points = {}
        for _, p in ipairs(r.points) do
            local q = {integer(p[1]), integer(p[2])}
            local prev = points[#points]
            if not prev or prev[1] ~= q[1] or prev[2] ~= q[2] then points[#points+1] = q end
        end
        total = total + #points; assert(total <= 65536, 'Too many road points')
        if #points >= 2 then
            local a, b = points[1], points[#points]
            if a[1] > b[1] or (a[1] == b[1] and a[2] > b[2]) then
                local reverse = {}; for i=#points,1,-1 do reverse[#reverse+1] = points[i] end; points=reverse
            end
            out.roads[#out.roads+1] = {id=id, name=M.clean(r.name), width=math.max(1, math.min(128, integer(r.width or 25))), points=points}
        end
    end
    table.sort(out.roads, function(a,b) return a.id < b.id end)
    -- Connected OSM ways with the same name are one address street. Separate
    -- streets sharing a display name remain separate. Endpoint/vertex keys and
    -- smallest source ID resolve components without depending on input order.
    local parent,vertices,bounds={},{},{}
    local function root(i) while parent[i]~=i do i=parent[i] end;return i end
    for i,r in ipairs(out.roads) do
        parent[i]=i
        do -- connected same-name pieces share one address street
            for _,p in ipairs(r.points) do
                local key=r.name..'\0'..M.key(p[1],p[2]);local other=vertices[key]
                if other then local a,b=root(i),root(other);parent[math.max(a,b)]=math.min(a,b) else vertices[key]=i end
            end
        end
    end
    for i,r in ipairs(out.roads) do
        local id=root(i);local b=bounds[id] or {math.huge,math.huge,-math.huge,-math.huge};bounds[id]=b
        for _,p in ipairs(r.points) do b[1]=math.min(b[1],p[1]);b[2]=math.min(b[2],p[2]);b[3]=math.max(b[3],p[1]);b[4]=math.max(b[4],p[2]) end
    end
    for i,r in ipairs(out.roads) do
        local id=root(i);local b=bounds[id];r.street_id=out.roads[id].id;r.street_axis=b[3]-b[1]>=b[4]-b[2] and 1 or 2
    end
    return out
end
function M.grid(sizeX, sizeZ, spacingX, spacingZ, width, culture, seed)
    local roads = {}
    -- These are the lanes excluded by the inner-city (2*cursor-1)%4 grid.
    for axis=1,2 do
        local extent, spacing = axis==1 and sizeX or sizeZ, axis==1 and spacingX or spacingZ
        for i=0,floor(extent/(2*spacing)) do
            local p = (2*i+0.5)*spacing
            if p < extent then
                local id = (axis==1 and 'X' or 'Z') .. string.format('%04d', i)
                roads[#roads+1] = {id=id, name=M.name(id,culture,seed), width=width,
                    points=axis==1 and {{p,0},{p,sizeZ}} or {{0,p},{sizeX,p}}}
            end
        end
    end
    return M.normalize({schema=1,generation='game',roads=roads})
end
local function pairArms(e,pairUp)
    local pairs={}
    for i=1,#e do for j=i+1,#e do
        local dot=e[i].dx*e[j].dx+e[i].dz*e[j].dz
        if dot<-0.65 then pairs[#pairs+1]={a=i,b=j,d=dot} end
    end end
    table.sort(pairs,function(a,b) if a.d~=b.d then return a.d<b.d end;if a.a~=b.a then return a.a<b.a end;return a.b<b.b end)
    local taken={}
    for _,pair in ipairs(pairs) do
        if not taken[pair.a] and not taken[pair.b] then
            taken[pair.a]=true;taken[pair.b]=true
            pairUp(e[pair.a],e[pair.b])
        end
    end
end

local function nameStreets(lines,culture,seed,root)
    local used,assigned={},{}
    for i,r in ipairs(lines) do
        local component=root and root(i) or i
        if not assigned[component] then
            local salt,id,name=0,lines[component].id
            repeat
                name=M.name(salt==0 and id or id..':'..salt,culture,seed)
                if r.suffix then name=name:gsub('%S+$',r.suffix) end
                salt=salt+1
            until not used[name] or salt>512
            assigned[component]=name;used[name]=true
        end
        r.name=assigned[component]
    end
    return M.normalize({schema=1,generation='game',roads=lines})
end

-- Extract a centreline graph from a finite street/clearance mask. Zhang-Suen
-- thinning preserves junctions and loops; stable raster traversal sets IDs.
-- This is run once in synced Lua, never in the renderer or engine RNG.
function M.trace(mask, nx, nz, step, culture, seed)
    local function at(x,z) return x>0 and x<=nx and z>0 and z<=nz and mask[(z-1)*nx+x] and 1 or 0 end
    for pass=1,256 do
        local changed=false
        for phase=1,2 do
            local remove={}
            for z=2,nz-1 do for x=2,nx-1 do
                local k=(z-1)*nx+x
                if mask[k] then
                    local p={at(x,z-1),at(x+1,z-1),at(x+1,z),at(x+1,z+1),at(x,z+1),at(x-1,z+1),at(x-1,z),at(x-1,z-1)}
                    local n,a=0,0
                    for i=1,8 do n=n+p[i];if p[i]==0 and p[i%8+1]==1 then a=a+1 end end
                    local b,c
                    if phase==1 then b=p[1]*p[3]*p[5];c=p[3]*p[5]*p[7]
                    else b=p[1]*p[3]*p[7];c=p[1]*p[5]*p[7] end
                    if n>=2 and n<=6 and a==1 and b==0 and c==0 then remove[#remove+1]=k end
                end
            end end
            if #remove>0 then changed=true;for _,k in ipairs(remove) do mask[k]=nil end end
        end
        if not changed then break end
    end
    local function neighbours(k)
        local x,z=(k-1)%nx+1,floor((k-1)/nx)+1;local list={}
        for dz=-1,1 do for dx=-1,1 do
            if (dx~=0 or dz~=0) and at(x+dx,z+dz)==1 then
                -- Diagonals only when there is no cardinal connection. This
                -- avoids triangular junctions and one-cell spurious branches.
                if dx==0 or dz==0 or (at(x+dx,z)==0 and at(x,z+dz)==0) then list[#list+1]=(z+dz-1)*nx+x+dx end
            end
        end end
        table.sort(list);return list
    end
    local adjacency,keys={},{}
    for k=1,nx*nz do if mask[k] then keys[#keys+1]=k;adjacency[k]=neighbours(k) end end
    local visited,lines={},{}
    local function edge(a,b) return math.min(a,b)..':'..math.max(a,b) end
    local function walk(start,next)
        local chain={start};local prev,k=start,next;visited[edge(prev,k)]=true
        while true do
            chain[#chain+1]=k
            local ns=adjacency[k];if #ns~=2 or k==start then break end
            local following=ns[1]==prev and ns[2] or ns[1]
            if visited[edge(k,following)] then break end
            visited[edge(k,following)]=true;prev,k=k,following
        end
        if #chain>=4 then
            local points={}
            for _,cell in ipairs(chain) do points[#points+1]={((cell-1)%nx+0.5)*step,(floor((cell-1)/nx)+0.5)*step} end
            -- Remove staircase noise without moving the endpoints/junctions.
            -- One local B-spline pass stays within one raster cell of source.
            local smooth={points[1]}
            for i=2,#points-1 do
                smooth[#smooth+1]={integer((points[i-1][1]+4*points[i][1]+points[i+1][1])/6),integer((points[i-1][2]+4*points[i][2]+points[i+1][2])/6)}
            end
            smooth[#smooth+1]=points[#points];lines[#lines+1]={id='lane/'..start..'/'..next,width=math.min(24,step),points=smooth}
        end
    end
    for _,k in ipairs(keys) do if #adjacency[k]~=2 then for _,n in ipairs(adjacency[k]) do if not visited[edge(k,n)] then walk(k,n) end end end end
    for _,k in ipairs(keys) do for _,n in ipairs(adjacency[k]) do if not visited[edge(k,n)] then walk(k,n) end end end
    table.sort(lines,function(a,b) return a.id<b.id end)
    -- Continue a street through a junction using the straightest compatible
    -- tangent pair. Names describe routes, not every little graph edge.
    local parent,ends={},{}
    local function root(i) while parent[i]~=i do i=parent[i] end;return i end
    for i,r in ipairs(lines) do
        parent[i]=i
        for side=1,2 do
            local p=side==1 and r.points[1] or r.points[#r.points]
            local q=side==1 and r.points[math.min(4,#r.points)] or r.points[math.max(1,#r.points-3)]
            local dx,dz=q[1]-p[1],q[2]-p[2];local length=sqrt(dx*dx+dz*dz)
            if length>0 then
                local key=M.key(p[1],p[2]);ends[key]=ends[key] or {}
                ends[key][#ends[key]+1]={i=i,dx=dx/length,dz=dz/length}
            end
        end
    end
    local junctions={};for key in pairs(ends) do junctions[#junctions+1]=key end;table.sort(junctions)
    for _,key in ipairs(junctions) do
        pairArms(ends[key],function(left,right)
            local a,b=root(left.i),root(right.i)
            parent[math.max(a,b)]=math.min(a,b)
        end)
    end
    return nameStreets(lines,culture,seed,root)
end

local abs, min, max, ceil = math.abs, math.min, math.max, math.ceil
local ipairs, sort = ipairs, table.sort

-- Clip the perpendicular bisector of two lots to the part closer to them
-- than to any third lot. These are local edges of a bounded Voronoi diagram.
local function bisector(p,q,reach)
    local dx,dz=q.x-p.x,q.z-p.z
    local length=sqrt(dx*dx+dz*dz)
    local ux,uz=-dz/length,dx/length
    local mx,mz=(p.x+q.x)/2,(p.z+q.z)/2
    local span=sqrt(max(0,reach*reach-length*length/4))
    local lo,hi=-span,span
    for _,other in ipairs(p.neighbours) do
        if other~=q then
            local x,z=other.x-p.x,other.z-p.z
            local along=2*(x*ux+z*uz)
            local bound=x*(x-dx)+z*(z-dz)
            if along>1e-7 then hi=min(hi,bound/along)
            elseif along< -1e-7 then lo=max(lo,bound/along)
            elseif bound<0 then return end
            if hi-lo<1e-6 then return end
        end
    end
    -- Limit unsupported ends. Diagonally opposite lots at a missing corner
    -- can otherwise grow a short, outward-facing spur past the last junction.
    local outer=lo==-span or hi==span
    if lo==-span then lo=max(lo,-length*0.4) end
    if hi==span then hi=min(hi,length*0.4) end
    if outer and length>reach and hi-lo<192 then return end
    if hi-lo<1e-6 then return end
    return {integer(mx+lo*ux),integer(mz+lo*uz)},{integer(mx+hi*ux),integer(mz+hi*uz)}
end

local function distance(a,b)
    local x,z=b[1]-a[1],b[2]-a[2]
    return sqrt(x*x+z*z)
end

-- Nearly rectangular blocks can produce two T junctions separated by a
-- tiny diagonal. Coalesce each close pair once, without cascading merges.
local function streetGraph(lots,reach)
    local nodes,edges,byKey={},{},{}
    local function node(pos)
        local key=M.key(pos[1],pos[2])
        local n=byKey[key]
        if not n then
            n={pos[1],pos[2],degree=0,arms={}}
            nodes[#nodes+1]=n
            byKey[key]=n
        end
        n.degree=n.degree+1
        return n
    end
    for _,p in ipairs(lots) do
        for _,q in ipairs(p.neighbours) do
            if p.x<q.x or (p.x==q.x and p.z<q.z) then
                local a,b=bisector(p,q,reach)
                if a and (a[1]~=b[1] or a[2]~=b[2]) then
                    edges[#edges+1]={a=node(a),b=node(b),length=distance(a,b),id=#edges+1}
                end
            end
        end
    end
    sort(edges,function(a,b)
        if a.length==b.length then return a.id<b.id end
        return a.length<b.length
    end)
    for _,edge in ipairs(edges) do
        local a,b=edge.a,edge.b
        if edge.length>112 then break end
        if a.degree>=3 and b.degree>=3 and not a.merged and not b.merged then
            a[1],a[2]=integer((a[1]+b[1])/2),integer((a[2]+b[2])/2)
            a.merged,b.merged=a,a
        end
    end
    local function arm(a,b,len)
        local e={from=a,to=b,dx=(b[1]-a[1])/len,dz=(b[2]-a[2])/len}
        a.arms[#a.arms+1]=e
        return e
    end
    for _,edge in ipairs(edges) do
        local a,b=edge.a.merged or edge.a,edge.b.merged or edge.b
        local len=distance(a,b)
        if len>0 and (len>=96 or (a.degree>1 and b.degree>1)) then
            local l,r=arm(a,b,len),arm(b,a,len)
            l.reverse,r.reverse=r,l
        end
    end
    return nodes
end

local function continueStreet(a,b)
    a.reverse.next,b.reverse.next=b,a
end

local function avenues(nodes)
    local routes={}
    local function follow(arm)
        local route={arm.from}
        while arm and not arm.visited do
            arm.visited,arm.reverse.visited=true,true
            route[#route+1]=arm.to
            arm=arm.next
        end
        routes[#routes+1]=route
    end
    for _,n in ipairs(nodes) do pairArms(n.arms,continueStreet) end
    -- Walk from open ends first, then collect any closed circuits.
    for pass=1,2 do
        for _,n in ipairs(nodes) do
            for _,e in ipairs(n.arms) do
                if not e.visited and (pass==2 or not e.reverse.next) then follow(e) end
            end
        end
    end
    return routes
end

-- Douglas-Peucker split points describe the bends of an entire avenue.
-- Interior junctions remain in the graph and move onto the fitted span.
local function fitAvenues(nodes,routes)
    local spans={}
    local function split(route,first,last)
        local a,b=route[first],route[last]
        local length=distance(a,b)
        local nx,nz=a[2]-b[2],b[1]-a[1]
        local worst,pivot=28*length
        for i=first+1,last-1 do
            local p=route[i]
            local deviation=abs(nx*(p[1]-a[1])+nz*(p[2]-a[2]))
            if deviation>worst then worst,pivot=deviation,i end
        end
        if length==0 then
            if last-first<2 then return end
            pivot=floor((first+last)/2)
        end
        if pivot then
            split(route,first,pivot)
            split(route,pivot,last)
        else
            spans[#spans+1]={route=route,first=first,last=last,length=length,
                nx=nx/length,nz=nz/length,index=#spans+1}
        end
    end
    for _,route in ipairs(routes) do split(route,1,#route) end
    -- Long streets establish the local axes. Align near-perpendicular side
    -- streets to them only when the entire run stays within one road width.
    sort(spans,function(a,b)
        if a.length==b.length then return a.index<b.index end
        return a.length>b.length
    end)
    for _,s in ipairs(spans) do
        local route,x,z,axis=s.route,0,0
        for i=s.first,s.last do
            local p=route[i]
            x,z=x+p[1],z+p[2]
            local cross=p.axis
            if cross and (not axis or cross.length>axis.length)
                and abs(cross.nx*s.nx+cross.nz*s.nz)<0.14 then axis=cross end
        end
        local count=s.last-s.first+1
        x,z=x/count,z/count
        if axis then
            local ok=true
            for i=s.first,s.last do
                local p=route[i]
                if abs((p[1]-x)*axis.nz-(p[2]-z)*axis.nx)>24 then ok=false;break end
            end
            if ok then s.nx,s.nz=-axis.nz,axis.nx end
        end
        s.offset=s.nx*x+s.nz*z
        for i=s.first,s.last do
            local p=route[i]
            if not p.axis then p.axis=s
            elseif not p.cross and abs(p.axis.nx*s.nz-p.axis.nz*s.nx)>0.6 then p.cross=s end
        end
    end
    -- Each junction is shared by every incident route. Solve its position
    -- once so joining streets cannot end up with different endpoints.
    for _,p in ipairs(nodes) do
        local a,b=p.axis,p.cross
        if a then
            local x,z
            if b then
                local det=a.nx*b.nz-a.nz*b.nx
                x,z=(a.offset*b.nz-b.offset*a.nz)/det,(a.nx*b.offset-b.nx*a.offset)/det
            else
                local shift=a.offset-a.nx*p[1]-a.nz*p[2]
                x,z=p[1]+shift*a.nx,p[2]+shift*a.nz
            end
            if (x-p[1])^2+(z-p[2])^2<=32*32 then p[1],p[2]=integer(x),integer(z) end
        end
    end
end

-- Clip the fitted lines, not just their control points. Bucket house cores
-- once so each sample only checks lots that overlap its own cell.
local function clipRoutes(routes,lots,radius,sizeX,sizeZ,blocked)
    local pitch=max(1,radius*2)
    local stride=ceil(sizeX/pitch)+2
    local cells={}
    for _,p in ipairs(lots) do
        for z=floor((p.z-radius)/pitch),floor((p.z+radius)/pitch) do
            for x=floor((p.x-radius)/pitch),floor((p.x+radius)/pitch) do
                local k=z*stride+x
                local cell=cells[k] or {}
                cell[#cell+1]=p
                cells[k]=cell
            end
        end
    end
    local function clear(x,z)
        if x<0 or x>sizeX or z<0 or z>sizeZ then return false end
        local cell=cells[floor(z/pitch)*stride+floor(x/pitch)]
        if cell then
            for _,p in ipairs(cell) do
                local dx,dz=abs(x-p.x),abs(z-p.z)
                -- Bevel corners so diagonal lanes can graze a plot.
                if dx<=radius and dz<=radius and dx+dz<=radius*1.75 then return false end
            end
        end
        if not blocked then return true end
        local forbidden,slope,height=blocked(x,z)
        return not forbidden,slope,height
    end
    local lines={}
    for _,route in ipairs(routes) do
        local points,length={},0
        local function finish()
            if length>=128 then
                lines[#lines+1]={id='lane/'..(#lines+1),width=24,points=points}
            end
            points,length={},0
        end
        local function append(x,z)
            local p={x,z}
            if #points>0 then length=length+distance(points[#points],p) end
            points[#points+1]=p
        end
        for i=2,#route do
            local a,b=route[i-1],route[i]
            local steps=max(1,ceil(distance(a,b)/12))
            local lastX,lastZ
            for j=0,steps do
                local x=integer(a[1]+(b[1]-a[1])*j/steps)
                local z=integer(a[2]+(b[2]-a[2])*j/steps)
                if clear(x,z) then
                    if #points==0 then append(x,z) end
                    lastX,lastZ=x,z
                elseif lastX then
                    append(lastX,lastZ)
                    finish()
                    lastX=nil
                end
            end
            if lastX then append(lastX,lastZ) end
        end
        finish()
    end
    return lines,clear
end

function M.infer(plots,sizeX,sizeZ,blocked,culture,seed,radius,connectRegions)
    radius=radius or 96
    local reach=radius+256
    local lots={}
    for i,p in ipairs(plots) do lots[i]={x=p.x,z=p.z,neighbours={}} end
    sort(lots,function(a,b) return a.x<b.x or (a.x==b.x and a.z<b.z) end)
    -- Sweep in x order. No lot beyond twice the local reach can clip a lane.
    for i,p in ipairs(lots) do
        for j=i+1,#lots do
            local q=lots[j]
            local dx,dz=q.x-p.x,q.z-p.z
            if dx>2*reach then break end
            if dx*dx+dz*dz<4*reach*reach and (dx~=0 or dz~=0) then
                p.neighbours[#p.neighbours+1]=q
                q.neighbours[#q.neighbours+1]=p
            end
        end
    end
    local nodes=streetGraph(lots,reach)
    local routes=avenues(nodes)
    fitAvenues(nodes,routes)
    local lines,clear=clipRoutes(routes,lots,radius,sizeX,sizeZ,blocked)
    if connectRegions then connectRegions(lines,clear) end
    return nameStreets(lines,culture,seed)
end

function M.nearest(network, x, z, street)
    local best
    for _, r in ipairs(network.roads) do
        local along = 0
        for i=2,#r.points do
            local a,b=r.points[i-1],r.points[i]
            local dx,dz=b[1]-a[1],b[2]-a[2]; local length=sqrt(dx*dx+dz*dz)
            local t=math.max(0,math.min(1,((x-a[1])*dx+(z-a[2])*dz)/(length*length)))
            local ex,ez=x-a[1]-dx*t,z-a[2]-dz*t; local distance=ex*ex+ez*ez
            local preferred=street and street==r.name or false
            if not best or (preferred and not best.preferred) or (preferred==best.preferred and distance<best.distance) then
                best={road=r, distance=distance, along=along+t*length, side=dx*(z-a[2])-dz*(x-a[1])>=0 and 1 or 2, preferred=preferred}
            end
            along=along+length
        end
    end
    return best
end
-- Initial plot batch is sorted geometrically, never by unit creation order.
-- Imported numbers win; generated numbers skip every occupied odd/even number.
function M.assign(network, plots)
    local sorted, groups, result = {}, {}, {}
    for _,p in ipairs(plots) do sorted[#sorted+1]=p end
    table.sort(sorted,function(a,b) return M.key(a.x,a.z)<M.key(b.x,b.z) end)
    for _,p in ipairs(sorted) do
        local key=M.key(p.x,p.z); assert(not result[key], 'Duplicate city plot')
        local street=M.clean(p.street_name); local near=M.nearest(network,p.x,p.z,street~='' and street or nil)
        local id=near and near.road.street_id or 'unmapped'
        -- An addr:street without corresponding geometry remains authoritative.
        if street~='' and (not near or near.road.name~=street) then id='address/'..street end
        local name=street~='' and street or near and near.road.name or 'Unmapped Street'
        local number=M.clean(p.house_number)
        local a={plot_key=key,street_id=id,street_name=name,house_number=number~='' and number or nil,
            number_source=number~='' and 'osm' or 'generated', generation=network.generation}
        result[key]=a
        local group=groups[id] or {entries={},used={}}; groups[id]=group
        if a.house_number then group.used[a.house_number]=true end
        group.entries[#group.entries+1]={address=a,along=near and (near.road.street_axis==1 and p.x or p.z) or p.x,side=near and near.side or 1,key=key}
    end
    for _,g in pairs(groups) do
        table.sort(g.entries,function(a,b) return a.along==b.along and a.key<b.key or a.along<b.along end)
        local nextNumber={1,2}
        for _,e in ipairs(g.entries) do
            if not e.address.house_number then
                local n=nextNumber[e.side]
                while g.used[tostring(n)] do n=n+2 end
                e.address.house_number=tostring(n); g.used[tostring(n)]=true; nextNumber[e.side]=n+2
            end
        end
    end
    return result
end
-- Data-only wire format: UTF-8 names/IDs hex encoded, integer geometry.
local function hex(s) return (s:gsub('.',function(c) return string.format('%02x',c:byte()) end)) end
local function unhex(s)
    assert(#s%2==0 and not s:find('[^0-9a-f]'), 'Invalid road text')
    return (s:gsub('..',function(c) return string.char(tonumber(c,16)) end))
end
function M.encode(network)
    local lines={'1|'..network.generation}
    for _,r in ipairs(network.roads) do
        local points={};for _,p in ipairs(r.points) do points[#points+1]=p[1]..','..p[2] end
        lines[#lines+1]=hex(r.id)..'|'..hex(r.name)..'|'..r.width..'|'..table.concat(points,';')
    end
    return table.concat(lines,'\n')
end
function M.decode(data)
    assert(#data<=2000000, 'City roads too large')
    local generation=data:match('^1|(%a+)\n') or data:match('^1|(%a+)$')
    assert(generation=='map' or generation=='game','Invalid city road header')
    local roads={}
    for line in data:gmatch('[^\n]+') do
        if line:sub(1,2)~='1|' then
            local id,name,width,coords=line:match('^([0-9a-f]+)|([0-9a-f]*)|(%d+)|([%d,;%-]+)$')
            assert(id,'Invalid city road record')
            local points={};for x,z in coords:gmatch('(%-?%d+),(%-?%d+)') do points[#points+1]={tonumber(x),tonumber(z)} end
            roads[#roads+1]={id=unhex(id),name=unhex(name),width=tonumber(width),points=points}
        end
    end
    return M.normalize({schema=1,generation=generation,roads=roads})
end
return M
