-- Shared, incremental survey of public terrain. Object checks are deliberately
-- disabled: hidden buildings and units must never affect this intelligence.
return function(policy)
    local T={ready=false,status="surveying terrain",regions={},crossings={}}
    local spGetGroundHeight=Spring.GetGroundHeight
    local spTestMoveOrder=Spring.TestMoveOrder
    local vehicle=UnitDefNames.ground_truck_mg
    local floor,ceil,max,min=math.floor,math.ceil,math.max,math.min
    local yield,resume,status=coroutine.yield,coroutine.resume,coroutine.status
    if not vehicle or not spGetGroundHeight or not spTestMoveOrder then
        T.status="terrain survey unavailable"
        function T.Update() end
        return T
    end
    local step=max(policy.sampleStep,ceil(max(Game.mapSizeX,Game.mapSizeZ)/policy.maximumAxisCells))
    local nx,nz=ceil(Game.mapSizeX/step),ceil(Game.mapSizeZ/step)
    local total=nx*nz
    local land,east,north,clearance,region={}, {}, {}, {}, {}
    local routeCache,routeOrder,jobs={}, {}, {}
    local function coordinates(i)
        return min(Game.mapSizeX-1,((i-1)%nx+0.5)*step),
            min(Game.mapSizeZ-1,(floor((i-1)/nx)+0.5)*step)
    end
    local function traversable(x,z)
        local y=spGetGroundHeight(x,z)
        return y and y>=0 and spTestMoveOrder(vehicle.id,x,y,z,0,0,0,true,false,false)==true
    end
    local function neighbors(i)
        local x=(i-1)%nx
        return {
            x>0 and east[i-1] and land[i-1] and i-1 or false,
            x<nx-1 and east[i] and land[i+1] and i+1 or false,
            i>nx and north[i-nx] and land[i-nx] and i-nx or false,
            i<=total-nx and north[i] and land[i+nx] and i+nx or false,
        }
    end
    local function flood(queue,visit)
        local head=1
        while head<=#queue do
            local i=queue[head];head=head+1
            for _,j in ipairs(neighbors(i)) do if j then visit(i,j,queue) end end
            yield()
        end
    end
    local survey=coroutine.create(function()
        for i=1,total do
            local x,z=coordinates(i)
            land[i]=traversable(x,z)
            if land[i] then
                east[i]=(i%nx~=0) and traversable(min(Game.mapSizeX-1,x+step/2),z)
                north[i]=(i<=total-nx) and traversable(x,min(Game.mapSizeZ-1,z+step/2))
            end
            yield()
        end
        T.status="finding districts"
        local shore={}
        for i=1,total do
            if land[i] then
                for _,j in ipairs(neighbors(i)) do
                    if not j then clearance[i]=1;shore[#shore+1]=i;break end
                end
            end
            yield()
        end
        flood(shore,function(i,j,q)
            if not clearance[j] then clearance[j]=clearance[i]+1;q[#q+1]=j end
        end)
        local seeds={}
        for i=1,total do
            if land[i] and not region[i] and clearance[i]>=policy.coreClearance then
                local id=#T.regions+1
                T.regions[id]={id=id,cells=0,cellList={},entrances=0,entranceWidth=0,links={},boundaries={}}
                region[i]=id;seeds[#seeds+1]=i
                flood({i},function(_,j,q)
                    if not region[j] and clearance[j]>=policy.coreClearance then
                        region[j]=id;q[#q+1]=j;seeds[#seeds+1]=j
                    end
                end)
            end
            yield()
        end
        -- Grow the broad districts into their shores and narrow connecting
        -- roads. Their meeting boundaries identify separate bridge entrances.
        flood(seeds,function(i,j,q)
            if not region[j] then region[j]=region[i];q[#q+1]=j end
        end)
        for i=1,total do
            if land[i] and not region[i] then
                local id=#T.regions+1
                T.regions[id]={id=id,cells=0,cellList={},entrances=0,entranceWidth=0,links={},boundaries={},narrow=true}
                region[i]=id
                flood({i},function(_,j,q) if not region[j] then region[j]=id;q[#q+1]=j end end)
            end
            yield()
        end
        for i=1,total do
            if region[i] then
                local r=T.regions[region[i]];r.cells=r.cells+1
                r.cellList[#r.cellList+1]=i
                for _,j in ipairs(neighbors(i)) do
                    if j and region[j]~=region[i] then
                        local other=region[j]
                        r.links[other]=true
                        r.boundaries[other]=r.boundaries[other] or {}
                        r.boundaries[other][i]=true
                    end
                end
            end
            yield()
        end
        for _,r in ipairs(T.regions) do
            -- Scan in cell order for repeatable entrance grouping.
            for _,i in ipairs(r.cellList) do
                for _,j in ipairs(neighbors(i)) do
                    local boundary=j and r.boundaries[region[j]]
                    if boundary and boundary[i] then
                        local width=1;boundary[i]=nil
                        local x,z=coordinates(i)
                        local bx,bz=coordinates(j)
                        local sumX,sumZ=x,z
                        flood({i},function(_,k,q)
                            if boundary[k] then
                                boundary[k]=nil;width=width+1;q[#q+1]=k
                                local px,pz=coordinates(k)
                                sumX,sumZ=sumX+px,sumZ+pz
                            end
                        end)
                        -- Both districts see this boundary. Publish one centre
                        -- at the shared edge, with the lane normal to the cut.
                        if r.id<region[j] then
                            T.crossings[#T.crossings+1]={
                                x=sumX/width+(bx-x)/2,z=sumZ/width+(bz-z)/2,
                                width=width*step,facing=bx~=x and 0 or 1,
                            }
                        end
                        r.entrances=r.entrances+1
                        r.entranceWidth=max(r.entranceWidth,width*step)
                    end
                end
                yield()
            end
            r.boundaries=nil;r.cellList=nil
        end
        for _,r in ipairs(T.regions) do
            if not r.component then
                local q={r.id};r.component=r.id
                local head=1
                while head<=#q do
                    local current=T.regions[q[head]];head=head+1
                    for other in pairs(current.links) do
                        if not T.regions[other].component then
                            T.regions[other].component=r.id;q[#q+1]=other
                        end
                    end
                    yield()
                end
            end
        end
        T.ready=true;T.status="terrain ready"
    end)
    function T.Cell(p)
        if not T.ready or not p or p.x<0 or p.z<0 or p.x>=Game.mapSizeX or p.z>=Game.mapSizeZ then return end
        local x,z=floor(p.x/step),floor(p.z/step)
        local i=z*nx+x+1
        if land[i] then return i end
        -- Houses can sit on coastal cell boundaries. Only snap locally.
        local best,distance
        for dz=-1,1 do for dx=-1,1 do
            local xx,zz=x+dx,z+dz
            local k=zz*nx+xx+1
            if xx>=0 and xx<nx and zz>=0 and zz<nz and land[k] then
                local px,pz=coordinates(k);local d=(px-p.x)^2+(pz-p.z)^2
                if not distance or d<distance then best,distance=k,d end
            end
        end end
        return best
    end
    function T.Region(p)
        local i=T.Cell(p)
        return i and T.regions[region[i]]
    end
    function T.Connected(a,b)
        local ra,rb=T.Region(a),T.Region(b)
        if ra and rb then return ra.component==rb.component end
        -- Unknown sampling is not evidence that a site is unreachable.
    end
    function T.Routes(p)
        local source=T.Cell(p)
        if not source then return end
        local cached=routeCache[source]
        if cached then return cached.ready and cached.distances or nil end
        if #jobs>=policy.routeCacheSize then return end
        cached={distances={[source]=0}}
        routeCache[source]=cached;routeOrder[#routeOrder+1]=source
        if #routeOrder>policy.routeCacheSize then routeCache[table.remove(routeOrder,1)]=nil end
        jobs[#jobs+1]=coroutine.create(function()
            flood({source},function(i,j,q)
                if not cached.distances[j] then
                    cached.distances[j]=cached.distances[i]+step;q[#q+1]=j
                end
            end)
            cached.ready=true
        end)
    end
    function T.RouteDistance(routes,p)
        local cell=T.Cell(p)
        return routes and cell and routes[cell]
    end
    -- Walk downhill through the existing, incrementally computed distance
    -- field. No second path search or queries about unit occupancy.
    function T.LandRoute(from,to)
        local cell,goal=T.Cell(from),T.Cell(to)
        if not cell or not goal or not T.Connected(from,to) then return end
        local costs=T.Routes(to)
        if not costs then return nil,true end
        local path={}
        while cell~=goal and #path<512 do
            local best=cell
            for _,other in ipairs(neighbors(cell)) do
                if other and costs[other] and costs[other]<costs[best] then best=other end
            end
            if best==cell then return end
            cell=best
            local x,z=coordinates(cell)
            path[#path+1]={x=x,z=z}
        end
        if cell==goal then return path end
    end
    function T.Update()
        local work=not T.ready and survey or jobs[1]
        if not work then return end
        local budget=T.status=="surveying terrain" and policy.samplesPerFrame or policy.operationsPerFrame
        for _=1,budget do
            local ok,err=resume(work)
            if not ok then error(err) end
            if status(work)=="dead" then
                if work~=survey then table.remove(jobs,1) end
                break
            end
        end
    end
    return T
end
