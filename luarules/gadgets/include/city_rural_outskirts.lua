-- A bounded supplemental pass. Pair positions are exact 180-degree mirrors;
-- selection does not consume the main city's random stream.
local M = {}
local floor, ceil, sqrt = math.floor, math.ceil, math.sqrt
local min, max = math.min, math.max
function M.Place(width, height, cfg, existing, api)
    local distance2 = cfg.separation^2
    local buckets = {}
    local function key(x,z) return floor(x/cfg.separation)..':'..floor(z/cfg.separation) end
    local function insert(p)
        local k=key(p.x,p.z)
        buckets[k]=buckets[k] or {}
        buckets[k][#buckets[k]+1]=p
    end
    for _,p in ipairs(existing) do insert(p) end
    local function clear(x,z)
        local bx,bz=floor(x/cfg.separation),floor(z/cfg.separation)
        for dx=-1,1 do for dz=-1,1 do
            for _,p in ipairs(buckets[(bx+dx)..':'..(bz+dz)] or {}) do
                if (x-p.x)^2+(z-p.z)^2<distance2 then return false end
            end
        end end
        return true
    end
    local function nearestDistance(x,z)
        local result=math.huge
        for _,p in ipairs(existing) do result=min(result,(x-p.x)^2+(z-p.z)^2) end
        return result
    end
    local candidates={}
    local step=max(cfg.gridStep,ceil(sqrt(width*height/cfg.maxCandidates)))
    for x=cfg.edgeMargin,width-cfg.edgeMargin,step do
        for z=cfg.edgeMargin,height-cfg.edgeMargin,step do
            local mx,mz=width-x,height-z
            if (x<mx or (x==mx and z<mz)) and (x-mx)^2+(z-mz)^2>=distance2
                and clear(x,z) and clear(mx,mz) then
                candidates[#candidates+1]={a={x=x,z=z},b={x=mx,z=mz},
                    score=min(nearestDistance(x,z),nearestDistance(mx,mz))}
            end
        end
    end
    table.sort(candidates,function(a,b)
        if a.score~=b.score then return a.score>b.score end
        if a.a.x~=b.a.x then return a.a.x<b.a.x end
        return a.a.z<b.a.z
    end)
    local placed,checks=0,0
    for _,pair in ipairs(candidates) do
        if placed>=cfg.minimum or checks>=cfg.maxPathChecks then break end
        local a,b=pair.a,pair.b
        if clear(a.x,a.z) and clear(b.x,b.z)
            and api.Valid(a.x,a.z) and api.Valid(b.x,b.z) then
            checks=checks+1
            if api.Reachable(a.x,a.z) and api.Reachable(b.x,b.z) then
                local pairIndex=placed/2+1
                local first=api.Create(a.x,a.z,pairIndex,0)
                if first then
                    local second=api.Create(b.x,b.z,pairIndex,2)
                    if second then
                        placed=placed+2
                        insert(a);insert(b)
                    else
                        -- A failed mirror must not leave an asymmetric farm.
                        api.Remove(first)
                    end
                end
            end
        end
    end
    return placed,placed>=cfg.minimum and 'complete' or 'insufficient-valid-pairs'
end
return M
