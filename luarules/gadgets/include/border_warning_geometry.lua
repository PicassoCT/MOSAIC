-- Pure shoreline-clipped border geometry. No enemy positions are required.
local M={}
function M.Build(map,ground,gaps)
    local segments,labels={},{}
    local inset,step,height=8,8,64
    local edges={
        {x=inset,z=inset,dx=1,dz=0,length=map.mapSizeX-2*inset},
        {x=map.mapSizeX-inset,z=inset,dx=0,dz=1,length=map.mapSizeZ-2*inset},
        {x=map.mapSizeX-inset,z=map.mapSizeZ-inset,dx=-1,dz=0,length=map.mapSizeX-2*inset},
        {x=inset,z=map.mapSizeZ-inset,dx=0,dz=-1,length=map.mapSizeZ-2*inset},
    }
    local function point(e,t) return e.x+e.dx*t,e.z+e.dz*t end
    local function visible(e,t)
        local x,z=point(e,t)
        if ground(x,z)<=0 then return false end
        for _,gap in ipairs(gaps or {}) do
            -- Only the checkpoint's nearest edge receives an opening.
            if gap.edge==e.index and math.abs(t-gap.t)<gap.radius then return false end
        end
        return true
    end
    for index,e in ipairs(edges) do
        e.index=index
        for t=0,e.length-.001,step do
            local a,b=t,math.min(t+step,e.length)
            local va,vb=visible(e,a),visible(e,b)
            if va or vb then
                if va~=vb then
                    local lo,hi=a,b
                    for _=1,12 do
                        local mid=(lo+hi)/2
                        if visible(e,mid)==va then lo=mid else hi=mid end
                    end
                    if va then b=lo else a=hi end
                end
                if b-a>.01 and visible(e,(a+b)/2) then
                    local ax,az=point(e,a);local bx,bz=point(e,b)
                    segments[#segments+1]={ax,ground(ax,az)+2,az,bx,ground(bx,bz)+2,bz,a,b,height}
                end
            end
        end
        for t=384,e.length,768 do
            if visible(e,t) then
                local x,z=point(e,t);labels[#labels+1]={x,ground(x,z)+height+8,z}
            end
        end
    end
    return segments,labels
end
function M.Gap(map,x,z,radius)
    local distances={z,map.mapSizeX-x,map.mapSizeZ-z,x}
    local edge=1
    for i=2,4 do if distances[i]<distances[edge] then edge=i end end
    local along={x-8,z-8,map.mapSizeX-8-x,map.mapSizeZ-8-z}
    return {edge=edge,t=along[edge],radius=radius}
end
return M
