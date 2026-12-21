-- One synced pass over generated city streets. All coordinates in this module
-- are world units. The renderer and simulation have no routing work to do.
local abs,ceil,floor,max,min,sqrt=math.abs,math.ceil,math.floor,math.max,math.min,math.sqrt
local ipairs,sort=ipairs,table.sort
local function round(x) return floor(x+0.5) end
local function distance(a,b)
    local x,z=b[1]-a[1],b[2]-a[2]
    return sqrt(x*x+z*z)
end

-- Connected streets share integer vertices, including through junctions.
-- Only free ends can carry traffic out along an existing street's tangent.
local function settlements(lines)
    local vertices,parent,counts={},{},{}
    local function root(i)
        while parent[i]~=i do parent[i]=parent[parent[i]];i=parent[i] end
        return i
    end
    for i,line in ipairs(lines) do
        parent[i]=i
        for _,p in ipairs(line.points) do
            local key=p[1]..':'..p[2]
            counts[key]=(counts[key] or 0)+1
            local old=vertices[key]
            if old then
                local a,b=root(i),root(old)
                parent[max(a,b)]=min(a,b)
            else
                vertices[key]=i
            end
        end
    end
    local groups,towns={},{}
    for i,line in ipairs(lines) do
        local id=root(i)
        local town=groups[id]
        if not town then
            town={id=id,length=0,ends={},x=0,z=0,n=0}
            groups[id]=town
            towns[#towns+1]=town
        end
        local points=line.points
        for j,p in ipairs(points) do
            if j>1 then town.length=town.length+distance(points[j-1],p) end
            town.x,town.z,town.n=town.x+p[1],town.z+p[2],town.n+1
        end
    end
    if #towns<2 then return {} end
    for i,line in ipairs(lines) do
        local town,points=groups[root(i)],line.points
        for side=1,2 do
            local p=points[side==1 and 1 or #points]
            local q=points[side==1 and 2 or #points-1]
            local len=distance(p,q)
            if len>0 and counts[p[1]..':'..p[2]]==1 then
                local tip={p[1],p[2],dx=(p[1]-q[1])/len,dz=(p[2]-q[2])/len}
                town.ends[#town.ends+1]=tip
            end
        end
    end
    sort(towns,function(a,b)
        if a.length==b.length then return a.id<b.id end
        return a.length>b.length
    end)
    local result={}
    for _,town in ipairs(towns) do
        town[1],town[2]=town.x/town.n,town.z/town.n
        -- A clipped bit of frontage beside a larger street isn't a village.
        local keep=town.length>=200 and #town.ends>0
        if keep and town.length<900 then
            for _,other in ipairs(result) do
                for _,tip in ipairs(other.ends) do
                    if distance(town,tip)<440 then keep=false;break end
                end
                if not keep then break end
            end
        end
        if keep then result[#result+1]=town end
        if #result==32 then break end
    end
    return result
end

-- Reserve the existing road ribbons. A connector joins an actual vertex or
-- stays clear of the street, avoiding apparent crossings with no junction.
local function roadSpace(lines)
    local cells={}
    local function reserve(points)
        for i=2,#points do
            local a,b=points[i-1],points[i]
            local steps=max(1,ceil(distance(a,b)/20))
            for j=0,steps do
                local x=round((a[1]+(b[1]-a[1])*j/steps)/32)
                local z=round((a[2]+(b[2]-a[2])*j/steps)/32)
                cells[z*65536+x]=true
            end
        end
    end
    for _,line in ipairs(lines) do reserve(line.points) end
    local function occupied(x,z)
        local k=round(z/32)*65536+round(x/32)
        for row=k-65536,k+65536,65536 do
            if cells[row-1] or cells[row] or cells[row+1] then return true end
        end
        return false
    end
    return reserve,occupied
end

-- Rank exits by approach direction as well as gap. Prefer the middle of
-- a settlement's frontage over a corner for otherwise equal approaches.
local function approaches(a,b)
    local options={}
    for _,p in ipairs(a.ends) do
        if not p.used then
            for _,q in ipairs(b.ends) do
                if not q.used then
                    local d=distance(p,q)
                    if d>=320 then
                        local x,z=(q[1]-p[1])/d,(q[2]-p[2])/d
                        local entry,exit=x*p.dx+z*p.dz,-x*q.dx-z*q.dz
                        if entry>=0 and exit>=0 then
                            local skew=abs((p[1]-a[1])*z-(p[2]-a[2])*x)+abs((q[1]-b[1])*z-(q[2]-b[2])*x)
                            local cost=d+(2-entry-exit)*780+skew*0.12
                            options[#options+1]={a=p,b=q,cost=cost,id=#options+1}
                        end
                    end
                end
            end
        end
    end
    sort(options,function(l,r)
        if l.cost==r.cost then return l.id<r.id end
        return l.cost<r.cost
    end)
    return options
end

-- Sweep cross sections perpendicular to the journey. Keep a separate best
-- arrival for each heading, since the next bend depends on the way in.
local function corridor(a,b,sample)
    local d=distance(a,b)
    local lead=min(d*0.2,180)
    local start={a[1]+lead*a.dx,a[2]+lead*a.dz}
    local goal={b[1]+lead*b.dx,b[2]+lead*b.dz}
    local length=distance(start,goal)
    local ux,uz=(goal[1]-start[1])/length,(goal[2]-start[2])/length
    local steps=max(2,ceil(length/220))
    local along=length/steps
    local lateral=along*0.72
    local limit=min(12,ceil(steps*0.45))
    local function station(i,j)
        local x=round(start[1]+ux*i*along-uz*j*lateral)
        local z=round(start[2]+uz*i*along+ux*j*lateral)
        local ok,slope,height=sample(x,z)
        if not ok then return end
        -- A little extra space to either side lets the fitted curve stay
        -- clear of shorelines when the shortest polyline hugs a bank.
        local margin=0
        if i>0 and i<steps then
            local mx,mz=round(uz*140),round(ux*140)
            if not sample(x-mx,z+mz) or not sample(x+mx,z-mz) then margin=260 end
        end
        return {x,z,h=height or 0,s=slope or 0,margin=margin,states={}}
    end
    local first=station(0,0)
    if not first then return end
    first.states[0]={cost=0,dx=a.dx,dz=a.dz,p=first}
    local prev={[0]=first}
    for i=1,steps do
        local row={}
        local span=min(limit,2*i,2*(steps-i))
        for j=-span,span do
            local p=station(i,j)
            if p then
                for dir=-2,2 do
                    local q=prev[j-dir]
                    if q then
                        local dx,dz=p[1]-q[1],p[2]-q[2]
                        local len=sqrt(dx*dx+dz*dz)
                        dx,dz=dx/len,dz/len
                        local ok,slope,h=sample(round((p[1]+q[1])/2),round((p[2]+q[2])/2))
                        if ok then
                            local rise=h and abs(p.h-h)+abs(q.h-h) or abs(p.h-q.h)
                            local cost=p.margin+len*(1+5*(p.s+q.s+2*(slope or 0)))+rise*7
                            if i==steps then cost=cost+1000*(1+dx*b.dx+dz*b.dz) end
                            local best
                            for k=-2,2 do
                                local state=q.states[k]
                                if state then
                                    local bend=1-dx*state.dx-dz*state.dz
                                    local total=state.cost+cost+bend*1000
                                    if not best or total<best.cost then
                                        best={cost=total,dx=dx,dz=dz,p=p,prev=state}
                                    end
                                end
                            end
                            if best then p.states[dir]=best;row[j]=p end
                        end
                    end
                end
            end
        end
        if not next(row) then return end
        prev=row
    end
    local best
    for k=-2,2 do
        local state=prev[0].states[k]
        if state and (not best or state.cost<best.cost) then best=state end
    end
    local path={[1]=a,[steps+3]=b}
    for i=steps+2,2,-1 do path[i]=best.p;best=best.prev end
    return path
end

-- Spread changes of heading across several hundred units. Hold the two
-- approach tangents, and pin a bend if moving it would cut into an obstacle.
local function sweep(path,sample)
    local n=#path
    local points={path[1],path[2]}
    points[n-1],points[n]=path[n-1],path[n]
    for i=3,n-2 do
        local p=path[i]
        points[i]={p[1],p[2]}
    end
    for pass=1,24 do
        local left=points[2]
        local lx,lz=left[1],left[2]
        for i=3,n-2 do
            local p,r=points[i],points[i+1]
            local x,z=(lx+2*p[1]+r[1])/4,(lz+2*p[2]+r[2])/4
            lx,lz=p[1],p[2]
            if sample(round(x),round(z)) then p[1],p[2]=x,z end
        end
    end
    -- Ease a turn out of town over several control points rather than
    -- spending the whole change of direction at the last intersection.
    local count=min(5,floor((n-3)/2))
    local function ease(i,tip,anchor,step)
        local p=points[i]
        local t=step/(count+1)
        local weight=(1-t)*(1-t)
        local length=distance(anchor,p)
        p[1]=p[1]+weight*(anchor[1]+tip.dx*length-p[1])
        p[2]=p[2]+weight*(anchor[2]+tip.dz*length-p[2])
    end
    for i=1,count do
        ease(2+i,path[1],path[2],i)
        ease(n-1-i,path[n],path[n-1],i)
    end
    -- A long, open, perfectly aligned gap gets one shallow sweep. Its
    -- ends have zero lateral velocity, preserving both avenue tangents.
    local a,b=points[2],points[n-1]
    local len=distance(a,b)
    if len>1750 then
        local dx,dz=(b[1]-a[1])/len,(b[2]-a[2])/len
        for i=3,n-2 do
            local p=points[i]
            if abs((p[1]-a[1])*dz-(p[2]-a[2])*dx)>12 then return points end
        end
        local amplitude=min(260,len*0.055)
        for i=3,n-2 do
            local t=(i-2)/(n-3)
            local offset=16*amplitude*t*t*(1-t)*(1-t)
            local p=points[i]
            p[1],p[2]=p[1]-dz*offset,p[2]+dx*offset
        end
    end
    return points
end

-- Two corner-cutting passes preserve the tangent at either street end.
-- Validate the actual rounded ribbon on both shoulders as well as its spine.
local function curve(path,width,clear)
    for pass=1,2 do
        local rounded={path[1]}
        for i=2,#path do
            local a,b=path[i-1],path[i]
            if i>2 then rounded[#rounded+1]={(3*a[1]+b[1])/4,(3*a[2]+b[2])/4} end
            if i<#path then rounded[#rounded+1]={(a[1]+3*b[1])/4,(a[2]+3*b[2])/4} end
        end
        rounded[#rounded+1]=path[#path]
        path=rounded
    end
    local points={path[1]}
    local cost=0
    local px,pz,previousHeight
    for i=2,#path do
        local a=points[#points]
        local b={round(path[i][1]),round(path[i][2])}
        local len=distance(a,b)
        if len>0 then
            local dx,dz=(b[1]-a[1])/len,(b[2]-a[2])/len
            local steps=ceil(len/12)
            local margin=width/2+4
            for j=0,steps do
                local x,z=a[1]+dx*len*j/steps,a[2]+dz*len*j/steps
                local ok,slope,height=clear(round(x),round(z))
                if not ok or not clear(round(x-dz*margin),round(z+dx*margin))
                    or not clear(round(x+dz*margin),round(z-dx*margin)) then return end
                if height and previousHeight then cost=cost+7*abs(height-previousHeight) end
                previousHeight=height
                cost=cost+len/(steps+1)*(1+18*(slope or 0))
            end
            if px then
                local dot=px*dx+pz*dz
                if dot<0.82 then return end
                cost=cost+(1-dot)*2400
                if dot>1-1e-12 then points[#points]=nil end
            end
            points[#points+1]=b
            px,pz=dx,dz
        end
    end
    return points,cost
end

local function roadType(a,b,gap)
    local smaller=min(a.length,b.length)
    if smaller<1300 then return 'Lane',18 end
    if gap<1900 then return 'Road',24 end
    if smaller>=7000 and gap>=3000 then return 'Highway',36 end
    return 'Road',28
end

return function(lines,clear)
    local towns=settlements(lines)
    if #towns<2 then return end
    local reserve,occupied=roadSpace(lines)
    local edges,parent,links={},{},{}
    for i,a in ipairs(towns) do
        parent[i],links[i]=i,{}
        for j=i+1,#towns do
            edges[#edges+1]={i=i,j=j,d=distance(a,towns[j])}
        end
    end
    sort(edges,function(a,b)
        if a.d~=b.d then return a.d<b.d end
        if a.i~=b.i then return a.i<b.i end
        return a.j<b.j
    end)
    local function root(i)
        while parent[i]~=i do i=parent[i] end
        return i
    end
    -- Bound work even for fragmented shorelines or disconnected islands.
    local remaining=160000
    local function join(edge)
        local a,b=towns[edge.i],towns[edge.j]
        local options=approaches(a,b)
        local best
        for i=1,min(#options,5) do
            local o=options[i]
            local start,goal=o.a,o.b
            local gap=distance(start,goal)
            if remaining<=0 or (best and best.cost<=gap*1.10) then break end
            local suffix,width=roadType(a,b,gap)
            local function sample(x,z)
                remaining=remaining-1
                if remaining<0 then return false end
                if occupied(x,z) and (x-start[1])^2+(z-start[2])^2>80*80
                    and (x-goal[1])^2+(z-goal[2])^2>80*80 then return false end
                return clear(x,z)
            end
            local path=corridor(start,goal,sample)
            if path then
                local smooth=sweep(path,sample)
                local points,cost
                -- Ease back towards the safe corridor on tight mountain passes.
                for pass=1,4 do
                    points,cost=curve(pass==4 and path or smooth,width,sample)
                    if points or remaining<=0 then break end
                    for j=3,#smooth-2 do
                        local p,q=smooth[j],path[j]
                        p[1],p[2]=(p[1]+q[1])/2,(p[2]+q[2])/2
                    end
                end
                if points and (not best or cost<best.cost) then
                    best={start=start,goal=goal,cost=cost,
                        line={id='region/'..edge.i..'/'..edge.j,suffix=suffix,width=width,points=points}}
                end
            end
        end
        if not best then return false end
        best.start.used,best.goal.used=true,true
        lines[#lines+1]=best.line
        reserve(best.line.points)
        links[edge.i][edge.j],links[edge.j][edge.i]=edge.d,edge.d
        return true
    end
    -- Kruskal over feasible settlement links. Failed crossings leave the
    -- components available to connect via a different neighbour.
    for _,edge in ipairs(edges) do
        local a,b=root(edge.i),root(edge.j)
        if a~=b and join(edge) then parent[b]=a;edge.used=true end
        if remaining<=0 then return end
    end
    -- Add a limited number of alternatives when the tree takes a long detour.
    local extras=ceil(#towns/5)
    for k=1,#towns do
        links[k][k]=0
        for i=1,#towns do
            if links[i][k] then
                for j=1,#towns do
                    if links[k][j] then links[i][j]=min(links[i][j] or math.huge,links[i][k]+links[k][j]) end
                end
            end
        end
    end
    for _,edge in ipairs(edges) do
        local detour=links[edge.i][edge.j]
        if not edge.used and detour and detour>1.8*edge.d and join(edge) then extras=extras-1 end
        if remaining<=0 or extras==0 then break end
    end
end
