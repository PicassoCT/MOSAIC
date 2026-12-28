-- Build a sparse street graph on the first public alert. Neighbouring road
-- samples join at crossings, including maps with separate street polylines.
local M = {}
local floor, ceil, sqrt, min, max = math.floor, math.ceil, math.sqrt, math.min, math.max
local function distance(a,b)
    return (a.x-b.x)^2+(a.z-b.z)^2
end

function M.New(cfg,carDef,gaia,minDistance)
    local height,canMove = Spring.GetGroundHeight,Spring.TestMoveOrder
    local nearby,team = Spring.GetUnitsInCylinder,Spring.GetUnitTeam
    local width,depth = Game.mapSizeX, Game.mapSizeZ
    local cell = 80
    local stride = ceil(width/cell)+2
    local neighbours = {-1,1,-stride,stride,-stride-1,-stride+1,stride-1,stride+1}
    local cells,nodes,source
    local function key(x,z) return floor(x/cell)+stride*floor(z/cell) end
    local function sample(x,z)
        if x<32 or z<32 or x>width-32 or z>depth-32 then return end
        local k=key(x,z)
        local score=(x%cell-cell/2)^2+(z%cell-cell/2)^2
        local node=cells[k]
        if not node then
            node={key=k}; cells[k]=node; nodes[#nodes+1]=node
        end
        if not node.score or score<node.score then
            node.x,node.z,node.score=x,z,score
            node.edge=min(x,z,width-x,depth-z)
        end
    end
    local function index(network)
        source,cells,nodes=network,{},{}
        for _,road in ipairs(network.roads) do
            for i=2,#road.points do
                local a,b=road.points[i-1],road.points[i]
                local dx,dz=b[1]-a[1],b[2]-a[2]
                local n=max(1,ceil(sqrt(dx*dx+dz*dz)/(cell/2)))
                for j=0,n do sample(a[1]+dx*j/n,a[2]+dz*j/n) end
            end
        end
    end

    -- Test the actual truck footprint between road points. Never issue an
    -- order through a wall and hope the movement controller finds a way in.
    local function clear(a,b)
        local n=max(1,ceil(sqrt(distance(a,b))/24))
        for i=1,n do
            local x,z=a.x+(b.x-a.x)*i/n,a.z+(b.z-a.z)*i/n
            local y=height(x,z)
            if y<0 or not canMove(carDef,x,y,z) then return false end
        end
        return true
    end
    local function safeEntry(p)
        -- Only an open approach from the map boundary can create a new car.
        -- Never appear at a house or inside an occupied compound.
        if p.edge>cfg.entryDepth then return false end
        local edge={x=p.x,z=p.z}
        if p.edge==p.x then edge.x=32
        elseif p.edge==p.z then edge.z=32
        elseif p.edge==width-p.x then edge.x=width-32
        else edge.z=depth-32 end
        if not clear(edge,edge) or not clear(edge,p) then return false end
        for _,id in ipairs(nearby(p.x,p.z,cfg.entryClearance)) do
            if team(id)~=gaia then return false end
        end
        return #nearby(p.x,p.z,64)==0
    end

    -- One reverse flood from all acceptable posts. Both patrols and distant
    -- reinforcements follow the same streets, without cutting across the site.
    local function routes(site,previous)
        local parent,queue={},{}
        local nearest,best=nil,cfg.blockedRange^2
        for _,p in ipairs(nodes) do
            local d=distance(p,site)
            if d>=cfg.inner^2 and (not previous or distance(p,previous.goal)>=cfg.separation^2) then
                if d<=cfg.outer^2 then
                    parent[p]=p;queue[#queue+1]=p
                elseif d<best then
                    nearest,best=p,d
                end
            end
        end
        -- A waterfront site may be well beyond the last paved intersection.
        if not queue[1] and nearest then parent[nearest]=nearest;queue[1]=nearest end
        local head=1
        while head<=#queue do
            local p=queue[head];head=head+1
            for _,offset in ipairs(neighbours) do
                local q=cells[p.key+offset]
                if q and not parent[q] and distance(q,site)>cfg.outer^2 and distance(p,q)<=150^2 then
                    parent[q]=p;queue[#queue+1]=q
                end
            end
        end
        return parent,queue
    end

    local function plan(site,cars,spawn,previous)
        local network=GG.CityRoadNetwork
        if not network or not network.roads then return end
        if network~=source then index(network) end
        local parent,queue=routes(site,previous)
        local function from(p,id)
            local path={p}
            local q=p
            while parent[q]~=q do
                local nextPoint=parent[q]
                if not clear(q,nextPoint) then
                    -- A roadblock near the site becomes the outer post.
                    if distance(q,site)>cfg.blockedRange^2 then return end
                    break
                end
                path[#path+1]=nextPoint
                q=nextPoint
            end
            if previous and distance(q,previous.goal)<cfg.separation^2 then return end
            return {car=id,path=path,entry=p,goal=q}
        end
        for _,car in ipairs(cars) do
            local nearest,best=nil,200^2
            local k=key(car.x,car.z)
            for x=-2,2 do for z=-2,2 do
                local p=cells[k+x+z*stride]
                if p and parent[p] and distance(p,car)<best then
                    nearest,best=p,distance(p,car)
                end
            end end
            if nearest and clear(car,nearest) then
                local route=from(nearest,car.id)
                if route then return route end
            end
        end
        if not spawn then return end
        local attempts=0
        for _,p in ipairs(queue) do
            if p.edge<=cfg.entryDepth and distance(p,site)>=minDistance^2 and
                (not previous or distance(p,previous.entry)>=cfg.separation^2) and safeEntry(p) then
                local route=from(p)
                if route then return route end
                attempts=attempts+1
                if attempts>=6 then break end
            end
        end
    end
    return {Plan=plan,Clear=clear}
end
return M
